# Validation

This document can be used to validate the inputs and result of the execution of the
transaction which you are signing.

## Expected Domain and Message Hashes

Validate the domain and message hashes. These values should match both the values on your
ledger and the values printed to the terminal when you run the task. The hashes assume the
pinned nonces in [config.toml](./config.toml) (ProxyAdminOwner 15, DunamuUpgradeSafe 3,
GIWASecurityCouncil 4) and move only if one of those nonces moves.

> [!CAUTION]
>
> Before signing, ensure the below hashes match what is on your ledger.
>
> ### DunamuUpgradeSafe (`0x3d58888b6903B87bD030b93F6FD37cb843b92DB7`)
>
> - Domain Hash:  `0x7facc7260bdbe9daf48f963a4cc37c2f6c572f111108f5098f7a812765fb69ae`
> - Message Hash: `0xec10f5a30bf2ab451bcaeda6f17065f4fc55d9fd8a9cd050f992286f60bfa8a8`
>
> ### GIWASecurityCouncil (`0x37FF75B6545F0747b21c43EEB95744b791d1bf1C`)
>
> - Domain Hash:  `0xd40b6fd43756c32be619cfaf561fa03ebd664df652dbadab1cb5160c47ea115b`
> - Message Hash: `0xe25b3e42a2c595748363b81cb4384a178e17eaab6110dcb6b16553f050a0f3ec`

Root GIWA Sepolia ProxyAdminOwner (`0x0B266965c88C78f17e1F9f59784249bf8Da1CB9E`) safe
transaction hash (identical on both signing paths):
`0x26b853c4bc66347e370e8e8e7e5bbbbc69ce888aed6f4396f6a21617d27181c4`

Child safe transaction hashes (the value each owner signs, `keccak256(0x1901 ‖ domain ‖ message)`):

