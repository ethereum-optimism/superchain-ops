TODO: Please address all TODOs in this file before submitting your task to be reviewed.

# Reviewer Validation

This document can be used by reviewers to validate the inputs and result of the execution of the upgrade transaction
which you are reviewing.

Signers do not need this document. They use [VALIDATION.md](./VALIDATION.md).

The steps are:

1. [Task Inputs](#task-inputs)
2. [Expected Domain and Message Hashes](#expected-domain-and-message-hashes)
3. [Understanding Task Calldata](#understanding-task-calldata)
4. [State Validations](#state-validations)
5. [Post-execution Checks](#post-execution-checks)

## Task Inputs

For each value in [config.toml](./config.toml), please verify that it matches the source provided below. This validates
that the task is built from the correct inputs, and not only that it is consistent with its own configuration.

TODO: List every address and value in config.toml with a link to its source, e.g. the Superchain Registry.

| Input | Value | Source |
| ----- | ----- | ------ |
| <TODO-enter-input-name> | `<TODO-enter-value>` | <TODO-enter-link-to-source> |

## Expected Domain and Message Hashes

The expected domain and message hashes are listed in [VALIDATION.md](./VALIDATION.md#expected-domain-and-message-hashes).
These values should match the values printed to the terminal when you run the task, for each safe.

The hash of the transaction which the root safe executes is:

- Safe Transaction Hash: `<TODO-enter-safe-transaction-hash>`

## Understanding Task Calldata

The command to encode the calldata is:

TODO: Explain with commands how to encode the calldata. You may not need to do this section if the upgrade isn't part of a governance proposal.

The resulting calldata:
```
TODO: add calldata here
```

## State Validations

For each contract listed in the state diff, please verify that no contracts or state changes shown in the Tenderly diff are missing from this document. Additionally, please verify that for each contract:

- The following state changes (and none others) are made to that contract. This validates that no unexpected state
  changes occur.
- All addresses (in section headers and storage values) match the provided name, using the Etherscan and Superchain
  Registry links provided. This validates the bytecode deployed at the addresses contains the correct logic.
- All key values match the semantic meaning provided, which can be validated using the storage layout links provided.

### State Overrides

Note: The changes listed below do not include threshold, nonce and owner mapping overrides. These changes are listed and explained in the [<TODO NESTED OR SINGLE>-VALIDATION.md](../../../../../<TODO>) file.

TODO: List every state override defined in config.toml and explain why it is needed. Write "None" if the task defines no other state overrides.

### Task State Changes

TODO: You can copy the markdown state changes printed in the terminal and paste them here.

## Post-execution Checks

The following calls can be used to validate the result of the transaction once it is executed onchain.

TODO: Add the commands to run after execution, with the expected value of each.

```bash
TODO: add commands here
```
