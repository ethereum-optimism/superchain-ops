// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {LibString} from "@solady/utils/LibString.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

import {AddressRegistry} from "src/tasks/MultisigTask.sol";
import {SimpleTaskBase} from "src/tasks/types/SimpleTaskBase.sol";
import {Action} from "src/libraries/MultisigTypes.sol";
import {AccountAccessParser} from "src/libraries/AccountAccessParser.sol";

/// @notice Safe's official migration contract. Its functions only work through a delegatecall from the Safe.
interface ISafeMigration {
    function migrateWithFallbackHandler() external;
    function migrateL2WithFallbackHandler() external;
}

/// @notice Upgrades a Safe to `targetVersion` and sets the fallback handler of that version. Nothing else changes: the
/// owners, threshold, modules and guard stay the same. The config sets `safeAddressString` and `targetVersion`.
/// To support a new version, add its addresses to `_loadTargetVersion`, and the singletons and handlers it upgrades from.
contract UpgradeSafe is SimpleTaskBase {
    using stdToml for string;
    using LibString for string;
    using AccountAccessParser for VmSafe.AccountAccess[];

    /// @notice The same contract that OPCMTaskBase uses. The upgrade must be a delegatecall, to change the Safe's storage.
    address public constant MULTICALL3_DELEGATECALL_ADDRESS = 0x93dc480940585D9961bfcEab58124fFD3d60f76a;

    /// @notice Official Safe 1.3.0 singletons. There are two deployments of each one, and both are in use.
    /// https://github.com/safe-global/safe-deployments/tree/main/src/assets/v1.3.0
    address public constant SAFE_SINGLETON_130 = 0xd9Db270c1B5E3Bd161E8c8503c55cEABeE709552;
    address public constant SAFE_SINGLETON_130_EIP155 = 0x69f4D1788e39c87893C980c06EdF4b7f686e2938;
    address public constant SAFE_L2_SINGLETON_130 = 0x3E5c63644E683549055b9Be8653de26E0B4CD36E;
    address public constant SAFE_L2_SINGLETON_130_EIP155 = 0xfb1bffC9d739B8D520DaF37dF666da4C687191EA;

    /// @notice Official Safe 1.3.0 fallback handlers, also with two deployments.
    address public constant FALLBACK_HANDLER_130 = 0xf48f2B2d2a534e402487b3ee7C18c33Aec0Fe5e4;
    address public constant FALLBACK_HANDLER_130_EIP155 = 0x017062a1dE2FE6b99BE3d9d37841FeD19F573804;

    /// @notice Storage slot of the singleton, which is the implementation of the Safe.
    bytes32 internal constant SINGLETON_SLOT = bytes32(0);

    /// @notice keccak256("fallback_manager.handler.address")
    bytes32 internal constant FALLBACK_HANDLER_SLOT = 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5;

    /// @notice keccak256("guard_manager.guard.address")
    bytes32 internal constant GUARD_SLOT = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;

    /// @notice Safe version to upgrade to, and the official migration contract for it.
    string public targetVersion;
    ISafeMigration public safeMigration;

    /// @notice Whether the Safe uses the L2 singleton, which emits extra events. The upgrade keeps the same variant.
    bool public isL2Singleton;

    /// @notice Official contracts of the target version that the Safe must use after the upgrade.
    address public newSingleton;
    address public newFallbackHandler;

    /// @notice Owners of the Safe if it has the LivenessGuard, or empty if it has no guard.
    address[] internal _livenessGuardOwners;

    string internal _safeAddressString;

    /// @notice Returns the safe address string identifier, which is read from the config.
    function safeAddressString() public view override returns (string memory) {
        return _safeAddressString;
    }

    /// @notice Returns the storage write permissions required for this task. The Safe itself is always allowed.
    function _taskStorageWrites() internal view override returns (string[] memory storageWrites_) {
        // The LivenessGuard records who signed each transaction.
        if (_livenessGuardOwners.length > 0) {
            storageWrites_ = new string[](1);
            storageWrites_[0] = "LivenessGuard";
        }
    }

    /// @notice Reads the config, and checks that the Safe can be upgraded.
    function _templateSetup(string memory _taskConfigFilePath, address _rootSafe) internal override {
        super._templateSetup(_taskConfigFilePath, _rootSafe);
        string memory toml = vm.readFile(_taskConfigFilePath);
        _safeAddressString = toml.readString(".safeAddressString");

        address singleton = _loadAddress(_rootSafe, SINGLETON_SLOT);
        isL2Singleton = singleton == SAFE_L2_SINGLETON_130 || singleton == SAFE_L2_SINGLETON_130_EIP155;
        require(
            isL2Singleton || singleton == SAFE_SINGLETON_130 || singleton == SAFE_SINGLETON_130_EIP155,
            "UpgradeSafe: unsupported current singleton"
        );

        // The upgrade replaces the fallback handler. Functions of a custom handler would be lost.
        address fallbackHandler = _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT);
        require(
            fallbackHandler == FALLBACK_HANDLER_130 || fallbackHandler == FALLBACK_HANDLER_130_EIP155,
            "UpgradeSafe: unsupported current fallback handler"
        );

        address guard = _loadAddress(_rootSafe, GUARD_SLOT);
        if (guard != address(0)) {
            require(guard == simpleAddrRegistry.get("LivenessGuard"), "UpgradeSafe: unsupported guard");
            _livenessGuardOwners = IGnosisSafe(_rootSafe).getOwners();
        }

        _loadTargetVersion(toml.readString(".targetVersion"));
        vm.label(address(safeMigration), "SafeMigration");
        vm.label(newSingleton, "NewSafeSingleton");
        vm.label(newFallbackHandler, "NewFallbackHandler");
    }

    /// @notice Upgrades the Safe with a single delegatecall.
    function _build(address) internal override {
        Address.functionDelegateCall(
            address(safeMigration),
            isL2Singleton
                ? abi.encodeCall(ISafeMigration.migrateL2WithFallbackHandler, ())
                : abi.encodeCall(ISafeMigration.migrateWithFallbackHandler, ()),
            "UpgradeSafe: upgrade failed"
        );
    }

    /// @notice Checks that the Safe is on the target version and that nothing else changed.
    function _validate(VmSafe.AccountAccess[] memory _accountAccesses, Action[] memory, address _rootSafe)
        internal
        view
        override
    {
        require(_loadAddress(_rootSafe, SINGLETON_SLOT) == newSingleton, "UpgradeSafe: wrong singleton");
        require(IGnosisSafe(_rootSafe).VERSION().eq(targetVersion), "UpgradeSafe: wrong version");
        require(
            _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT) == newFallbackHandler, "UpgradeSafe: wrong fallback handler"
        );

        // The nonce, singleton and fallback handler always change, so nothing else did if there are exactly 3 changes.
        require(
            _accountAccesses.getStateDiffFor(_rootSafe, false).length == 3, "UpgradeSafe: unexpected change in the Safe"
        );
    }

    /// @notice The LivenessGuard stores the owners during the transaction. They are EOAs, so they have to be excluded
    /// from the check that stored addresses have code.
    function _getCodeExceptions() internal view override returns (address[] memory) {
        return _livenessGuardOwners;
    }

    /// @notice Reads an address from a storage slot of the Safe.
    function _loadAddress(address _safe, bytes32 _slot) internal view returns (address) {
        return address(uint160(uint256(vm.load(_safe, _slot))));
    }

    /// @notice Sets the official contracts of a version. The Safe delegatecalls the migration contract, so the addresses
    /// are set here, where they are reviewed once, and not in the task config.
    function _loadTargetVersion(string memory _version) internal {
        targetVersion = _version;
        if (_version.eq("1.4.1")) {
            // Same addresses on mainnet and Sepolia.
            // https://github.com/safe-global/safe-deployments/tree/main/src/assets/v1.4.1
            safeMigration = ISafeMigration(0x526643F69b81B008F46d95CD5ced5eC0edFFDaC6);
            newSingleton =
                isL2Singleton ? 0x29fcB43b46531BcA003ddC8FCB67FFE91900C762 : 0x41675C099F32341bf84BFc5382aF534df5C7461a;
            newFallbackHandler = 0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99;
        } else {
            revert("UpgradeSafe: unsupported target version");
        }
    }

    /// ==================================================
    /// === Multicall3Delegatecall, as in OPCMTaskBase ===
    /// ==================================================

    function _configureTask(string memory _taskConfigFilePath)
        internal
        override
        returns (AddressRegistry addrRegistry_, IGnosisSafe parentMultisig_, address multicallTarget_)
    {
        (addrRegistry_, parentMultisig_,) = super._configureTask(_taskConfigFilePath);
        multicallTarget_ = MULTICALL3_DELEGATECALL_ADDRESS;
    }

    function _getMulticallAddress(address _safe, address[] memory _allSafes) internal pure override returns (address) {
        require(_safe != address(0), "Safe address cannot be zero address");
        return _safe == _allSafes[_allSafes.length - 1] ? MULTICALL3_DELEGATECALL_ADDRESS : MULTICALL3_ADDRESS;
    }

    function _getMulticall3Calldata(Action[] memory _actions) internal pure override returns (bytes memory) {
        (address[] memory targets,, bytes[] memory arguments) = processTaskActions(_actions);
        IMulticall3.Call3[] memory calls = new IMulticall3.Call3[](targets.length);
        for (uint256 i; i < calls.length; i++) {
            calls[i] = IMulticall3.Call3({target: targets[i], allowFailure: false, callData: arguments[i]});
        }
        return abi.encodeCall(IMulticall3.aggregate3, (calls));
    }

    /// @notice Pranks delegatecalls too, so that `_build` runs in the context of the Safe.
    function _prankMultisig(address _rootSafe) internal override {
        vm.startPrank(_rootSafe, true);
    }
}