- DunamuUpgradeSafe: `0xadc5f6f6f6f35319843f6b873023571e38bdffda17d0f26b5701b7defab4fe97`
- GIWASecurityCouncil: `0x2620096714912f5c7127566e28b534d9679f97c4bdbcf4a444619dafa491401e`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src/tasks/sep/136-U22-giwa-sepolia
just simulate-stack sep 136-U22-giwa-sepolia DunamuUpgradeSafe   # or GIWASecurityCouncil
```

Check:

1. The domain and message hashes printed to the terminal match the ones at the top of this
   file.
2. In the Tenderly link printed by the simulation: paste the `0x174dea71…` hex the simulation
   prints under "Insert the following hex into the 'Raw input data' field" into the **Raw input
   data** field and simulate; the contracts touched must be the ones listed in
   [Task State Changes](#task-state-changes), and nothing else.
3. The decoded `upgrade` input shows `startingRespectedGameType = 5`, game 5 enabled with the
   proposer as its args, and games 0, 1, 8, 9 and 10 disabled.

## For Facilitators and Reviewers

Everything from here on is for facilitators executing the task and for reviewers: the raw
calldata and its breakdown, the pre-execution checks and execution commands, the expected
state changes and the post-execution checks. Signers only need the two sections above.

### Task Calldata

```
0x82ad56cb000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000016000000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000060000000000000000000000000000000000000000000000000000000000000008486fe1c660000000000000000000000000000000000000000000000000000000000000020000000000000000000000000ef3a8c9ec7873c3acee4e6153fb66072cde9032d000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a70000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000006000000000000000000000000000000000000000000000000000000000000006648a847e2e00000000000000000000000000000000000000000000000000000000000000200000000000000000000000008352825ba56c32d816dd906ad4a392b5bc9ec98400000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000520000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000c00000000000000000000000000000000000000000000000000000000000000160000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000002a00000000000000000000000000000000000000000000000000000000000000360000000000000000000000000000000000000000000000000000000000000040000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000020000000000000000000000000032d5bd4401047e3a3d9f5e18226bf4e1699097c0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000090000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a0000000000000000000000000000000000000000000000000000000000000080000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000000000000000000000000a000000000000000000000000000000000000000000000000000000000000000276f76657272696465732e6366672e7374617274696e6752657370656374656447616d6554797065000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000020000000000000000000000000000000000000000000000000000000000000000500000000000000000000000000000000000000000000000000000000
```

### Understanding Task Calldata

The task is a single `Multicall3DelegateCall.aggregate3` from the ProxyAdminOwner (selector
`0x82ad56cb`, the first four bytes above) containing **2** delegatecalls, both to the OPCM
`0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` with `allowFailure = false`:

| # | Function | Selector | Payload |
|---|---|---|---|
| 1 | `upgradeSuperchain((address,(string,bytes)[]))` | `0x86fe1c66` | GIWA SuperchainConfig `0xEF3a8c9Ec7873C3ACEE4e6153fb66072cdE9032d`, no extra instructions |
| 2 | `upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))` | `0x8a847e2e` | GIWA Sepolia Testnet |

The `upgrade` call carries the chain's `SystemConfigProxy`, six game configs in the fixed order
0, 1, 8, 5, 9, 10 and one extra instruction, `overrides.cfg.startingRespectedGameType`
(ABI-encoded `5`). Game types 0, 1, 8, 9 and 10 are disabled (`enabled = false`, zero bond,
empty args). Unlike U21 there is no `PermittedProxyDeployment` instruction: the chain already
has its ETHLockbox and v10 never deploys one.

| Chain | SystemConfigProxy | Game 5 args (proposer), bond | Game 9 | `startingRespectedGameType` |
|---|---|---|---|---|
| GIWA Sepolia Testnet | `0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984` | `0x032D5bd4401047e3A3d9f5e18226bF4E1699097c`, 0 | disabled (no SUPER_CANNON_KONA impl) | 5 |

The proposer is the chain's registry `Proposer` role ([addresses.json](https://github.com/ethereum-optimism/superchain-registry/blob/f03068f75ce200dd39c6f77639015cc6fc413d34/superchain/extra/addresses/addresses.json)), the same address
the current SUPER_PERMISSIONED game args carry.

To verify the fingerprint of call 1:

```bash
cast calldata "upgradeSuperchain((address,(string,bytes)[]))" "(0xEF3a8c9Ec7873C3ACEE4e6153fb66072cdE9032d,[])"
# Expected: 0x86fe1c660000000000000000000000000000000000000000000000000000000000000020000000000000000000000000ef3a8c9ec7873c3acee4e6153fb66072cde9032d00000000000000000000000000000000000000000000000000000000000000400000000000000000000000000000000000000000000000000000000000000000
```

To decode the calldata back into the two calls and the `upgrade` input:

```bash
cast calldata-decode "aggregate3((address,bool,bytes)[])" <task calldata>
# then, for the 0x8a847e2e... payload returned above:
cast calldata-decode "upgrade((address,(bool,uint256,uint32,bytes)[],(string,bytes)[]))" <payload>
# (0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984, [(false, 0, 0, 0x), (false, 0, 1, 0x), (false, 0, 8, 0x),
#  (true, 0, 5, 0x…032d5bd4401047e3a3d9f5e18226bf4e1699097c), (false, 0, 9, 0x), (false, 0, 10, 0x)],
#  [("overrides.cfg.startingRespectedGameType", 0x…05)])
```

### Pre-execution checks and execution

Before approving, confirm the live state still matches the assumptions in
[config.toml](./config.toml):

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com

# Nonces must equal the pins (15 / 3 / 4); if not, re-simulate and regenerate the hashes.
cast call 0x0B266965c88C78f17e1F9f59784249bf8Da1CB9E "nonce()(uint256)" -r $RPC   # ProxyAdminOwner
cast call 0x3d58888b6903B87bD030b93F6FD37cb843b92DB7 "nonce()(uint256)" -r $RPC   # DunamuUpgradeSafe
cast call 0x37FF75B6545F0747b21c43EEB95744b791d1bf1C "nonce()(uint256)" -r $RPC   # GIWASecurityCouncil

# The chain is on v9 (U21).
cast call 0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984 "lastUsedOPCMVersion()(string)" -r $RPC   # 9.0.3
```

