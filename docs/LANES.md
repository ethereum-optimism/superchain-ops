# Lane Tasks

This document provides instructions for creating, signing and executing tasks that run in a **lane**. Lane tasks don't use the nonces of the safes, so tasks in different lanes can be signed at the same time and executed in any order.

A task runs in a lane if its `config.toml` has a `lane`. Follow [SINGLE.md](./SINGLE.md) or [NESTED.md](./NESTED.md) as usual. This document only describes what is different.

- [Requirements](#requirements)
- [Configuring the task](#configuring-the-task)
   - [Rollbacks](#rollbacks)
   - [Replacing a signed task](#replacing-a-signed-task)
- [Approving the transaction](#approving-the-transaction)
- [Validating the state](#validating-the-state)
   - [State Overrides](#state-overrides)
   - [State Changes](#state-changes)
- [\[For Facilitator ONLY\] How to execute](#for-facilitator-only-how-to-execute)

## Requirements

The root safe executes a lane task with Safe's [Safe4337Module](https://etherscan.io/address/0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226), through the ERC-4337 [EntryPoint](https://etherscan.io/address/0x0000000071727De22E5E9d8BAf0edAc6f37da032). The EntryPoint keeps a separate nonce for each lane. The simulation reverts if one of these requirements is not met:

- The `Safe4337Module` is enabled on the root safe.
- The child safes don't have a guard. The `LivenessGuard` doesn't see the signatures of lane tasks, so it would count the signers as inactive.
- The child safes are not owned by other safes.
- The task doesn't change the root safe itself, e.g. its owners or modules. Use a task without a lane for these changes.

## Configuring the task

Add these values at the top of the `config.toml`:

```toml
lane = "u23-op-ink-soneium"
validUntil = 1801612800 # 2027-02-03
```

| Key | Required | Description |
|-----|----------|-------------|
| `lane` | Yes | Name of the lane. Use a different name for each task, without the task number. Do not change it if the task is renumbered. |
| `validUntil` | Yes | Unix timestamp after which the task can't be executed. Use 21 days after the task is ready to sign. It must be within the next year. |
| `validAfter` | No | Unix timestamp before which the task can't be executed, e.g. the end of a governance vote. |
| `sequence` | No | Place of the task in the lane, starting from `0` (default). See [Rollbacks](#rollbacks). |

You don't need to specify the nonces of the safes in `[stateOverrides]`. The domain and message hashes don't change when other tasks are executed.

For nested tasks, remove the `just approve` command from the `README.md` of the task.

> [!NOTE]
> If a task expires before it is executed, update its `validUntil` and sign it again, or mark it as cancelled in its `README.md`. Otherwise, the stacked simulation will fail for this task and all the tasks after it.

### Rollbacks

A rollback uses the same `lane` as the task that it reverts, with the next `sequence`:

```toml
lane = "u23-op-ink-soneium"
sequence = 1
validUntil = 1801612800 # 2027-02-03
```

It can be simulated and signed before the first task is executed, but it can only be executed after it.

### Replacing a signed task

To replace a task that is already signed, use the same `lane` and `sequence` in the new version. Only one of the two versions can be executed.

## Approving the transaction

The commands are the same as for other tasks. When validating the domain hash and the message hash, note that:

- **Nested tasks:** the message hash is the same for all child safes. The domain hash is different for each safe.
- **Single tasks:** the domain hash is the one of the `Safe4337Module`, so it's the same for all safes.
- There is no op-txverify link, because op-txverify doesn't support lane tasks yet.
- The Tenderly simulation of a nested task doesn't show the hashes of the child safes.

> [!WARNING]
> Make sure the domain hash and message hash on your Ledger screen match the ones in the task's `VALIDATION.md`.
> If any of these values does not match, do not sign.

## Validating the state

The state overrides and state changes in [SINGLE-VALIDATION.md](./SINGLE-VALIDATION.md) and [NESTED-VALIDATION.md](./NESTED-VALIDATION.md) don't apply to lane tasks. The following ones must be present instead.

### State Overrides

On the root safe:

- **Key:** `0x0000000000000000000000000000000000000000000000000000000000000004` <br/>
  **Value:** `0x0000000000000000000000000000000000000000000000000000000000000001` <br/>
  **Meaning:** The threshold is set to `1`.
- **Key:** _Needs to be computed._ <br/>
  **Value:** `0x0000000000000000000000000000000000000000000000000000000000000001` <br/>
  **Meaning:** The sender of the simulation, which is the first owner of the root safe, has approved the task. The key can be derived from `cast index bytes32 $SAFE_HASH $(cast index address $SENDER 8)`, where `$SAFE_HASH` is the "Safe Hash" of the root safe in the simulation output.

If the previous task of the lane is not executed yet, there is also an override on the EntryPoint. It sets the nonce of the lane to the `sequence` of the task, and has the same key as the state change below.

### State Changes

The only state change related to the execution is one increment of the nonce of the lane, on the EntryPoint:

- **Key:** _Needs to be computed._ <br/>
  **Before:** the `sequence` of the task <br/>
  **After:** the `sequence` of the task, plus 1

The key can be computed with:

```shell
LANE_KEY=0x$(cast keccak "<LANE>" | cut -c19-)
cast index uint192 $LANE_KEY $(cast index address $ROOT_SAFE 1)
```

The nonces of the safes must not change. In Tenderly, you will also see the nonce of the sender increase.

## [For Facilitator ONLY] How to execute

There is no `just approve` step. The signatures of all child safes are sent in one transaction.

1. Check that the tasks which this task depends on are executed. Nothing onchain enforces the order of tasks in different lanes.
2. Collect outputs from all participating signers of all child safes.
3. Concatenate all signatures, in any order, and export it as the `SIGNATURES`
   environment variable, i.e. `export
   SIGNATURES="0x[SIGNATURE1][SIGNATURE2]..."`.
4. Run `just execute` to execute the transaction onchain.

```shell
export SIGNATURES="0xAAAABBBB"
just --dotenv-path $(pwd)/.env execute
```

The transaction has a gas limit of 16.5M. The account that sends it needs enough ETH for this limit, but only pays for the gas used.

`just execute` prints if the task was executed or if it failed.

> [!WARNING]
> Etherscan shows the transaction as successful even if the task failed. The result of the task is the `success` value of the `UserOperationEvent`, in the "Logs" tab.

- **If the task failed:** its place in the lane is used. Fix the task, increase its `sequence` by 1 and sign it again. If its rollback is already signed, do the same for the rollback.
- **If `just execute` stops before it prints the result:** the transaction may still be executed. Check it on Etherscan before trying again.
