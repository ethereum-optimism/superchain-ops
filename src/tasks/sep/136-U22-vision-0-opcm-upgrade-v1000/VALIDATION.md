# Validation

This document can be used to validate the inputs and result of the execution of the
transaction which you are signing.

## Expected Domain and Message Hashes

Validate the domain and message hashes. These values should match both the values on your
ledger and the values printed to the terminal when you run the task. The hashes assume the
pinned nonce in [config.toml](./config.toml) (staging ProxyAdminOwner 165) and move if that
nonce or the calldata changes.

> [!CAUTION]
>
> Before signing, ensure the below hashes match what is on your ledger.
>
> ### Staging ProxyAdminOwner (`0xe934Dc97E347C6aCef74364B50125bb8689c40ff`)
>
> - Domain Hash:  `0x07e03428d7125835eca12b6dd1a02903029b456da3a091ecd66fda859fbce61e`
> - Message Hash: `0x02e4f5e2dc79049c2f7eed7e420b4c49be91528e59691ee13e7ea5ccb0b7ffec`

Safe transaction hash: `0x06035f51ab9d273d81e1aa8ab59e928bd15b4f898fd4617e8927d2976590c9a1`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src/tasks/sep/136-U22-vision-0-opcm-upgrade-v1000
just simulate-stack sep 136-U22-vision-0-opcm-upgrade-v1000
```

Check:

1. The domain and message hashes printed to the terminal match the ones at the top of this
   file.
2. In the Tenderly link printed by the simulation: paste the `0x6a761202…` hex the simulation
   prints under "Insert the following hex into the 'Raw input data' field" (the Safe
   `execTransaction`, not the task calldata) into the **Raw input data** field and simulate; the
   contracts touched must be the ones listed in [Task State Changes](#task-state-changes),
   and nothing else.
3. The decoded `upgrade` input shows `startingRespectedGameType = 5`, game 5 enabled with
   proposer `0xe3822be9D1084eA2278b2D463b7fb339371dc3E1` and no bond, and games 0, 1, 8, 9 and
   10 disabled.

## For Facilitators and Reviewers

Everything from here on is for facilitators executing the task and for reviewers: the inputs,
the raw calldata and its breakdown, the pre-execution checks and execution commands, the
expected state changes and the post-execution checks. Signers only need the two sections above.

### Inputs, verified on Sepolia (2026-12-11)

Addresses come from the op-deployer `state.json` in devnets-private `stg/vision-0` and the
superchain-registry entry for `vision-0` (`sepolia-devnets`, superchain-registry #1452); each was
checked on-chain.

| Input | Value | Check |
|---|---|---|
| Executing Safe | `0xe934Dc97E347C6aCef74364B50125bb8689c40ff`, Safe 1.4.1, 1-of-1 (owner EOA `0x107781Bc6FA8f66B843f4216fd6D5862D3aa4fcd`), nonce 165 | `getOwners`, `getThreshold`, `nonce` |
| OPCM | `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7`, `version()` 10.0.0, `devFeatureBitmap()` zero | `op_contracts_manager` of `op-contracts/v10.0.0` in `standard-versions-sepolia.toml`; same OPCM as sep/126 |
| SuperchainConfig | `0x289d2A1b1AE6E0470D8B72E53B6E3f485f251DBb` (devnet), 2.5.0 | `SystemConfig.superchainConfig()` |
| SystemConfigProxy | `0x80997dca1D43e315590287aE7410f1eb945e22eA`, 4.3.0, `l2ChainId` 420130025, `lastUsedOPCM` `0x49Fbb5dc6Af181bD91686a6520C16236040A20B1` (devnet v9.0.3 OPCM) | on-chain |
| ProxyAdmin | `0xd416a2D5C5CFdB14E35C7695143Ea6b70DFc7e46`, owner the staging PAO | on-chain |
| DisputeGameFactoryProxy | `0x52C51252C810ab8540924E378a2090DDe89077a6`; only game 5 registered (impl `0x5C3eb47cB0174aea522a2a9Ae79487139A53D691`, bond 0, args ASR + proposer `0xe3822be9…c3E1`); 0, 1, 4, 8, 9, 10 unregistered | `gameImpls`, `initBonds`, `gameArgs` |
| AnchorStateRegistryProxy | `0x653AECA9D72994D135A1357432BebC65e3388483`, respected game type 5 | on-chain |
| DelayedWETH proxy | `0x88e8abaF5E47D671daeEB0342d1C4412c5F62040`, delay 302400 | `SystemConfig.delayedWETH()` |

vision-0 has no Challenger and no DelayedWETH entry in the registry, because its only game,
SUPER_PERMISSIONED, has no challenger and the registry derives DelayedWETH names from game types.
Neither changes the task: the template reads the DelayedWETH (and DisputeGameFactory,
AnchorStateRegistry, ETHLockbox) live from the chain to allowlist and check its writes, and it
looks up `Challenger` with a lookup that returns zero when absent, so no challenger override is
passed to the validator. The simulation prints "Target address not found in superchain-registry"
for the DelayedWETH for the same reason; that warning is expected.

### Task Calldata

```
0x82ad56cb000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000016000000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000060000000000000000000000000000000000000000000000000000000000000008486fe1c660000000000000000000000000000000000000000000000000000000000000020000000000000000000000000289d2a1b1ae6e0470d8b72e53b6e3f485f251dbb000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a70000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000006648a847e2e000000000000000000000000000000000000000000000000000000000000002000000000000000000000000080997dca1d43e315590287ae7410f1eb945e22ea00000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000520000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000c00000000000000000000000000000000000000000000000000000000000000160000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000002a00000000000000000000000000000000000000000000000000000000000000360000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000020000000000000000000000000e3822be9d1084ea2278b2d463b7fb339371dc3e10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000090000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a0000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000a000000000000000000000000000000000000000000000000000000000000000276f76657272696465732e6366672e7374617274696e6752657370656374656447616d6554797065000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000
```

### Understanding Task Calldata

The task is a single `Multicall3DelegateCall.aggregate3` from the staging ProxyAdminOwner
(selector `0x82ad56cb`) with **2** delegatecalls, both to the v10 OPCM
`0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` with `allowFailure = false`:

| # | Function | Selector | Payload |
|---|---|---|---|
| 1 | `upgradeSuperchain((address,(string,bytes)[]))` | `0x86fe1c66` | devnet SuperchainConfig `0x289d2A1b1AE6E0470D8B72E53B6E3f485f251DBb`, no extra instructions |
| 2 | `upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))` | `0x8a847e2e` | vision-0, decoded below |

Decoded `upgrade` input:

```
(0x80997dca1D43e315590287aE7410f1eb945e22eA,                 # vision-0 SystemConfigProxy
 [(false, 0, 0, 0x),                                         # CANNON: disabled
  (false, 0, 1, 0x),                                         # PERMISSIONED_CANNON: disabled
  (false, 0, 8, 0x),                                         # CANNON_KONA: disabled
  (true,  0, 5, 0x000…00e3822be9d1084ea2278b2d463b7fb339371dc3e1), # SUPER_PERMISSIONED: proposer, no bond
  (false, 0, 9, 0x),                                         # SUPER_CANNON_KONA: disabled
  (false, 0, 10, 0x)],                                       # ZK_DISPUTE_GAME: disabled
 [("overrides.cfg.startingRespectedGameType", 0x…05)])       # respected game type 5
