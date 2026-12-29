// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {Enum, IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {Signatures} from "@base-contracts/script/universal/Signatures.sol";
import {Solarray} from "lib/optimism/packages/contracts-bedrock/scripts/libraries/Solarray.sol";

import {Action} from "src/libraries/MultisigTypes.sol";
import {MigrateToLiveness2} from "src/template/MigrateToLiveness2.sol";
import {UpgradeSafe} from "src/template/UpgradeSafe.sol";
import {SafeTemplateTest} from "test/template/SafeTemplateTest.sol";

interface ISaferSafesLiveness {
    function challenge(address _safe) external;
    function respond() external;
    function challengeStartTime(address _safe) external view returns (uint256);
}

interface ILivenessModule {
    function livenessInterval() external view returns (uint256);
    function canRemove(address _owner) external view returns (bool);
    function getRequiredThreshold(uint256 _numOwners) external view returns (uint256);
    function removeOwners(address[] memory _previousOwners, address[] memory _ownersToRemove) external;
}

contract UpgradeSafeHarness is UpgradeSafe {
    function validateSafe(VmSafe.AccountAccess[] memory _accesses, address _safe) external view {
        _validate(_accesses, new Action[](0), _safe);
    }
}

contract RevertingMigration {
    address public constant SAFE_L2_SINGLETON = address(0);

    function migrateWithFallbackHandler() external pure {
        revert("migration error");
    }
}

