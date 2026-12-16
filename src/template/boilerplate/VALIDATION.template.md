TODO: Please address all TODOs in this file before submitting your task to be reviewed.

# Validation

This document can be used by signers to validate the transaction which you are signing.

The task has already been validated by its reviewers, using
[REVIEWERS.md](./REVIEWERS.md). As a signer, you validate that the hashes you
approve on your ledger are the hashes the reviewers validated.

The steps are:

1. [Understanding the Task](#understanding-the-task)
2. [Expected Domain and Message Hashes](#expected-domain-and-message-hashes)
3. [Validating the Hashes](#validating-the-hashes)

## Understanding the Task

TODO: Describe in two or three sentences what the transaction does, on which chains and for which safes. A signer must be able to read this without opening any other file.

Optional: the inputs, the calldata and the state changes of the task are documented in
[REVIEWERS.md](./REVIEWERS.md). Signers are not expected to validate them.

## Expected Domain and Message Hashes

First, we need to validate the domain and message hashes. These values should match both the values on your ledger and
the values printed to the terminal when you run the task.

> [!CAUTION]
>
> Before signing, ensure the below hashes match what is on your ledger.
>
> ### <TODO-enter-safe-name> (`<TODO-enter-safe-address>`)
>
> - Domain Hash:  `<TODO-enter-domain-hash>`
> - Message Hash: `<TODO-enter-message-hash>`

## Validating the Hashes

Run the sign command for your safe from the task's [README.md](./README.md). Before approving on your ledger, please
verify that for your safe:

- The domain hash and the message hash printed to the terminal match the hashes above.
- The domain hash and the message hash shown on your ledger match the hashes above.
- The domain hash and the message hash shown by op-txverify match the hashes above.
- The domain hash and the message hash in the signing request match the hashes above.

Compare the whole value of each hash, not only its first and last characters.

> [!IMPORTANT]
>
> If any of these values does not match, do not sign. Reject the transaction on your ledger and report it to the security on-call.
