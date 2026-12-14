# 132-U22-op-uni-zk-v1000

Status: [CANCELLED]

> [!WARNING]
> Cancelled: U22 does not enable ZK_DISPUTE_GAME. The v10 OPCM wires the ZK game to its bundled
> SP1 PLONK verifier, which relies on the BN254 curve
> ([BN254 security warning](https://blog.ethereum.org/2026/12/06/bn254-security-warning)), and
> `OPCMUpgradeV1000` now refuses `zkEnabled = true`, so this task no longer simulates. Do not sign
> or execute it. Discard any signatures already collected: they stay executable until the pinned
> nonces (L1PAO 64, FoundationUpgradeSafe 88, SecurityCouncil 78) are used by other transactions.

## Objective

Second `OPCMUpgradeV1000` run on the migrated OP Sepolia + Unichain Sepolia set: registers ZK_DISPUTE_GAME (10) on the shared DisputeGameFactory, disables SUPER_CANNON_KONA (9) and sets the respected game type to 10. Must use the same v10 OPCM address as the upgrade. Both chains carry identical game configs.

## Simulation & Signing

```bash
cd src/tasks/sep/132-U22-op-uni-zk-v1000

just simulate-stack sep 132-U22-op-uni-zk-v1000 council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 132-U22-op-uni-zk-v1000 council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
