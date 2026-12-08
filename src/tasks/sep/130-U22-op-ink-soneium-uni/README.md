# 130-U22-op-ink-soneium-uni

Status: [EXECUTED](https://sepolia.etherscan.io/tx/0x284daae348804d032797cd4efe271b42a7231547081a401f7800bca78d96521a)

## Objective

Upgrade 22 (`op-contracts/v10.0.0`) on OP, Ink, Soneium and Unichain Sepolia from the Sepolia L1PAO `0x1Eb2fFc903729a0F03966B917003800b145F56E2` (FoundationUpgradeSafe + SecurityCouncil): one `OPCM.upgradeSuperchain`, then one `OPCM.upgrade` per chain via `OPCMUpgradeV1000`. Every chain keeps SUPER_CANNON_KONA (9) as the respected game type, its anchor, delays and ETHLockbox.

## Simulation & Signing

```bash
cd src/tasks/sep/130-U22-op-ink-soneium-uni

just simulate-stack sep 130-U22-op-ink-soneium-uni council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 130-U22-op-ink-soneium-uni council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
