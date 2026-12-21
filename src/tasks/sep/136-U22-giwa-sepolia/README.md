# 136-U22-giwa-sepolia

Status: DRAFT, NOT READY TO SIGN

## Objective

Executes the L1 part of Upgrade 22 (`op-contracts/v10.0.0`) on GIWA Sepolia Testnet (chain id
91342) in a single transaction from the GIWA Sepolia ProxyAdminOwner
([`0x0B266965c88C78f17e1F9f59784249bf8Da1CB9E`](https://github.com/ethereum-optimism/superchain-registry/blob/f03068f75ce200dd39c6f77639015cc6fc413d34/superchain/configs/sepolia/giwa.toml#L44),
a nested 2-of-2 of the DunamuUpgradeSafe `0x3d58888b6903B87bD030b93F6FD37cb843b92DB7` and the
GIWASecurityCouncil `0x37FF75B6545F0747b21c43EEB95744b791d1bf1C`, each 1-of-1): one
`OPCM.upgradeSuperchain` on GIWA's own SuperchainConfig followed by one `OPCM.upgrade`, through
the v10.0.0
[OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7`](https://github.com/ethereum-optimism/superchain-registry/blob/f03068f75ce200dd39c6f77639015cc6fc413d34/validation/standard/standard-versions-sepolia.toml#L28-L43)
(version 10.0.0).

| Chain | Chain ID | Respected game type | SystemConfigProxy |
|---|---|---|---|
| GIWA Sepolia Testnet | 91342 | SUPER_PERMISSIONED (5), unchanged | [`0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984`](https://github.com/ethereum-optimism/superchain-registry/blob/f03068f75ce200dd39c6f77639015cc6fc413d34/superchain/configs/sepolia/giwa.toml#L49) |

The upgrade moves `SystemConfig` to 4.4.0, `OptimismPortal2` to 7.5.1, the
`AnchorStateRegistry` to 5.1.0, the `DelayedWETH` to 3.0.0, the `ETHLockbox` to 2.1.0, the
`L1CrossDomainMessenger` to 3.4.0 and the `L1StandardBridge` to 2.9.0. v10 stores the
withdrawal delays per chain; the upgrade carries GIWA's current values forward unchanged (proof
maturity 7 days, dispute game finality 3.5 days, bond withdrawal 3.5 days). GIWA Sepolia is
permissioned-only and not migrated (no `INTEROP`): it stays on SUPER_PERMISSIONED with the same
game implementation and arguments, SUPER_CANNON_KONA stays disabled, and the anchor is carried
forward (same shape as sepolia-devnet-6 in
[sep/127](../127-U22-staging-devnet-6-opcm-upgrade-v1000/README.md)). The Lagoon hardfork is
activated separately through the chain's `lagoon_time`.

## Simulation & Signing

This is a **nested** task: signers act through one of the ProxyAdminOwner's two owner safes, so
the child-safe argument (`DunamuUpgradeSafe` or `GIWASecurityCouncil`) is required.

```bash
cd src/tasks/sep/136-U22-giwa-sepolia

just simulate-stack sep 136-U22-giwa-sepolia DunamuUpgradeSafe   # or GIWASecurityCouncil

SKIP_DECODE_AND_PRINT=1 just sign-stack sep 136-U22-giwa-sepolia DunamuUpgradeSafe   # or GIWASecurityCouncil
```

## Execution

For facilitators, once both child safes have collected their signatures: approve once per
safe, then execute. Run the pre-execution checks in [VALIDATION.md](./VALIDATION.md) first.
Pass `TENDERLY_GAS` explicitly: forge's own gas estimate is too low for the child approvals
(the inner Safe call runs out of gas with `GS013`).

```bash
cd src/tasks/sep/136-U22-giwa-sepolia

TENDERLY_GAS=10000000 SIGNATURES=0x... just approve DunamuUpgradeSafe
TENDERLY_GAS=10000000 SIGNATURES=0x... just approve GIWASecurityCouncil
TENDERLY_GAS=10000000 just execute
```

## Validation

See [VALIDATION.md](./VALIDATION.md) for the expected domain/message hashes, the signer
checklist, the calldata breakdown, the pre-execution checks, the expected state changes and
the post-execution checks.
