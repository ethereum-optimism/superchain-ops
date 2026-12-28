// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {SafeUpgradeTaskBase} from "src/tasks/types/SafeUpgradeTaskBase.sol";
import {Action} from "src/libraries/MultisigTypes.sol";

interface ISaferSafes {
    struct ModuleConfig {
        uint256 livenessResponsePeriod;
        address fallbackOwner;
    }

    function configureLivenessModule(ModuleConfig memory _moduleConfig) external;
    function livenessSafeConfiguration(address _safe) external view returns (ModuleConfig memory);
}

/// @notice Moves the Security Council from Safe 1.3.0 and its LivenessModule and LivenessGuard to Safe 1.4.1 and
/// SaferSafes, in one transaction. It only enables the liveness module of SaferSafes, not the timelock guard.
/// A Safe that is already on 1.4.1 should use MigrateToLiveness2 instead.
contract UpgradeSafeToSaferSafes is SafeUpgradeTaskBase {
    using stdToml for string;

    address internal constant SENTINEL_MODULES = address(0x1);

    address public saferSafes;
    address public currentLivenessModule;
    uint256 public livenessResponsePeriod;
    address public fallbackOwner;

    /// @notice Returns the safe address string identifier.
    function safeAddressString() public pure override returns (string memory) {
        return "SecurityCouncil";
    }

    /// @notice Returns the storage write permissions required for this task. The Safe itself is always allowed.
    function _taskStorageWrites() internal pure override returns (string[] memory) {
        string[] memory storageWrites = new string[](2);
        storageWrites[0] = "SaferSafes";
        storageWrites[1] = "LivenessGuard"; // It still runs around this transaction, and records who signed it.
        return storageWrites;
    }

    /// @notice Reads the configuration, and checks that the Safe has the module and the guard that the task removes.
    function _templateSetup(string memory _taskConfigFilePath, address _rootSafe) internal override {
        super._templateSetup(_taskConfigFilePath, _rootSafe);
        string memory toml = vm.readFile(_taskConfigFilePath);

        saferSafes = simpleAddrRegistry.get("SaferSafes");
        currentLivenessModule = simpleAddrRegistry.get("CurrentLivenessModule");
        livenessResponsePeriod = toml.readUint(".livenessModule.livenessResponsePeriod");
        fallbackOwner = toml.readAddress(".livenessModule.fallbackOwner");

        require(saferSafes.code.length > 0, "SaferSafes has no code");
        require(fallbackOwner.code.length > 0, "Fallback owner has no code");
        require(livenessResponsePeriod > 0, "Liveness response period must be greater than 0");

        // Any other module would keep its access to the Safe, so it has to be handled explicitly.
        address[] memory modules = _modules(_rootSafe);
        require(modules.length == 1 && modules[0] == currentLivenessModule, "Unexpected modules on the Safe");
        require(
            _loadAddress(_rootSafe, GUARD_SLOT) == simpleAddrRegistry.get("LivenessGuard"),
            "Unexpected guard on the Safe"
        );
    }

    /// @notice The same changes as MigrateToLiveness2.
    function _postUpgradeCalls(address _rootSafe) internal view override returns (IMulticall3.Call3Value[] memory) {
        IMulticall3.Call3Value[] memory calls = new IMulticall3.Call3Value[](4);
        calls[0] = _call(_rootSafe, abi.encodeCall(IGnosisSafe.setGuard, (address(0))));
        calls[1] = _call(_rootSafe, abi.encodeCall(IGnosisSafe.enableModule, (saferSafes)));
        calls[2] = _call(
            saferSafes,
            abi.encodeCall(
                ISaferSafes.configureLivenessModule, (ISaferSafes.ModuleConfig(livenessResponsePeriod, fallbackOwner))
            )
        );
        // SaferSafes was just added to the start of the list, so it comes right before the old module.
        calls[3] = _call(_rootSafe, abi.encodeCall(IGnosisSafe.disableModule, (saferSafes, currentLivenessModule)));
        return calls;
    }

    /// @notice Checks the full configuration of the Safe after the change.
    function _validate(VmSafe.AccountAccess[] memory _accountAccesses, Action[] memory _actions, address _rootSafe)
        internal
        view
        override
    {
        super._validate(_accountAccesses, _actions, _rootSafe);

        require(
            _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT) == SAFE_MIGRATION.SAFE_FALLBACK_HANDLER(),
            "Validation failed: wrong fallback handler"
        );
        require(_loadAddress(_rootSafe, GUARD_SLOT) == address(0), "Validation failed: guard was not removed");

        address[] memory modules = _modules(_rootSafe);
        require(
            modules.length == 1 && modules[0] == saferSafes, "Validation failed: SaferSafes must be the only module"
        );

        ISaferSafes.ModuleConfig memory config = ISaferSafes(saferSafes).livenessSafeConfiguration(_rootSafe);
        require(
            config.livenessResponsePeriod == livenessResponsePeriod,
            "Validation failed: Liveness response period mismatch"
        );
        require(config.fallbackOwner == fallbackOwner, "Validation failed: Fallback owner mismatch");
    }

    /// @notice The LivenessGuard stores the owners during the transaction and removes them at the end. They are EOAs, so
    /// they have to be excluded from the check that stored addresses have code.
    function _getCodeExceptions() internal view override returns (address[] memory) {
        return _ownersBefore;
    }

    function _modules(address _safe) internal view returns (address[] memory modules_) {
        (modules_,) = IGnosisSafe(_safe).getModulesPaginated(SENTINEL_MODULES, 100);
    }

    function _call(address _target, bytes memory _data) internal pure returns (IMulticall3.Call3Value memory) {
        return IMulticall3.Call3Value({target: _target, allowFailure: false, value: 0, callData: _data});
    }
}
