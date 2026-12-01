# Validation

This document can be used to validate the inputs and result of the execution of the
transaction which you are signing.

## Expected Domain and Message Hashes

Validate the domain and message hashes. These values should match both the values on your
ledger and the values printed to the terminal when you run the task. The hashes assume the
pinned nonces in [config.toml](./config.toml) (L1PAO 63, FoundationUpgradeSafe 87,
SecurityCouncil 77) and move if those nonces or the calldata change.

> [!CAUTION]
>
> Before signing, ensure the below hashes match what is on your ledger.
>
> ### Foundation Upgrade Safe (`0xDEe57160aAfCF04c34C887B5962D0a69676d3C8B`)
>
> - Domain Hash:  `0x37e1f5dd3b92a004a23589b741196c8a214629d4ea3a690ec8e41ae45c689cbb`
> - Message Hash: `0xb84cc04331ba1f0ea126815b15dbadf48215207a7bfe2331dee91fc0cfb15fe5`
>
> ### Security Council (`0xf64bc17485f0B4Ea5F06A96514182FC4cB561977`)
>
> - Domain Hash:  `0xbe081970e9fc104bd1ea27e375cd21ec7bb1eec56bfe43347c3e36c5d27b8533`
> - Message Hash: `0x3bad90a6012e6dbea84c3dee78b168194449c90c7f671b402a63b5a73a659acd`

Safe transaction hash (root safe): `0xebbc979b1b550535f0a6b2fb016f134bfd9114b4616fe340a5795924de0c75a0`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src/tasks/sep/131-U22-op-uni-opcm-migrate-v1000
just simulate-stack sep 131-U22-op-uni-opcm-migrate-v1000 council   # or foundation
```

Check:

1. The domain and message hashes printed to the terminal match the ones for your safe at the
   top of this file.
2. In the Tenderly link printed by the simulation: paste the `0x174dea71…` hex the simulation
   prints under "Insert the following hex into the 'Raw input data' field" (the Multicall3 call,
   not the task calldata) into the **Raw input data** field and simulate; the
   contracts touched must be the ones listed in [Task State Changes](#task-state-changes),
   and nothing else.
3. The decoded `migrate` input lists both SystemConfigProxies, game 5 with proposer
   `0x9884C33C…35F5`, game 9 with prestate `0x034589…d93d` and a 0.08 ETH bond, the starting
   anchor root `0x6dfce217…d229` at `1796040000` and `startingRespectedGameType = 9`.

## For Facilitators and Reviewers

Everything from here on is for facilitators executing the task and for reviewers: the raw
calldata and its breakdown, the pre-execution checks and execution commands, the expected
state changes and the post-execution checks. Signers only need the two sections above.

### Task Calldata

```
0x82ad56cb00000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000000000000000002000000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a7000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000600000000000000000000000000000000000000000000000000000000000000304ba55287c000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000000a000000000000000000000000000000000000000000000000000000000000001006dfce2179cfe8d2a583c70766e3c74f6c76670152860831b65c6105a2d9fd229000000000000000000000000000000000000000000000000000000006b0d654000000000000000000000000000000000000000000000000000000000000000090000000000000000000000000000000000000000000000000000000000000002000000000000000000000000aee94b9ab7752d3f7704bde212c0c6a0b701571d000000000000000000000000034edd2a225f7f429a63e0f1d2084b9e0a93b538000000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000000400000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000005000000000000000000000000000000000000000000000000000000000000008000000000000000000000000000000000000000000000000000000000000000200000000000000000000000009884c33c65111da7bbed0e63cd2392f503b135f50000000000000000000000000000000000000000000000000000000000000001000000000000000000000000000000000000000000000000011c37937e080000000000000000000000000000000000000000000000000000000000000000000900000000000000000000000000000000000000000000000000000000000000800000000000000000000000000000000000000000000000000000000000000020034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d00000000000000000000000000000000000000000000000000000000
```

### Understanding Task Calldata

The task is a single `Multicall3DelegateCall.aggregate3` from the L1PAO (selector
`0x82ad56cb`) with **1** delegatecall to the v10 OPCM
`0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` (`allowFailure = false`):
`migrate((address[],(bool,uint256,uint32,bytes)[],(bytes32,uint256),uint32))`, selector `0xba55287c`.

| Field | Value |
|---|---|
| `chainSystemConfigs` | `0xaeE94b9aB7752D3F7704bDE212c0C6A0b701571D` (Unichain Sepolia, 1301), `0x034edD2A225f7f429A63E0f1D2084B9E0A93b538` (OP Sepolia, 11155420), ascending chain ID |
| `disputeGameConfigs[0]` | SUPER_PERMISSIONED (5), enabled, bond 0, args = proposer `0x9884C33C65111DA7Bbed0e63cD2392F503b135F5` (OP Sepolia's registry `Proposer`) |
| `disputeGameConfigs[1]` | SUPER_CANNON_KONA (9), enabled, bond 0.08 ETH, args = prestate `0x034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d` (kona-client v1.10.0-rc.1 `cannon64-kona-interop`, [superchain-registry #1425](https://github.com/ethereum-optimism/superchain-registry/pull/1425), [`standard-prestates.toml`](https://github.com/ethereum-optimism/superchain-registry/blob/7b9bf4b634e75224a494abbd30170bc72fed743a/validation/standard/standard-prestates.toml#L504-L506)) |
| `startingAnchorRoot` | `0x6dfce2179cfe8d2a583c70766e3c74f6c76670152860831b65c6105a2d9fd229` @ `1796040000` (2026-11-30 12:00:00 UTC) |
| `startingRespectedGameType` | 9 (SUPER_CANNON_KONA), unchanged from today on both chains |

The shared game takes one proposer, so Unichain Sepolia's op-proposer
(`0x97E74f93DF7Fb8eb2542d0Cc42DFB21AaBB40800`) must be stopped after migration.

The starting anchor root is the two-chain super root
`keccak256(0x01 ‖ be64(ts) ‖ be256(1301) ‖ outputRoot_uni ‖ be256(11155420) ‖ outputRoot_op)`
at `ts = 1796040000`, taking on each chain the L2 block whose timestamp is `ts` (Unichain
Sepolia block 69187572, OP Sepolia block 52118730), with
`outputRoot = keccak256(bytes32(0) ‖ stateRoot ‖ withdrawalsRoot ‖ blockHash)`. Recompute with:

```bash
go run ./op-chain-ops/cmd/check-super-root --timestamp 1796040000 \
  --rpc-endpoints https://sepolia.unichain.org,https://sepolia.optimism.io
