// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {OPCMUpgradeV800} from "src/template/OPCMUpgradeV800.sol";
import {SuperchainAddressRegistry} from "src/SuperchainAddressRegistry.sol";

contract OPCMUpgradeV800SetupValidationHarness is OPCMUpgradeV800 {
    function setupForTest(string memory configPath) external {
        superchainAddrRegistry = new SuperchainAddressRegistry(configPath);
        _templateSetup(configPath, address(0));
    }
}

/// @notice Exercises the `_templateSetup` checks of OPCMUpgradeV800 against the 035 example task.
/// @dev Forks Sepolia at the task's pinned block, where the v8 OPCM in the example config exists.
contract OPCMUpgradeV800SetupValidationTest is Test {
    string constant CONFIG = "test/tasks/example/sep/035-opcm-upgrade-v800/config.toml";
    // This directory is in the .gitignore file.
    string constant TEST_CONFIG_DIR = "test-config-files";
    uint256 internal constant FORK_BLOCK_NUMBER = 11_619_054;

    // op-contracts/v8.0.0-rc.3 OPCM on Sepolia, version 8.0.1: the OPCM the example task uses.
    address internal constant OPCM = 0x6AbfAbBC793883adD5fa308A97163E8225a9f4Ca;

    uint256 internal constant SEPOLIA_DEVNET_2 = 420130015;
    uint256 internal constant SEPOLIA_DEVNET_3 = 420130018;
    uint32 internal constant ZK_DISPUTE_GAME = 10;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("sepolia"), FORK_BLOCK_NUMBER);
    }

    function test_setup_succeeds_against_v8_opcm() public {
        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        harness.setupForTest(CONFIG);
        assertEq(harness.chainsToUpgrade(0), SEPOLIA_DEVNET_2);
        assertEq(harness.chainsToUpgrade(1), SEPOLIA_DEVNET_3);
        assertEq(address(harness.opcm()), OPCM);
    }

    function test_rejects_zero_cannon_kona_prestate() public {
        _assertSetupReverts(
            "zero-prestate",
            'cannonKonaPrestate = "0x03e3a42cf9a1d116f414206c465c6cdb74556136090e7c9556329403da0f310f"',
            'cannonKonaPrestate = "0x0000000000000000000000000000000000000000000000000000000000000000"',
            "OPCMUpgradeV800: cannonKonaPrestate is zero"
        );
    }

    /// @dev The upgrade re-anchors the chain to a super root, so a zero root is rejected.
    function test_rejects_zero_starting_anchor_root() public {
        _assertSetupReverts(
            "zero-anchor-root",
            'startingAnchorRootRoot = "0xdead000000000000000000000000000000000000000000000000000000000000"',
            'startingAnchorRootRoot = "0x0000000000000000000000000000000000000000000000000000000000000000"',
            "OPCMUpgradeV800: startingAnchorRootRoot is zero"
        );
    }

    /// @dev Both `opcmUpgrades` entries name the same chain.
    function test_rejects_duplicate_chain_config() public {
        _assertSetupReverts(
            "duplicate-chain",
            "chainId = 420130018\ncannonKonaPrestate",
            "chainId = 420130015\ncannonKonaPrestate",
            "OPCMUpgradeV800: duplicate chain config"
        );
    }

    /// @dev The template carries no ZK game config, so a chain with a registered ZK_DISPUTE_GAME is rejected.
    function test_rejects_chain_with_registered_zk_dispute_game() public {
        OPCMUpgradeV800SetupValidationHarness resolved = new OPCMUpgradeV800SetupValidationHarness();
        resolved.setupForTest(CONFIG);
        address factory = resolved.superchainAddrRegistry().getAddress("DisputeGameFactoryProxy", SEPOLIA_DEVNET_2);
        vm.mockCall(factory, abi.encodeWithSignature("gameImpls(uint32)", ZK_DISPUTE_GAME), abi.encode(address(1)));

        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        vm.expectRevert(bytes("OPCMUpgradeV800: chains with a registered ZK_DISPUTE_GAME are not supported"));
        harness.setupForTest(CONFIG);
    }

    /// @dev Only an 8.0.x OPCM is accepted: the example OPCM reporting another minor version is rejected.
    function test_rejects_non_v8_0_opcm() public {
        vm.mockCall(OPCM, abi.encodeWithSignature("version()"), abi.encode("8.1.0"));
        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        vm.expectRevert(bytes("Incorrect OPCM major/minor version"));
        harness.setupForTest(CONFIG);
    }

    function test_rejects_opcm_with_zero_validator() public {
        vm.mockCall(OPCM, abi.encodeWithSignature("opcmStandardValidator()"), abi.encode(address(0)));
        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        vm.expectRevert(bytes("OPCM returned zero validator"));
        harness.setupForTest(CONFIG);
    }

    function test_rejects_opcm_validator_without_code() public {
        vm.mockCall(
            OPCM,
            abi.encodeWithSignature("opcmStandardValidator()"),
            abi.encode(0x000000000000000000000000000000000000dEaD)
        );
        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        vm.expectRevert(bytes("Validator has no code"));
        harness.setupForTest(CONFIG);
    }

    /// @notice Writes the example config with `from` replaced by `to`, then expects setup to revert with `reason`.
    function _assertSetupReverts(string memory name, string memory from, string memory to, string memory reason)
        internal
    {
        string memory config = _edit(vm.readFile(CONFIG), from, to);
        OPCMUpgradeV800SetupValidationHarness harness = new OPCMUpgradeV800SetupValidationHarness();
        vm.expectRevert(bytes(reason));
        harness.setupForTest(_write(name, config));
    }

    /// @notice Returns `config` with `from` replaced by `to`, failing if `from` is not found.
    function _edit(string memory config, string memory from, string memory to) internal pure returns (string memory) {
        string memory edited = vm.replace(config, from, to);
        assertTrue(keccak256(bytes(edited)) != keccak256(bytes(config)), "test config edit did not apply");
        return edited;
    }

    /// @notice Writes `config` to a test config file and returns its path.
    function _write(string memory name, string memory config) internal returns (string memory) {
        vm.createDir(TEST_CONFIG_DIR, true);
        string memory path = string.concat(TEST_CONFIG_DIR, "/opcm-upgrade-v800-", name, ".toml");
        vm.writeFile(path, config);
        return path;
    }
}
