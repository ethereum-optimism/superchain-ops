# 133-U22-staging-devnet-2-zk-v1000

Status: [CANCELLED]

> [!WARNING]
> Cancelled: U22 does not enable ZK_DISPUTE_GAME. The v10 OPCM wires the ZK game to its bundled
> SP1 PLONK verifier, which relies on the BN254 curve
> ([BN254 security warning](https://blog.ethereum.org/2026/12/06/bn254-security-warning)), and
> `OPCMUpgradeV1000` now refuses `zkEnabled = true`, so this task no longer simulates. Do not sign
> or execute it. Discard any signature already collected: it stays executable until staging PAO
> nonce 165 is used by another transaction.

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
