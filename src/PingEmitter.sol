// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title PingEmitter — deterministic demo trigger for Transfer Watchdog (Lasna).
/// @notice Emits Ping events that WatchdogReactive subscribes to.
///         Call ping(value) with value >= the ping threshold (default 100)
///         and the full loop runs: event -> reactive -> callback -> alert.
///         This guarantees a demonstrable on-chain loop at any time, even
///         when no large WETH transfer happens on Base Sepolia.
contract PingEmitter {
    event Ping(address indexed user, uint256 value);

    function ping(uint256 value) external {
        emit Ping(msg.sender, value);
    }
}
