# 134-U22-ink-sepolia-zk-v1000

Status: [CANCELLED]

> [!WARNING]
> Cancelled: U22 does not enable ZK_DISPUTE_GAME. The v10 OPCM wires the ZK game to its bundled
> SP1 PLONK verifier, which relies on the BN254 curve
> ([BN254 security warning](https://blog.ethereum.org/2026/12/06/bn254-security-warning)), and
> `OPCMUpgradeV1000` now refuses `zkEnabled = true`, so this task no longer simulates. Do not sign
> or execute it. Discard any signatures already collected: they stay executable until the pinned
> nonces (L1PAO 65, FoundationUpgradeSafe 89, SecurityCouncil 79) are used by other transactions.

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
