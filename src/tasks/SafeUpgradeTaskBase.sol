// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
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

/// @notice Base for tasks that upgrade a Safe from 1.3.0 to 1.4.1 and change its configuration in the same transaction.
///
/// The Safe delegatecalls Multicall3Delegatecall, which delegatecalls in order:
///   1. SafeMigration, to set the 1.4.1 singleton and its fallback handler.
///   2. Multicall3, to make the regular calls returned by `_postUpgradeCalls`, with the Safe as the sender.
///
/// The second step can't call its targets directly because Multicall3Delegatecall only makes delegatecalls.
abstract contract SafeUpgradeTaskBase is SimpleTaskBase {
    using LibString for string;

    /// @notice The same contract that OPCMTaskBase uses.
    address public constant MULTICALL3_DELEGATECALL_ADDRESS = 0x93dc480940585D9961bfcEab58124fFD3d60f76a;

    /// @notice SafeMigration 1.4.1. Same address on mainnet and Sepolia.
    /// https://github.com/safe-global/safe-deployments/blob/main/src/assets/v1.4.1/safe_migration.json
    ISafeMigration public constant SAFE_MIGRATION = ISafeMigration(0x526643F69b81B008F46d95CD5ced5eC0edFFDaC6);

    /// @notice Safe 1.3.0 singletons that this task can upgrade. Safe has two official deployments of each one, and both
    /// are in use: the Security Council uses the canonical one on mainnet, and the EIP-155 L2 one on Sepolia.
    /// https://github.com/safe-global/safe-deployments/tree/main/src/assets/v1.3.0
    address public constant SAFE_SINGLETON_130 = 0xd9Db270c1B5E3Bd161E8c8503c55cEABeE709552;
    address public constant SAFE_SINGLETON_130_EIP155 = 0x69f4D1788e39c87893C980c06EdF4b7f686e2938;
    address public constant SAFE_L2_SINGLETON_130 = 0x3E5c63644E683549055b9Be8653de26E0B4CD36E;
    address public constant SAFE_L2_SINGLETON_130_EIP155 = 0xfb1bffC9d739B8D520DaF37dF666da4C687191EA;

    /// @notice keccak256("fallback_manager.handler.address")
    bytes32 internal constant FALLBACK_HANDLER_SLOT = 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5;

    /// @notice keccak256("guard_manager.guard.address")
    bytes32 internal constant GUARD_SLOT = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;

    /// @notice Whether the Safe uses the L2 singleton, which emits extra events. The upgrade keeps the same variant.
    bool public isL2Singleton;

    /// @notice Owners and threshold before the upgrade, which must not change.
    address[] internal _ownersBefore;
    uint256 internal _thresholdBefore;

    /// @notice Regular calls that the Safe makes after it is on 1.4.1, in order.
    function _postUpgradeCalls(address _rootSafe) internal view virtual returns (IMulticall3.Call3Value[] memory);

    /// @notice Checks which 1.3.0 singleton the Safe uses, and records its owners and threshold.
    function _templateSetup(string memory _taskConfigFilePath, address _rootSafe) internal virtual override {
        super._templateSetup(_taskConfigFilePath, _rootSafe);

        address singleton = _loadAddress(_rootSafe, bytes32(0));
        isL2Singleton = singleton == SAFE_L2_SINGLETON_130 || singleton == SAFE_L2_SINGLETON_130_EIP155;
        require(
            isL2Singleton || singleton == SAFE_SINGLETON_130 || singleton == SAFE_SINGLETON_130_EIP155,
            "SafeUpgradeTaskBase: Safe is not on 1.3.0"
        );

        _ownersBefore = IGnosisSafe(_rootSafe).getOwners();
        _thresholdBefore = IGnosisSafe(_rootSafe).getThreshold();
    }

    /// @notice Upgrades the Safe and then makes the calls of the template.
    function _build(address _rootSafe) internal override {
        (bool success,) = address(SAFE_MIGRATION).delegatecall(
            isL2Singleton
                ? abi.encodeCall(ISafeMigration.migrateL2WithFallbackHandler, ())
                : abi.encodeCall(ISafeMigration.migrateWithFallbackHandler, ())
        );
        require(success, "SafeUpgradeTaskBase: Safe upgrade failed");

        (success,) =
            MULTICALL3_ADDRESS.delegatecall(abi.encodeCall(IMulticall3.aggregate3Value, (_postUpgradeCalls(_rootSafe))));
        require(success, "SafeUpgradeTaskBase: post-upgrade calls failed");
    }

    /// @notice Checks the upgrade itself. Templates must call this and check their own changes, including the fallback
    /// handler, which they may replace.
    function _validate(VmSafe.AccountAccess[] memory, Action[] memory, address _rootSafe)
        internal
        view
        virtual
        override
    {
        address expected = isL2Singleton ? SAFE_MIGRATION.SAFE_L2_SINGLETON() : SAFE_MIGRATION.SAFE_SINGLETON();
        require(_loadAddress(_rootSafe, bytes32(0)) == expected, "SafeUpgradeTaskBase: wrong singleton");
        require(IGnosisSafe(_rootSafe).VERSION().eq("1.4.1"), "SafeUpgradeTaskBase: wrong version");
        require(
            keccak256(abi.encode(IGnosisSafe(_rootSafe).getOwners())) == keccak256(abi.encode(_ownersBefore)),
            "SafeUpgradeTaskBase: owners changed"
        );
        require(IGnosisSafe(_rootSafe).getThreshold() == _thresholdBefore, "SafeUpgradeTaskBase: threshold changed");
    }

    /// @notice Reads an address from a storage slot of the Safe.
    function _loadAddress(address _safe, bytes32 _slot) internal view returns (address) {
        return address(uint160(uint256(vm.load(_safe, _slot))));
    }

    /// ==================================================
    /// ====== Multicall3Delegatecall, as OPCM tasks =====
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

    /// @notice Pranks delegatecalls too, so that `_build` runs them in the context of the Safe.
    function _prankMultisig(address _rootSafe) internal override {
        vm.startPrank(_rootSafe, true);
    }
}
