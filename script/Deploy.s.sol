// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { PingEmitter } from "../src/PingEmitter.sol";
import { WatchdogReactive } from "../src/WatchdogReactive.sol";
import { AlertBoard } from "../src/AlertBoard.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";

/// @notice Deploy order (per Reactive docs): reactive first, then callback
///         with the reactive address, then set the callback on the reactive
///         contract. All three deploy to Lasna testnet (chain 5318007).
///         Env: PRIVATE_KEY, PING_THRESHOLD (default 100),
///         TRANSFER_THRESHOLD (default 0.01 ether of WETH).
///         Run: forge script script/Deploy.s.sol --rpc-url https://lasna-rpc.rnk.dev/ --broadcast --chain-id 5318007
contract Deploy is Script {
    address payable internal constant SYSTEM = payable(0x8888888888888888888888888888888888888888);
    address internal constant WETH_BASE_SEPOLIA = 0x4200000000000000000000000000000000000006;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        uint256 pingThreshold = vm.envOr("PING_THRESHOLD", uint256(100));
        uint256 transferThreshold = vm.envOr("TRANSFER_THRESHOLD", uint256(0.01 ether));
        vm.startBroadcast(deployerKey);

        PingEmitter ping = new PingEmitter();
        console.log("PingEmitter:", address(ping));

        WatchdogReactive reactive = new WatchdogReactive{ value: 0.5 ether }(
            address(ping),
            WETH_BASE_SEPOLIA,
            pingThreshold,
            transferThreshold
        );
        console.log("WatchdogReactive:", address(reactive));

        AlertBoard board = new AlertBoard{ value: 0.5 ether }(IPayable(SYSTEM), address(reactive));
        console.log("AlertBoard:", address(board));

        reactive.setCallback(address(board));
        console.log("callback set on reactive");

        vm.stopBroadcast();
    }
}
