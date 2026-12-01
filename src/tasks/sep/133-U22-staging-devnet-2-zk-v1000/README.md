# 133-U22-staging-devnet-2-zk-v1000

Status: [READY TO SIGN]

Staging run of the Ink ZK activation: sepolia-devnet-2 is the Ink-like staging chain (on v10, not in an interop set, SUPER_CANNON_KONA respected). Same single OPCM re-run as [134-U22-ink-sepolia-zk-v1000](../134-U22-ink-sepolia-zk-v1000/README.md) and eth/097 (ZK on, SCK off, respect 10).

## Summary

| | |
|---|---|
| Target date | TBD, before sep/134 (Ink Sepolia) |
| Depends on | [126-U22-staging-devnet-2-3-op-uni-replica-opcm-upgrade-v1000](../126-U22-staging-devnet-2-3-op-uni-replica-opcm-upgrade-v1000/README.md) (executed) and the staging hard fork. |
| Sequencing | Staging. Staging PAO nonce 162. Must run before sep/134 and eth/097. |

| Chain | Chain ID | Change |
|---|---|---|
| sepolia-devnet-2 | 420130015 | ZK (10) on, SCK (9) off, respect 10 |

## Objective

Second `OPCMUpgradeV1000` run on sepolia-devnet-2 from the staging ProxyAdminOwner Safe `0xe934Dc97E347C6aCef74364B50125bb8689c40ff` (1-of-1): registers ZK_DISPUTE_GAME (10) on the chain's own DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Exercises the non-interop ZK path before Ink Sepolia and Ink.

## Open items

- [x] OPCM address: op-contracts/v10.0.0 OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` ([`standard-versions-sepolia.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-versions-sepolia.toml#L23)).
- [x] `expectedValidationErrors`: OVERRIDES-L1PAOMULTISIG, SYSCON-130, as in sep/126.
- [x] ZK config: vkey `0x0073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d71562` (kona-sp1 v1.0.0-rc.1, [superchain-registry #1426](https://github.com/ethereum-optimism/superchain-registry/pull/1426), [`standard-prestates.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-prestates.toml#L512-L514)), 4 day max challenge duration, 3 day max prove duration, 0.1 ETH challenger bond, 0.2 ETH init bond.
- [x] Domain/message hashes in VALIDATION.md.
- [x] Calldata breakdown and state changes in VALIDATION.md.
- [ ] ZK proposer and challenger config ready for devnet-2; stop proposer, execute, restart.
- [ ] Old challenger keeps playing in-flight SUPER_CANNON_KONA games.

## Simulation & Signing

This is a **single-safe** task, so no child-safe argument is needed.

```bash
cd src/tasks/sep/133-U22-staging-devnet-2-zk-v1000

just simulate-stack sep 133-U22-staging-devnet-2-zk-v1000

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 133-U22-staging-devnet-2-zk-v1000
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
