# Validation

This document can be used to validate the inputs and result of the execution of the
transaction which you are signing.

## Expected Domain and Message Hashes

The hashes assume the pinned nonces in [config.toml](./config.toml) and move if those nonces or
the calldata change.

> [!CAUTION]
>
> Before signing, ensure the below hashes match what is on your ledger.
>
> ### Foundation Upgrade Safe (`0x847B5c174615B1B7fDF770882256e2D3E95b9D92`)
>
> - Domain Hash:  `0xa4a9c312badf3fcaa05eafe5dc9bee8bd9316c78ee8b0bebe3115bb21b732672`
> - Message Hash: `0x7f4ef14d39f631315329f8a945731235bf5cb5668ff20906b4eae7c71f9bb5e2`
>
> ### Security Council (`0xc2819DC788505Aac350142A7A707BF9D03E3Bd03`)
>
> - Domain Hash:  `0xdf53d510b56e539b90b369ef08fce3631020fbf921e3136ea5f8747c20bce967`
> - Message Hash: `0x1a3ee35fff426bde4f96c53d011a6af0d46dacc688b0aab27f9b7a76882305d4`

Safe transaction hash (root safe): `0xd6359fdf00ff976f391f055d3c5b7c52e6fe57e88690e18bf5adbf38cd331df3`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src/tasks/eth/095-U22-op-uni-opcm-migrate-v1000
just simulate-stack eth 095-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

Check:

1. The domain and message hashes printed to the terminal match the ones for your safe at the
   top of this file.
