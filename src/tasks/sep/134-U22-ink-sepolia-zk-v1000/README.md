# 134-U22-ink-sepolia-zk-v1000

Status: [READY TO SIGN]

## Objective

Second `OPCMUpgradeV1000` run on Ink Sepolia (not part of the interop set): registers ZK_DISPUTE_GAME (10) on the chain's DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Uses the same v10 OPCM as the U22 upgrade and the same ZK config as 132-U22-op-uni-zk-v1000.

## Simulation & Signing

```bash
cd src/tasks/sep/134-U22-ink-sepolia-zk-v1000

just simulate-stack sep 134-U22-ink-sepolia-zk-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 134-U22-ink-sepolia-zk-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
