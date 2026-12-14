# 095-U22-op-uni-opcm-migrate-v1000

Status: [EXECUTED](https://etherscan.io/tx/0x0f4b5bd12e826fa05ac24c967ccfce721fb1a0baf9717a2b4ae6e236047c77d2)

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