```

The proposer is the live one from the SUPER_PERMISSIONED game args and the op-deployer intent.
To decode:

```bash
cast calldata-decode "aggregate3((address,bool,bytes)[])" <task calldata>
cast calldata-decode "upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))" <0x8a847e2e… payload>
```

### Pre-execution checks and execution

Before executing, confirm the live nonce still matches the pin in
[config.toml](./config.toml); if not, re-simulate and regenerate the hashes:

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com
cast call 0xe934Dc97E347C6aCef74364B50125bb8689c40ff "nonce()(uint256)" -r $RPC   # 165
```

Then execute with the collected signature (the safe is 1-of-1; `just execute` refuses to run
without `SIGNATURES`):

```bash
cd src/tasks/sep/136-U22-vision-0-opcm-upgrade-v1000

SIGNATURES=0x... just execute
```

### Task State Changes

From the simulation at Sepolia block 12314311. No ETH or ERC-20 moves and no proxy is created.
`upgradeSuperchain` writes nothing: the devnet SuperchainConfig is already at 2.5.0, the v10
version. Every "before" implementation is the `op-contracts/v9.0.0` entry and every "after" the
`op-contracts/v10.0.0` entry of `standard-versions-sepolia.toml`. Not written: L1ERC721Bridge
and OptimismMintableERC20Factory (already at their v10 versions), the L1CrossDomainMessenger
proxy (its implementation lives in the AddressManager), and the DisputeGameFactory (game 5 is
re-registered with the same implementation, args and bond; no other game is added). The starting
anchor root (`0xdead…` at 0) and empty anchor game are carried forward, which the template checks.

