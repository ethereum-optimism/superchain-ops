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
> - Message Hash: `0x31bcc469535080e928384b006d3d95d3ff8b502cef9f06ff522442fbb1cbf017`

Safe transaction hash: `0x6745af47003284d604c700524ae89390849f7ebb7893c03e3a1273e523353ae6`

## For Signers

Simulate the task and check the output against this file before signing.

```bash
cd src
just simulate-stack sep-devnets 001-U22-compliance-0-opcm-upgrade-v1000
```

Check:

1. The domain and message hashes printed to the terminal match the ones at the top of this file.
2. The Safe call is a single `Multicall3.aggregate3` to the OPCM
   `0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7` (`op-contracts/v10.0.0`), calling `upgrade` for the
   compliance-0 SystemConfig `0x3642a95392d85205E958706b428F0eD0dF87EfDb`, with SUPER_PERMISSIONED (5)
   as the starting respected game type and proposer `0x6eF9CAC25d654E1476CD49969b2dad14784E0546`.
   There is no `upgradeSuperchain` call (`skipUpgradeSuperchain = true`).
3. The template's post-upgrade validation passes with only the expected errors
   `OVERRIDES-L1PAOMULTISIG,SYSCON-130,DF-60`.

## Task State Changes

To be completed from the Tenderly simulation before the status moves to READY TO SIGN.
