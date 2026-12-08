# Validation

Simulated 2026-12-08 against live Sepolia at Safe nonce 8, exit 0.

## Expected hashes

```
Safe Hash:    0xd85533afb80d964ee3ea967456f4c677220b69fe8423944406e7d6fcb499895c
Domain Hash:  0x51f29ca0551362b92587cd685e062d74d8f6189c847da73569ffd14f97ab1552
Message Hash: 0x2c2c616f4dcabc28c5edf41fbd5be4de2b29189df2f73be7f6591ee02b1c47ca
```

Data to sign:

```
0x190151f29ca0551362b92587cd685e062d74d8f6189c847da73569ffd14f97ab15522c2c616f4dcabc28c5edf41fbd5be4de2b29189df2f73be7f6591ee02b1c47ca
```

Independent check against the live Safe, without the tooling (returns the Safe hash above):

```bash
cast call 0x044a91B182C3B4c1b645421d9a3c498Dfa7cCb85 \
  "getTransactionHash(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,uint256)(bytes32)" \
  0x93dc480940585D9961bfcEab58124ffD3d60f76a 0 "$(cat u22-task-calldata.txt)" 1 0 0 0 \
  0x0000000000000000000000000000000000000000 0x0000000000000000000000000000000000000000 8 --rpc-url $RPC
```

The validator returns exactly `OVERRIDES-L1PAOMULTISIG,OVERRIDES-CHALLENGER,SYSCON-130,DF-60`
(chain-specific ProxyAdminOwner and challenger, own SuperchainConfig, permissioned-only factory).

## Expected state changes

8 accounts, 15 storage slots, no balance changes. Anything beyond these means stop and investigate.

| Contract | Change |
|---|---|
| ProxyAdminOwner Safe `0x044a…cb85` | nonce 8 -> 9 |
| SystemConfig `0x9328…181c` | implementation; OPCM pointer `0x160f…39cc` -> `0x91c1…76a7` |
| OptimismPortal `0xff9b…d0c3` | implementation; initialized version 3 -> 4; slot `0x40` proof maturity delay = 604800 |
| AnchorStateRegistry `0x4da1…a32c` | implementation; initialized version 1 -> 2; slot `0x07` finality delay = 302400 |
| DelayedWETH `0x2e02…17fe` | implementation; initialized version 1 -> 2; slot `0x06` delay = 302400 |
| ETHLockbox `0xa06f…7fee` | implementation |
| L1StandardBridge `0x0c50…9ded` | implementation |
| AddressManager `0xa848…9e41` | L1CrossDomainMessenger implementation `0x7d4e…9448` -> `0x8765…7df2` |

No DisputeGameFactory or SuperchainConfig write: both are already at the versions v10 ships.

## Raw state diff from the simulation


---

### `0x044a91b182c3b4c1b645421d9a3c498dfa7ccb85` (Unknown (GnosisSafe)) 

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000005`
- **Decoded Kind:** `uint256`
- **Before:** `8`
- **After:** `9`
- **Summary:** nonce
- **Detail:** 


---

### `0x0c50be539ab5d72d226038928f2eb25100899ded` 

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0xB37a11AadF167B2F0b8dD85372De4bC66CD4A891`
- **After:** `0x6689Ae0CE25899a9a5eF22ddD453d56edabBA36E`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.


---

### `0x2e02e6cb6a632ff1c83cc5f3596342299b8117fe` 

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
- **Before:** `0x0000000000000000000000000000000000000000000000000000000000000001`
- **After:** `0x0000000000000000000000000000000000000000000000000000000000000002`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000006`
- **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
- **After:** `0x0000000000000000000000000000000000000000000000000000000000049d40`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0xF024e96317907C3b8d8CB346B9FD9034c8640e15`
- **After:** `0x03e166FB7C8C536BeDEb5164fBc28ad57aFd4660`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.


---

### `0x4da165963420deeb0788f338b7a1df41e535a32c` 

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
- **Before:** `0x000000000000000000009328ea869949f33c57b7b680b6edb58769e2181c0001`
- **After:** `0x000000000000000000009328ea869949f33c57b7b680b6edb58769e2181c0002`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000007`
- **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
- **After:** `0x0000000000000000000000000000000000000000000000000000000000049d40`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0x2b27299C577d4720100e2735b652444DcEa652D0`
- **After:** `0xb11Be60743211FdE36786E4A27F07Fab11F94165`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.


---

### `0x9328ea869949f33c57b7b680b6edb58769e2181c` 

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0xADe27248542c0F3E89b49e4eB76155e267F14377`
- **After:** `0x66B88c1303a1c2ff4af31626f59B44a3a9Ee85a4`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.


- **Key:**          `0x99f45962df4bc30de8d4c3c6d1ffc0f100edce16e80c7a5768b6d55ca463ff42`
- **Before:** `0x000000000000000000000000160f0fe4dc1b3f4026687e8dd4b7f800879939cc`
- **After:** `0x00000000000000000000000091c167c7afbd0d0acc0aa7e4525e90b5cccb76a7`
- **Summary:** 
- **Detail:** 



---

### `0xa06f6ab459ddd8ac8df644f462b7d80c749f7fee` 

- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0xDF75E6b07E98873E36BA5c05508F80c1454e0aFe`
- **After:** `0x406948c860F07b24AD910F9C48C2677Cc7eB78D1`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.


---

### `0xa848d05c539b0e03afab6e4db5c4e02568689e41` 

- **Key:**          `0x515216935740e67dfdda5cf8e248ea32b3277787818ab59153061ac875c9385e`
- **Before:** `0x0000000000000000000000007d4ec7fb1a1b9e6d61c04d5e21e3d68cff639448`
- **After:** `0x0000000000000000000000008765c0ca048ad8879a712376d99ec427af8e7df2`
- **Summary:** 
- **Detail:** 



---

### `0xff9b597b0781457ae6aa7256ca5ed5839bf7d0c3` 

- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000000`
- **Before:** `0x0000000000000000000000000000000000000000000000000000000000000003`
- **After:** `0x0000000000000000000000000000000000000000000000000000000000000004`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x0000000000000000000000000000000000000000000000000000000000000040`
- **Before:** `0x0000000000000000000000000000000000000000000000000000000000000000`
- **After:** `0x0000000000000000000000000000000000000000000000000000000000093a80`
- **Summary:** 
- **Detail:** 



- **Key:**          `0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc`
- **Decoded Kind:** `address`
- **Before:** `0xb20B23af6071405C37dDDA0C0640e8eBb7899645`
- **After:** `0x3Fdbe48F21e9509F815c7482AB213c16403cD414`
- **Summary:** ERC-1967 implementation slot
- **Detail:** Standard slot for storing the implementation address in a proxy contract that follows the ERC-1967 standard.