/// @notice Runs the template against the real Safes on a mainnet fork.
contract UpgradeSafeTest is SafeTemplateTest {
    uint256 constant FORK_BLOCK = 26728864;

    ISaferSafesLiveness constant SAFER_SAFES = ISaferSafesLiveness(0xA8447329e52F64AED2bFc9E7a2506F7D369f483a);
    ILivenessModule constant LIVENESS_MODULE = ILivenessModule(0x0454092516c9A4d636d3CAfA1e82161376C8a748);

    /// @notice Config of the example task.
    string councilConfig = string.concat(SECURITY_COUNCIL_CONFIG, TARGET_VERSION_CONFIG);

    function setUp() public {
        vm.createSelectFork("mainnet", FORK_BLOCK);
    }

    /// @notice The Security Council upgrades, moves to SaferSafes with MigrateToLiveness2, and can then respond to a
    /// challenge from the Foundation with a transaction signed by its current owners.
    function test_upgradeThenMigrateToLiveness2_succeeds() public {
        bytes32 domainSeparator = COUNCIL.domainSeparator();
        uint256 nonce = COUNCIL.nonce();

        _simulate(new UpgradeSafe(), councilConfig);

        // Signers see the same domain hash on their Ledger after the upgrade.
        assertEq(COUNCIL.domainSeparator(), domainSeparator);

        _simulate(
            new MigrateToLiveness2(),
            string.concat(SECURITY_COUNCIL_CONFIG, LIVENESS2_CONFIG, CURRENT_LIVENESS_MODULE_CONFIG)
        );
        assertEq(COUNCIL.nonce(), nonce + 2);

        vm.prank(address(FOUNDATION));
        SAFER_SAFES.challenge(address(COUNCIL));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), block.timestamp);

        _execFromCouncil(address(SAFER_SAFES), abi.encodeCall(ISaferSafesLiveness.respond, ()));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), 0);
    }

    /// @notice Between the upgrade and MigrateToLiveness2, the old LivenessModule can still remove inactive owners.
    function test_oldLivenessModule_succeeds() public {
        _simulate(new UpgradeSafe(), councilConfig);

        address[] memory owners = COUNCIL.getOwners();
        vm.warp(block.timestamp + LIVENESS_MODULE.livenessInterval() + 1);
        assertTrue(LIVENESS_MODULE.canRemove(owners[0]));

        LIVENESS_MODULE.removeOwners(Solarray.addresses(SENTINEL_MODULES), Solarray.addresses(owners[0]));
        assertFalse(COUNCIL.isOwner(owners[0]));
        assertEq(COUNCIL.getOwners().length, owners.length - 1);
        assertEq(COUNCIL.getThreshold(), LIVENESS_MODULE.getRequiredThreshold(owners.length - 1));
    }

    /// @notice The L1PAO is owned by the Foundation and the Security Council. Either approval gives the same upgrade.
    function test_l1paoWithChildSafes_succeeds() public {
        string memory config = string.concat(L1PAO_CONFIG, TARGET_VERSION_CONFIG);
        uint256 snapshot = vm.snapshotState();
        _simulate(new UpgradeSafe(), config, FOUNDATION);
        assertEq(L1PAO.VERSION(), "1.4.1");

        vm.revertToState(snapshot);
        _simulate(new UpgradeSafe(), config, COUNCIL);
        assertEq(L1PAO.VERSION(), "1.4.1");
    }

    /// @notice The config can set the L2 singleton, which the Safes on Sepolia use.
    function test_l2Singleton_succeeds() public {
        _simulate(
            new UpgradeSafe(),
            string.concat(
                SECURITY_COUNCIL_CONFIG,
                'targetVersion = "1.4.1"\n',
                'addresses.newSingleton = "0x29fcB43b46531BcA003ddC8FCB67FFE91900C762"\n',
                'addresses.newFallbackHandler = "0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99"\n'
            )
        );
        assertEq(_load(COUNCIL, SINGLETON_SLOT), 0x29fcB43b46531BcA003ddC8FCB67FFE91900C762);
    }

    /// @notice The task can't run twice.
    function test_alreadyUpgraded_reverts() public {
        _simulate(new UpgradeSafe(), councilConfig);
        _assertRefused(new UpgradeSafe(), councilConfig, "UpgradeSafe: already on the target version");
    }

    /// @notice The template only accepts versions that it has an official migration contract for.
    function test_unsupportedVersion_reverts() public {
        _assertRefused(
            new UpgradeSafe(),
            string.concat(SECURITY_COUNCIL_CONFIG, 'targetVersion = "1.5.0"\n'),
            "UpgradeSafe: unsupported target version"
        );
    }

    /// @notice Safe's 4337 module is both a module and the fallback handler, so the upgrade would break it.
    function test_moduleAsFallbackHandler_reverts() public {
        _store(COUNCIL, FALLBACK_HANDLER_SLOT, address(LIVENESS_MODULE));
        _assertRefused(new UpgradeSafe(), councilConfig, "UpgradeSafe: the fallback handler is a module");
    }

    function test_unknownGuard_reverts() public {
        _store(COUNCIL, GUARD_SLOT, address(SAFER_SAFES));
        _assertRefused(new UpgradeSafe(), councilConfig, "UpgradeSafe: unsupported guard");
    }

    /// @notice The error of the migration contract is not lost.
    function test_migrationReverts_reverts() public {
        vm.etch(0x526643F69b81B008F46d95CD5ced5eC0edFFDaC6, address(new RevertingMigration()).code);
        _assertRefused(new UpgradeSafe(), councilConfig, "migration error");
    }

    /// @notice Each check of the validation fails if its value is wrong after the upgrade.
    function test_validate_reverts() public {
        UpgradeSafeHarness task = new UpgradeSafeHarness();
        VmSafe.AccountAccess[] memory accesses = _simulate(task, councilConfig);
        task.validateSafe(accesses, address(COUNCIL));

        uint256 snapshot = vm.snapshotState();
        _store(COUNCIL, SINGLETON_SLOT, 0x29fcB43b46531BcA003ddC8FCB67FFE91900C762);
        vm.expectRevert("UpgradeSafe: wrong singleton");
        task.validateSafe(accesses, address(COUNCIL));

        vm.revertToState(snapshot);
        vm.mockCall(address(COUNCIL), abi.encodeCall(IGnosisSafe.VERSION, ()), abi.encode("1.3.0"));
        vm.expectRevert("UpgradeSafe: wrong version");
        task.validateSafe(accesses, address(COUNCIL));
        vm.clearMockedCalls();

        _store(COUNCIL, FALLBACK_HANDLER_SLOT, address(SAFER_SAFES));
        vm.expectRevert("UpgradeSafe: wrong fallback handler");
        task.validateSafe(accesses, address(COUNCIL));

        vm.revertToState(snapshot);
        _addThresholdChange(accesses, COUNCIL);
        vm.expectRevert("UpgradeSafe: unexpected change in the Safe");
        task.validateSafe(accesses, address(COUNCIL));
    }

    function _execFromCouncil(address _to, bytes memory _data) internal {
        bytes32 hash = COUNCIL.getTransactionHash(
            _to, 0, _data, Enum.Operation.Call, 0, 0, 0, address(0), address(0), COUNCIL.nonce()
        );
        address[] memory owners = COUNCIL.getOwners();
        for (uint256 i = 0; i < COUNCIL.getThreshold(); i++) {
            vm.prank(owners[i]);
            COUNCIL.approveHash(hash);
        }
        bytes memory signatures = Signatures.genPrevalidatedSignatures(Signatures.getApprovers(address(COUNCIL), hash));
        COUNCIL.execTransaction(
            _to, 0, _data, Enum.Operation.Call, 0, 0, 0, address(0), payable(address(0)), signatures
        );
    }
}
