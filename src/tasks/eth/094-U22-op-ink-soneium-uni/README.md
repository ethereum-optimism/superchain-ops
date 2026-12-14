# 094-U22-op-ink-soneium-uni

Status: [EXECUTED](https://etherscan.io/tx/0x493d87bb27099cbdfb79bda86eddc4facb1a0d80e70514b4698cb3233154cd17)

## Objective

Upgrade 22 (`op-contracts/v10.0.0`) on the four OP-governed Mainnet chains from the Mainnet L1PAO `0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A` (FoundationUpgradeSafe + SecurityCouncil): one `OPCM.upgradeSuperchain`, then one `OPCM.upgrade` per chain via `OPCMUpgradeV1000`. OP Mainnet, Ink and Unichain keep SUPER_CANNON_KONA (9); Soneium stays permissioned on SUPER_PERMISSIONED (5). Only OP Mainnet and Unichain migrate afterwards.

## Simulation & Signing

```bash
cd src/tasks/eth/094-U22-op-ink-soneium-uni

just simulate-stack eth 094-U22-op-ink-soneium-uni council   # or foundation

SKIP_DECODE_AND_PRINT=1 just sign-stack eth 094-U22-op-ink-soneium-uni council   # or foundation
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
