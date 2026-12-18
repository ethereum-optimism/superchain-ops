# Task bundle

`bundle.json` is a single file that holds everything needed to check what a task will do: the task inputs, the
calldata, the hashes to sign and the state changes of the simulation. It is generated from the task configuration
and the simulation, never written by hand.

A tool that checks a task, for example a signer's second device, can read this one file instead of collecting data
from `config.toml`, `VALIDATION.md` and the terminal output.

## Generate a bundle

Pin the fork block in the task's `.env` (see [Reproducibility](#reproducibility)), then run from the task directory:

```bash
just generate-bundle <network> <task-name> [child-safe-name-depth-1] [child-safe-name-depth-2]
```

The arguments are the same as for `just simulate-stack`. For a nested task, pass any one of the child safes. The
bundle always lists all the safes that sign. `GENERATE_BUNDLE=true just simulate-stack ...` does the same.

The bundle is written to `src/tasks/<network>/<task-name>/bundle.json`. In a stacked simulation, only the task being
simulated gets a bundle. The tasks stacked below it are simulated for their state changes only.

## Reproducibility

The same task at the same fork block gives the same bytes. The file has no timestamps, paths, links or random values,
and the keys are written in a fixed order.

The calldata and the state changes depend on chain state, so the fork block has to be pinned:

```bash
# src/tasks/<network>/<task-name>/.env
FORK_BLOCK_NUMBER=<block>
```

The pinned block is recorded in the bundle as `task.forkBlockNumber`. If it is missing, the bundle was generated
against the latest block and will not match a later run.

To check a bundle, regenerate it and compare:

```bash
just generate-bundle <network> <task-name> && git diff --exit-code src/tasks/<network>/<task-name>/bundle.json
```

## Format

Large numbers (nonces, values, wei) are decimal strings. Addresses are checksummed. Bytes are `0x` prefixed lowercase hex.

| Key | Content |
|---|---|
| `schemaVersion` | Version of the format. Increases when a key is renamed, removed or changes meaning. |
| `task.network`, `task.name` | Taken from the task directory. |
| `task.template` | `templateName` from `config.toml`. |
| `task.configKeccak256` | `keccak256` of the `config.toml` bytes. |
| `task.chainId` | Chain the simulation ran against. |
| `task.forkBlockNumber` | Pinned fork block. Omitted when not pinned. |
| `safes[]` | Every safe in the call chain, root safe first (`depth` 0). Holds `address`, `nonce`, `multicall`, the `calldata` the safe executes and its `safeTxHash`. |
| `signing[]` | The safes whose owners sign: the root safe, or all contract owners of the root safe for a nested task. Holds `dataToSign` (`0x1901 ‖ domainHash ‖ messageHash`), `domainHash` and `messageHash`. These are the values shown on the hardware wallet. |
| `actions[]` | The calls the task makes: `target`, `value`, `operation` (`call` or `delegatecall`), `data` and `description`. |
| `stateChanges[]` | Net storage changes from the simulation, sorted: `address`, `contract`, `l2ChainId`, `slot`, `oldValue`, `newValue` and a decoded `summary` when the slot is known. |
| `transfers[]` | ETH and ERC20 transfers: `from`, `to`, `token` (zero address for ETH) and `value`. |

## What the bundle does not cover

The bundle records the result of a simulation. It does not replace the review of the task, and nothing in it is
signed. It is only as trustworthy as the place it is read from, so a reader should regenerate it rather than trust
a copy.
