# 131-U22-op-uni-opcm-migrate-v1000

Status: [EXECUTED](https://sepolia.etherscan.io/tx/0x767deee4bd45aeb6394436154a83929b108ce4e527b8f93b1df1e4aec2373cc2)

## Objective

`OPCMv2.migrate` (`OPCMMigrateV1000`) for OP Sepolia and Unichain Sepolia as one interop dependency set: deploys a shared ETHLockbox, DisputeGameFactory and AnchorStateRegistry, makes the first chain's DelayedWETH the shared one, moves both chains' ETH into the shared lockbox, enables INTEROP and registers SUPER_PERMISSIONED (5) and SUPER_CANNON_KONA (9) on the shared factory, respecting 9. One-way, invalidates prior withdrawal proofs.

## Simulation & Signing

```bash
cd src/tasks/sep/131-U22-op-uni-opcm-migrate-v1000

just simulate-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