---

### `0x4df29d459e7ee9889efa0811e81103fff33c7234` (EthLockbox) - Chain ID: 420130025

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0xDF75E6b07E98873E36BA5c05508F80c1454e0aFe`
  - **After:** `0x406948c860F07b24AD910F9C48C2677Cc7eB78D1`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** ETHLockbox 2.0.0 → 2.1.0.

---

### `0x57eb700d89c82c907711b0a48ef2bf044b5d1342` (L1StandardBridge) - Chain ID: 420130025

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0xB37a11AadF167B2F0b8dD85372De4bC66CD4A891`
  - **After:** `0x6689Ae0CE25899a9a5eF22ddD453d56edabBA36E`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** L1StandardBridge 2.8.2 → 2.9.0.

---

### `0x653aeca9d72994d135a1357432bebc65e3388483` (AnchorStateRegistry) - Chain ID: 420130025

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000001`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000000002`
  - **Summary:** `_initialized` 1 → 2
  - **Detail:** Re-initialization by the v10 implementation (reinitializer version 2). The other variables packed in slot 0 stay zero.

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000007`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000049d40`
  - **Summary:** `disputeGameFinalityDelaySeconds` stored as 302400 (3.5 days)
  - **Detail:** v10 moves the finality delay from an immutable into storage. The value equals the live v9 `disputeGameFinalityDelaySeconds()` (302400), carried forward unchanged.

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0x2b27299C577d4720100e2735b652444DcEa652D0`
  - **After:** `0xb11Be60743211FdE36786E4A27F07Fab11F94165`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** AnchorStateRegistry 4.0.0 → 5.1.0.

---

### `0x6e4d12a57417972938cd02476c71f0a6a65b099b` (AddressManager) - Chain ID: 420130025

- **Key:**          `0x515216935740e67dfdda5cf8e248ea32b3277787818ab59153061ac875c9385e`
  - **Before:** `0x0000000000000000000000007d4ec7fb1a1b9e6d61c04d5e21e3d68cff639448`
  - **After:** `0x0000000000000000000000008765c0ca048ad8879a712376d99ec427af8e7df2`
  - **Summary:** `addresses["OVM_L1CrossDomainMessenger"]`: L1CrossDomainMessenger 2.13.0 → 3.4.0
  - **Detail:** The L1CrossDomainMessenger is a ResolvedDelegateProxy whose implementation is read from the AddressManager. Key = `cast index bytes32 $(cast keccak OVM_L1CrossDomainMessenger) 1`.

---

### `0x80997dca1d43e315590287ae7410f1eb945e22ea` (SystemConfig) - Chain ID: 420130025

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0xADe27248542c0F3E89b49e4eB76155e267F14377`
  - **After:** `0x66B88c1303a1c2ff4af31626f59B44a3a9Ee85a4`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** SystemConfig 4.3.0 → 4.4.0.

- **Key:**          `0x99f45962df4bc30de8d4c3c6d1ffc0f100edce16e80c7a5768b6d55ca463ff42`
  - **Before:** `0x00000000000000000000000049fbb5dc6af181bd91686a6520c16236040a20b1`
  - **After:** `0x00000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a7`
  - **Summary:** `lastUsedOPCM`: devnet v9.0.3 OPCM → v10 OPCM
  - **Detail:** The slot backing `lastUsedOPCM()`; before execution it holds the getter's live value `0x49Fbb5dc…20B1`, the OPCM vision-0 was deployed with.

---

### `0x88e8abaf5e47d671daeeb0342d1c4412c5f62040` (DelayedWETH) - Chain ID: 420130025

