# Task Creation Guide

This guide walks through the process of creating new tasks using existing templates, including network-specific considerations and best practices.

## Quick Start

To scaffold a new task using an existing template:

```bash
cd src/
just new task
```

Follow the prompts from the justfile to create a new task directory with pre-populated README.md, VALIDATION.md, REVIEWERS.md and config.toml files.

## Directory Structure

Tasks are organized by network in the following structure:

```
src/tasks/
├── eth/    # Ethereum mainnet tasks (Task developers create tasks here)
├── sep/    # Sepolia testnet tasks (Task developers create tasks here)
└── sep-devnets/  # OP Labs devnet tasks on Sepolia (see src/tasks/sep-devnets/README.md)
```

### Task Naming Convention

Tasks MUST follow ascending lexicographical order using the format: `[network]/[###]-[descriptive-name]`.
To view the current lexicographical ordering of tasks within a network, run: `just task ls`. 
This will list all tasks for the specified network in order.

Format:
```
[network]/[###]-[descriptive-name]
```
Example:
```
eth/001-first-task
eth/002-second-task
eth/003-third-task
```

## Task Status Lifecycle

Tasks follow two different lifecycles: one for tasks scheduled for execution on a specific future date, and another for contingency tasks that may be executed later, such as pausing a contract.

For tasks that are in development for execution at a concrete future date, the statuses are as follows:

1. "DRAFT, NOT READY TO SIGN": Initial development stage, not ready to sign
2. "READY TO SIGN": Task ready for signature
3. "SIGNED": Task signed and ready for execution
4. "EXECUTED": Task completed successfully on chain

For tasks that are used for an unspecified reason in the future, such as pausing a contract, the statuses are as follows:

1. "DRAFT, NOT READY TO SIGN": Initial development stage, not ready to sign
2. "CONTINGENCY TASK, SIGN AS NEEDED": Task that may be signed based on specific conditions, such as emergency rollback
3. "EXECUTED": Task completed successfully on chain. Once executed, the README should be updated to contain a link to the execution of the transaction on chain. Example [here](https://github.com/ethereum-optimism/superchain-ops/pull/543/files).

## Validation Files

Every task has two validation files. Each one is written for a different role and contains only what that role needs.

| File | Role | Purpose |
|------|------|---------|
| `VALIDATION.md` | Signers | Validate that the hashes they approve are the hashes the reviewers validated |
| `REVIEWERS.md` | Reviewers | Validate the inputs, the calldata and the state changes of the task |

The templates for both files are in [`src/template/boilerplate/`](../src/template/boilerplate/), and `just new task` copies them into your task directory.

Some sections are copied from the output of the simulation and some are written by hand:

| File | Section | How to fill it in |
|------|---------|-------------------|
| `VALIDATION.md` | Understanding the Task | Written by hand |
| `VALIDATION.md` | Expected Domain and Message Hashes | Copied from the terminal, for each safe |
| `VALIDATION.md` | Validating the Hashes | From the template, no changes needed |
| `REVIEWERS.md` | Task Inputs | Written by hand, with a link to the source of each value |
| `REVIEWERS.md` | Expected Domain and Message Hashes | Safe transaction hash copied from the terminal |
| `REVIEWERS.md` | Understanding Task Calldata | Calldata copied from the terminal, explanation written by hand |
| `REVIEWERS.md` | State Overrides | Written by hand |
| `REVIEWERS.md` | Task State Changes | Copied from the terminal, meaning of each change written by hand |
| `REVIEWERS.md` | Post-execution Checks | Written by hand |

Please note:

- The domain and message hashes are listed only in `VALIDATION.md`. The simulation reads them from this file and reverts if they do not match.
- Keep `VALIDATION.md` short. Signers are not expected to validate the calldata or the state changes, so these belong in `REVIEWERS.md`.
- Tasks created before this split have a single `VALIDATION.md` for both roles. They do not need to be changed.

## Before Submitting Your Task for Review

Before opening a PR for your task, you **must** complete the following steps:

### 1. Run a Tenderly Simulation

Every task PR author is responsible for running a successful simulation before requesting review. Use one of the following commands from your task directory:

**Single task simulation:**
```bash
just --dotenv-path $(pwd)/.env simulate
```

**Stacked simulation (recommended if your task depends on others):**
```bash
cd src/
just simulate-stack <network> <your-task-name>
```

See [SINGLE.md](SINGLE.md) or [NESTED.md](NESTED.md) for detailed simulation instructions.

### 2. Review and Understand the Simulation Results

After running the simulation, a Tenderly link will be printed to your terminal. You **must**:

1. **Open the Tenderly link** and review the simulation in the Tenderly UI
2. **Verify all state changes** match your expectations and the task's `REVIEWERS.md`
3. **Understand every state diff** - you should be able to explain what each storage slot change means
4. **Check for unexpected changes** - ensure no unintended side effects

> **Important**: As the task author, you are responsible for understanding the full impact of your task. Reviewers and signers will rely on your analysis. If you cannot explain a state change, investigate further before submitting.

### 3. PR Submission Checklist

Before opening your PR, confirm:

- [ ] Simulation completes successfully (no reverts)
- [ ] You have reviewed the Tenderly simulation and understand all state changes
- [ ] `README.md` is complete with accurate task description
- [ ] `VALIDATION.md` describes the task for signers with correct domain/message hashes
- [ ] `REVIEWERS.md` documents the task inputs, calldata and expected state changes
- [ ] Task status is set appropriately (usually "DRAFT, NOT READY TO SIGN" initially)
- [ ] All TODOs in generated files have been addressed