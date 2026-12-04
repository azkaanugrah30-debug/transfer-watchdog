// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test, console } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";
import { PingEmitter } from "../src/PingEmitter.sol";
import { WatchdogReactive } from "../src/WatchdogReactive.sol";
import { AlertBoard } from "../src/AlertBoard.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";

/// @notice Fork test against Lasna (forge test --fork-url https://lasna-rpc.rnk.dev/).
///         Validates: deploy + both subscriptions (constructor), react() for
///         Ping and WETH Transfer paths (threshold filter, callback request),
///         wrong-topic/wrong-chain filtering, onlySystem guard, and the
///         AlertBoard callback path via pranked proxy.
contract WatchdogTest is Test {
    address payable internal constant SYSTEM = payable(0x8888888888888888888888888888888888888888);
    address internal constant WETH_BASE_SEPOLIA = 0x4200000000000000000000000000000000000006;
    uint256 internal constant PING_TOPIC_0 = uint256(keccak256("Ping(address,uint256)"));
    uint256 internal constant TRANSFER_TOPIC_0 = uint256(keccak256("Transfer(address,address,uint256)"));

    PingEmitter ping;
    WatchdogReactive reactive;
    AlertBoard board;

    function setUp() public {
        ping = new PingEmitter();
        reactive = new WatchdogReactive{ value: 1 ether }(address(ping), WETH_BASE_SEPOLIA, 100, 0.01 ether);
        board = new AlertBoard{ value: 1 ether }(IPayable(SYSTEM), address(reactive));
        reactive.setCallback(address(board));
    }

    function _pingLog(address user, uint256 value) internal view returns (IReactive.LogRecord memory) {
        return
            IReactive.LogRecord({
                chainId: 5318007,
                contractAddress: address(ping),
                topic0: PING_TOPIC_0,
                topic1: uint256(uint160(user)),
                topic2: 0,
                topic3: 0,
                data: abi.encode(value),
                blockNumber: block.number,
                opCode: 3,
                blockHash: 0,
                txHash: 0,
                logIndex: 0
            });
    }

    function _transferLog(address from, address to, uint256 value) internal view returns (IReactive.LogRecord memory) {
        return
            IReactive.LogRecord({
                chainId: 84532,
                contractAddress: WETH_BASE_SEPOLIA,
                topic0: TRANSFER_TOPIC_0,
                topic1: uint256(uint160(from)),
                topic2: uint256(uint160(to)),
                topic3: 0,
                data: abi.encode(value),
                blockNumber: block.number,
                opCode: 3,
                blockHash: 0,
                txHash: 0,
                logIndex: 0
            });
    }

    function testReactPingBelowThresholdNoCallback() public {
        vm.prank(SYSTEM);
        reactive.react(_pingLog(address(0x1234), 50));
        assertEq(reactive.pingsSeen(), 1);
        assertEq(reactive.lastPingValue(), 50);
        assertEq(reactive.callbacksRequested(), 0);
    }

    function testReactPingAtThresholdRequestsCallback() public {
        vm.recordLogs();
        vm.prank(SYSTEM);
        reactive.react(_pingLog(address(0x1234), 250));
        assertEq(reactive.pingsSeen(), 1);
        assertEq(reactive.lastPingValue(), 250);
        assertEq(reactive.callbacksRequested(), 1);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bool found;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == SYSTEM) found = true;
        }
        assertTrue(found, "no CallbackRequest event from SYSTEM");
    }

    function testReactTransferBelowThresholdNoCallback() public {
        vm.prank(SYSTEM);
        reactive.react(_transferLog(address(0x1111), address(0x2222), 0.005 ether));
        assertEq(reactive.transfersSeen(), 1);
        assertEq(reactive.lastTransferValue(), 0.005 ether);
        assertEq(reactive.lastTransferFrom(), address(0x1111));
        assertEq(reactive.callbacksRequested(), 0);
    }

    function testReactTransferAtThresholdRequestsCallback() public {
        vm.recordLogs();
        vm.prank(SYSTEM);
        reactive.react(_transferLog(address(0x1111), address(0x2222), 0.05 ether));
        assertEq(reactive.transfersSeen(), 1);
        assertEq(reactive.lastTransferValue(), 0.05 ether);
        assertEq(reactive.callbacksRequested(), 1);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bool found;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == SYSTEM) found = true;
        }
        assertTrue(found, "no CallbackRequest event from SYSTEM");
    }

    function testReactIgnoresOtherTopics() public {
        IReactive.LogRecord memory log_ = _pingLog(address(0x1234), 999);
        log_.topic0 = uint256(keccak256("SomethingElse()"));
        vm.prank(SYSTEM);
        reactive.react(log_);
        assertEq(reactive.pingsSeen(), 0);
        assertEq(reactive.transfersSeen(), 0);
    }

    function testReactIgnoresWrongChain() public {
        IReactive.LogRecord memory log_ = _transferLog(address(0x1111), address(0x2222), 1 ether);
        log_.chainId = 1; // mainnet, not Base Sepolia
        vm.prank(SYSTEM);
        reactive.react(log_);
        assertEq(reactive.transfersSeen(), 0);
    }

    function testReactRevertsForNonSystem() public {
        vm.expectRevert();
        reactive.react(_pingLog(address(0x1234), 250));
    }

    function testCallbackBoardAcceptsOnlyProxyAndSender() public {
        // Direct call (not via proxy) must revert.
        vm.expectRevert();
        board.alert(address(reactive), 0, address(0x1234), address(0), 250);
        // Via proxy (SYSTEM on Lasna) with the right sender works.
        vm.prank(SYSTEM);
        board.alert(address(reactive), 0, address(0x1234), address(0), 250);
        assertEq(board.alertCount(), 1);
        assertEq(board.lastValue(), 250);
        assertEq(board.lastKind(), 0);
        // Via proxy but wrong sender must revert.
        vm.prank(SYSTEM);
        vm.expectRevert();
        board.alert(address(0xdead), 0, address(0x1234), address(0), 250);
    }

    function testCallbackBoardStoresTransferAlert() public {
        vm.prank(SYSTEM);
        board.alert(address(reactive), 1, address(0x1111), address(0x2222), 0.05 ether);
        assertEq(board.alertCount(), 1);
        AlertBoard.Alert[] memory alerts = board.getAlerts();
        assertEq(alerts.length, 1);
        assertEq(alerts[0].kind, 1);
        assertEq(alerts[0].from, address(0x1111));
        assertEq(alerts[0].to, address(0x2222));
        assertEq(alerts[0].value, 0.05 ether);
    }
}
