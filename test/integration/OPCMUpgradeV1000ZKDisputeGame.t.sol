// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {LibString} from "solady/utils/LibString.sol";
import {OPCMUpgradeV1000} from "src/template/OPCMUpgradeV1000.sol";
import {OPCMMigrateV1000} from "src/template/OPCMMigrateV1000.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

interface ISystemConfigZK {
    function disputeGameFactory() external view returns (address);
    function isFeatureEnabled(bytes32) external view returns (bool);
    function lastUsedOPCMVersion() external view returns (string memory);
}

interface IOptimismPortalZK {
    function anchorStateRegistry() external view returns (address);
    function ethLockbox() external view returns (address);
}

interface IDisputeGameFactoryZK {
    function gameImpls(uint32) external view returns (address);
}

interface IAnchorStateRegistryZK {
    function respectedGameType() external view returns (uint32);
}

/// @notice Runs the U22 sequence on a Sepolia fork with the 048 and 049 example tasks and the v10 OPCM they point at:
/// upgrade -> migrate -> re-runs on the migrated set. ZK_DISPUTE_GAME stays unregistered throughout, and a re-run that
/// enables it is refused, so the OPCM never wires its bundled SP1 verifier.
contract OPCMUpgradeV1000ZKDisputeGameTest is Test {
    using LibString for string;

    string constant UPGRADE_CONFIG = "test/tasks/example/sep/048-opcm-upgrade-v1000/config.toml";
    string constant MIGRATE_CONFIG = "test/tasks/example/sep/049-opcm-migrate-v1000/config.toml";
    string constant TESTING_DIRECTORY = "opcm-upgrade-v1000-zk";
    uint256 internal constant FORK_BLOCK_NUMBER = 12_162_600;

    address internal constant FOUNDATION_UPGRADE_SAFE = 0xDEe57160aAfCF04c34C887B5962D0a69676d3C8B;

    address internal constant UNICHAIN_SEPOLIA_SYSTEM_CONFIG = 0xaeE94b9aB7752D3F7704bDE212c0C6A0b701571D;
    address internal constant UNICHAIN_SEPOLIA_PORTAL = 0x0d83dab629f0e0F9d36c0Cbc89B69a489f0751bD;
    address internal constant OP_SEPOLIA_SYSTEM_CONFIG = 0x034edD2A225f7f429A63E0f1D2084B9E0A93b538;
    address internal constant OP_SEPOLIA_PORTAL = 0x16Fc5058F25648194471939df75CF27A2fdC48BC;

    uint32 internal constant SUPER_PERMISSIONED = 5;
    uint32 internal constant SUPER_CANNON_KONA = 9;
    uint32 internal constant ZK_DISPUTE_GAME = 10;
    bytes32 internal constant INTEROP = "INTEROP";

    string constant RESPECT_SUPER_CANNON_KONA = "startingRespectedGameType = 9 # SUPER_CANNON_KONA, unchanged";
    // Only the 048 config's first entry (Unichain Sepolia) has this comment above its expected errors.
    string constant FIRST_ENTRY_HEADER =
        "# Live validator output captured during simulation against the v10 OPCM.\nexpectedValidationErrors = \"\"\n";

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("sepolia"), FORK_BLOCK_NUMBER);
    }

    /// @notice upgrade (048) -> migrate (049) -> re-runs on the migrated set, with the guards between.
    function test_u22_flow() public {
        _simulateUpgrade(UPGRADE_CONFIG);
        for (uint256 i = 0; i < 2; i++) {
            address sysCfg = _systemConfigs()[i];
            assertEq(ISystemConfigZK(sysCfg).lastUsedOPCMVersion(), "10.0.0");
            assertFalse(ISystemConfigZK(sysCfg).isFeatureEnabled(INTEROP));
            assertEq(_respectedGameType(_portals()[i]), SUPER_CANNON_KONA);
            assertTrue(_dgf(sysCfg).gameImpls(SUPER_CANNON_KONA) != address(0));
            assertEq(_dgf(sysCfg).gameImpls(ZK_DISPUTE_GAME), address(0));
        }
        assertTrue(_dgf(UNICHAIN_SEPOLIA_SYSTEM_CONFIG) != _dgf(OP_SEPOLIA_SYSTEM_CONFIG), "dgfs shared before migrate");

        new OPCMMigrateV1000().simulate(MIGRATE_CONFIG, FOUNDATION_UPGRADE_SAFE);
        _assertMigrated();
        IDisputeGameFactoryZK shared = _dgf(OP_SEPOLIA_SYSTEM_CONFIG);
        assertEq(shared.gameImpls(ZK_DISPUTE_GAME), address(0), "migrate registered ZK_DISPUTE_GAME");

        // Re-runs use 048 without its nonce overrides, which only apply to the first task at FORK_BLOCK_NUMBER.
        string memory rerun = _withoutStateOverrides(vm.readFile(UPGRADE_CONFIG));

        _assertSimulateReverts(
            "zk-enabled",
            _enableZK(rerun),
            "OPCMUpgradeV1000: ZK_DISPUTE_GAME cannot be enabled: the OPCM's SP1 verifier uses BN254"
        );

        // Both upgrade() calls rewrite the shared factory, so the entries must agree.
        _assertSimulateReverts(
            "differing-configs",
            _edit(
                rerun,
                string.concat(FIRST_ENTRY_HEADER, "startingRespectedGameType = 9"),
                string.concat(FIRST_ENTRY_HEADER, "startingRespectedGameType = 5")
            ),
            "OPCMUpgradeV1000: chains sharing a DisputeGameFactory must use identical game configs"
        );

        _simulateEditedUpgrade("fallback", _edit(rerun, RESPECT_SUPER_CANNON_KONA, "startingRespectedGameType = 5"));
        assertEq(_respectedGameType(OP_SEPOLIA_PORTAL), SUPER_PERMISSIONED);
        assertEq(_respectedGameType(UNICHAIN_SEPOLIA_PORTAL), SUPER_PERMISSIONED);
        assertTrue(shared.gameImpls(SUPER_CANNON_KONA) != address(0), "fallback removed SUPER_CANNON_KONA");
        assertEq(shared.gameImpls(ZK_DISPUTE_GAME), address(0), "fallback registered ZK_DISPUTE_GAME");
    }

    function _assertMigrated() internal view {
        assertEq(address(_dgf(UNICHAIN_SEPOLIA_SYSTEM_CONFIG)), address(_dgf(OP_SEPOLIA_SYSTEM_CONFIG)), "shared dgf");
        assertEq(
            IOptimismPortalZK(UNICHAIN_SEPOLIA_PORTAL).anchorStateRegistry(),
            IOptimismPortalZK(OP_SEPOLIA_PORTAL).anchorStateRegistry(),
            "shared asr"
        );
        assertEq(
            IOptimismPortalZK(UNICHAIN_SEPOLIA_PORTAL).ethLockbox(),
            IOptimismPortalZK(OP_SEPOLIA_PORTAL).ethLockbox(),
            "shared lockbox"
        );
        assertTrue(ISystemConfigZK(UNICHAIN_SEPOLIA_SYSTEM_CONFIG).isFeatureEnabled(INTEROP));
        assertTrue(ISystemConfigZK(OP_SEPOLIA_SYSTEM_CONFIG).isFeatureEnabled(INTEROP));
        assertEq(_respectedGameType(OP_SEPOLIA_PORTAL), SUPER_CANNON_KONA);
    }

    function _simulateUpgrade(string memory config) internal {
        new OPCMUpgradeV1000().simulate(config, FOUNDATION_UPGRADE_SAFE);
    }

    /// @notice Simulates an edited upgrade config from a temporary file, then deletes the file.
    function _simulateEditedUpgrade(string memory name, string memory config) internal {
        string memory path = _write(name, config);
        _simulateUpgrade(path);
        MultisigTaskTestHelper.removeFile(path);
    }

    /// @notice Simulates `config` from a temporary file and expects it to revert with `reason`.
    function _assertSimulateReverts(string memory name, string memory config, string memory reason) internal {
        string memory path = _write(name, config);
        OPCMUpgradeV1000 task = new OPCMUpgradeV1000();
        vm.expectRevert(bytes(reason));
        task.simulate(path, FOUNDATION_UPGRADE_SAFE);
        MultisigTaskTestHelper.removeFile(path);
    }

    /// @notice Turns ZK_DISPUTE_GAME on in every entry of the 048 config with the U22 kona-sp1 vkey and placeholder
    /// durations and bonds, and respects it. SUPER_CANNON_KONA stays registered.
    function _enableZK(string memory config) internal pure returns (string memory) {
        config = _edit(
            config,
            "zkEnabled = false",
            string.concat(
                "zkChallengerBond = 1000000000000000000\nzkEnabled = true\nzkInitBond = 80000000000000000\n",
                "zkMaxChallengeDuration = 604800\nzkMaxProveDuration = 259200\n",
                "zkPrestate = \"0x0073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d71562\""
            )
        );
        return _edit(config, RESPECT_SUPER_CANNON_KONA, "startingRespectedGameType = 10");
    }

    /// @notice Drops the `[stateOverrides]` section, which pins the safe nonces at FORK_BLOCK_NUMBER.
    function _withoutStateOverrides(string memory config) internal pure returns (string memory) {
        uint256 start = config.indexOf("\n[stateOverrides]");
        assertTrue(start != LibString.NOT_FOUND, "no stateOverrides section");
        return config.slice(0, start + 1);
    }

    function _dgf(address sysCfg) internal view returns (IDisputeGameFactoryZK) {
        return IDisputeGameFactoryZK(ISystemConfigZK(sysCfg).disputeGameFactory());
    }

    function _respectedGameType(address portal) internal view returns (uint32) {
        return IAnchorStateRegistryZK(IOptimismPortalZK(portal).anchorStateRegistry()).respectedGameType();
    }

    function _systemConfigs() internal pure returns (address[2] memory) {
        return [UNICHAIN_SEPOLIA_SYSTEM_CONFIG, OP_SEPOLIA_SYSTEM_CONFIG];
    }

    function _portals() internal pure returns (address[2] memory) {
        return [UNICHAIN_SEPOLIA_PORTAL, OP_SEPOLIA_PORTAL];
    }

    /// @notice Returns `config` with `from` replaced by `to`, failing if `from` is not found.
    function _edit(string memory config, string memory from, string memory to) internal pure returns (string memory) {
        string memory edited = vm.replace(config, from, to);
        assertTrue(keccak256(bytes(edited)) != keccak256(bytes(config)), "test config edit did not apply");
        return edited;
    }

    /// @notice Writes `config` to a temporary test config file and returns its path.
    function _write(string memory name, string memory config) internal returns (string memory) {
        return MultisigTaskTestHelper.createTempTomlFile(config, TESTING_DIRECTORY, name);
    }
}
