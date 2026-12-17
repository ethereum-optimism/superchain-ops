# Single Execution

- [Environment Setup](#environment-setup)
- [Approving the transaction](#approving-the-transaction)
   - [1. Update repo and move to the appropriate folder for this rehearsal task](#1-update-repo-and-move-to-the-appropriate-folder-for-this-rehearsal-task)
   - [2. Setup Ledger](#2-setup-ledger)
   - [3. Simulate and validate the transaction](#3-simulate-and-validate-the-transaction)
   - [3.1. Validate the domain hash and the message hash.](#31-validate-the-domain-hash-and-the-message-hash)
   - [3.2. Validate with op-txverify](#32-validate-with-op-txverify)
   - [4. Approve the signature on your ledger](#4-approve-the-signature-on-your-ledger)
   - [5. Send the output to Facilitator(s)](#5-send-the-output-to-facilitators)
- [\[For Facilitator ONLY\] How to execute](#for-facilitator-only-how-to-execute)
   - [Execute the output](#execute-the-output)

## Environment Setup

Make sure you've followed the setup instructions in the [main README](./README.md).

Then, if this task contains a `.env` file, open it. The `ETH_RPC_URL` value may be empty and
contain instructions for populating it, typically with an L1 RPC URL that has archive data.
Fill this out with an appropriate value.

## Approving the transaction

### 1. Update repo and move to the appropriate folder for this rehearsal task

```shell
cd superchain-ops/src
git pull
just --justfile ../../justfile clean
just --justfile ../../justfile install
cd tasks/<NETWORK_DIR>/<RUNBOOK_DIR>
```

### 2. Setup Ledger

Your Ledger needs to be connected and unlocked. The Ethereum
application needs to be opened on Ledger with the message "Application
is ready".

### 3. Simulate and validate the transaction

Make sure your ledger is still unlocked and run the following command.

**Note:** The default simulation requires a connected ledger. For development/testing purposes, you can simulate without a ledger by adding `SIMULATE_WITHOUT_LEDGER=1` to your command or `.env` file.

**Note:** Remember that by default the script will assume the derivation path of your address is `m/44'/60'/0'/0/0`.
If you wish to use a different account, set the `HD_PATH` environment variable. For example, `HD_PATH=1` will derive the address using `m/44'/60'/1'/0/0` instead.

```shell
# Default: simulate with ledger
just --dotenv-path $(pwd)/.env simulate

# To use a different HD derivation path (e.g. path 1):
HD_PATH=1 just --dotenv-path $(pwd)/.env simulate

# Alternative: simulate without ledger (useful for development/testing):
SIMULATE_WITHOUT_LEDGER=1 just --dotenv-path $(pwd)/.env simulate
```

**This will generate an op-txverify link with instructions on how to verify the domain and message hashes. Follow and complete the instructions before proceeding.**

We will be performing 2 validations of the domain hash and message hash to approve on your Ledger:

1. Validate the domain hash and the message hash.
2. Validate with op-txverify.

You do not need to open the Tenderly simulation or validate the state diff. These are validated by the reviewers of
the task, using the task's `REVIEWERS.md`.

#### 3.1. Validate the domain hash and the message hash.

Find the `Domain Hash` and the `Message Hash` for your Safe in the output of the simulation. These values must match
the hashes listed for your Safe in the "Expected Domain and Message Hashes" section of the task's `VALIDATION.md`.
Compare the whole value of each hash.

Note down these values. You will need to compare them with the ones
displayed on the Ledger screen at signing.

#### 3.2. Validate with op-txverify

Use [op-txverify](https://github.com/ethereum-optimism/op-txverify) to confirm
the transaction and the message/domain hashes.

1. Run the `simulate` command for your given Superchain Ops task.
2. Find the **`OP-TXVERIFY LINK`** section of the Superchain Ops task output.
3. Copy the link as shown in the output (links to `op-txverify.optimism.io`) and send it to another device (phone is easiest).
4. Run `op-txverify qr` on your first device. This will open a QR scanner.
5. Open the link on your second device. This will start flashing a series of QR codes.
6. Place your second device in front of the camera of the first device. Once enough QR codes have been scanned, you’ll see a success message.
7. Return to the first device and view the output of `op-txverify`.
8. Review the transaction contents and confirm that it matches the transaction that you expect to send, including all addresses and input parameters.
9. Review the message hash and domain hash and confirm that it matches the hashes presented in Superchain Ops.
10. Return to Superchain Ops to complete signing.

### 4. Approve the signature on your ledger

Once the validations are done, it's time to actually sign the
transaction. Make sure your ledger is still unlocked and run the
following:

```shell
just --dotenv-path $(pwd)/.env sign

# To use a different HD derivation path (e.g. path 1):
HD_PATH=1 just --dotenv-path $(pwd)/.env sign

# To use keystore instead of ledger:
USE_KEYSTORE=1 just --dotenv-path $(pwd)/.env sign
```

> [!WARNING]
> This is the most security critical part of the playbook: make sure the
> domain hash and message hash in the following three places match:
>
> 1. On your Ledger screen.
> 2. In the task's `VALIDATION.md`.
> 3. In the output of op-txverify.
>
> If any of these values does not match, do not sign. Reject the
> transaction on your ledger and report it to the security on-call.

After verification, sign the transaction. You will see the `Data`,
`Signer` and `Signature` printed in the console. Format should be
something like this:

```shell
Data:  <DATA>
Signer: <ADDRESS>
Signature: <SIGNATURE>
```

Double check the signer address is the right one.

### 5. Send the output to Facilitator(s)

Nothing has occurred onchain - these are offchain signatures which
will be collected by Facilitators for execution. Execution can occur
by anyone once a threshold of signatures are collected, so a
Facilitator will do the final execution for convenience.

Share the `Data`, `Signer` and `Signature` with the Facilitator, and
congrats, you are done!

## [For Facilitator ONLY] How to execute

### Execute the output

1. Collect outputs from all participating signers.
2. Concatenate all signatures and export it as the `SIGNATURES`
   environment variable, i.e. `export
   SIGNATURES="0x[SIGNATURE1][SIGNATURE2]..."`.
3. Run `just execute` to execute the transaction onchain.

For example, if the quorum is 2 and you get the following outputs:

```shell
Data:  0xDEADBEEF
Signer: 0xC0FFEE01
Signature: AAAA
```

```shell
Data:  0xDEADBEEF
Signer: 0xC0FFEE02
Signature: BBBB
```

Then you should run:

```shell
export SIGNATURES="0xAAAABBBB"
just --dotenv-path $(pwd)/.env execute
```
