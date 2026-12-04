# Transfer Watchdog

**Large-transfer alerts, powered by Reactive Network. Set it once, forget it.**

A reactive contract on Lasna testnet watches WETH transfers on Base Sepolia. Any transfer of **0.01 WETH or more** triggers an on-chain alert automatically — no server, no cron job, no babysitting. A built-in test trigger (Ping) lets anyone demonstrate the full loop on demand.

Built for the **Reactive Omni Buildathon** (DoraHacks), Track 2 — *Set It and Forget It*.

Live demo: https://azkaanugrah30-debug.github.io/transfer-watchdog/

## How it works

```
WETH Transfer (Base Sepolia) ──┐
                                ▼
Ping event (Lasna, test trigger) ──► WatchdogReactive (Lasna)
                                        │ react(): amount >= threshold?
                                        ▼
                                  requestCallback ──► AlertBoard (Lasna)
                                                        │ logs AlertLogged
                                                        ▼
                                                  This page (reads Lasna RPC)
```

1. **Watch.** `WatchdogReactive` subscribes to `Transfer` events of WETH on Base Sepolia, plus `Ping` events from `PingEmitter` on Lasna.
2. **Filter.** When an event arrives, `react()` checks the amount. Below the threshold it is ignored — the contract never reverts just to filter (reverting still costs gas).
3. **Callback.** A matching event requests a callback to `AlertBoard` on Lasna, with the transfer details in the payload.
4. **Alert.** `AlertBoard` logs the alert on-chain. The frontend reads it straight from the public Lasna RPC — no backend, no API key.

## Contracts (Lasna testnet, chain 5318007)

| Contract | Address |
|---|---|
| PingEmitter | *(filled after deploy)* |
| WatchdogReactive | *(filled after deploy)* |
| AlertBoard | *(filled after deploy)* |
| WETH (Base Sepolia, watched) | `0x4200000000000000000000000000000000000006` |

Thresholds: ping ≥ 100 · WETH transfer ≥ 0.01.

## Proof — one full loop, on-chain

| Step | Tx hash |
|---|---|
| 1. Origin event (ping) | *(filled after live test)* |
| 2. Reactive tx | *(filled after live test)* |
| 3. Callback tx | *(filled after live test)* |

## Setup

```bash
# Foundry 1.x required
forge build
forge test --fork-url https://lasna-rpc.rnk.dev/
```

## Deploy (Lasna testnet)

```bash
# 1. Get lREACT: send Sepolia ETH to the faucet contract (1 ETH -> 100 lREACT)
cast send 0x9b9BB25f1A81078C544C829c5EB7822d747Cf434 \
  --rpc-url https://ethereum-sepolia-rpc.publicnode.com \
  --private-key $PRIVATE_KEY "request(address)" $YOUR_ADDRESS --value 0.1ether

# 2. Deploy (needs ~1.5 lREACT: 3 contracts + 0.5 lREACT funding each for reactive + board)
PRIVATE_KEY=$PRIVATE_KEY forge script script/Deploy.s.sol \
  --rpc-url https://lasna-rpc.rnk.dev/ --broadcast --chain-id 5318007

# 3. Fire a test ping and watch the loop
cast send <PING_ADDRESS> "ping(uint256)" 250 \
  --rpc-url https://lasna-rpc.rnk.dev/ --private-key $PRIVATE_KEY
```

## Demo video

*(link added after recording — under 3 minutes)*

## Credits

- Reactive Network docs: https://dev.reactive.network
- Reactive contract library: https://github.com/Reactive-Network/reactive-lib-omni (v0.1.0, vendored under `lib/`)
- Foundry: https://getfoundry.sh

## Notes

- **Testnet only.** Lasna + Base Sepolia. No real funds, no mainnet.
- The frontend is a static page (`index.html` + `app.js`) served from this repo via GitHub Pages; it talks to the public Lasna RPC directly.
