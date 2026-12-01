# 134-U22-ink-sepolia-zk-v1000

Status: [READY TO SIGN]

ZK is activated on Ink Sepolia with a single OPCM re-run (ZK on, SUPER_CANNON_KONA off, respect 10), the same operation as [132-U22-op-uni-zk-v1000](../132-U22-op-uni-zk-v1000/README.md) for OP and Unichain.

## Summary

| | |
|---|---|
| Target date | TBD, after sep/132 |
| Depends on | [132-U22-op-uni-zk-v1000](../132-U22-op-uni-zk-v1000/README.md) (Dec 11, 2026) and the staging rehearsal [133-U22-staging-devnet-2-zk-v1000](../133-U22-staging-devnet-2-zk-v1000/README.md). |
| Sequencing | Runs after 132-U22-op-uni-zk-v1000. Nonces L1PAO 65, FUS 89, SC 79. Any L1PAO/FUS/SC task landing before it shifts these. |

| Chain | Chain ID | Change |
|---|---|---|
| Ink Sepolia | 763373 | ZK (10) on, SCK (9) off, respect 10 |

## Objective

Second `OPCMUpgradeV1000` run on Ink Sepolia (not part of the interop set): registers ZK_DISPUTE_GAME (10) on the chain's DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Uses the same v10 OPCM as the U22 upgrade and the same ZK config as 132-U22-op-uni-zk-v1000.

## Open items

- [x] OPCM address: op-contracts/v10.0.0 OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` ([`standard-versions-sepolia.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-versions-sepolia.toml#L23)).
- [x] ZK config: vkey `0x0073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d71562` (kona-sp1 v1.0.0-rc.1, [superchain-registry #1426](https://github.com/ethereum-optimism/superchain-registry/pull/1426), [`standard-prestates.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-prestates.toml#L512-L514)), 4 day max challenge duration, 3 day max prove duration, 0.1 ETH challenger bond, 0.2 ETH init bond.
- [x] Domain/message hashes in VALIDATION.md.
- [x] Calldata breakdown and state changes in VALIDATION.md.
- [ ] Execution date (a few weeks after 132-U22-op-uni-zk-v1000).
- [ ] Re-pin nonces against whatever lands in between.
- [ ] ZK proposer and challenger config ready for Ink Sepolia; stop proposer, execute, restart.
- [ ] Old challenger keeps playing in-flight SUPER_CANNON_KONA games.

## Simulation & Signing

This is a **nested** task: signers act through one of the L1PAO's two owner safes, so the
child-safe argument (`council` or `foundation`) is required.

```bash
cd src/tasks/sep/134-U22-ink-sepolia-zk-v1000

just simulate-stack sep 134-U22-ink-sepolia-zk-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 134-U22-ink-sepolia-zk-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
