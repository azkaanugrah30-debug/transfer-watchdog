// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/src/base/AbstractCallback.sol";

/// @title AlertBoard — callback contract for Transfer Watchdog (Lasna).
/// @notice Receives callbacks from WatchdogReactive via the Lasna callback
///         proxy, which on Lasna IS the system contract
///         (0x8888888888888888888888888888888888888888).
///         Stores an on-chain alert log the frontend reads:
///         kind 0 = test ping, kind 1 = large WETH transfer on Base Sepolia.
contract AlertBoard is AbstractCallback {
    struct Alert {
        uint8 kind;
        address from;
        address to;
        uint256 value;
        uint256 timestamp;
    }

    event AlertLogged(
        address indexed reactive,
        uint8 kind,
        address from,
        address to,
        uint256 value,
        uint256 timestamp
    );

    Alert[] public alerts;
    uint256 public alertCount;
    uint256 public lastValue;
    uint256 public lastAt;
    uint8 public lastKind;

    constructor(IPayable callbackProxy_, address callbackSender_) payable AbstractCallback(callbackProxy_, callbackSender_) {}

    function alert(address reactive_, uint8 kind_, address from_, address to_, uint256 value_)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        alerts.push(Alert({ kind: kind_, from: from_, to: to_, value: value_, timestamp: block.timestamp }));
        alertCount++;
        lastValue = value_;
        lastAt = block.timestamp;
        lastKind = kind_;
        emit AlertLogged(reactive_, kind_, from_, to_, value_, block.timestamp);
    }

    function getAlerts() external view returns (Alert[] memory) {
        return alerts;
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }
}
