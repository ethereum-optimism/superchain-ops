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
> - Message Hash: `0xa08a120abfa362890803819976382d038b149f1111b74ff43be642f6df7c0183`
>
> ### Security Council (`0xc2819DC788505Aac350142A7A707BF9D03E3Bd03`)
>
> - Domain Hash:  `0xdf53d510b56e539b90b369ef08fce3631020fbf921e3136ea5f8747c20bce967`
> - Message Hash: `0x992f6c8ea41816ed33f2e8ccb481355501ad9cbb3fdd6e1614527a938261f079`

Safe transaction hash (root safe): `0x7ee0121851b838d26a9b65858c4cfedf886f869de81baaad69eb49c975ce7bc7`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src/tasks/eth/097-U22-ink-zk-v1000
just simulate-stack eth 097-U22-ink-zk-v1000 council   # or foundation
```

Check:

1. The domain and message hashes printed to the terminal match the ones for your safe at the
   top of this file.
2. In the Tenderly link printed by the simulation: paste the `0x174dea71…` hex the simulation
   prints under "Insert the following hex into the 'Raw input data' field" (the Multicall3 call
   that bundles the child-safe approval and the L1PAO `execTransaction`, not the task calldata)
   into the **Raw input data** field and simulate; the contracts touched must be the ones listed
   in [Task State Changes](#task-state-changes), and nothing else.
3. The decoded `upgrade` input is for Ink's SystemConfigProxy
   `0x62C0a111929fA32ceC2F76aDba54C16aFb6E8364` and shows game 5 with proposer
   `0x3832bfbe…D177`, game 9 disabled, game 10 enabled with vkey `0x0073def5…1562` and a 0.2 ETH
   bond, and `startingRespectedGameType = 10`.

## For Facilitators and Reviewers

Everything from here on is for facilitators executing the task and for reviewers: the raw
calldata and its breakdown, the pre-execution checks and execution commands, the expected
state changes and the post-execution checks. Signers only need the two sections above.

### Task Calldata

```
0x82ad56cb00000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000001600000000000000000000000007d060b2f703c7a32bb0d3775da2e6c4cc0cddd5600000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000060000000000000000000000000000000000000000000000000000000000000008486fe1c66000000000000000000000000000000000000000000000000000000000000002000000000000000000000000095703e0982140d16f8eba6d158fccede42f04a4c00000000000000000000000000000000000000000000000000000000000000400000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000007d060b2f703c7a32bb0d3775da2e6c4cc0cddd560000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000006e48a847e2e000000000000000000000000000000000000000000000000000000000000002000000000000000000000000062c0a111929fa32cec2f76adba54c16afb6e8364000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000005a0000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000c00000000000000000000000000000000000000000000000000000000000000160000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000002a000000000000000000000000000000000000000000000000000000000000003600000000000000000000000000000000000000000000000000000000000000400000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000005000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000200000000000000000000000003832bfbef03173e4c49a00ec0dd178817a02d17700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000900000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000002c68af0bb140000000000000000000000000000000000000000000000000000000000000000000a000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000800073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d715620000000000000000000000000000000000000000000000000000000000054600000000000000000000000000000000000000000000000000000000000003f480000000000000000000000000000000000000000000000000016345785d8a000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000a000000000000000000000000000000000000000000000000000000000000000276f76657272696465732e6366672e7374617274696e6752657370656374656447616d6554797065000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000a00000000000000000000000000000000000000000000000000000000
```

### Understanding Task Calldata

The task is a single `Multicall3DelegateCall.aggregate3` from the L1PAO (selector
`0x82ad56cb`) containing **2** delegatecalls, both to the v10 OPCM
`0x7d060B2f703c7A32Bb0D3775DA2E6c4Cc0cDdd56` with `allowFailure = false`:

| # | Function | Selector | Payload |
|---|---|---|---|
| 1 | `upgradeSuperchain((address,(string,bytes)[]))` | `0x86fe1c66` | SuperchainConfig `0x95703e0982140D16f8ebA6d158FccEde42f04a4C`, no extra instructions |
| 2 | `upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))` | `0x8a847e2e` | Ink, SystemConfigProxy `0x62C0a111929fA32ceC2F76aDba54C16aFb6E8364` |

The `upgrade` call carries the game configs in the fixed order 0, 1, 8, 5, 9, 10, and the extra
instruction `overrides.cfg.startingRespectedGameType = 10`:

| Game | Enabled | Bond | Args |
|---|---|---|---|
| 0, 1, 8 | no | 0 | empty |
| 5 (SUPER_PERMISSIONED) | yes | 0 | proposer `0x3832bfbeF03173E4C49a00ec0DD178817A02D177` (Ink's proposer, Superchain Registry, unchanged) |
| 9 (SUPER_CANNON_KONA) | no | 0 | empty |
| 10 (ZK_DISPUTE_GAME) | yes | 0.2 ETH | `abi.encode(vkey, maxChallengeDuration, maxProveDuration, challengerBond)` = `0x0073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d71562`, 345600 (4 days), 259200 (3 days), 0.1 ETH |

This is the eth/096 game config applied to Ink alone. Ink is not part of the OP Mainnet +
Unichain interop set: it keeps its own DisputeGameFactory, AnchorStateRegistry and DelayedWETH.
The vkey is the kona-sp1 v1.0.0-rc.1 super-aggregation vkey (`standard-prestates.toml`), the
same one eth/096 uses.

```bash
cast calldata-decode "aggregate3((address,bool,bytes)[])" <task calldata>
cast calldata-decode "upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))" <0x8a847e2e… payload>
```

### Pre-execution checks and execution

Run after eth/096. Stop Ink's proposer before executing and restart it on the ZK game
afterwards. Confirm the live nonces match the pins in [config.toml](./config.toml); if not,
re-simulate and regenerate the hashes:

```bash
RPC=https://ethereum-rpc.publicnode.com
cast call 0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A "nonce()(uint256)" -r $RPC   # L1PAO 54
cast call 0x847B5c174615B1B7fDF770882256e2D3E95b9D92 "nonce()(uint256)" -r $RPC   # FoundationUpgradeSafe 90
cast call 0xc2819DC788505Aac350142A7A707BF9D03E3Bd03 "nonce()(uint256)" -r $RPC   # SecurityCouncil 81
```

Then approve once per child safe with the collected signatures and execute:

```bash
cd src/tasks/eth/097-U22-ink-zk-v1000

