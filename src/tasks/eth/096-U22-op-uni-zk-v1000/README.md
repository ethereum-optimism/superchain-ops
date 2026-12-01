# 096-U22-op-uni-zk-v1000

Status: [DRAFT, NOT READY TO SIGN]

## Objective

Second `OPCMUpgradeV1000` run on the migrated OP Mainnet + Unichain set: registers ZK_DISPUTE_GAME (10) on the shared DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Must use the same v10 OPCM address as the upgrade. Both chains carry identical game configs.

## Simulation & Signing

```bash
cd src/tasks/eth/096-U22-op-uni-zk-v1000

just simulate-stack eth 096-U22-op-uni-zk-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack eth 096-U22-op-uni-zk-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
