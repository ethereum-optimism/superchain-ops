# Documentation

This directory contains documentation for the superchain-ops task system.

## Key Concepts

### Validation Files

Every task requires a `VALIDATION.md` file so signers know they are signing the right thing, and a `REVIEWERS.md` file so reviewers can validate what the task does.

When signing a transaction with a hardware wallet, signers see only cryptographic hashes - not human-readable details about what the transaction does. The validation files bridge this gap.

`VALIDATION.md` is for signers and provides:

- **A short description of the task** - What the transaction does, on which chains and for which safes
- **Expected domain and message hashes** - Signers verify these match their hardware wallet display before approving

`REVIEWERS.md` is for reviewers and provides:

- **Task inputs** - Every address and value in the task configuration, with its source
- **Detailed breakdown of the transaction** - What contracts are called, what parameters are passed
- **Expected state changes** - What onchain state will change after execution

This ensures reviewers validate the intended operation, and signers can independently verify they are approving the transaction the reviewers validated, not a malicious transaction.

See [NEW_TASK_GUIDE.md](NEW_TASK_GUIDE.md#validation-files) for how to fill in both files.

## Index

| Document | Description |
|----------|-------------|
| [NEW_TASK_GUIDE.md](NEW_TASK_GUIDE.md) | How to create a new task using existing templates |
| [NEW_TEMPLATE_GUIDE.md](NEW_TEMPLATE_GUIDE.md) | How to create a new template for tasks |
| [SINGLE.md](SINGLE.md) | Single safe execution workflow |
| [NESTED.md](NESTED.md) | Nested safe execution workflow |
| [SINGLE-VALIDATION.md](SINGLE-VALIDATION.md) | Validation patterns for single safe operations |
| [NESTED-VALIDATION.md](NESTED-VALIDATION.md) | Validation patterns for nested safe operations |
| [simulate-l2-deposit-transactions.md](simulate-l2-deposit-transactions.md) | Simulating L2 deposit transactions with integration tests |
| [simulate-l2-ownership-transfer.md](simulate-l2-ownership-transfer.md) | Simulating L2 ownership transfers via Tenderly |
