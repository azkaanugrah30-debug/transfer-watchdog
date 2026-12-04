// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";

/// @title WatchdogReactive — Reactive Network contract for Transfer Watchdog.
/// @notice Subscribes to TWO event sources:
///   1. `Transfer` of WETH on Base Sepolia (chain 84532) — the real feature:
///      any transfer >= transferThreshold triggers a callback.
///   2. `Ping` from PingEmitter on Lasna (chain 5318007) — a deterministic
///      demo trigger: anyone can fire a ping and watch the full loop run.
///         On a matching event it requests a callback to AlertBoard on Lasna
///         (chainId == block.chainid), which logs the alert on-chain.
///         Track 2 (Set It and Forget It): a personal large-transfer alert
///         you set once and leave running.
contract WatchdogReactive is AbstractReactive {
    uint256 public constant BASE_SEPOLIA_CHAIN_ID = 84532;
    uint256 public constant LASNA_CHAIN_ID = 5318007;
    uint256 public constant TRANSFER_TOPIC_0 = uint256(keccak256("Transfer(address,address,uint256)"));
    uint256 public constant PING_TOPIC_0 = uint256(keccak256("Ping(address,uint256)"));

    address public immutable pingContract;
    address public immutable wethContract;
    address public owner;
    address public callbackContract;
    uint256 public pingThreshold;
    uint256 public transferThreshold;

    uint256 public pingsSeen;
    uint256 public transfersSeen;
    uint256 public lastPingValue;
    address public lastPingUser;
    uint256 public lastTransferValue;
    address public lastTransferFrom;
    address public lastTransferTo;
    uint256 public callbacksRequested;

    event PingObserved(address indexed user, uint256 value);
    event TransferObserved(address indexed from, address indexed to, uint256 value);
    event CallbackRequested(address indexed to, uint256 value);

    constructor(
        address pingContract_,
        address wethContract_,
        uint256 pingThreshold_,
        uint256 transferThreshold_
    ) payable {
        owner = msg.sender;
        pingContract = pingContract_;
        wethContract = wethContract_;
        pingThreshold = pingThreshold_;
        transferThreshold = transferThreshold_;
        // Real feature: large WETH transfers on Base Sepolia.
        SYSTEM.subscribe(
            BASE_SEPOLIA_CHAIN_ID,
            wethContract_,
            TRANSFER_TOPIC_0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
        // Demo trigger: Ping events on Lasna itself.
        SYSTEM.subscribe(
            LASNA_CHAIN_ID,
            pingContract_,
            PING_TOPIC_0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    function setCallback(address callback_) external onlyOwner {
        callbackContract = callback_;
    }

    function setThresholds(uint256 pingThreshold_, uint256 transferThreshold_) external onlyOwner {
        pingThreshold = pingThreshold_;
        transferThreshold = transferThreshold_;
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }

    function _requestAlert(uint8 kind, address from_, address to_, uint256 value_) internal {
        bytes memory payload = abi.encodeWithSignature(
            "alert(address,uint8,address,address,uint256)",
            address(0),
            kind,
            from_,
            to_,
            value_
        );
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: block.chainid,
                recipient: callbackContract,
                gasLimit: 500000,
                payload: payload
            })
        );
        callbacksRequested++;
        emit CallbackRequested(callbackContract, value_);
    }

    /// @inheritdoc IReactive
    function react(LogRecord memory log_) external onlySystem {
        if (log_.opCode != 3) return;
        if (log_.topic0 == TRANSFER_TOPIC_0 && log_.chainId == BASE_SEPOLIA_CHAIN_ID) {
            address from = address(uint160(log_.topic1));
            address to = address(uint160(log_.topic2));
            uint256 value = abi.decode(log_.data, (uint256));
            transfersSeen++;
            lastTransferFrom = from;
            lastTransferTo = to;
            lastTransferValue = value;
            emit TransferObserved(from, to, value);
            if (value >= transferThreshold && callbackContract != address(0)) {
                _requestAlert(1, from, to, value);
            }
            return;
        }
        if (log_.topic0 == PING_TOPIC_0 && log_.chainId == LASNA_CHAIN_ID) {
            address user = address(uint160(log_.topic1));
            uint256 value = abi.decode(log_.data, (uint256));
            pingsSeen++;
            lastPingUser = user;
            lastPingValue = value;
            emit PingObserved(user, value);
            if (value >= pingThreshold && callbackContract != address(0)) {
                _requestAlert(0, user, address(0), value);
            }
            return;
        }
    }
}
