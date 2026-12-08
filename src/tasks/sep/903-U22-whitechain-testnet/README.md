# 903-U22-whitechain-testnet

Status: DRAFT, READY TO SIMULATE (not signed)

## Objective

Upgrade 22 (`op-contracts/v10.0.0`) on Whitechain Sepolia (chain id 1874): one
`OPCM.upgradeSuperchain` on the chain's own SuperchainConfig, then one `OPCM.upgrade`, through the
[OPCM `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7`](https://sepolia.etherscan.io/address/0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7)
(version 10.0.0), template `OPCMUpgradeV1000`. Executed by the ProxyAdminOwner Safe
`0x044a91B182C3B4c1b645421d9a3c498Dfa7cCb85` (2-of-3, Safe 1.4.1) at nonce 8.

| Chain | Chain ID | Change |
|---|---|---|
| Whitechain Sepolia | 1874 | v9 -> v10, SUPER_PERMISSIONED (5) kept |

- The respected game type, anchor root, anchor game, proposer and ETHLockbox
  (`0xA06f6ab459ddd8Ac8Df644f462B7D80C749F7fee`) are carried forward; the template asserts each.
- SUPER_CANNON_KONA (9) and ZK_DISPUTE_GAME (10) stay unregistered. The chain is not migrated:
  custom-gas-token chains cannot join an interop set.
- The withdrawal delays move from contract immutables into per-chain storage at their current
  values (proof maturity 7 days, dispute game finality 3.5 days, bond withdrawal 3.5 days). After
  the upgrade the ProxyAdminOwner can change them with `OptimismPortal2.setProofMaturityDelaySeconds`
  (1 to 7 days), `AnchorStateRegistry.setDisputeGameFinalityDelaySeconds` (12 hours to 3.5 days) and
  `DelayedWETH.setDelay` (12 hours to 7 days).

This task is the L1 contract upgrade only. The Lagoon hardfork is a separate step and is not
scheduled for Whitechain in the superchain-registry.

## Prerequisites

- sep/902 (U21) executed: SystemConfig 4.3.0, portal 6.1.0, respected game type 5. Met since
  2026-11-23.
- Safe nonce is 8. The hashes below are valid only at nonce 8.
- No component change is required for the L1 upgrade itself.

## EIP-7702 owners

Two of the three Safe owners carry an EIP-7702 delegation. `MultisigTask.sol` treats any owner with
code as a nested Safe and reverts on `nonce()`. Apply the patch in this folder before simulating
(it is not committed to the branch):

```bash
git apply src/tasks/sep/903-U22-whitechain-testnet/7702-multisigtask.patch
```

## Simulation & signing

Single-safe task, no child-safe argument.

```bash
cd src/tasks/sep/903-U22-whitechain-testnet
OP_CI_SEPOLIA_L1_ARCHIVE_RPC_URL=<sepolia archive rpc> SIMULATE_WITHOUT_LEDGER=1 just simulate
just sign                      # or USE_KEYSTORE=1 just sign
SIGNATURES=0x<sig1><sig2> just execute
```

If the simulation fails with `block not found`, pin `FORK_BLOCK_NUMBER` a few blocks behind the head.

## Validation

See [VALIDATION.md](./VALIDATION.md). Rehearsed on the replica devnet (chain id 18740) as
sep/904-U22-whitechain-replica.
