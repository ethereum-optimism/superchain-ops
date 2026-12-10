# 903-U22-whitechain-testnet

Status: READY TO SIGN (hashes verified by simulation at Safe nonce 8; not signed)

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

## Rehearsal

Rehearsed end to end on 2026-12-08 on a Sepolia replica of Whitechain (chain id 18741: custom gas
token, permissioned, 1 s blocks, deployed at v8 with the same op-deployer build, then U21).

- Same template and inputs as this task, apart from the chain's addresses. Two differences: the
  replica Safe is 1-of-1 with a plain EOA owner (executed with a pre-validated signature, so the
  EIP-7702 patch and the two-signature flow were exercised only in this task's own simulation), and
  the replica's `minBaseFee` is 0, so the packed SystemConfig slot exception was likewise exercised
  only here. The upgrade executed
  in one transaction
  ([`0x53020458...cdb34`](https://sepolia.etherscan.io/tx/0x53020458edf73a43935fb477332033675c3d9307cdcb6cce4e089b885a3cdb34),
  2,156,847 gas). The state diff had the same shape as here: 8 accounts, 15 slots.
- After it: SystemConfig 4.4.0, OptimismPortal2 7.5.1, AnchorStateRegistry 5.1.0, DelayedWETH
  3.0.0, ETHLockbox 2.1.0. Delays read 604800 / 302400 / 302400 seconds, respected game type 5,
  lockbox unchanged.
- The chain kept proposing on the pre-upgrade component versions (op-node v1.19.11, op-batcher
  v1.17.4, op-proposer v1.17.1), so the L1 upgrade needs no component change beforehand.
- Lagoon was then activated on the replica with op-node v1.21.0, op-reth v2.11.0, op-batcher
  v1.19.0 and op-proposer v1.18.0. The fork block carried the 30 upgrade transactions, all
  successful; it was batched and derived as safe, and the first proposal after the fork matched
  the node's super root.

Two things to know when moving a node to op-node v1.21.0:

- `--sequencer.max-safe-lag` no longer exists; the node will not start with it.
- Once `lagoon_time` is set, a chain that is not in the superchain-registry build must pass
  `--interop.dependency-set` with a file containing only itself
  (`{"dependencies":{"1874":{}}}`), or op-node exits at startup.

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

See [VALIDATION.md](./VALIDATION.md). Re-simulated on 2026-12-08 at Sepolia head ~12294900: same
hashes, same 8 accounts and 15 slots. See [Rehearsal](#rehearsal) for the replica run.
