# 131-U22-op-uni-opcm-migrate-v1000

Status: [READY TO SIGN]

## Objective

`OPCMv2.migrate` (`OPCMMigrateV1000`) for OP Sepolia and Unichain Sepolia as one interop dependency set: deploys a shared ETHLockbox, DisputeGameFactory and AnchorStateRegistry, makes the first chain's DelayedWETH the shared one, moves both chains' ETH into the shared lockbox, enables INTEROP and registers SUPER_PERMISSIONED (5) and SUPER_CANNON_KONA (9) on the shared factory, respecting 9. One-way, invalidates prior withdrawal proofs. Ink Sepolia and Minato do not migrate.

## Simulation & Signing

```bash
cd src/tasks/sep/131-U22-op-uni-opcm-migrate-v1000

just simulate-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
