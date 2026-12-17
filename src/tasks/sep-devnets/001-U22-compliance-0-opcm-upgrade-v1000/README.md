# 001-U22-compliance-0-opcm-upgrade-v1000

Status: DRAFT, NOT READY TO SIGN

## Summary

| | |
|---|---|
| Target date | Dec 2026 |
| Depends on | compliance-0 in the superchain-registry (`sepolia-devnets`, superchain-registry #1455) and the registry submodule bump that includes it. |
| Sequencing | Prerequisite for U23 (`op-contracts/v11.0.0`) on compliance-0. The shared devnet SuperchainConfig was already upgraded by [sep/126](../../sep/126-U22-staging-devnet-2-3-op-uni-replica-opcm-upgrade-v1000/README.md), so this task skips `OPCM.upgradeSuperchain`. Staging PAO nonce 165. |

| Chain | Chain ID | Change |
|---|---|---|
| compliance-0 | 420130026 | v9 -> v10, SUPER_PERMISSIONED (5) kept |

## Objective

Upgrade 22 (`op-contracts/v10.0.0`) on the OP Labs staging devnet compliance-0: one `OPCM.upgrade` via `OPCMUpgradeV1000`, from the staging ProxyAdminOwner Safe `0xe934Dc97E347C6aCef74364B50125bb8689c40ff` (1-of-1). SUPER_PERMISSIONED (5) stays the only game and the respected game type; games 9 and 10 stay disabled, with all ZK fields zero.

## Open items

- [x] OPCM address: op-contracts/v10.0.0 OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` (`standard-versions-sepolia.toml`), the same one as sep/126.
- [x] Chain contracts: compliance-0 on the devnet SuperchainConfig `0x289d2A1b1AE6E0470D8B72E53B6E3f485f251DBb` (version 2.5.0) and the staging PAO (checked onchain).
- [x] `expectedValidationErrors`: OVERRIDES-L1PAOMULTISIG, SYSCON-130, DF-60, as on sepolia-devnet-3 (also SUPER_PERMISSIONED only). Confirmed in simulation.
- [ ] Bump `lib/superchain-registry` once superchain-registry #1455 is merged.
- [ ] Re-check staging PAO nonce (165 on 2026-12-16) before signing.

## Simulation & Signing

This is a **single-safe** task, so no child-safe argument is needed.

```bash
cd src
just simulate-stack sep-devnets 001-U22-compliance-0-opcm-upgrade-v1000

USE_KEYSTORE=1 SKIP_DECODE_AND_PRINT=1 just sign-stack sep-devnets 001-U22-compliance-0-opcm-upgrade-v1000
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