SIGNATURES=0x... just approve council
SIGNATURES=0x... just approve foundation
just execute
```

### Task State Changes

Only Ink's DisputeGameFactory and AnchorStateRegistry are written; Ink's other contracts and the
SuperchainConfig are already on v10 (eth/094) and are not written. No ETH moves.

| Contract | Change |
|---|---|
| L1PAO `0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A` | nonce 54 → 55 |
| Ink DisputeGameFactoryProxy `0x10d7B35078d3baabB96Dd45a9143B94be65b12CD` | game 9 cleared: `gameImpls[9]` `0x4deb67df…b7e8` → zero, `initBonds[9]` 0.08 ETH → 0, `gameArgs[9]` (124 bytes: prestate `0x034589…d93d`, MIPS `0xaCc005DC…5cfA`, Ink ASR, Ink DelayedWETH, chain ID 0) → empty |
| Ink DisputeGameFactoryProxy | game 10 set: `gameImpls[10]` → `0x6ec6179dfeb3f2a30c24c8c0a336f3e44cbbf310` (ZKDisputeGame 2.1.0, from the OPCM's `implementations()`), `initBonds[10]` → 0.2 ETH, `gameArgs[10]` (140 bytes) → vkey `0x0073def5…1562`, SP1 verifier `0x27af7710890fea51698ab6d52ca534aa5753674a` (from the OPCM's `implementations()`), 345600, 259200, 0.1 ETH challenger bond, Ink ASR `0xEe018bAf058227872540AC60eFbd38b023d9dAe2`, Ink DelayedWETH `0x57b4C29DAee99a28E6E86778b499361294c134eA` |
| Ink AnchorStateRegistryProxy `0xEe018bAf058227872540AC60eFbd38b023d9dAe2` | `respectedGameType` (slot 6, low 4 bytes) 9 → 10; `retirementTimestamp` and `ethLockbox` (Ink's ETHLockbox `0xbd4AbB32…5a14`) in the same slot unchanged |

The DisputeGameFactory is Ink's `DisputeGameFactoryProxy` in `configs/mainnet/ink.toml`; the ASR,
DelayedWETH and ETHLockbox are Ink's entries in `extra/addresses/addresses.json`. The game 10
args therefore point at Ink's own contracts, not the shared OP Mainnet + Unichain ones.

Mapping slots are `gameImpls` = 101, `initBonds` = 102, `gameArgs` = 105, keyed by game type
(`cast index uint32 9 101` = `0x9e7d1aa1…59be`, `cast index uint32 10 101` = `0xc63fe489…e5b4`,
`cast index uint32 9 102` = `0xa495b722…0f15`, `cast index uint32 10 102` = `0x2830c211…2f89`;
`gameArgs` length slots `0xd59adc54…f134` (9) and `0x9d9c791c…a4f6` (10), data at their
keccak, `0x42faa456…a794` and `0xee570914…b85d` onwards).

Game 5 and the anchor root are unchanged. In-flight SUPER_CANNON_KONA games keep resolving
against their own implementation.

Tenderly also shows the approving child safe's nonce (FUS 90 → 91 or SC 81 → 82), the L1PAO
`approvedHashes` entry for that child safe (FUS slot `0xc39754a1…2bdc`, SC slot
`0xfbe8319f…8879`, 0 → 1) and, on the council path, the SecurityCouncil LivenessGuard
`0x24424336f04440b1c28685a38303ac33c9d14a25` `lastLive` update.

The template's post-execution checks run the v10 StandardValidator on Ink; no findings are
accepted (`expectedValidationErrors = ""`).

### Post-execution checks

```bash
RPC=https://ethereum-rpc.publicnode.com
DGF=0x10d7B35078d3baabB96Dd45a9143B94be65b12CD
cast call 0xEe018bAf058227872540AC60eFbd38b023d9dAe2 "respectedGameType()(uint32)" -r $RPC  # 10
cast call $DGF "gameImpls(uint32)(address)" 9 -r $RPC           # 0x0000000000000000000000000000000000000000
cast call $DGF "gameImpls(uint32)(address)" 10 -r $RPC          # 0x6ec6179dfeb3f2a30c24c8c0a336f3e44cbbf310
cast call $DGF "initBonds(uint32)(uint256)" 10 -r $RPC          # 200000000000000000
cast call $DGF "gameArgs(uint32)(bytes)" 10 -r $RPC             # vkey ‖ verifier ‖ durations ‖ bond ‖ 0xee018baf… ‖ 0x57b4c29d…
```
