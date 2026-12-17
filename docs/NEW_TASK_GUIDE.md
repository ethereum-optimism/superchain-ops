# Task Creation Guide

This guide walks through the process of creating new tasks using existing templates, including network-specific considerations and best practices.

## Quick Start

### Plan the task

Add a `[[task]]` entry to [src/tasks/tracker.toml](../src/tasks/tracker.toml) in its own PR.
Only `eth` and `sep` tasks need a plan; `sep-devnets` tasks don't. Get the plan approved and
merged before opening the task PR. Reviewers check this sequence manually.

Choose the next number for the network after checking both the tracker and `ls src/tasks/<network>`.
A plan reserves its number even before the folder exists. Keep entries sorted by `id`.

For example, a plan for a hypothetical upgrade might look like this.

```toml
[[task]]
id = "eth/098-example-upgrade"
summary = "Upgrade OP Mainnet and Unichain"
templateName = "OPCMUpgradeV1000"
chainIds = [10, 130]
safes = ["FoundationUpgradeSafe", "SecurityCouncil"]
signingWindow = { start = "2027-01-11", end = "2027-01-13" }
targetExecution = "2027-01-15"
author = "Alice"
facilitator = "Bob"
backupFacilitator = "Casey"
```

- Use the exact folder path relative to `src/tasks/` as the `id`. Leave the historical cutoffs fixed.
- List chain IDs in the same order as `config.toml`'s `l2chains`. Omit `chainIds` for tasks without L2 chains.
- Quote dates as `"YYYY-MM-DD"`. `targetExecution` must be on or after `signingWindow.end`.
- Name a `backupFacilitator` who is not the `facilitator`. Never list individual signers. Reviewers are not listed:
  they are the reviewers of the task PR.
- When applicable, add `after` (an array of prerequisite task IDs), `contingencyFor` (a task ID),
  `release`, `governanceProposal` or `governanceVote` (https links; add the vote once it is live).
  Omit unused fields. Keep status in the task README.

Run `just check-tracker` from `src/` before submitting the plan and again after configuring the task.
CI runs the same check. A plan can exist on its own. Once the folder exists, the checker requires
`config.toml` and compares its template and ordered chain IDs with the plan.

### Scaffold the task

Use the planned folder name and template when prompted.

```bash
cd src/
just new task
```

Follow the prompts from the justfile to create a new task directory with pre-populated README.md and config.toml files.

`just new task` refuses a name that sorts before the newest folder. If a later number already has a
folder, create the planned folder by hand: add a `config.toml` with `templateName` and `l2chains`, and
copy `README.template.md` and `VALIDATION.template.md` from `src/template/boilerplate/`.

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
To view the current lexicographical ordering of tasks within a network, run: `ls src/tasks/<network>`.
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
2. **Verify all state changes** match your expectations and the task's `VALIDATION.md`
3. **Understand every state diff** - you should be able to explain what each storage slot change means
4. **Check for unexpected changes** - ensure no unintended side effects

> **Important**: As the task author, you are responsible for understanding the full impact of your task. Reviewers and signers will rely on your analysis. If you cannot explain a state change, investigate further before submitting.

### 3. PR Submission Checklist

Before opening your PR, confirm:

- [ ] Simulation completes successfully (no reverts)
- [ ] You have reviewed the Tenderly simulation and understand all state changes
- [ ] `README.md` is complete with accurate task description
- [ ] `VALIDATION.md` documents expected state changes with correct domain/message hashes
- [ ] Task status is set appropriately (usually "DRAFT, NOT READY TO SIGN" initially)
- [ ] All TODOs in generated files have been addressed