2. In the Tenderly link printed by the simulation: paste the `0x174dea71…` hex the simulation
   prints under "Insert the following hex into the 'Raw input data' field" (the Multicall3 call
   that bundles the child-safe approval and the L1PAO `execTransaction`, not the task calldata)
   into the **Raw input data** field and simulate; the contracts touched must be the ones listed
   in [Task State Changes](#task-state-changes), and nothing else.
3. The decoded `migrate` input lists the OP Mainnet and Unichain SystemConfigProxies, game 5
   with proposer `0xc27ba3E0…5bE0`, game 9 with prestate `0x034589…d93d` and a 0.08 ETH bond,
   the starting anchor root `0x687b200a…5ace` at `1796040000` and
   `startingRespectedGameType = 9`.

## For Facilitators and Reviewers

Everything from here on is for facilitators executing the task and for reviewers: the raw
calldata and its breakdown, the pre-execution checks and execution commands, the expected
state changes and the post-execution checks. Signers only need the two sections above.

### Task Calldata

```
0x82ad56cb0000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000200000000000000000000000007d060b2f703c7a32bb0d3775da2e6c4cc0cddd56000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000304ba55287c000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000a00000000000000000000000000000000000000000000000000000000000000100687b200a51b7724e4b76fae8c1da3e975de887ddff604104aa1be16bc46a5ace000000000000000000000000000000000000000000000000000000006b0d654000000000000000000000000000000000000000000000000000000000000000090000000000000000000000000000000000000000000000000000000000000002000000000000000000000000229047fed2591dbec1ef1118d64f7af3db9eb290000000000000000000000000c407398d063f942febbcc6f80a156b47f3f1bda600000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000020000000000000000000000000c27ba3e0fc01567a5e57ae0c391aa98cecba5be00000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000011c37937e080000000000000000000000000000000000000000000000000000000000000000000900000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000020034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d00000000000000000000000000000000000000000000000000000000
```

### Understanding Task Calldata

The task is a single `Multicall3DelegateCall.aggregate3` from the L1PAO (selector
`0x82ad56cb`) with **1** delegatecall to the v10 OPCM
`0x7d060B2f703c7A32Bb0D3775DA2E6c4Cc0cDdd56` (`allowFailure = false`):
`migrate((address[],(bool,uint256,uint32,bytes)[],(bytes32,uint256),uint32))`, selector `0xba55287c`.

| Field | Value |
|---|---|
| `chainSystemConfigs` | `0x229047fed2591dbec1eF1118d64F7aF3dB9EB290` (OP Mainnet), `0xc407398d063f942feBbcC6F80a156b47F3f1BDA6` (Unichain), ascending chain ID |
| `disputeGameConfigs[0]` | SUPER_PERMISSIONED (5), enabled, bond 0, args = proposer `0xc27ba3E0Fc01567a5E57Ae0c391AA98cECBA5bE0` (OP Mainnet's proposer, Superchain Registry) |
| `disputeGameConfigs[1]` | SUPER_CANNON_KONA (9), enabled, bond 0.08 ETH, args = prestate `0x034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d` (kona-client v1.10.0-rc.1 `cannon64-kona-interop`, [`standard-prestates.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-prestates.toml#L504-L506)) |
| `startingAnchorRoot` | `0x687b200a51b7724e4b76fae8c1da3e975de887ddff604104aa1be16bc46a5ace` @ `1796040000` (2026-11-30 12:00:00 UTC) |
| `startingRespectedGameType` | 9 (SUPER_CANNON_KONA), unchanged from today on both chains |

The shared game takes one proposer, so Unichain's op-proposer
(`0x86b392cA30aD7453c8d88B56EB5A04fD0E2175b7`) must be stopped after migration.

The starting anchor root is the two-chain super root
`keccak256(0x01 ‖ be64(ts) ‖ be256(10) ‖ outputRoot_op ‖ be256(130) ‖ outputRoot_uni)`
at `ts = 1796040000`, from the latest block at or before `ts` on each chain: OP Mainnet block
160220611 (timestamp `ts - 1`, output `0xd63231dd…4879`) and Unichain block 65291641 (output
`0xd61bfe22…4de8`), both finalized, with
`outputRoot = keccak256(bytes32(0) ‖ stateRoot ‖ withdrawalsRoot ‖ blockHash)` (post-Isthmus the
header `withdrawalsRoot` is the L2ToL1MessagePasser storage root). Recompute with:

```bash
go run ./op-chain-ops/cmd/check-super-root --timestamp 1796040000 \
  --rpc-endpoints https://mainnet.optimism.io,https://mainnet.unichain.org
```

```bash
cast calldata-decode "aggregate3((address,bool,bytes)[])" <task calldata>
cast calldata-decode "migrate((address[],(bool,uint256,uint32,bytes)[],(bytes32,uint256),uint32))" <0xba55287c… payload>
```

### Pre-execution checks and execution

Run after eth/094. Confirm the live nonces match the pins in [config.toml](./config.toml); if
not, re-simulate and regenerate the hashes:

```bash
RPC=https://ethereum-rpc.publicnode.com
cast call 0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A "nonce()(uint256)" -r $RPC   # L1PAO 52
cast call 0x847B5c174615B1B7fDF770882256e2D3E95b9D92 "nonce()(uint256)" -r $RPC   # FoundationUpgradeSafe 88
cast call 0xc2819DC788505Aac350142A7A707BF9D03E3Bd03 "nonce()(uint256)" -r $RPC   # SecurityCouncil 79

# Both chains must be on the v10 OPCM (eth/094 executed).
for SC in 0x229047fed2591dbec1eF1118d64F7aF3dB9EB290 0xc407398d063f942feBbcC6F80a156b47F3f1BDA6; do
  cast call $SC "lastUsedOPCM()(address)" -r $RPC   # 0x7d060B2f703c7A32Bb0D3775DA2E6c4Cc0cDdd56
done
```

Then approve once per child safe with the collected signatures and execute:

```bash
cd src/tasks/eth/095-U22-op-uni-opcm-migrate-v1000

SIGNATURES=0x... just approve council
SIGNATURES=0x... just approve foundation
just execute
```

### Task State Changes

`migrate` creates three proxies, all administered by OP Mainnet's ProxyAdmin
`0x543bA4AADBAb8f9025686Bd03993043599c6fB04`. Their addresses are not fixed in advance: the
OPCM's deployment salt uses the execution `block.timestamp`, so they differ between simulation
runs and from the final execution. Check them by role in the Tenderly diff:

| New proxy | Implementation | Initialized with |
|---|---|---|
| Shared ETHLockbox | `0x406948c8…78D1` (2.1.0) | initialized 1; SuperchainConfig `0x95703e0982140D16f8ebA6d158FccEde42f04a4C` (slot 3); `authorizedPortals` for both portals and `authorizedLockboxes` for both legacy lockboxes set to true (slots 1 and 2) |
| Shared DisputeGameFactory | `0x72B97171…393b` (1.6.1) | initialized 1; owner (slot 0x33) L1PAO; `gameImpls[5]` → `0x5C3eb47c…D691`, `gameArgs[5]` → shared ASR + proposer `0xc27ba3E0…5bE0`; `gameImpls[9]` → `0x4deb67df…b7e8`, `gameArgs[9]` → prestate `0x034589…d93d`, MIPS `0xaCc005DC…5cfA`, shared ASR, shared DelayedWETH `0x1B6DBF05…3162`, chain ID 0; `initBonds[9]` → 0.08 ETH |
| Shared AnchorStateRegistry | `0xb11Be607…4165` (5.1.0) | initialized 2; shared factory (slot 1); anchor root `0x687b200a…5ace` @ 1796040000 (slots 3, 4); slot 6 = respected type 9, `retirementTimestamp` = execution timestamp, shared lockbox; finality delay 302400 (slot 7) |

No new DelayedWETH is deployed: OP Mainnet's existing DelayedWETH
`0x1B6DBF05EaF22d4E70dC993e8a19dd9F3dcb3162` becomes the shared DelayedWETH, and Unichain's
SystemConfig is repointed to it. The entire ETH balance of each legacy lockbox moves to the
shared lockbox: 188,557.619661524460925714 ETH from OP Mainnet's and 18,437.356892451647878831
ETH from Unichain's at simulation time (the amounts track the live balances).

Existing contracts written:

| Contract | OP Mainnet | Unichain | Change |
|---|---|---|---|
| SystemConfigProxy | `0x229047fed2591dbec1eF1118d64F7aF3dB9EB290` | `0xc407398d063f942feBbcC6F80a156b47F3f1BDA6` | `isFeatureEnabled[INTEROP]` (slot `0x252630ff…cdc7`) false → true; Unichain only: DelayedWETH (slot `keccak256("systemconfig.delayedweth") - 1`) `0x74ad145a…2FCf` → `0x1B6DBF05…3162` |
| OptimismPortalProxy | `0xbEb5Fc579115071764c7423A4f12eDde41f106Ed` | `0x0bd48f6B86a26D3a217d0Fa6FfE2B491B956A7a2` | `anchorStateRegistry` (slot 62) and `ethLockbox` (slot 63) → the shared contracts |
| ETHLockboxProxy (legacy) | `0x322b47Ff1FA8D5611F761e3E275C45B71b294D43` | `0x08bA0023eD60C7Bd040716dD13C45fA0062df5C5` | full ETH balance moved to the shared lockbox (no storage write) |
| DisputeGameFactoryProxy (legacy) | `0xe5965Ab5962eDc7477C8520243A95517CD252fA9` | `0x2F12d621a16e2d3285929C9996f478508951dFe4` | games 5 and 9 cleared: `gameImpls` and `gameArgs` (length and data) → zero. `initBonds[9]` is not touched and stays 0.08 ETH, harmless with no implementation |
| AnchorStateRegistryProxy (legacy) | `0x23B2C62946350F4246f9f9D027e071f0264FD113` | `0x27Cf508E4E3Aa8d30b3226aC3b5Ea0e8bcaCAFF9` | `ethLockbox` (slot 6, upper 20 bytes) → the shared lockbox; respected type 9 and `retirementTimestamp` unchanged |
| DelayedWETH proxy | `0x1B6DBF05EaF22d4E70dC993e8a19dd9F3dcb3162` | `0x74ad145aC900F1DD5551F0C9E143314DC4022FCf` | `ethLockbox` (slot 5) → the shared lockbox |

Mapping slots: DisputeGameFactory `gameImpls` = 101, `initBonds` = 102, `gameArgs` = 105
(`cast index uint32 5 101` = `0xa658daa5…e9b2`, `cast index uint32 9 101` = `0x9e7d1aa1…59be`,
`cast index uint32 9 102` = `0xa495b722…0f15`, `gameArgs` length slots `0x58181d40…d979` (5) and
`0xd59adc54…f134` (9), data at their keccak); ETHLockbox `authorizedPortals` = 1,
`authorizedLockboxes` = 2 (e.g. `cast index address 0xbEb5Fc579115071764c7423A4f12eDde41f106Ed 1`
= `0xe94ce3e9…2398`); SystemConfig `isFeatureEnabled` = 109
(`cast index bytes32 $(cast format-bytes32-string INTEROP) 109`).

Plus the L1PAO nonce (52 → 53). Tenderly also shows the approving child safe's nonce (FUS 88 →
89 or SC 79 → 80), the L1PAO `approvedHashes` entry for that child safe (FUS slot
`0x7abc9f97…8611`, SC slot `0xac56e30e…f350`, 0 → 1) and, on the council path, the
SecurityCouncil LivenessGuard `0x24424336f04440b1c28685a38303ac33c9d14a25` `lastLive` update.

The template's post-execution checks run the OPCM migration validator and the per-chain v10
StandardValidator; no findings are accepted (`expectedValidationErrors = ""`, both
`expectedChainValidationErrors` empty).

### Post-execution checks

```bash
RPC=https://ethereum-rpc.publicnode.com
for P in 0xbEb5Fc579115071764c7423A4f12eDde41f106Ed 0x0bd48f6B86a26D3a217d0Fa6FfE2B491B956A7a2; do
  cast call $P "anchorStateRegistry()(address)" -r $RPC   # same shared ASR on both
  cast call $P "ethLockbox()(address)" -r $RPC            # same shared lockbox on both
done
for SC in 0x229047fed2591dbec1eF1118d64F7aF3dB9EB290 0xc407398d063f942feBbcC6F80a156b47F3f1BDA6; do
  cast call $SC "delayedWETH()(address)" -r $RPC          # 0x1B6DBF05EaF22d4E70dC993e8a19dd9F3dcb3162 on both
  cast call $SC "disputeGameFactory()(address)" -r $RPC   # same shared DGF on both
done
ASR=$(cast call 0xbEb5Fc579115071764c7423A4f12eDde41f106Ed "anchorStateRegistry()(address)" -r $RPC)
cast call $ASR "respectedGameType()(uint32)" -r $RPC      # 9
cast call $ASR "getAnchorRoot()(bytes32,uint256)" -r $RPC # 0x687b200a…5ace, 1796040000
LB=$(cast call 0xbEb5Fc579115071764c7423A4f12eDde41f106Ed "ethLockbox()(address)" -r $RPC)
cast balance $LB -e -r $RPC                               # sum of both legacy lockbox balances
cast balance 0x322b47Ff1FA8D5611F761e3E275C45B71b294D43 -r $RPC   # 0
cast balance 0x08bA0023eD60C7Bd040716dD13C45fA0062df5C5 -r $RPC   # 0
```
