// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {MultisigTask} from "src/tasks/MultisigTask.sol";
import {AccountAccessParser} from "src/libraries/AccountAccessParser.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

/// @notice Helpers to run the templates that change a Safe against the real Safes on a mainnet fork.
abstract contract SafeTemplateTest is Test {
    using AccountAccessParser for VmSafe.AccountAccess[];

    IGnosisSafe constant L1PAO = IGnosisSafe(0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A);
    IGnosisSafe constant FOUNDATION = IGnosisSafe(0x847B5c174615B1B7fDF770882256e2D3E95b9D92);
    IGnosisSafe constant COUNCIL = IGnosisSafe(0xc2819DC788505Aac350142A7A707BF9D03E3Bd03);

    /// @notice Storage slots of a Safe, and the start and end of its list of modules.
    bytes32 constant SINGLETON_SLOT = bytes32(0);
    bytes32 constant FALLBACK_HANDLER_SLOT = 0x6c9a6c4a39284e37ed1cf53d337577d14212a4870fb976a4366c693b939918d5;
    bytes32 constant GUARD_SLOT = 0x4a204f620c8c5ccdca3fd54d003badd85ba500436a431f0cbda4f558c93c34c8;
    address constant SENTINEL_MODULES = address(0x1);

    string constant SECURITY_COUNCIL_CONFIG = 'safeAddressString = "SecurityCouncil"\n';
    string constant FOUNDATION_CONFIG = 'safeAddressString = "FoundationUpgradeSafe"\n';
    string constant L1PAO_CONFIG =
        'safeAddressString = "ProxyAdminOwner"\naddresses.ProxyAdminOwner = "0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A"\n';
    string constant TARGET_VERSION_CONFIG =
        'targetVersion = "1.4.1"\naddresses.newSingleton = "0x41675C099F32341bf84BFc5382aF534df5C7461a"\naddresses.newFallbackHandler = "0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99"\n';
    string constant LIVENESS2_CONFIG =
        'addresses.saferSafes = "0xA8447329e52F64AED2bFc9E7a2506F7D369f483a"\nlivenessModule.livenessResponsePeriod = 2592000\nlivenessModule.fallbackOwner = "0x847B5c174615B1B7fDF770882256e2D3E95b9D92"\n';
    string constant CURRENT_LIVENESS_MODULE_CONFIG =
        'addresses.currentLivenessModule = "0x0454092516c9A4d636d3CAfA1e82161376C8a748"\n';

    /// @notice Simulates a task on a Safe whose owners are EOAs, which leaves its changes on the fork.
    function _simulate(MultisigTask _task, string memory _toml) internal returns (VmSafe.AccountAccess[] memory) {
        return _simulate(_task, _toml, IGnosisSafe(address(0)));
    }

    /// @notice Simulates a task on a Safe that is owned by other Safes, with the approval of one of them. Also checks that
    /// the task can write to the contracts that it changes, and to no other one.
    function _simulate(MultisigTask _task, string memory _toml, IGnosisSafe _childSafe)
        internal
        returns (VmSafe.AccountAccess[] memory accesses_)
    {
        address[] memory childSafes = new address[](address(_childSafe) == address(0) ? 0 : 1);
        if (childSafes.length > 0) childSafes[0] = address(_childSafe);

        string memory config = _writeConfig(_toml);
        (accesses_,,,) = _task.simulate(config, childSafes);
        MultisigTaskTestHelper.removeFile(config);

        // The simulation already fails if the task changes a contract that is not allowed.
        assertEq(_task.getAllowedStorageAccess().length, accesses_.getUniqueWrites(false).length, "allowlist too broad");
    }

    /// @notice Checks that the setup of a task refuses to run.
    function _assertRefused(MultisigTask _task, string memory _toml, string memory _error) internal {
        string memory config = _writeConfig(_toml);
        vm.expectRevert(bytes(_error));
        _task.simulate(config);
        MultisigTaskTestHelper.removeFile(config);
    }

    function _writeConfig(string memory _toml) internal returns (string memory) {
        // Tests run in parallel, so the name of the file has to depend on the test contract and function.
        string memory salt = string.concat(vm.toString(address(this).codehash), vm.toString(msg.sig), _toml);
        return MultisigTaskTestHelper.createTempTomlFile(_toml, "SafeTemplateTest", salt);
    }

    /// @notice Slot of a module in the list, which stores the module that follows it.
    function _moduleSlot(address _module) internal pure returns (bytes32) {
        return keccak256(abi.encode(_module, uint256(1)));
    }

    function _load(IGnosisSafe _safe, bytes32 _slot) internal view returns (address) {
        return address(uint160(uint256(vm.load(address(_safe), _slot))));
    }

    function _store(IGnosisSafe _safe, bytes32 _slot, address _value) internal {
        vm.store(address(_safe), _slot, bytes32(uint256(uint160(_value))));
    }

    /// @notice Adds a change of the threshold of the Safe to the accesses of a task.
    function _addThresholdChange(VmSafe.AccountAccess[] memory _accesses, IGnosisSafe _safe) internal pure {
        VmSafe.StorageAccess[] memory storageAccesses = new VmSafe.StorageAccess[](1);
        storageAccesses[0].account = address(_safe);
        storageAccesses[0].slot = bytes32(uint256(4));
        storageAccesses[0].isWrite = true;
        storageAccesses[0].newValue = bytes32(uint256(1));
        // The first access is the call to the Safe, which has no storage accesses that count as changes.
        _accesses[0].storageAccesses = storageAccesses;
    }
}
