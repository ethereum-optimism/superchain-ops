// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {LibString} from "@solady/utils/LibString.sol";

import {SimpleTaskBase} from "src/tasks/types/SimpleTaskBase.sol";
import {Action} from "src/libraries/MultisigTypes.sol";

interface ISafe4337Module {
    function SUPPORTED_ENTRYPOINT() external view returns (address);
}

/// @notice Enables Safe's 4337 module on a Safe and sets it as the fallback handler, so that the Safe can execute
/// operations with ERC-4337 nonces. Regular transactions with the Safe nonce keep working.
/// The config sets `safeAddressString`. A Safe that is on 1.3.0 has to be upgraded with UpgradeSafe first.
contract EnableSafe4337Module is SimpleTaskBase {
    using stdToml for string;
    using LibString for string;

    /// @notice Safe4337Module 0.3.0. Same address on mainnet and Sepolia.
    /// https://github.com/safe-global/safe-modules-deployments/blob/main/src/assets/safe-4337-module/v0.3.0/safe-4337-module.json
    address public constant SAFE_4337_MODULE = 0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226;

    /// @notice EntryPoint v0.7, the only contract that can execute operations through the module.
    address public constant ENTRY_POINT = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;

    /// @notice CompatibilityFallbackHandler of Safe 1.4.1. The module inherits it, so the Safe keeps its functions,
    /// such as the EIP-1271 `isValidSignature`.
    address public constant FALLBACK_HANDLER_141 = 0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99;

    /// @notice keccak256("fallback_manager.handler.address")
    bytes32 internal constant FALLBACK_HANDLER_SLOT = 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5;

    /// @notice keccak256("guard_manager.guard.address")
    bytes32 internal constant GUARD_SLOT = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;

    /// @notice State of the Safe before the change. The modules must stay enabled, and the rest must not change.
    address internal _singletonBefore;
    address[] internal _ownersBefore;
    uint256 internal _thresholdBefore;
    address[] internal _modulesBefore;

    string internal _safeAddressString;

    /// @notice Returns the safe address string identifier, which is read from the config.
    function safeAddressString() public view override returns (string memory) {
        return _safeAddressString;
    }

    /// @notice Returns the storage write permissions required for this task. Only the Safe changes, which is always allowed.
    function _taskStorageWrites() internal pure override returns (string[] memory) {
        return new string[](0);
    }

    /// @notice Reads the config, checks that the module can be enabled safely, and records the state of the Safe.
    function _templateSetup(string memory _taskConfigFilePath, address _rootSafe) internal override {
        super._templateSetup(_taskConfigFilePath, _rootSafe);
        _safeAddressString = vm.readFile(_taskConfigFilePath).readString(".safeAddressString");

        require(
            ISafe4337Module(SAFE_4337_MODULE).SUPPORTED_ENTRYPOINT() == ENTRY_POINT,
            "EnableSafe4337Module: wrong EntryPoint"
        );
        require(IGnosisSafe(_rootSafe).VERSION().eq("1.4.1"), "EnableSafe4337Module: Safe is not on 1.4.1");
        // Operations of the module skip the guard, so enabling it would silently bypass one.
        require(_loadAddress(_rootSafe, GUARD_SLOT) == address(0), "EnableSafe4337Module: Safe has a guard");
        // The module replaces the fallback handler. Functions of any other handler would be lost.
        address fallbackHandler = _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT);
        require(
            fallbackHandler == FALLBACK_HANDLER_141 || fallbackHandler == SAFE_4337_MODULE,
            "EnableSafe4337Module: unexpected fallback handler"
        );

        _singletonBefore = _loadAddress(_rootSafe, bytes32(0));
        _ownersBefore = IGnosisSafe(_rootSafe).getOwners();
        _thresholdBefore = IGnosisSafe(_rootSafe).getThreshold();
        _modulesBefore = _modules(_rootSafe);
    }

    /// @notice Enables the module and sets it as the fallback handler, which the EntryPoint calls to validate operations.
    function _build(address _rootSafe) internal override {
        IGnosisSafe(_rootSafe).enableModule(SAFE_4337_MODULE);
        IGnosisSafe(_rootSafe).setFallbackHandler(SAFE_4337_MODULE);
    }

    /// @notice Checks that the module is enabled and that the rest of the configuration did not change.
    function _validate(VmSafe.AccountAccess[] memory, Action[] memory, address _rootSafe) internal view override {
        // Safes add new modules at the start of the list.
        address[] memory modules = _modules(_rootSafe);
        require(modules.length == _modulesBefore.length + 1, "EnableSafe4337Module: wrong number of modules");
        require(modules[0] == SAFE_4337_MODULE, "EnableSafe4337Module: module not enabled");
        for (uint256 i; i < _modulesBefore.length; i++) {
            require(modules[i + 1] == _modulesBefore[i], "EnableSafe4337Module: other modules changed");
        }
        require(
            _loadAddress(_rootSafe, FALLBACK_HANDLER_SLOT) == SAFE_4337_MODULE,
            "EnableSafe4337Module: wrong fallback handler"
        );

        require(_loadAddress(_rootSafe, bytes32(0)) == _singletonBefore, "EnableSafe4337Module: singleton changed");
        require(
            keccak256(abi.encode(IGnosisSafe(_rootSafe).getOwners())) == keccak256(abi.encode(_ownersBefore)),
            "EnableSafe4337Module: owners changed"
        );
        require(IGnosisSafe(_rootSafe).getThreshold() == _thresholdBefore, "EnableSafe4337Module: threshold changed");
        require(_loadAddress(_rootSafe, GUARD_SLOT) == address(0), "EnableSafe4337Module: guard changed");
    }

    /// @notice No code exceptions for this template.
    function _getCodeExceptions() internal view override returns (address[] memory) {}

    /// @notice Returns the modules of the Safe.
    function _modules(address _safe) internal view returns (address[] memory modules_) {
        (modules_,) = IGnosisSafe(_safe).getModulesPaginated(address(0x1), 100);
    }

    /// @notice Reads an address from a storage slot of the Safe.
    function _loadAddress(address _safe, bytes32 _slot) internal view returns (address) {
        return address(uint160(uint256(vm.load(_safe, _slot))));
    }
}
