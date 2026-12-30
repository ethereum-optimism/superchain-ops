// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {EnumerableSet} from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import {console} from "forge-std/console.sol";
import {Script} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {Test} from "forge-std/Test.sol";
import {StdStyle} from "forge-std/StdStyle.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";

import {Signatures} from "@base-contracts/script/universal/Signatures.sol";
import {Simulation} from "@base-contracts/script/universal/Simulation.sol";
import {IGnosisSafe, Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {AccountAccessParser} from "src/libraries/AccountAccessParser.sol";
import {GnosisSafeHashes} from "src/libraries/GnosisSafeHashes.sol";
import {PackedUserOperation, SafeOperation} from "src/libraries/SafeOperation.sol";
import {Action, TemplateConfig, TaskType, TaskPayload, SafeData} from "src/libraries/MultisigTypes.sol";
import {StateOverrideManager} from "src/tasks/StateOverrideManager.sol";
import {Utils} from "src/libraries/Utils.sol";
import {MultisigTaskPrinter} from "src/libraries/MultisigTaskPrinter.sol";
import {TaskManager} from "src/tasks/TaskManager.sol";
import {Solarray} from "lib/optimism/packages/contracts-bedrock/scripts/libraries/Solarray.sol";

type AddressRegistry is address;

abstract contract MultisigTask is Test, Script, StateOverrideManager, TaskManager {
    using EnumerableSet for EnumerableSet.AddressSet;
    using AccountAccessParser for VmSafe.AccountAccess[];
    using AccountAccessParser for VmSafe.AccountAccess;
    using StdStyle for string;
    using stdToml for string;

    /// @notice Maximum gas limit for transactions, 15M gas is ~90% of the limit
    uint256 internal constant MAX_GAS_LIMIT = 15_000_000;

    /// @notice AddressesRegistry contract
    AddressRegistry public addrRegistry;

    /// @notice Configuration set by the task's template
    TemplateConfig public templateConfig;

    /// @notice The address of the multicall target for this task
    address public multicallTarget;

    /// @notice struct to store the addresses that are expected to have storage accesses
    EnumerableSet.AddressSet internal _allowedStorageAccesses;

    /// @notice struct to store the addresses that are expected to have balance changes
    EnumerableSet.AddressSet internal _allowedBalanceChanges;

    /// @notice (account => slot => allowed) storage slots exempted from the
    /// `isLikelyAddressThatShouldHaveCode` check. Used for packed slots where the
    /// low 160 bits are not an independent address (e.g. SystemConfig slot 0x6c
    /// packs `superchainConfig` with `minBaseFee`). Populated from the task's
    /// `[storageCodeExceptions]` config section.
    mapping(address => mapping(bytes32 => bool)) internal _storageCodeExceptions;

    /// @notice Period in which a lane task can be executed, in unix seconds. `_validUntil` is zero for other tasks.
    uint48 private _validAfter;
    uint48 private _validUntil;

    /// @notice Snapshot of the chain state before the tasks transaction is executed.
    uint256 private _preExecutionSnapshot;

    /// @notice flag to determine if the task is being simulated
    uint256 private _buildStarted;

    /// ==================================================
    /// ============== EntryPoint Functions ==============
    /// ==================================================

    /// @notice Simulate a task in isolation that has nested safe architecture with a child safe at depth 2, a child safe at depth 1, and a root safe.
    function simulate(string memory taskConfigFilePath, address childSafeDepth2, address childSafeDepth1) public {
        require(
            childSafeDepth1 != address(0) && childSafeDepth2 != address(0),
            "MultisigTask: Both child safes must be provided."
        );
        simulate(taskConfigFilePath, Solarray.addresses(childSafeDepth2, childSafeDepth1));
    }

    /// @notice Simulate a task in isolation that has nested safe architecture with a child safe at depth 1 and a root safe.
    function simulate(string memory taskConfigFilePath, address childSafeDepth1) public {
        require(childSafeDepth1 != address(0), "MultisigTask: Child safe must be provided.");
        simulate(taskConfigFilePath, Solarray.addresses(childSafeDepth1));
    }

    /// @notice Simulate a task in isolation that only has a root safe and no nested safes.
    function simulate(string memory taskConfigFilePath) public {
        simulate(taskConfigFilePath, new address[](0));
    }

    /// @notice Simulates the nested safe transaction of the task.
    /// This works by printing the 'data to sign' for the nested safe which is then passed to the eip712sign binary for signing.
    /// Returns dataToSign for ALL sibling child safes (not just the one being simulated).
    function simulate(string memory taskConfigFilePath, address[] memory _childSafes)
        public
        returns (VmSafe.AccountAccess[] memory, Action[] memory, bytes[] memory, address)
    {
        return _runTask(taskConfigFilePath, "", _childSafes, true);
    }

    /// @notice Executes the root safe transaction of the task with the given configuration file path and signatures.
    function execute(string memory taskConfigFilePath, bytes memory signatures, address[] memory _childSafes)
        public
        returns (VmSafe.AccountAccess[] memory)
    {
        (VmSafe.AccountAccess[] memory accountAccesses,,,) =
            _runTask(taskConfigFilePath, signatures, _childSafes, false);
        return accountAccesses;
    }

    /// @notice Approves the the root safe transaction from a nested safe.
    function approve(string memory taskConfigFilePath, address[] memory _childSafes, bytes memory signatures) public {
        (TaskPayload memory payload,) = _taskSetup(taskConfigFilePath, _childSafes);
        // TODO: blmalone add test for this.
        require(payload.safes.length > 1, "MultisigTask: approve call must have at least 1 child safe.");
        require(!isLaneTask(), "MultisigTask: lane tasks are approved with signatures only");
        uint256 childSafeIndex = 0;
        executeTaskStep(signatures, payload, childSafeIndex);
        address approvalSafe = payload.safes[childSafeIndex];
        console.log(
            "--------- Successfully %s Child Multisig %s Approval ---------",
            _isBroadcastContext() ? "Broadcasted" : "Simulated",
            approvalSafe
        );
    }

    /// @notice Executes a task for a given safe. The 'executionSafeIdx' is the index of the safe in the payload.safes array.
    function executeTaskStep(bytes memory signatures, TaskPayload memory payload, uint256 executionSafeIdx)
        public
        returns (VmSafe.AccountAccess[] memory, bytes32 txHash_)
    {
        if (isLaneTask()) return _executeLaneTask(signatures, payload);

        SafeData memory safeData = Utils.getSafeData(payload, executionSafeIdx);
        txHash_ = getHash(safeData.callData, safeData.safe, 0, safeData.nonce, payload.safes);

        // If we are simulating, we need to approve the hash from each owner.
        // Otherwise, we are executing the task and all approvals are already done.
        // No signatures means we are simulating.
        if (signatures.length == 0) {
            address[] memory owners = IGnosisSafe(safeData.safe).getOwners();
            for (uint256 i = 0; i < owners.length; i++) {
                vm.prank(owners[i]);
                IGnosisSafe(safeData.safe).approveHash(txHash_);
                // Manually increment the nonce for each owner. If we executed the approveHash function from the owner directly (contract or EOA),
                // the nonce would be incremented by 1 and we wouldn't have to do this manually.
                _incrementOwnerNonce(owners[i]);
            }
            signatures = _prepareSignatures(safeData.safe, txHash_);
        } else {
            // If signatures are attached, this means EOA's have signed, so we order the signatures.
            signatures = Signatures.sortUniqueSignatures(
                safeData.safe, signatures, txHash_, IGnosisSafe(safeData.safe).getThreshold(), signatures.length
            );
        }

        address safeMulticallTarget;
        if (executionSafeIdx == payload.safes.length - 1) {
            safeMulticallTarget = _getMulticallAddress(safeData.safe, payload.safes);
        } else {
            safeMulticallTarget = MULTICALL3_ADDRESS; // For any non-root safe, we use the multicall3 address.
        }

        bytes32 recomputedHash = IGnosisSafe(safeData.safe).getTransactionHash(
            safeMulticallTarget,
            0,
            safeData.callData,
            Enum.Operation.DelegateCall,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            safeData.nonce
        );

        require(recomputedHash == txHash_, "MultisigTask: hash mismatch");

        // Snapshot state before executing the transaction. After validation, we revert to this snapshot.
        _preExecutionSnapshot = vm.snapshotState();
        vm.startStateDiffRecording();

        _execTransaction(
            safeData.safe, safeMulticallTarget, 0, safeData.callData, Enum.Operation.DelegateCall, signatures
        );

        return (vm.stopAndReturnStateDiff(), txHash_);
    }

    /// ==================================================
    /// ============== Public Misc Functions =============
    /// ==================================================

    /// @notice Returns true if the task runs in a lane (config key `lane`) instead of with the nonces of the safes.
    function isLaneTask() public view returns (bool) {
        return _validUntil != 0;
    }

    /// @notice Returns the allowed storage accesses.
    function getAllowedStorageAccess() public view returns (address[] memory) {
        return _allowedStorageAccesses.values();
    }

    /// @notice Get task actions. Splits the actions into targets, values, and arguments.
    function processTaskActions(Action[] memory actions)
        public
        pure
        returns (address[] memory targets, uint256[] memory values, bytes[] memory arguments)
    {
        uint256 actionsLength = actions.length;
        require(actionsLength > 0, "No actions found");

        targets = new address[](actionsLength);
        values = new uint256[](actionsLength);
        arguments = new bytes[](actionsLength);

        for (uint256 i; i < actionsLength; i++) {
            require(actions[i].target != address(0), "Invalid target for task");
            // if there are no args and no eth, the action is not valid
            require(
                (actions[i].arguments.length == 0 && actions[i].value > 0) || actions[i].arguments.length > 0,
                "Invalid arguments for task"
            );
            targets[i] = actions[i].target;
            arguments[i] = actions[i].arguments;
            values[i] = actions[i].value;
        }
    }

    /// @notice Build the task actions for all l2chains in the task.
    /// Contract calls must be performed in plain solidity.
    function build(address rootSafe) public returns (Action[] memory actions) {
        require(rootSafe != address(0), "Must set address registry for multisig address to be set");
        require(_buildStarted == uint256(0), "Build already started");

        _buildStarted = 1;

        _startBuild(rootSafe);
        _build(rootSafe);
        actions = _endBuild(rootSafe);

        _buildStarted = 0;

        return actions;
    }

    /// @notice Validate actions inclusion. Default implementation checks for duplicate actions.
    function validateAction(address target, uint256 value, bytes memory data, Action[] memory actions) public pure {
        uint256 actionsLength = actions.length;
        for (uint256 i = 0; i < actionsLength; i++) {
            // Check if the target, arguments and value matches with other existing actions.
            bool isDuplicateTarget = actions[i].target == target;
            bool isDuplicateArguments = keccak256(actions[i].arguments) == keccak256(data);
            bool isDuplicateValue = actions[i].value == value;

            require(!(isDuplicateTarget && isDuplicateArguments && isDuplicateValue), "Duplicated action found");
        }
    }

    /// @notice Get the hash for this safe transaction.
    function getHash(
        bytes memory callData,
        address safe,
        uint256 value,
        uint256 originalNonce,
        address[] memory allSafes
    ) public view returns (bytes32) {
        return keccak256(_getDataToSign(callData, safe, value, originalNonce, allSafes));
    }

    /// @notice Get the safe address string from the config file. If the string is not found, use the value from the template.
    function loadSafeAddressString(MultisigTask task, string memory taskConfigFilePath)
        public
        view
        returns (string memory)
    {
        string memory file = vm.readFile(taskConfigFilePath);
        try vm.parseTomlString(file, ".safeAddressString") returns (string memory _safeAddressString) {
            console.log(
                vm.toUppercase("[INFO]").green().bold(),
                "Safe address string found in config file, this takes precedence over the template value:",
                _safeAddressString
            );
            return _safeAddressString;
        } catch (bytes memory) {
            return task.safeAddressString();
        }
    }

    /// @notice Execute post-task checks. e.g. read state variables of the deployed contracts to make
    /// sure they are deployed and initialized correctly, or read states that are expected to have changed during the simulate step.
    function validate(
        VmSafe.AccountAccess[] memory accountAccesses,
        Action[] memory actions,
        TaskPayload memory payload
    ) public virtual {
        uint256 rootSafeIndex = payload.safes.length - 1;
        address rootSafe = payload.safes[rootSafeIndex];
        uint256 originalRootSafeNonce = payload.originalNonces[rootSafeIndex];
        address[] memory accountsWithWrites = accountAccesses.getUniqueWrites(false);
        // By default, we allow storage accesses to newly created contracts.
        address[] memory newContracts = accountAccesses.getNewContracts();

        for (uint256 i; i < accountsWithWrites.length; i++) {
            address addr = accountsWithWrites[i];
            require(
                _allowedStorageAccesses.contains(addr) || Utils.contains(newContracts, addr),
                string(
                    abi.encodePacked(
                        "MultisigTask: address ",
                        MultisigTaskPrinter.getAddressLabel(addr),
                        " not in allowed storage accesses"
                    )
                )
            );
        }

        if (isLaneTask()) {
            require(
                accountAccesses.getStateDiffFor(rootSafe, false).length == 0,
                "MultisigTask: lane tasks can't change the root safe"
            );
        } else {
            require(IGnosisSafe(rootSafe).nonce() == originalRootSafeNonce + 1, "MultisigTask: nonce not incremented");
        }

        _validate(accountAccesses, actions, rootSafe);

        _checkStateDiff(accountAccesses);
    }

    /// @notice Get the build started flag. Useful for finding slot number of state variable using StdStorage.
    function getBuildStarted() public view returns (uint256) {
        return _buildStarted;
    }

    /// @notice Get the pre-execution snapshot. Useful for finding slot number of state variable using StdStorage.
    function getPreExecutionSnapshot() public view returns (uint256) {
        return _preExecutionSnapshot;
    }

    /// @notice This function builds a series of nested transactions where each safe in the chain
    /// must approve the transaction of the next safe, creating a left-to-right execution
    /// dependency. The rightmost safe executes the actual actions, while all preceding
    /// safes generate approval transactions for their successor.
    /// Vendored from: https://github.com/base/contracts/blob/ea4a921ba601b1c385a363777d6fc52b7392327b/script/universal/MultisigScript.sol#L335-L358
    function transactionDatas(Action[] memory _actions, address[] memory _allSafes, uint256[] memory _originalNonces)
        public
        view
        returns (bytes[] memory calldatas_)
    {
        // The very last call is the actual (aggregated) call to execute
        calldatas_ = new bytes[](_allSafes.length);
        calldatas_[calldatas_.length - 1] = _getMulticall3Calldata(_actions);

        // The first n-1 calls are the nested approval calls
        for (uint256 i = _allSafes.length - 1; i > 0; i--) {
            address targetSafe = _allSafes[i];
            bytes memory callToApprove = calldatas_[i];

            calldatas_[i - 1] = _generateApproveCalldata(targetSafe, callToApprove, 0, _originalNonces[i], _allSafes);
        }
    }

    /// ==================================================
    /// =============== Internal Functions ===============
    /// ==================================================

    /// @notice Get the calldata to be executed by the root safe.
    function _getMulticall3Calldata(Action[] memory actions) internal view virtual returns (bytes memory data) {
        (address[] memory targets, uint256[] memory values, bytes[] memory arguments) = processTaskActions(actions);
        IMulticall3.Call3Value[] memory calls = new IMulticall3.Call3Value[](targets.length);

        for (uint256 i; i < calls.length; i++) {
            require(targets[i] != address(0), "Invalid target for multisig");
            calls[i] = IMulticall3.Call3Value({
                target: targets[i],
                allowFailure: false,
                value: values[i],
                callData: arguments[i]
            });
        }

        data = abi.encodeCall(IMulticall3.aggregate3Value, (calls));
    }

    /// @notice Validate that the payload is valid.
    function _validatePayload(TaskPayload memory payload) internal view {
        // All arrays must be the same length.
        require(payload.calldatas.length == payload.safes.length, "MultisigTask: datas and safes length mismatch");
        require(
            payload.calldatas.length == payload.originalNonces.length, "MultisigTask: datas and nonces length mismatch"
        );
        require(payload.calldatas.length > 0, "MultisigTask: no calldatas provided");
        Utils.validateSafesOrder(payload.safes);

        // For nested calls, validate that each predecessor contains the hash of its successor.
        // In a lane there is no approveHash call: the child safe signs the root safe's data itself.
        if (payload.calldatas.length > 1 && !isLaneTask()) {
            for (uint256 i = 0; i < payload.calldatas.length - 1; i++) {
                bytes memory predecessorCalldata = payload.calldatas[i];
                bytes memory successorCalldata = payload.calldatas[i + 1];
                address successorSafe = payload.safes[i + 1];
                uint256 successorNonce = payload.originalNonces[i + 1];

                bytes32 hashFromPredecessor = GnosisSafeHashes.decodeMulticallApproveHash(predecessorCalldata);
                bytes32 expectedSuccessorHash =
                    getHash(successorCalldata, successorSafe, 0, successorNonce, payload.safes);
                require(
                    hashFromPredecessor == expectedSuccessorHash,
                    "MultisigTask: predecessor hash does not match successor hash"
                );
            }
        }
    }

    /// @notice Prank as the multisig. Override to prank with delegatecall flag set to true in case of OPCM tasks.
    function _prankMultisig(address rootSafe) internal virtual {
        vm.startPrank(rootSafe);
    }

    /// @notice Helper function to prepare the signatures to be executed.
    function _prepareSignatures(address _safe, bytes32 hash) internal view returns (bytes memory) {
        // prepend the prevalidated signatures to the signatures
        address[] memory approvers = Signatures.getApprovers(_safe, hash);
        return Signatures.genPrevalidatedSignatures(approvers);
    }

    /// @notice Returns true if the given account access should be recorded as an action. This function is used to filter out
    /// actions that we defined in the `_build` function of our template. The actions selected by this function will get executed
    /// by the relevant Multicall3 contract (e.g. `Multicall3` or `Multicall3DelegateCall`).
    function _isValidAction(VmSafe.AccountAccess memory access, uint256 topLevelDepth, address rootSafe)
        internal
        view
        returns (bool)
    {
        bool accountNotRegistryOrVm =
            (access.account != AddressRegistry.unwrap(addrRegistry) && access.account != address(vm));
        bool accessorNotRegistry = access.accessor != AddressRegistry.unwrap(addrRegistry);
        bool isCall = (access.kind == VmSafe.AccountAccessKind.Call && access.depth == topLevelDepth);
        bool isTopLevelDelegateCall =
            (access.kind == VmSafe.AccountAccessKind.DelegateCall && access.depth == topLevelDepth);
        bool accessorIsRootSafe = (access.accessor == rootSafe);
        return accountNotRegistryOrVm && accessorNotRegistry && (isCall || isTopLevelDelegateCall) && accessorIsRootSafe;
    }

    /// @notice This function performs basic checks on the state diff.
    /// It checks that all touched accounts have code, that the balances are unchanged if not expected, and that no self-destructs occurred.
    function _checkStateDiff(VmSafe.AccountAccess[] memory accountAccesses) internal view {
        require(accountAccesses.length > 0, "No account accesses");
        address[] memory allowedAccesses = getAllowedStorageAccess();
        address[] memory newContracts = accountAccesses.getNewContracts();
        address[] memory codeExceptions = _getCodeExceptions();
        for (uint256 i; i < accountAccesses.length; i++) {
            VmSafe.AccountAccess memory accountAccess = accountAccesses[i];
            // All touched accounts should have code, with the exception of precompiles.
            bool isPrecompile = accountAccess.account >= address(0x1) && accountAccess.account <= address(0xa);
            if (!isPrecompile) {
                // HACK: Allow OPCM Migrate usage of loadOrDeployProxy(address(0), bytes4(0), ...)
                // Where loadOrDeployProxy makes a staticcall to the zero address
                if (
                    !(
                        accountAccess.account == address(0) && accountAccess.data.length == 4
                            && bytes4(accountAccess.data) == bytes4(0)
                            && accountAccess.kind == VmSafe.AccountAccessKind.StaticCall
                    )
                ) {
                    require(
                        accountAccess.account.code.length != 0,
                        string.concat("Account has no code: ", vm.toString(accountAccess.account))
                    );
                }
            }

            if (!_allowedBalanceChanges.contains(accountAccess.account)) {
                // Skip balance change checks for newly deployed contracts.
                // Ensure that existing contracts, that haven't been allow listed, do not contain a value transfer.
                if (!Utils.contains(newContracts, accountAccess.account)) {
                    require(
                        !accountAccess.containsValueTransfer(),
                        string.concat("Unexpected balance change: ", vm.toString(accountAccess.account))
                    );
                }
            }

            require(
                accountAccess.kind != VmSafe.AccountAccessKind.SelfDestruct,
                string.concat("Self-destructed account: ", vm.toString(accountAccess.account))
            );
            for (uint256 j; j < accountAccess.storageAccesses.length; j++) {
                VmSafe.StorageAccess memory storageAccess = accountAccess.storageAccesses[j];
                if (!storageAccess.isWrite) continue; // Skip SLOADs.
                uint256 value = uint256(storageAccess.newValue);
                address account = storageAccess.account;
                // Skip the code check for slots explicitly whitelisted via the task's
                // `[storageCodeExceptions]` config (e.g. packed slots whose low 160 bits
                // are not an independent address).
                if (!_storageCodeExceptions[account][storageAccess.slot]) {
                    if (Utils.isLikelyAddressThatShouldHaveCode(value, codeExceptions)) {
                        // Log account, slot, and value if there is no code.
                        // forgefmt: disable-start
                        string memory err = string.concat("Likely address in storage has no code\n", "  account: ", vm.toString(account), "\n  slot:    ", vm.toString(storageAccess.slot), "\n  value:   ", vm.toString(bytes32(value)));
                        // forgefmt: disable-end
                        require(address(uint160(value)).code.length != 0, err);
                    } else {
                        // Log account, slot, and value if there is code.
                        // forgefmt: disable-start
                        string memory err = string.concat("Likely address in storage has unexpected code\n", "  account: ", vm.toString(account), "\n  slot:    ", vm.toString(storageAccess.slot), "\n  value:   ", vm.toString(bytes32(value)));
                        // forgefmt: disable-end
                        require(address(uint160(value)).code.length == 0, err);
                    }
                }
                require(account.code.length != 0, string.concat("Storage account has no code: ", vm.toString(account)));
                require(!storageAccess.reverted, string.concat("Storage access reverted: ", vm.toString(account)));
                bool allowed;
                for (uint256 k; k < allowedAccesses.length; k++) {
                    allowed = allowed || (account == allowedAccesses[k]) || Utils.contains(newContracts, account);
                }
                require(allowed, string.concat("Unallowed Storage access: ", vm.toString(account)));
            }
        }
    }

    /// @notice Helper function that returns whether or not the current context is a broadcast context.
    function _isBroadcastContext() internal view returns (bool) {
        return vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) || vm.isContext(VmSafe.ForgeContext.ScriptResume);
    }

    /// @notice Executes a transaction to the target multisig.
    function _execTransaction(
        address multisig,
        address target,
        uint256 value,
        bytes memory data,
        Enum.Operation operationType,
        bytes memory signatures
    ) internal {
        if (_isBroadcastContext()) {
            vm.broadcast();
        }

        bytes memory callData = abi.encodeWithSelector(
            IGnosisSafe.execTransaction.selector,
            target,
            value,
            data,
            operationType,
            0,
            0,
            0,
            address(0),
            payable(address(0)),
            signatures
        );

        // Use the TENDERLY_GAS environment variable to set a specific gas limit, if provided.
        // Otherwise, default to the remaining gas. This helps surface out-of-gas errors earlier,
        // before they would show up in Tenderly's simulation results.
        uint256 gas = vm.envOr("TENDERLY_GAS", gasleft());
        MultisigTaskPrinter.printGasForExecTransaction(gas);

        (bool success, bytes memory returnData) = multisig.call{gas: gas}(callData);

        // Check that the transaction did not exceed the maximum gas limit.
        // We must check gas consumed BEFORE refunds, because the EVM requires enough gas upfront,
        // therefore we check gasTotalUsed + gasRefunded.
        // Note: gasRefunded is int64 and can legitimately be negative. It is the per-call EIP-3529
        // refund delta, not the tx-level counter (which floors at 0), so a call frame whose SSTORE
        // refund removals outweigh its grants reports a negative value. See
        // https://github.com/paradigmxyz/revm-inspectors/issues/267. We therefore clamp it to 0 for
        // the gas-cap accounting below rather than treating a negative value as an error.
        VmSafe.Gas memory gasInfo = vm.lastCallGas();
        uint256 gasRefunded = gasInfo.gasRefunded > 0 ? uint256(uint64(gasInfo.gasRefunded)) : 0;
        uint256 gasConsumedBeforeRefund = uint256(gasInfo.gasTotalUsed) + gasRefunded;
        if (gasConsumedBeforeRefund > MAX_GAS_LIMIT) {
            console.log("Gas consumed before refund:", gasConsumedBeforeRefund);
            console.log("Gas refunded:", gasRefunded);
            console.log("Gas final used:", gasInfo.gasTotalUsed);
            console.log("Gas limit:", MAX_GAS_LIMIT);
            console.log("Fusaka EIP-7825 cap: 16,777,216 gas");
            revert("MultisigTask: transaction exceeds 15M gas limit");
        }

        if (!success) {
            MultisigTaskPrinter.printErrorExecutingMultisigTransaction(returnData);
            revert("MultisigTask: execute failed");
        }
    }

    /// @notice Executes the root safe's operation through the EntryPoint. The child safes send no transaction:
    /// their owners' signatures are in the operation.
    function _executeLaneTask(bytes memory signatures, TaskPayload memory payload)
        private
        returns (VmSafe.AccountAccess[] memory accountAccesses_, bytes32 txHash_)
    {
        SafeData memory root = Utils.getSafeData(payload, payload.safes.length - 1);
        bytes memory dataToSign = _getDataToSign(root.callData, root.safe, 0, root.nonce, payload.safes);
        txHash_ = keccak256(dataToSign);

        // No signatures means we are simulating.
        if (signatures.length == 0) {
            address[] memory owners = IGnosisSafe(root.safe).getOwners();
            for (uint256 i = 0; i < owners.length; i++) {
                vm.prank(owners[i]);
                IGnosisSafe(root.safe).approveHash(txHash_);
            }
            signatures = _prepareSignatures(root.safe, txHash_);
        } else if (isNestedSafe(root.safe)) {
            signatures = SafeOperation.packContractSignatures(root.safe, dataToSign, signatures);
        } else {
            signatures = SafeOperation.selectSignatures(root.safe, txHash_, signatures);
        }
        PackedUserOperation[] memory ops = _buildLaneOperation(root, payload.safes, signatures);

        // Snapshot state before executing the transaction. After validation, we revert to this snapshot.
        _preExecutionSnapshot = vm.snapshotState();
        vm.startStateDiffRecording();
        vm.recordLogs();
        if (_isBroadcastContext()) {
            vm.broadcast();
        }
        // The fees are zero, but the EntryPoint still needs a beneficiary that accepts ETH.
        SafeOperation.ENTRY_POINT.handleOps{gas: SafeOperation.TRANSACTION_GAS_LIMIT}(ops, payable(root.safe));
        accountAccesses_ = vm.stopAndReturnStateDiff();

        // The EntryPoint doesn't revert when the operation fails, it only reports it in an event.
        require(SafeOperation.isSuccessful(vm.getRecordedLogs()), "MultisigTask: execute failed");
    }

    /// @notice Builds the operation of the root safe, with the given signatures.
    function _buildLaneOperation(SafeData memory root, address[] memory allSafes, bytes memory signatures)
        private
        view
        returns (PackedUserOperation[] memory)
    {
        address target = _getMulticallAddress(root.safe, allSafes);
        return SafeOperation.build(root.safe, target, root.callData, root.nonce, _validAfter, _validUntil, signatures);
    }

    /// @notice To show the full transaction trace in Tenderly, we build custom calldata
    /// that shows both the child multisig approving the hash, as well as the root safe
    /// executing the task. This is only used when simulating a nested multisig and a nested-nested multisig.
    function _getNestedSimulationMulticall3Calldata(address[] memory allSafes, bytes[] memory allCalldatas)
        internal
        view
        returns (bytes memory data)
    {
        uint256 numSafes = allSafes.length;
        require(numSafes >= 2, "MultisigTask: at least two safes expected for nested simulation");

        IMulticall3.Call3Value[] memory calls = new IMulticall3.Call3Value[](numSafes);

        // Non-root safes approve successors (all safes except the root).
        for (uint256 i = 0; i < numSafes - 1; i++) {
            address currentSafe = allSafes[i];
            bytes memory currentCalldata = allCalldatas[i];
            bytes memory approveExec = GnosisSafeHashes.encodeExecTransactionCalldata(
                currentSafe,
                currentCalldata,
                Signatures.genPrevalidatedSignature(MULTICALL3_ADDRESS),
                MULTICALL3_ADDRESS
            );
            calls[i] =
                IMulticall3.Call3Value({target: currentSafe, allowFailure: false, value: 0, callData: approveExec});
        }

        // Root safe executes final aggregated actions with immediate child's prevalidated signature
        address rootSafe = allSafes[numSafes - 1];
        bytes memory rootSafeCalldata = allCalldatas[numSafes - 1];
        address immediateChild = allSafes[numSafes - 2];
        bytes memory rootExec = GnosisSafeHashes.encodeExecTransactionCalldata(
            rootSafe,
            rootSafeCalldata,
            Signatures.genPrevalidatedSignature(immediateChild),
            _getMulticallAddress(rootSafe, allSafes)
        );
        calls[numSafes - 1] =
            IMulticall3.Call3Value({target: rootSafe, allowFailure: false, value: 0, callData: rootExec});

        return abi.encodeCall(IMulticall3.aggregate3Value, (calls));
    }

    /// @notice Runs the task with the given configuration file path.
    function _runTask(
        string memory _taskConfigFilePath,
        bytes memory _signatures,
        address[] memory _childSafes,
        bool _isSimulate
    ) internal returns (VmSafe.AccountAccess[] memory, Action[] memory, bytes[] memory dataToSign_, address rootSafe) {
        (TaskPayload memory payload, Action[] memory actions) = _taskSetup(_taskConfigFilePath, _childSafes);
        uint256 rootSafeIndex = payload.safes.length - 1;
        rootSafe = payload.safes[rootSafeIndex];
        require(
            _isSimulate || _signatures.length > 0 || !isLaneTask(),
            "MultisigTask: lane tasks need signatures to execute"
        );
        (VmSafe.AccountAccess[] memory accountAccesses, bytes32 txHash) =
            executeTaskStep(_signatures, payload, rootSafeIndex);

        validate(accountAccesses, actions, payload);
        dataToSign_ = print(accountAccesses, _isSimulate, txHash, payload);

        // Sanity check that the root safe is a nested safe.
        if (payload.safes.length > 1) {
            require(isNestedSafe(rootSafe), "MultisigTask: multisig must be a nested safe.");
        }

        return (accountAccesses, actions, dataToSign_, rootSafe);
    }

    /// @notice Using the tasks config.toml file, this function configures the task.
    function _taskSetup(string memory _taskConfigFilePath, address[] memory _childSafes)
        internal
        returns (TaskPayload memory payload_, Action[] memory actions_)
    {
        require(_preExecutionSnapshot == 0, "MultisigTask: already initialized");
        templateConfig.safeAddressString = loadSafeAddressString(MultisigTask(address(this)), _taskConfigFilePath);
        IGnosisSafe _root;
        (addrRegistry, _root, multicallTarget) = _configureTask(_taskConfigFilePath);

        // Appends the root safe. The earlier a safe address appears in the array, the deeper its level of nesting.
        address[] memory allSafes = Solarray.extend(_childSafes, Solarray.addresses(address(_root)));

        // Overrides only matter for simulation and signing. It's important this happens before '_templateSetup' so that
        // template developers can assert that the state overrides are applied correctly.
        uint256[] memory allOriginalNonces = _overrideState(_taskConfigFilePath, allSafes);
        _templateSetup(_taskConfigFilePath, address(_root)); // May set variables used in '_taskStorageWrites'.

        templateConfig.allowedStorageKeys = _taskStorageWrites();
        templateConfig.allowedStorageKeys.push(templateConfig.safeAddressString);
        templateConfig.allowedBalanceChanges = _taskBalanceChanges();

        _setAllowedStorageAccesses();
        _setAllowedBalanceChanges();

        vm.label(AddressRegistry.unwrap(addrRegistry), "AddrRegistry");
        vm.label(address(this), "MultisigTask");

        actions_ = build(address(_root));
        bytes[] memory allCalldatas = transactionDatas(actions_, allSafes, allOriginalNonces);
        payload_ = TaskPayload({safes: allSafes, calldatas: allCalldatas, originalNonces: allOriginalNonces});
        _validatePayload(payload_);
    }

    /// @notice Get the multicall address for the given safe. Override to return required multicall address.
    function _getMulticallAddress(address safe, address[] memory) internal view virtual returns (address) {
        require(safe != address(0), "Safe address cannot be zero address");
        return multicallTarget;
    }

    /// @notice Returns the EIP-712 data whose hash the owners of the given safe sign.
    function _getDataToSign(
        bytes memory callData,
        address safe,
        uint256 value,
        uint256 originalNonce,
        address[] memory allSafes
    ) internal view returns (bytes memory) {
        if (!isLaneTask()) {
            address multicallAddress = _getMulticallAddress(safe, allSafes);
            return GnosisSafeHashes.getEncodedTransactionData(safe, callData, value, originalNonce, multicallAddress);
        }
        if (safe != allSafes[allSafes.length - 1]) {
            // `callData` is the data of the root safe, which a child safe signs as a message.
            return SafeOperation.MODULE.encodeMessageDataForSafe(safe, callData);
        }
        PackedUserOperation[] memory ops = _buildLaneOperation(SafeData(safe, callData, originalNonce), allSafes, "");
        return SafeOperation.encode(ops[0], _validAfter, _validUntil);
    }

    /// @notice Creates calldata for a safe to pre-approve a transaction that will be
    /// executed by a safe higher in the hierarchy chain.
    function _generateApproveCalldata(
        address _safe,
        bytes memory _data,
        uint256 _value,
        uint256 _originalNonce,
        address[] memory allSafes
    ) internal view returns (bytes memory) {
        // In a lane, the child safe signs the data of its parent instead of approving its hash onchain.
        if (isLaneTask()) return _getDataToSign(_data, _safe, _value, _originalNonce, allSafes);
        bytes32 hash = getHash(_data, _safe, _value, _originalNonce, allSafes);
        return _generateApproveHashCalldata(_safe, hash, _value);
    }

    /// @notice Creates multicall3 calldata for a safe to approve a given hash.
    /// @param _safe The safe that will execute the approveHash call.
    /// @param _hash The hash to approve.
    /// @param _value The ETH value to send with the approval.
    function _generateApproveHashCalldata(address _safe, bytes32 _hash, uint256 _value)
        internal
        pure
        returns (bytes memory)
    {
        IMulticall3.Call3Value[] memory approvalCall = new IMulticall3.Call3Value[](1);
        approvalCall[0] = IMulticall3.Call3Value({
            target: _safe,
            allowFailure: false,
            value: _value,
            callData: abi.encodeCall(IGnosisSafe(_safe).approveHash, (_hash))
        });
        return abi.encodeCall(IMulticall3.aggregate3Value, (approvalCall));
    }

    /// ==================================================
    /// =============== Private Functions ================
    /// ==================================================

    /// @notice Increments the nonce of the given owner.
    /// If the owner is a contract, we need to increment the nonce manually.
    /// This is in lieu of executing approveHash from the owner contract.
    function _incrementOwnerNonce(address owner) private {
        if (address(owner).code.length > 0) {
            uint256 currentOwnerNonce = IGnosisSafe(owner).nonce();
            vm.store(owner, bytes32(uint256(0x5)), bytes32(uint256(currentOwnerNonce + 1)));
        } else {
            uint256 currentOwnerNonce = vm.getNonce(owner);
            vm.setNonce(owner, uint64(currentOwnerNonce + 1));
        }
    }

    /// @notice to be used by the build function to capture the state changes applied by a given task.
    /// These state changes will inform whether or not the task will be executed onchain.
    function _startBuild(address rootSafe) private {
        _prankMultisig(rootSafe);

        _preExecutionSnapshot = vm.snapshotState();

        vm.startStateDiffRecording();
    }

    /// @notice To be used at the end of the build function to snapshot the actions performed by the task and revert these changes
    /// then, stop the prank and record the state diffs and actions that were taken by the task.
    function _endBuild(address rootSafe) private returns (Action[] memory) {
        VmSafe.AccountAccess[] memory accesses = vm.stopAndReturnStateDiff();
        vm.stopPrank();

        // Roll back state changes.
        require(
            vm.revertToState(_preExecutionSnapshot),
            "MultisigTask: failed to revert back to snapshot, unsafe state to run task"
        );
        require(accesses.length > 0, "MultisigTask: no account accesses found");

        // Determine the minimum call depth to isolate top-level calls only.
        // This ensures subcalls are excluded when counting actions.
        // Since account accesses are ordered by call execution (in Foundry),
        // the first entry always corresponds to a top-level call.
        uint256 topLevelDepth = accesses[0].depth;

        // Process valid actions
        Action[] memory tempActions = new Action[](accesses.length); // Pre-allocate max size
        uint256 validCount = 0;

        for (uint256 i = 0; i < accesses.length; i++) {
            if (_isValidAction(accesses[i], topLevelDepth, rootSafe)) {
                // Ensure action uniqueness.
                validateAction(accesses[i].account, accesses[i].value, accesses[i].data, tempActions);

                (string memory opStr, Enum.Operation op) = GnosisSafeHashes.getOperationDetails(accesses[i].kind);

                tempActions[validCount] = Action({
                    value: accesses[i].value,
                    target: accesses[i].account,
                    arguments: accesses[i].data,
                    operation: op,
                    description: string(
                        abi.encodePacked(
                            opStr,
                            " ",
                            MultisigTaskPrinter.getAddressLabel(accesses[i].account),
                            " with ",
                            vm.toString(accesses[i].value),
                            " eth and ",
                            vm.toString(accesses[i].data),
                            " data."
                        )
                    )
                });
                validCount++;
            }
        }

        Action[] memory validActions = new Action[](validCount);
        for (uint256 i = 0; i < validCount; i++) {
            validActions[i] = tempActions[i];
        }

        return validActions;
    }

    /// @notice Applies user-defined state overrides to the current state and stores the original nonces before simulation.
    function _overrideState(string memory _taskConfigFilePath, address[] memory _allSafes)
        private
        returns (uint256[] memory allOriginalNonces_)
    {
        _setStateOverridesFromConfig(_taskConfigFilePath); // Sets global '_stateOverrides' variable.
        _setStorageCodeExceptionsFromConfig(_taskConfigFilePath); // Sets '_storageCodeExceptions' mapping.
        allOriginalNonces_ = new uint256[](_allSafes.length);
        for (uint256 i = 0; i < _allSafes.length; i++) {
            allOriginalNonces_[i] = _getNonceOrOverride(_allSafes[i], _taskConfigFilePath);

            address[] memory owners = IGnosisSafe(_allSafes[i]).getOwners();
            for (uint256 j = 0; j < owners.length; j++) {
                if (owners[j].code.length > 0) _getNonceOrOverride(owners[j], _taskConfigFilePath); // Nonce safety checks performed for each owner that is a safe.
            }
        }
        string memory toml = vm.readFile(_taskConfigFilePath);
        if (toml.keyExists(".lane")) {
            allOriginalNonces_[_allSafes.length - 1] = _setUpLane(toml, _allSafes[_allSafes.length - 1]);
        }
        // We must do this after setting the nonces above. It allows us to make sure we're reading the correct network state when setting the nonces.
        _applyStateOverrides(); // Applies '_stateOverrides' to the current state.
    }

    /// @notice Reads the lane of the task from its config and returns the nonce of its operation. Config keys:
    ///   lane = "u19-ink"         # Tasks with different lanes can be executed in any order.
    ///   validUntil = 1798761600  # The task can't be executed after this time. Normally 21 days after it is ready to sign.
    ///   validAfter = 1796083200  # Optional: nor before this time.
    ///   sequence = 1             # Optional: place in the lane, from 0. For tasks that run after another, like a rollback.
    function _setUpLane(string memory toml, address rootSafe) private returns (uint256 nonce_) {
        require(
            IGnosisSafe(rootSafe).isModuleEnabled(address(SafeOperation.MODULE)),
            "MultisigTask: the root safe has no 4337 module"
        );
        address[] memory owners = IGnosisSafe(rootSafe).getOwners();
        for (uint256 i = 0; i < owners.length; i++) {
            if (owners[i].code.length == 0) continue;
            require(!isNestedSafe(owners[i]), "MultisigTask: lanes don't support nested-nested safes");
            // Contract signatures don't call the guard, so a LivenessGuard would count its owners as inactive.
            bytes32 guardSlot = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;
            require(vm.load(owners[i], guardSlot) == bytes32(0), "MultisigTask: a child safe has a guard");
        }

        _validAfter = uint48(toml.readUintOr(".validAfter", 0));
        _validUntil = uint48(toml.readUint(".validUntil"));
        // The upper limit catches mistakes, such as a time in milliseconds.
        require(
            _validUntil > block.timestamp && _validUntil <= block.timestamp + 365 days,
            "MultisigTask: validUntil must be within the next year"
        );
        if (_validAfter > block.timestamp) vm.warp(_validAfter);

        uint192 key = uint192(uint256(keccak256(bytes(toml.readString(".lane")))));
        uint64 sequence = uint64(toml.readUintOr(".sequence", 0));
        nonce_ = uint256(key) << 64 | sequence;
        uint256 currentNonce = SafeOperation.ENTRY_POINT.getNonce(rootSafe, key);
        require(currentNonce <= nonce_, "MultisigTask: the place in the lane was already used");
        if (currentNonce < nonce_) {
            // Simulate as if the previous tasks of the lane were executed.
            bytes32 safeSlot = keccak256(abi.encode(rootSafe, SafeOperation.NONCE_SEQUENCE_SLOT));
            bytes32 sequenceSlot = keccak256(abi.encode(key, safeSlot));
            _addStateOverride(address(SafeOperation.ENTRY_POINT), sequenceSlot, bytes32(uint256(sequence)));
        }
        _allowedStorageAccesses.add(address(SafeOperation.ENTRY_POINT));
    }

    /// @notice Read storage code exceptions from a TOML config file.
    /// Format (slots are exempted from the `isLikelyAddressThatShouldHaveCode` check):
    ///   [storageCodeExceptions]
    ///   "0xSystemConfigAddr" = ["0x...006c"]
    function _setStorageCodeExceptionsFromConfig(string memory _taskConfigFilePath) private {
        string memory toml = vm.readFile(_taskConfigFilePath);
        string memory exceptionsKey = ".storageCodeExceptions";
        if (!toml.keyExists(exceptionsKey)) return;

        string[] memory accountStrings = vm.parseTomlKeys(toml, exceptionsKey);
        for (uint256 i = 0; i < accountStrings.length; i++) {
            address account = vm.parseAddress(accountStrings[i]);
            bytes32[] memory slots = toml.readBytes32Array(string.concat(exceptionsKey, ".", accountStrings[i]));
            for (uint256 j = 0; j < slots.length; j++) {
                _storageCodeExceptions[account][slots[j]] = true;
            }
        }
    }

    /// ==================================================
    /// =============== Print Functions ==================
    /// ==================================================

    /// @notice Print task related data for task developers and signers.
    /// Returns dataToSign for ALL sibling child safes of the root safe (contract owners).
    function print(
        VmSafe.AccountAccess[] memory accountAccesses,
        bool isSimulate,
        bytes32 txHash,
        TaskPayload memory payload
    ) public returns (bytes[] memory dataToSign_) {
        console.log("");
        MultisigTaskPrinter.printWelcomeMessage();
        SafeData memory rootSafe = Utils.getSafeData(payload, payload.safes.length - 1);
        // Decoding account accesses and printing to the console significantly impacts performance.
        // Performance only becomes a concern when we're running many tasks in CI and local testing.
        if (!Utils.skipDecodeAndPrint()) {
            accountAccesses.decodeAndPrint(rootSafe.safe, txHash);
        }
        MultisigTaskPrinter.printTaskCalldata(rootSafe.callData);

        bytes memory simulatedDataToSign; // dataToSign for the current safe in the loop, used for printing.
        // Only print safe and execution data if the task is being simulated.
        if (isSimulate) {
            for (uint256 i = payload.safes.length - 1; i >= 0; i--) {
                bytes32 safeHash =
                    getHash(payload.calldatas[i], payload.safes[i], 0, payload.originalNonces[i], payload.safes);
                console.log("");
                uint256 level = payload.safes.length - i - 1;
                MultisigTaskPrinter.printTitle(string.concat("Safe (Depth: ", vm.toString(level), ")"));
                console.log("Safe Address:   ", MultisigTaskPrinter.getAddressLabel(payload.safes[i]));
                console.log("Safe Hash:      ", vm.toString(safeHash));
                simulatedDataToSign =
                    _getDataToSign(payload.calldatas[i], payload.safes[i], 0, payload.originalNonces[i], payload.safes);

                bool isLastTask = i == 0;
                if (isLastTask) {
                    _printLastSafe(simulatedDataToSign, rootSafe.safe, payload);
                    break;
                }
            }
            _printTenderlySimulationData(payload);

            // Collect dataToSign for validation against VALIDATION.md
            if (payload.safes.length <= 1) {
                // Single safe task - return just the root safe's dataToSign
                dataToSign_ = new bytes[](1);
                dataToSign_[0] = simulatedDataToSign;
            } else {
                // Nested task - collect dataToSign for ALL sibling child safes
                dataToSign_ = _collectAllSiblingDataToSign(payload, simulatedDataToSign);
            }
        } else {
            // For non-simulation (execute), return empty array
            dataToSign_ = new bytes[](0);
        }
    }

    /// @notice Helper function to print the final safe information.
    function _printLastSafe(bytes memory dataToSign, address rootSafe, TaskPayload memory payload) private view {
        (bytes32 domainSeparator, bytes32 messageHash) =
            GnosisSafeHashes.getDomainAndMessageHashFromEncodedTransactionData(dataToSign);
        console.log("Domain Hash:    ", vm.toString(domainSeparator));
        console.log("Message Hash:   ", vm.toString(messageHash));
        MultisigTaskPrinter.printEncodedTransactionData(dataToSign);
        if (isLaneTask()) return; // op-txverify doesn't support lanes yet.
        address rootMulticallTarget = _getMulticallAddress(rootSafe, payload.safes);
        address childMulticallTarget =
            payload.safes.length > 1 ? _getMulticallAddress(payload.safes[0], payload.safes) : address(0);
        MultisigTaskPrinter.printOPTxVerifyLink(block.chainid, payload, rootMulticallTarget, childMulticallTarget);
    }

    /// @notice Collects dataToSign for ALL sibling child safes (contract owners of the root safe).
    /// This enables validation of hashes for all signers, not just the one being simulated.
    /// @dev Only called for nested tasks (payload.safes.length > 1).
    function _collectAllSiblingDataToSign(TaskPayload memory payload, bytes memory simulatedDataToSign)
        internal
        view
        returns (bytes[] memory dataToSign_)
    {
        address[] memory safes = payload.safes;
        address rootSafe = safes[safes.length - 1];
        address simulatedChildSafe = safes[0];

        // Get all contract owners of the root safe (siblings)
        address[] memory rootOwners = IGnosisSafe(rootSafe).getOwners();
        uint256 contractOwnerCount;
        for (uint256 i; i < rootOwners.length; i++) {
            if (rootOwners[i].code.length > 0) {
                contractOwnerCount++;
            }
        }

        dataToSign_ = new bytes[](contractOwnerCount);
        uint256 idx;

        // The hash that child safes approve is the root safe's transaction hash
        uint256 rootSafeIndex = safes.length - 1;
        bytes32 rootTxHash =
            getHash(payload.calldatas[rootSafeIndex], rootSafe, 0, payload.originalNonces[rootSafeIndex], safes);

        // Generate approval calldata that all child safes sign
        bytes memory approvalCalldata = _generateApproveHashCalldata(rootSafe, rootTxHash, 0);

        for (uint256 i; i < rootOwners.length; i++) {
            if (rootOwners[i].code.length > 0) {
                address sibling = rootOwners[i];

                if (sibling == simulatedChildSafe) {
                    // Use the already computed dataToSign for the simulated child
                    dataToSign_[idx] = simulatedDataToSign;
                } else if (isLaneTask()) {
                    dataToSign_[idx] = _getDataToSign(payload.calldatas[0], sibling, 0, 0, safes);
                } else {
                    // Generate dataToSign for this sibling.
                    // Nonces were incremented exactly once during execution, so current - 1 gives pre-execution nonce.
                    // If nonces are incremented more than once elsewhere in MultisigTask, revert to caching original nonces.
                    address multicallAddr = _getMulticallAddress(sibling, safes);
                    uint256 originalNonce = IGnosisSafe(sibling).nonce() - 1;
                    dataToSign_[idx] = GnosisSafeHashes.getEncodedTransactionData(
                        sibling, approvalCalldata, 0, originalNonce, multicallAddr
                    );
                }
                idx++;
            }
        }
    }

    /// @notice Print the Tenderly simulation payload with the state overrides.
    function _printTenderlySimulationData(TaskPayload memory payload) internal {
        address targetAddress;
        bytes memory finalExec;
        address rootSafe = payload.safes[payload.safes.length - 1];

        uint256 postExecuteSnapshot = vm.snapshotState();
        // Roll back state changes so the Tenderly payload uses the pre-execution owner list.
        require(
            vm.revertToState(_preExecutionSnapshot),
            "MultisigTask: failed to revert back to _preExecutionSnapshot before printing Tenderly simulation data."
        );

        address simulationSender = IGnosisSafe(rootSafe).getOwners()[0];
        Simulation.StateOverride[] memory overrides;
        if (isLaneTask()) {
            // The sender calls the EntryPoint as an owner that already approved the operation.
            SafeData memory root = Utils.getSafeData(payload, payload.safes.length - 1);
            bytes32 txHash = getHash(root.callData, rootSafe, 0, root.nonce, payload.safes);
            address[] memory approver = Solarray.addresses(simulationSender);
            bytes32 approvalSlot = AccountAccessParser.calculateApproveHashSlots(approver, txHash)[0];
            _addStateOverride(rootSafe, approvalSlot, bytes32(uint256(1)));
            targetAddress = address(SafeOperation.ENTRY_POINT);
            finalExec = abi.encodeCall(
                SafeOperation.ENTRY_POINT.handleOps,
                (
                    _buildLaneOperation(root, payload.safes, Signatures.genPrevalidatedSignature(simulationSender)),
                    payable(rootSafe)
                )
            );
            overrides = getStateOverrides(rootSafe, new address[](0));
            // The link uses this gas limit. The one in the .env of a task can be too low for the EntryPoint.
            vm.setEnv("TENDERLY_GAS", vm.toString(SafeOperation.TRANSACTION_GAS_LIMIT));
        } else if (payload.safes.length > 1) {
            // Transaction involves multiple safes.
            targetAddress = MULTICALL3_ADDRESS;
            finalExec = _getNestedSimulationMulticall3Calldata(payload.safes, payload.calldatas);
            address[] memory childSafes = Utils.getChildSafes(payload);
            overrides = getStateOverrides(rootSafe, childSafes);
        } else {
            // Transaction involves a single safe.
            targetAddress = rootSafe;
            finalExec = GnosisSafeHashes.encodeExecTransactionCalldata(
                targetAddress,
                payload.calldatas[payload.calldatas.length - 1],
                Signatures.genPrevalidatedSignature(simulationSender),
                _getMulticallAddress(rootSafe, payload.safes)
            );
            overrides = getStateOverrides(rootSafe, new address[](0));
        }
        MultisigTaskPrinter.printTenderlySimulationData(targetAddress, finalExec, simulationSender, overrides);

        // Apply the post execution state changes. Many tests rely on the assumption that the transaction was executed.
        require(
            vm.revertToState(postExecuteSnapshot),
            "MultisigTask: failed to revert back to post-execution snapshot after printing Tenderly simulation data."
        );
    }

    /// ==================================================
    /// ============ Functions To Implement ==============
    /// ==================================================

    /// @notice Returns the type of task. L2TaskBase, SimpleTaskBase or OPCMTaskBase.
    function taskType() public pure virtual returns (TaskType);

    /// @notice Specifies the safe address string to run the template from. This string refers
    /// to a named contract, where the name is read from an address registry contract.
    function safeAddressString() public view virtual returns (string memory);

    /// @notice Returns an array of strings that refer to contract names in the address registry.
    /// Contracts with these names are expected to have their storage written to during the task.
    function _taskStorageWrites() internal view virtual returns (string[] memory);

    /// @notice Returns an array of strings that refer to contract names in the address registry.
    /// Contracts with these names are expected to have their balance changes during the task.
    /// By default returns an empty array. Override this function if your task expects balance changes.
    function _taskBalanceChanges() internal view virtual returns (string[] memory) {
        return new string[](0);
    }

    /// @notice By default, any value written to storage that looks like an address is expected to
    /// have code. Sometimes, accounts without code are expected, and this function allows you to
    /// specify a list of those addresses.
    function _getCodeExceptions() internal view virtual returns (address[] memory);

    /// @notice Different tasks have different inputs. A task template will create the appropriate
    /// storage structures for storing and accessing these inputs. In this method, you read in the
    /// task config file, parse the inputs from the TOML as needed, and save them off.
    /// State overrides are not applied yet. Keep this in mind when performing various pre-simulation assertions in this function.
    function _templateSetup(string memory taskConfigFilePath, address rootSafe) internal virtual;

    /// @notice Sets the allowed storage accesses.
    function _setAllowedStorageAccesses() internal virtual;

    /// @notice Sets the allowed balance changes.
    function _setAllowedBalanceChanges() internal virtual;

    /// @notice This method is responsible for deploying the required address registry, defining
    /// the root safe address, and setting the multicall target address.
    /// This method may also set any allowed and expected storage accesses that are expected in all
    /// use cases of the template.
    function _configureTask(string memory configPath)
        internal
        virtual
        returns (AddressRegistry, IGnosisSafe, address);

    /// @notice This is a solidity script of the calls you want to make, and its
    /// contents are extracted into calldata for the task. WARNING: Any state written to in this function will be reverted
    /// after the build function has been run.
    function _build(address rootSafe) internal virtual;

    /// @notice Called after the build function has been run, to execute assertions on the calls and
    /// state diffs. This function is how you obtain confidence the transaction does what it's supposed to do.
    function _validate(VmSafe.AccountAccess[] memory accountAccesses, Action[] memory actions, address rootSafe)
        internal
        virtual;
}