```

```bash
cast calldata-decode "aggregate3((address,bool,bytes)[])" <task calldata>
cast calldata-decode "migrate((address[],(bool,uint256,uint32,bytes)[],(bytes32,uint256),uint32))" <0xba55287c… payload>
```

### Pre-execution checks and execution

Run right after sep/130. Confirm the live nonces match the pins in
[config.toml](./config.toml); if not, re-simulate and regenerate the hashes:

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com
cast call 0x1Eb2fFc903729a0F03966B917003800b145F56E2 "nonce()(uint256)" -r $RPC   # L1PAO 63
cast call 0xDEe57160aAfCF04c34C887B5962D0a69676d3C8B "nonce()(uint256)" -r $RPC   # FoundationUpgradeSafe 87
cast call 0xf64bc17485f0B4Ea5F06A96514182FC4cB561977 "nonce()(uint256)" -r $RPC   # SecurityCouncil 77
```

```bash
cd src/tasks/sep/131-U22-op-uni-opcm-migrate-v1000

SIGNATURES=0x... just approve council
SIGNATURES=0x... just approve foundation
just execute
```

### Task State Changes

`migrate` creates three proxies, all administered by Unichain Sepolia's ProxyAdmin
`0x2BF403E5353A7a082ef6bb3Ae2Be3B866D8D3ea4` (owner: the L1PAO), because Unichain Sepolia is
the first chain in `chainSystemConfigs`. Their addresses are not fixed in advance (they depend
on the OPCM's deployment nonce), so check them by role in the Tenderly diff:

| New proxy | Address | Implementation | Initialized with |
|---|---|---|---|
| Shared ETHLockbox | new | `0x406948c8…78D1` (2.1.0) | initialized 1; SuperchainConfig `0xC2Be…11be`; `authorizedPortals` (slot 1) = both portals; `authorizedLockboxes` (slot 2) = both legacy lockboxes |
| Shared DisputeGameFactory | new | `0x72B97171…393b` (1.6.1) | initialized 1; owner (slot `0x33`) L1PAO; game 5 → `0x5C3eb47c…D691` (SuperPermissionedDisputeGame 1.1.0), args = shared ASR + proposer `0x9884…35F5`, bond 0; game 9 → `0x4deb67df…b7e8`, args = prestate `0x034589…d93d`, MIPS `0xacc005dc…5cfa`, shared ASR, shared DelayedWETH, bond 0.08 ETH |
| Shared AnchorStateRegistry | new | `0xb11Be607…4165` (5.1.0) | initialized 2; shared factory (slot 1); anchor `0x6dfce217…d229` @ 1796040000 (slots 3, 4); slot 6 = respected type 9, `retirementTimestamp` = execution timestamp, shared lockbox; finality delay 302400 (slot 7) |

Unichain Sepolia's DelayedWETH `0x467316799A2fDD610aB16B84A2E76BA1E006aCA1` becomes the
shared DelayedWETH: OP Sepolia's SystemConfig is repointed to it. Existing contracts written:

| Contract | OP Sepolia | Unichain Sepolia | Change |
|---|---|---|---|
| SystemConfigProxy | `0x034edD2A225f7f429A63E0f1D2084B9E0A93b538` | `0xaeE94b9aB7752D3F7704bDE212c0C6A0b701571D` | INTEROP feature enabled (`features[INTEROP]`, slot `0x252630ff…cdc7` = `cast index bytes32 $(cast format-bytes32-string INTEROP) 109`, 0 → 1); OP Sepolia DelayedWETH (slot `0x51547f31…58ff`) `0xF6900d82…8eB7` → `0x46731679…aCA1` |
| OptimismPortalProxy | `0x16Fc5058F25648194471939df75CF27A2fdC48BC` | `0x0d83dab629f0e0F9d36c0Cbc89B69a489f0751bD` | `anchorStateRegistry` (slot `0x3e`) and `ethLockbox` (slot `0x3f`) → the shared contracts |
| EthLockboxProxy (legacy) | `0xC38de74A8B0F6C671669cfB36e160548Fb4A0c05` | `0x62D47fd9256248D33A38A22ac4F0336Da1cfdfe4` | entire ETH balance moved to the shared lockbox (simulation: 866,387.85 ETH and 346,377.01 ETH); no storage written |
| DisputeGameFactoryProxy (legacy) | `0x05F9613aDB30026FFd634f38e5C4dFd30a197Fa1` | `0xeff73e5aa3B9AEC32c659Aa3E00444d20a84394b` | games 5 and 9 cleared: `gameImpls` and `gameArgs` (length + data) zeroed; `initBonds[9]` stays 0.08 ETH (unused without an implementation) |
| AnchorStateRegistryProxy (legacy) | `0xa1Cec548926eb5d69aa3B7B57d371EdBdD03e64b` | `0xBb6cA820978442750B682663efA851AD4131127b` | lockbox reference (slot 6, upper 20 bytes) → the shared lockbox; respected type and retirement timestamp unchanged |
| DelayedWETH proxy | `0xF6900d822268F011d085191fe1abc6B557038eB7` | `0x467316799A2fDD610aB16B84A2E76BA1E006aCA1` | lockbox reference (slot 5) → the shared lockbox |

Plus the L1PAO nonce (63 → 64) and, visible in Tenderly only, the L1PAO `approvedHashes` entry,
the approving child safe's nonce and, on the council path, the SecurityCouncil LivenessGuard
`lastLive` simulation artifact. The template's post-execution checks run the OPCM migration
validator and the per-chain StandardValidator with no accepted findings
(`expectedValidationErrors = ""`, `expectedChainValidationErrors = ["", ""]`). Ink Sepolia and
Minato are not touched.

### Post-execution checks

```bash
RPC=https://ethereum-sepolia-rpc.publicnode.com
for p in 0x16Fc5058F25648194471939df75CF27A2fdC48BC 0x0d83dab629f0e0F9d36c0Cbc89B69a489f0751bD; do
  cast call $p "anchorStateRegistry()(address)" -r $RPC   # same shared ASR on both
  cast call $p "ethLockbox()(address)" -r $RPC            # same shared lockbox on both
done
for SC in 0x034edD2A225f7f429A63E0f1D2084B9E0A93b538 0xaeE94b9aB7752D3F7704bDE212c0C6A0b701571D; do
  cast call $SC "isFeatureEnabled(bytes32)(bool)" $(cast format-bytes32-string INTEROP) -r $RPC   # true
  cast call $SC "delayedWETH()(address)" -r $RPC          # 0x467316799A2fDD610aB16B84A2E76BA1E006aCA1
done
ASR=$(cast call 0x16Fc5058F25648194471939df75CF27A2fdC48BC "anchorStateRegistry()(address)" -r $RPC)
cast call $ASR "respectedGameType()(uint32)" -r $RPC      # 9
cast call $ASR "getAnchorRoot()(bytes32,uint256)" -r $RPC # 0x6dfce217…d229, 1796040000
cast balance 0xC38de74A8B0F6C671669cfB36e160548Fb4A0c05 -r $RPC   # 0
cast balance 0x62D47fd9256248D33A38A22ac4F0336Da1cfdfe4 -r $RPC   # 0
```
