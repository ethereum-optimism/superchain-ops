# 095-U22-op-uni-opcm-migrate-v1000

Status: [DRAFT, NOT READY TO SIGN]

## Objective

`OPCMv2.migrate` (`OPCMMigrateV1000`) for OP Mainnet and Unichain as one interop dependency set: deploys a shared ETHLockbox, DisputeGameFactory and AnchorStateRegistry, makes the first chain's DelayedWETH the shared one, moves both chains' ETH into the shared lockbox, enables INTEROP and registers SUPER_PERMISSIONED (5) and SUPER_CANNON_KONA (9) on the shared factory, respecting 9. One-way, invalidates prior withdrawal proofs. Ink and Soneium do not migrate.

## Simulation & Signing

```bash
cd src/tasks/eth/095-U22-op-uni-opcm-migrate-v1000

just simulate-stack eth 095-U22-op-uni-opcm-migrate-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack eth 095-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
