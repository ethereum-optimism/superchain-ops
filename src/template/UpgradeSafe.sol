// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {LibString} from "@solady/utils/LibString.sol";

import {AddressRegistry} from "src/tasks/MultisigTask.sol";
import {SimpleTaskBase} from "src/tasks/types/SimpleTaskBase.sol";
import {Action} from "src/libraries/MultisigTypes.sol";

/// @notice Safe's official migration contract. Its functions only work through a delegatecall from the Safe.
interface ISafeMigration {
    function SAFE_SINGLETON() external view returns (address);
    function SAFE_L2_SINGLETON() external view returns (address);
    function SAFE_FALLBACK_HANDLER() external view returns (address);
    function migrateWithFallbackHandler() external;
    function migrateL2WithFallbackHandler() external;
}

/// @notice Upgrades a Safe to `targetVersion` and sets the fallback handler of that version. Nothing else changes: the
/// owners, threshold, modules and guard stay the same. The config sets `safeAddressString` and `targetVersion`.
/// To support a new version, add its migration contract to `_safeMigration`, and the singletons it upgrades from.
contract UpgradeSafe is SimpleTaskBase {
    using stdToml for string;
    using LibString for string;

    /// @notice The same contract that OPCMTaskBase uses. The upgrade must be a delegatecall, to change the Safe's storage.
    address public constant MULTICALL3_DELEGATECALL_ADDRESS = 0x93dc480940585D9961bfcEab58124fFD3d60f76a;

    /// @notice Official Safe 1.3.0 singletons. There are two deployments of each one, and both are in use.
    /// https://github.com/safe-global/safe-deployments/tree/main/src/assets/v1.3.0
    address public constant SAFE_SINGLETON_130 = 0xd9Db270c1B5E3Bd161E8c8503c55cEABeE709552;
    address public constant SAFE_SINGLETON_130_EIP155 = 0x69f4D1788e39c87893C980c06EdF4b7f686e2938;
    address public constant SAFE_L2_SINGLETON_130 = 0x3E5c63644E683549055b9Be8653de26E0B4CD36E;
    address public constant SAFE_L2_SINGLETON_130_EIP155 = 0xfb1bffC9d739B8D520DaF37dF666da4C687191EA;

    /// @notice keccak256("fallback_manager.handler.address")
    bytes32 internal constant FALLBACK_HANDLER_SLOT = 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5;

    /// @notice keccak256("guard_manager.guard.address")
    bytes32 internal constant GUARD_SLOT = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;

    /// @notice Safe version to upgrade to, and the official migration contract for it.
    string public targetVersion;
    ISafeMigration public safeMigration;

    /// @notice Whether the Safe uses the L2 singleton, which emits extra events. The upgrade keeps the same variant.
    bool public isL2Singleton;

    /// @notice State of the Safe before the upgrade, which must not change.
    address[] internal _ownersBefore;
    uint256 internal _thresholdBefore;
    address[] internal _modulesBefore;
    address internal _guardBefore;

    string internal _safeAddressString;

    /// @notice Returns the safe address string identifier, which is read from the config.
    function safeAddressString() public view override returns (string memory) {
        return _safeAddressString;
    }

    /// @notice Returns the storage write permissions required for this task. The Safe itself is always allowed.
    function _taskStorageWrites() internal pure override returns (string[] memory) {
        string[] memory storageWrites = new string[](1);
        storageWrites[0] = "LivenessGuard"; // On the Security Council, it records who signed each transaction.
        return storageWrites;
    }

    /// @notice Reads the config, checks which singleton the Safe uses, and records the state that must not change.
    function _templateSetup(string memory _taskConfigFilePath, address _rootSafe) internal override {
        super._templateSetup(_taskConfigFilePath, _rootSafe);
        string memory toml = vm.readFile(_taskConfigFilePath);
        _safeAddressString = toml.readString(".safeAddressString");
        targetVersion = toml.readString(".targetVersion");
        safeMigration = _safeMigration(targetVersion);

        address singleton = _loadAddress(_rootSafe, bytes32(0));
        isL2Singleton = singleton == SAFE_L2_SINGLETON_130 || singleton == SAFE_L2_SINGLETON_130_EIP155;
        require(
            isL2Singleton || singleton == SAFE_SINGLETON_130 || singleton == SAFE_SINGLETON_130_EIP155,
            "UpgradeSafe: unsupported current singleton"
        );

        _ownersBefore = IGnosisSafe(_rootSafe).getOwners();
        _thresholdBefore = IGnosisSafe(_rootSafe).getThreshold();
        _modulesBefore = _modules(_rootSafe);
        _guardBefore = _loadAddress(_rootSafe, GUARD_SLOT);
    }

    /// @notice Upgrades the Safe with a single delegatecall.
    function _build(address) internal override {
        (bool success,) = address(safeMigration).delegatecall(
            isL2Singleton
                ? abi.encodeCall(ISafeMigration.migrateL2WithFallbackHandler, ())
                : abi.encodeCall(ISafeMigration.migrateWithFallbackHandler, ())
        );
        require(success, "UpgradeSafe: upgrade failed");
    }

    /// @notice Checks that the Safe is on the target version and that the rest of its configuration did not change.
    function _validate(VmSafe.AccountAccess[] memory, Action[] memory, address _rootSafe) internal view override {
        address singleton = isL2Singleton ? safeMigration.SAFE_L2_SINGLETON() : safeMigration.SAFE_SINGLETON();
        require(_loadAddress(_rootSafe, bytes32(0)) == singleton, "UpgradeSafe: wrong singleton");
        require(IGnosisSafe(_rootSafe).VERSION().eq(targetVersion), "UpgradeSafe: wrong version");
        require(
            _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT) == safeMigration.SAFE_FALLBACK_HANDLER(),
            "UpgradeSafe: wrong fallback handler"
        );

        require(_isEqual(IGnosisSafe(_rootSafe).getOwners(), _ownersBefore), "UpgradeSafe: owners changed");
        require(IGnosisSafe(_rootSafe).getThreshold() == _thresholdBefore, "UpgradeSafe: threshold changed");
        require(_isEqual(_modules(_rootSafe), _modulesBefore), "UpgradeSafe: modules changed");
        require(_loadAddress(_rootSafe, GUARD_SLOT) == _guardBefore, "UpgradeSafe: guard changed");
    }

    /// @notice The LivenessGuard stores the owners during the transaction. They are EOAs, so they have to be excluded
    /// from the check that stored addresses have code.
    function _getCodeExceptions() internal view override returns (address[] memory) {
        return _ownersBefore;
    }

    /// @notice Returns Safe's official migration contract for a version. Each one can only upgrade to its own version.
    /// The Safe delegatecalls it, so the address is set here, where it is reviewed once, and not in the task config.
    function _safeMigration(string memory _version) internal pure returns (ISafeMigration) {
        // Same address on mainnet and Sepolia.
        // https://github.com/safe-global/safe-deployments/blob/main/src/assets/v1.4.1/safe_migration.json
        if (_version.eq("1.4.1")) return ISafeMigration(0x526643F69b81B008F46d95CD5ced5eC0edFFDaC6);
        revert("UpgradeSafe: unsupported target version");
    }

    /// @notice Returns the modules of the Safe.
    function _modules(address _safe) internal view returns (address[] memory modules_) {
        (modules_,) = IGnosisSafe(_safe).getModulesPaginated(address(0x1), 100);
    }

    /// @notice Reads an address from a storage slot of the Safe.
    function _loadAddress(address _safe, bytes32 _slot) internal view returns (address) {
        return address(uint160(uint256(vm.load(_safe, _slot))));
    }

    /// @notice Compares two lists of addresses, including their order.
    function _isEqual(address[] memory _a, address[] memory _b) internal pure returns (bool) {
        return keccak256(abi.encode(_a)) == keccak256(abi.encode(_b));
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
