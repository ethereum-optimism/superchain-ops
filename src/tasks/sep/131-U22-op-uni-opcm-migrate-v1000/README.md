# 131-U22-op-uni-opcm-migrate-v1000

Status: [READY TO SIGN]

## Summary

| | |
|---|---|
| Target date | Dec 8, 2026, right after the upgrade |
| Depends on | [130-U22-op-ink-soneium-uni](../130-U22-op-ink-soneium-uni/README.md) (migrate requires every chain on the v10 OPCM). |
| Sequencing | Sepolia 2/3. Followed by [132-U22-op-uni-zk-v1000](../132-U22-op-uni-zk-v1000/README.md). Nonces L1PAO 63, FUS 87, SC 77. |

| Chain | Chain ID | Change |
|---|---|---|
| OP Sepolia Testnet | 11155420 | INTEROP, shared dispute contracts |
| Unichain Sepolia Testnet | 1301 | INTEROP, shared dispute contracts |

## Objective

`OPCMv2.migrate` (`OPCMMigrateV1000`) for OP Sepolia and Unichain Sepolia as one interop dependency set: deploys a shared ETHLockbox, DisputeGameFactory and AnchorStateRegistry, makes the first chain's DelayedWETH the shared one, moves both chains' ETH into the shared lockbox, enables INTEROP and registers SUPER_PERMISSIONED (5) and SUPER_CANNON_KONA (9) on the shared factory, respecting 9. One-way, invalidates prior withdrawal proofs. Ink Sepolia and Minato do not migrate.

## Open items

- [x] OPCM address: op-contracts/v10.0.0 OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` ([superchain-registry #1424](https://github.com/ethereum-optimism/superchain-registry/pull/1424), [`standard-versions-sepolia.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-versions-sepolia.toml#L23)).
- [x] `expectedValidationErrors` from the v10 validator in simulation.
- [x] Domain/message hashes in VALIDATION.md.
- [x] Calldata breakdown and state changes in VALIDATION.md.
- [x] Dependency-set kona interop prestate `0x034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d` (kona-client v1.10.0-rc.1, [superchain-registry #1425](https://github.com/ethereum-optimism/superchain-registry/pull/1425), [`standard-prestates.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-prestates.toml#L504-L506)).
- [x] Shared SUPER_PERMISSIONED proposer: the OP chain's current proposer (see config.toml).
- [x] Starting anchor: super root at 1796040000 (2026-11-30 12:00 UTC), recomputed from the L2 block headers (see VALIDATION.md); refresh again only if execution slips far enough that proof/blob history no longer covers it.
- [ ] Gas of the single atomic `migrate()` call (open question on #1626).
- [ ] Supernode with OP Sepolia + Unichain Sepolia, challenger/proposer/dispute-mon cut-over ready (infra, no ops task).

## Simulation & Signing

This is a **nested** task: signers act through one of the L1PAO's two owner safes, so the
child-safe argument (`council` or `foundation`) is required.

```bash
cd src/tasks/sep/131-U22-op-uni-opcm-migrate-v1000

just simulate-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