Then approve once per child safe with the collected signatures and execute. Pass
`TENDERLY_GAS` explicitly (forge's own estimate leaves the inner Safe call short of gas):

```bash
cd src/tasks/sep/136-U22-giwa-sepolia

TENDERLY_GAS=10000000 SIGNATURES=0x... just approve DunamuUpgradeSafe
TENDERLY_GAS=10000000 SIGNATURES=0x... just approve GIWASecurityCouncil
TENDERLY_GAS=10000000 just execute
```

### Task State Changes

Tenderly lists the contracts below and nothing else, on either signing path. Chain addresses
are the registry entries in [addresses.json](https://github.com/ethereum-optimism/superchain-registry/blob/f03068f75ce200dd39c6f77639015cc6fc413d34/superchain/extra/addresses/addresses.json); storage slots follow the
`op-contracts/v10.0.0` storage layout snapshots. No ETH moves.

#### `0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984` (SystemConfigProxy)

- ERC-1967 implementation `0xADe27248542c0F3E89b49e4eB76155e267F14377` (4.3.0) →
  `0x66B88c1303a1c2ff4af31626f59B44a3a9Ee85a4` (4.4.0).
- Recorded OPCM slot `0x99f45962df4bc30de8d4c3c6d1ffc0f100edce16e80c7a5768b6d55ca463ff42`
  (`keccak256("systemconfig.opcm") - 1`) `0x160f0fe4dc1b3f4026687e8dd4b7f800879939cc` (9.0.3) →
  `0x91c167c7afbd0d0acc0aa7e4525e90b5cccb76a7` (10.0.0).

#### `0x956962C34687A954e611A83619ABaA37Ce6bC78A` (OptimismPortalProxy)

- ERC-1967 implementation `0xb20B23af6071405C37dDDA0C0640e8eBb7899645` (6.1.0) →
  `0x3Fdbe48F21e9509F815c7482AB213c16403cD414` (7.5.1).
- Slot `0x00` `_initialized` 3 → 4 (re-initialized by the upgrade).
- Slot `0x40` `proofMaturityDelaySeconds` 0 → `0x93a80` (604800, 7 days). New per-chain storage in
  v10; it carries the value the 6.1.0 implementation had as an immutable.

#### `0x7E3eFCDC2CccfA6aC0DBD29Da74003C693cd2CbC` (ETHLockbox proxy)

- ERC-1967 implementation `0xDF75E6b07E98873E36BA5c05508F80c1454e0aFe` (2.0.0) →
  `0x406948c860F07b24AD910F9C48C2677Cc7eB78D1` (2.1.0). Balance, `authorizedPortals` and
  `superchainConfig` unchanged.

#### `0x6DaB826f3cF6932FB8614D00442612834873d61d` (AnchorStateRegistryProxy)

- ERC-1967 implementation `0x2b27299C577d4720100e2735b652444DcEa652D0` (4.0.0) →
  `0xb11Be60743211FdE36786E4A27F07Fab11F94165` (5.1.0).
- Slot `0x00` `_initialized` (offset 0) 1 → 2. The rest of the slot (`spacer_0_2_20`, still
  holding `0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984`) is unchanged.
- Slot `0x07` `disputeGameFinalityDelaySeconds` 0 → `0x49d40` (302400, 3.5 days). New per-chain
  storage in v10; same value as the 4.0.0 immutable. Slot `0x06` (`respectedGameType` 5,
  `retirementTimestamp`, `ethLockbox`) and the anchor are unchanged.

#### `0x11adA074A88066119DC95e9eFE706736a82233B2` (DelayedWETH proxy)

Not in the registry (the simulation prints "Target address not found in superchain-registry"
for it). Balance 0.

- ERC-1967 implementation `0xF024e96317907C3b8d8CB346B9FD9034c8640e15` (2.0.0) →
  `0x03e166FB7C8C536BeDEb5164fBc28ad57aFd4660` (3.0.0).
- Slot `0x00` `_initialized` 1 → 2.
- Slot `0x06` `delay` 0 → `0x49d40` (302400, 3.5 days). New per-chain storage in v10; same value
  as the 2.0.0 immutable.

#### `0x77b2ffc0F57598cAe1DB76cb398059cF5d10A7E7` (L1StandardBridgeProxy)

- ERC-1967 implementation `0xB37a11AadF167B2F0b8dD85372De4bC66CD4A891` (2.8.2) →
  `0x6689Ae0CE25899a9a5eF22ddD453d56edabBA36E` (2.9.0).

#### `0xfb81df377572C9907119Ee087dDcb1Fae3fD752C` (AddressManager)

- `addresses[keccak256("OVM_L1CrossDomainMessenger")]` (slot 1 mapping,
  `0x515216935740e67dfdda5cf8e248ea32b3277787818ab59153061ac875c9385e`)
  `0x7d4ec7fb1a1b9e6d61c04d5e21e3d68cff639448` (L1CrossDomainMessenger 2.13.0) →
  `0x8765c0ca048ad8879a712376d99ec427af8e7df2` (3.4.0). The messenger proxy itself is a
  `ResolvedDelegateProxy` and has no storage change.

#### `0x0B266965c88C78f17e1F9f59784249bf8Da1CB9E` (GIWA Sepolia ProxyAdminOwner, 2-of-2 safe)

- **Key:** `0x0000000000000000000000000000000000000000000000000000000000000005`
  - **Before:** `0x...0f` (15) → **After:** `0x...10` (16)
  - **Summary:** nonce increment of the safe executing the task. The before-value is the
    nonce state override in [config.toml](./config.toml).
- **Key (DunamuUpgradeSafe path):** `0x2a914b8bedff930576c72a53e8ce453dc224dbc7d85912e891ae5da6a51191bb`
- **Key (GIWASecurityCouncil path):** `0x85f742a99a62983776ce9f615e086d6c1238ef5435bab0f14268631db8637996`
  - **Before:** `0x00...00` → **After:** `0x00...01`
  - **Summary:** `approvedHashes[<child safe>][<root safe tx hash>] = 1`, the child safe's
    approval of the task.

##### `0x3d58888b6903B87bD030b93F6FD37cb843b92DB7` (DunamuUpgradeSafe)

- **Key:** `0x0000000000000000000000000000000000000000000000000000000000000005`
  - **Before:** `0x...03` (3) → **After:** `0x...04` (4)
  - **Summary:** nonce increment of the approving child safe.

##### `0x37FF75B6545F0747b21c43EEB95744b791d1bf1C` (GIWASecurityCouncil)

- **Key:** `0x0000000000000000000000000000000000000000000000000000000000000005`
  - **Before:** `0x...04` (4) → **After:** `0x...05` (5)
  - **Summary:** nonce increment of the approving child safe.

Not listed, because their v10.0.0 implementations equal the live ones: the SuperchainConfig
(2.5.0, `0xA303a644cfbC0c34f6a9dBEaFdebA4C967EA01e7`; `upgradeSuperchain` writes nothing), the
DisputeGameFactory (1.6.1) and its SUPER_PERMISSIONED game implementation
`0x5C3eb47cB0174aea522a2a9Ae79487139A53D691` (args and bond unchanged), the L1ERC721Bridge and
the OptimismMintableERC20Factory. Tenderly also shows `Nonce N → N+1` (no storage key) on the
account used as the simulation's sender. That is its protocol account nonce, unrelated to the
Safe's signing nonce.

### Post-execution verification calls

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com
SC=0x8352825bA56C32d816Dd906Ad4A392B5BC9eC984; P=0x956962C34687A954e611A83619ABaA37Ce6bC78A
LB=0x7E3eFCDC2CccfA6aC0DBD29Da74003C693cd2CbC; ASR=0x6DaB826f3cF6932FB8614D00442612834873d61d
DGF=0x37347caB2afaa49B776372279143D71ad1f354F6; WETH=0x11adA074A88066119DC95e9eFE706736a82233B2

cast call $SC "version()(string)" -r $RPC                                # 4.4.0
cast call $SC "lastUsedOPCMVersion()(string)" -r $RPC                    # 10.0.0
cast call $P "version()(string)" -r $RPC                                 # 7.5.1
cast call $P "proofMaturityDelaySeconds()(uint256)" -r $RPC              # 604800
cast call $P "ethLockbox()(address)" -r $RPC                             # $LB
cast call $P "paused()(bool)" -r $RPC                                    # false
cast call $LB "version()(string)" -r $RPC                                # 2.1.0
cast call $ASR "version()(string)" -r $RPC                               # 5.1.0
cast call $ASR "disputeGameFinalityDelaySeconds()(uint256)" -r $RPC      # 302400
cast call $ASR "respectedGameType()(uint32)" -r $RPC                     # 5
cast call $WETH "version()(string)" -r $RPC                              # 3.0.0
cast call $WETH "delay()(uint256)" -r $RPC                               # 302400
cast call $DGF "gameImpls(uint32)(address)" 5 -r $RPC                    # 0x5C3eb47cB0174aea522a2a9Ae79487139A53D691
cast call 0x23ce19ED800fbbC964B9350b01B9113a8508D3F1 "version()(string)" -r $RPC   # 3.4.0 (L1CrossDomainMessenger)
cast call 0x77b2ffc0F57598cAe1DB76cb398059cF5d10A7E7 "version()(string)" -r $RPC   # 2.9.0 (L1StandardBridge)

# Unchanged: owners and guardian
cast call $DGF "owner()(address)" -r $RPC                                          # 0x0B266965c88C78f17e1F9f59784249bf8Da1CB9E
cast call $SC "owner()(address)" -r $RPC                                           # 0x3d58888b6903B87bD030b93F6FD37cb843b92DB7
cast call 0xEF3a8c9Ec7873C3ACEE4e6153fb66072cdE9032d "guardian()(address)" -r $RPC # 0xb033baF85ad00af475154a15c35FC00eda6f98A0
```
