// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {VmSafe} from "forge-std/Vm.sol";

import {Action} from "src/libraries/MultisigTypes.sol";
import {ISaferSafes, MigrateToLiveness2} from "src/template/MigrateToLiveness2.sol";
import {UpgradeSafe} from "src/template/UpgradeSafe.sol";
import {SafeTemplateTest} from "test/template/SafeTemplateTest.sol";

contract MigrateToLiveness2Harness is MigrateToLiveness2 {
    function validateSafe(VmSafe.AccountAccess[] memory _accesses, address _safe) external view {
        _validate(_accesses, new Action[](0), _safe);
    }
}

/// @notice Runs the template against the real Safes on a mainnet fork, after the Security Council upgraded to 1.4.1.
contract MigrateToLiveness2Test is SafeTemplateTest {
    address constant SAFER_SAFES = 0xA8447329e52F64AED2bFc9E7a2506F7D369f483a;
    address constant LIVENESS_MODULE = 0x0454092516c9A4d636d3CAfA1e82161376C8a748;
    address constant LIVENESS_GUARD = 0x24424336F04440b1c28685a38303aC33C9D14a25;

    function setUp() public {
        vm.createSelectFork("mainnet", 26729800);
        _simulate(new UpgradeSafe(), string.concat(SECURITY_COUNCIL_CONFIG, TARGET_VERSION_CONFIG));
    }

    /// @notice A Safe without the LivenessGuard needs no current module, and can't write to the guard.
    function test_safeWithoutLivenessGuard_succeeds() public {
        // The Security Council, as if it never had the old liveness module.
        _store(COUNCIL, GUARD_SLOT, address(0));
        _store(COUNCIL, _moduleSlot(SENTINEL_MODULES), SENTINEL_MODULES);
        _store(COUNCIL, _moduleSlot(LIVENESS_MODULE), address(0));

        _simulate(new MigrateToLiveness2(), string.concat(SECURITY_COUNCIL_CONFIG, LIVENESS2_CONFIG));
        assertTrue(COUNCIL.isModuleEnabled(SAFER_SAFES));
    }

    /// @notice Otherwise, the old module would stay enabled without the guard that it depends on.
    function test_missingCurrentLivenessModule_reverts() public {
        _assertRefused(
            new MigrateToLiveness2(),
            string.concat(SECURITY_COUNCIL_CONFIG, LIVENESS2_CONFIG),
            "currentLivenessModule must be set for a Safe with the LivenessGuard"
        );
    }

    /// @notice Each check of the validation fails if its value is wrong after the migration.
    function test_validate_reverts() public {
        MigrateToLiveness2Harness task = new MigrateToLiveness2Harness();
        VmSafe.AccountAccess[] memory accesses =
            _simulate(task, string.concat(SECURITY_COUNCIL_CONFIG, LIVENESS2_CONFIG, CURRENT_LIVENESS_MODULE_CONFIG));
        task.validateSafe(accesses, address(COUNCIL));

        uint256 snapshot = vm.snapshotState();
        _store(COUNCIL, _moduleSlot(SAFER_SAFES), address(0));
        vm.expectRevert("Validation failed: SaferSafes module is not enabled");
        task.validateSafe(accesses, address(COUNCIL));

        vm.revertToState(snapshot);
        _store(COUNCIL, _moduleSlot(LIVENESS_MODULE), SENTINEL_MODULES);
        vm.expectRevert("Validation failed: Old liveness module is still enabled");
        task.validateSafe(accesses, address(COUNCIL));

        vm.revertToState(snapshot);
        _store(COUNCIL, GUARD_SLOT, LIVENESS_GUARD);
        vm.expectRevert("Validation failed: Guard was not removed");
        task.validateSafe(accesses, address(COUNCIL));

        vm.revertToState(snapshot);
        _mockLivenessConfig(1, address(FOUNDATION));
        vm.expectRevert("Validation failed: Liveness response period mismatch");
        task.validateSafe(accesses, address(COUNCIL));

        _mockLivenessConfig(2592000, address(L1PAO));
        vm.expectRevert("Validation failed: Fallback owner mismatch");
        task.validateSafe(accesses, address(COUNCIL));
    }

    function _mockLivenessConfig(uint256 _period, address _fallbackOwner) internal {
        vm.mockCall(
            SAFER_SAFES,
            abi.encodeCall(ISaferSafes.livenessSafeConfiguration, (address(COUNCIL))),
            abi.encode(ISaferSafes.ModuleConfig({livenessResponsePeriod: _period, fallbackOwner: _fallbackOwner}))
        );
    }
}
