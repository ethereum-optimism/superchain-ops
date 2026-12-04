# 133-U22-staging-devnet-2-zk-v1000

Status: [READY TO SIGN]

## Objective

Second `OPCMUpgradeV1000` run on sepolia-devnet-2 from the staging ProxyAdminOwner Safe `0xe934Dc97E347C6aCef74364B50125bb8689c40ff` (1-of-1): registers ZK_DISPUTE_GAME (10) on the chain's own DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Exercises the non-interop ZK path before Ink Sepolia and Ink.

## Simulation & Signing

```bash
cd src/tasks/sep/133-U22-staging-devnet-2-zk-v1000

just simulate-stack sep 133-U22-staging-devnet-2-zk-v1000

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 133-U22-staging-devnet-2-zk-v1000
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
