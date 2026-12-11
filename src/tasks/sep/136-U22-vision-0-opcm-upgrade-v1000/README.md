# 136-U22-vision-0-opcm-upgrade-v1000

Status: [DRAFT, NOT READY TO SIGN]()

## Summary

| | |
|---|---|
| Target date | TBD (staging rehearsal of U22) |
| Depends on | superchain-registry PR adding `vision-0` (chain ID 420130025) to `sepolia-devnets`, merged and the `lib/superchain-registry` submodule bumped. Deploy of stg/vision-0 on op-contracts/v9 through the devnet v9.0.3 OPCM `0x49Fbb5dc6Af181bD91686a6520C16236040A20B1` (devnets-private #3010, #3184, #3189). |
| Sequencing | Staging ProxyAdminOwner nonce 165 (165 was last held by the cancelled sep/133). |

| Chain | Chain ID | Change |
|---|---|---|
| vision-0 | 420130025 | v9 -> v10, SUPER_PERMISSIONED (5) kept |

## Objective

Upgrade 22 (`op-contracts/v10.0.0`, 1-day withdrawals) on vision-0, a long-lived staging
devnet on Sepolia used to rehearse upgrades:
one `OPCM.upgradeSuperchain`, then one `OPCM.upgrade` via `OPCMUpgradeV1000`, from the staging
ProxyAdminOwner Safe `0xe934Dc97E347C6aCef74364B50125bb8689c40ff` (1-of-1). vision-0 runs
permissioned proofs only: SUPER_PERMISSIONED (5) stays the only game and the
respected game type; SUPER_CANNON_KONA (9) and ZK_DISPUTE_GAME (10) stay disabled.

## Open items

- [ ] superchain-registry: `vision-0` added to `sepolia-devnets` in
  [superchain-registry #1452](https://github.com/ethereum-optimism/superchain-registry/pull/1452);
  merge it and bump the `lib/superchain-registry` submodule (see the
  `fix-check-superchain-registry` skill). Simulated locally against #1452's branch (`f02ed895`).
- [x] `expectedValidationErrors`: `OVERRIDES-L1PAOMULTISIG,SYSCON-130,DF-60`, from the v10
  validator in simulation; each explained in VALIDATION.md.
- [x] Domain/message hashes, calldata and state changes in VALIDATION.md, from a passing
  simulation at Sepolia block 12314311.
- [x] OPCM address: op-contracts/v10.0.0 OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7`, as
  sep/126; on-chain `version()` 10.0.0, `devFeatureBitmap()` zero.
- [x] Chain contracts (op-deployer `state.json` in devnets-private `stg/vision-0`) checked
  on-chain: `SystemConfigProxy` `0x80997dca1d43e315590287ae7410f1eb945e22ea` reports
  `l2ChainId` 420130025, version 4.3.0, `lastUsedOPCM` the devnet v9.0.3 OPCM, the devnet
  SuperchainConfig `0x289d2A1b1AE6E0470D8B72E53B6E3f485f251DBb` (2.5.0); ProxyAdmin
  `0xd416a2D5C5CFdB14E35C7695143Ea6b70DFc7e46` and SystemConfig owned by the staging PAO.
- [x] Dispute games on-chain: only game 5 registered (impl
  `0x5C3eb47cB0174aea522a2a9Ae79487139A53D691`, bond 0, proposer
  `0xe3822be9d1084ea2278b2d463b7fb339371dc3e1`, the intent's proposer); games 0, 1, 4, 8, 9, 10
  unregistered; AnchorStateRegistry respected game type 5. Hence
  `startingRespectedGameType = 5`, `superCannonKonaEnabled = false`, zero prestate and bonds.
- [ ] Re-check staging PAO nonce (165 on 2026-12-11) before signing.

## Simulation & Signing

This is a **single-safe** task, so no child-safe argument is needed.

```bash
cd src/tasks/sep/136-U22-vision-0-opcm-upgrade-v1000

just simulate-stack sep 136-U22-vision-0-opcm-upgrade-v1000

USE_KEYSTORE=1 SKIP_DECODE_AND_PRINT=1 just sign-stack sep 136-U22-vision-0-opcm-upgrade-v1000
```

## Validation

See [VALIDATION.md](./VALIDATION.md).