Not in the registry (see [Inputs](#inputs-verified-on-sepolia-2026-12-11)); it is
`SystemConfig.delayedWETH()`.

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000001`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000000002`
  - **Summary:** `_initialized` 1 → 2
  - **Detail:** Re-initialization by the v10 implementation.

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000006`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000049d40`
  - **Summary:** `delay` stored as 302400 (3.5 days)
  - **Detail:** v10 moves the withdrawal delay from an immutable into storage. Equals the live v9 `delay()` (302400), carried forward unchanged.

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0xF024e96317907C3b8d8CB346B9FD9034c8640e15`
  - **After:** `0x03e166FB7C8C536BeDEb5164fBc28ad57aFd4660`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** DelayedWETH 2.0.0 → 3.0.0.

---

### `0x916413968e6bafdd5a78027563b3e692966a2fb7` (OptimismPortal2) - Chain ID: 420130025

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000003`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000000004`
  - **Summary:** `_initialized` 3 → 4
  - **Detail:** Re-initialization by the v10 implementation.

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000040`
  - **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
  - **After:** `0x0000000000000000000000000000000000000000000000000000000000093a80`
  - **Summary:** `proofMaturityDelaySeconds` stored as 604800 (7 days)
  - **Detail:** v10 moves the proof maturity delay from an immutable into storage. Equals the live v9 `proofMaturityDelaySeconds()` (604800), carried forward unchanged. Shortening withdrawals is a separate step, not part of this task.

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
  - **Decoded Kind:** `address`
  - **Before:** `0xb20B23af6071405C37dDDA0C0640e8eBb7899645`
  - **After:** `0x3Fdbe48F21e9509F815c7482AB213c16403cD414`
  - **Summary:** ERC-1967 implementation slot
  - **Detail:** OptimismPortal 6.1.0 → 7.5.1.

---

### `0xe934dc97e347c6acef74364b50125bb8689c40ff` (staging ProxyAdminOwner, GnosisSafe)

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000005`
  - **Decoded Kind:** `uint256`
  - **Before:** `165`
  - **After:** `166`
  - **Summary:** nonce
  - **Detail:** The executing Safe's nonce. The simulation labels this Safe "Guardian - Chain ID: 420130015" because the same Safe is also sepolia-devnet-2's Guardian in the registry; it is the vision-0 ProxyAdminOwner here.

### Expected validation errors

The template runs the v10 StandardValidator on vision-0 after the upgrade and requires its output
to equal `expectedValidationErrors`. The simulated output is
`OVERRIDES-L1PAOMULTISIG,SYSCON-130,DF-60`, all expected for a staging chain:

| Error | Raised by | Why it is expected |
|---|---|---|
| `OVERRIDES-L1PAOMULTISIG` | `validateWithOverrides` | The L1 ProxyAdminOwner is the staging Safe `0xe934…40ff`, not the validator's standard L1PAO multisig, so the template passes it as an override and the validator reports the override. No challenger override: vision-0 has no Challenger. |
| `SYSCON-130` | SystemConfig check | `SystemConfig.superchainConfig()` is the devnet SuperchainConfig `0x289d…1DBb`, not the validator's standard Sepolia SuperchainConfig `0xC2Be…11Be`. vision-0 was deployed against the devnet one, as op-int-0/uni-int-0 were. |
| `DF-60` | `assertValidSuperRootDisputeGames` | No permissionless super game (SUPER_CANNON_KONA) is registered; vision-0 runs permissioned proofs only. Same as sepolia-devnet-3 in sep/126. |

### Post-execution checks

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com
SC=0x80997dca1D43e315590287aE7410f1eb945e22eA
cast call $SC "version()(string)" -r $RPC                       # 4.4.0
cast call $SC "lastUsedOPCM()(address)" -r $RPC                 # 0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7
DGF=$(cast call $SC "disputeGameFactory()(address)" -r $RPC)
cast call $DGF "gameImpls(uint32)(address)" 5 -r $RPC           # 0x5C3eb47cB0174aea522a2a9Ae79487139A53D691
cast call $DGF "gameImpls(uint32)(address)" 9 -r $RPC           # 0x0000000000000000000000000000000000000000
cast call 0x653AECA9D72994D135A1357432BebC65e3388483 "respectedGameType()(uint32)" -r $RPC  # 5
```
