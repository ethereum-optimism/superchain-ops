// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {OPCMUpgradeV1100, IOPContractsManagerV1100} from "src/template/OPCMUpgradeV1100.sol";
import {SuperchainAddressRegistry} from "src/SuperchainAddressRegistry.sol";
import {Action} from "src/libraries/MultisigTypes.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

contract OPCMUpgradeV1100SetupHarness is OPCMUpgradeV1100 {
    function setupForTest(string memory configPath) external {
        superchainAddrRegistry = new SuperchainAddressRegistry(configPath);
        _templateSetup(configPath, address(0));
    }

    function bridgeHookOf(uint256 chainId) external view returns (address) {
        return upgrades[chainId].bridgeHook;
    }
}

/// @notice Exercises the `_templateSetup` checks of OPCMUpgradeV1100 against the 050 and 051 example tasks.
/// @dev Forks Sepolia at the tasks' pinned block, where all four chains are on op-contracts/v10 (10.0.0), the
/// op-contracts/v11.0.0-rc.1 OPCM in the example configs exists, and 050's ComplianceModule is configured for Ink
/// Sepolia.
contract OPCMUpgradeV1100SetupValidationTest is Test {
    string constant CONFIG = "test/tasks/example/sep/050-opcm-upgrade-v1100/config.toml";
    string constant INTEROP_CONFIG = "test/tasks/example/sep/051-opcm-upgrade-v1100-interop/config.toml";
    string constant TESTING_DIRECTORY = "opcm-upgrade-v1100";
    uint256 internal constant FORK_BLOCK_NUMBER = 12_439_370;

    address internal constant SUPERCHAIN_CONFIG = 0xC2Be75506d5724086DEB7245bd260Cc9753911Be;
    address internal constant FOUNDATION_UPGRADE_SAFE = 0xDEe57160aAfCF04c34C887B5962D0a69676d3C8B;
    string constant TEMPLATE_NAME = 'templateName = "OPCMUpgradeV1100"';
    string constant SKIP_UPGRADE_SUPERCHAIN = 'templateName = "OPCMUpgradeV1100"\nskipUpgradeSuperchain = true';
    string constant SKIP_UPGRADE_SUPERCHAIN_ERR =
        "OPCMUpgradeV1100: skipUpgradeSuperchain requires SuperchainConfig at or above the OPCM's version";

    address internal constant OPCM = 0xADaaE164A3606235D5B2cc651E7c9ECAD15bD806;
    string constant EXAMPLE_OPCM = 'OPCM = "0xADaaE164A3606235D5B2cc651E7c9ECAD15bD806"';
    // op-contracts/v10.0.0 OPCM on Sepolia, version 10.0.0: the release the chains are on (sep/130).
    string constant SEPOLIA_OPCM_V1000 = 'OPCM = "0x91C167C7AfBd0D0ACc0AA7e4525e90B5CCcb76A7"';

    string constant EXAMPLE_PRESTATE =
        'cannonKonaPrestate = "0x034589520fac03115a1d2f1dc8ae3632c15593d4b084a6bbb985966f20fed93d"';
    // op-program 1.9.0 `interop` prestate: listed in the registry, but not as `cannon64-kona-interop`.
    string constant OP_PROGRAM_INTEROP_PRESTATE =
        'cannonKonaPrestate = "0x03b985a286da46ca88c0a965a53942daade9ffe1ae6b854a8f2d083df1cfaf59"';

    // 050's ComplianceModule, configured for Ink Sepolia's portal.
    address internal constant HOOK = 0x8bF9845dD1D705dE016cd6D09c4b466473E4C447;
    string constant EXAMPLE_HOOK = 'bridgeHook = "0x8bF9845dD1D705dE016cd6D09c4b466473E4C447"';

    // Ink Sepolia's portal, SystemConfig, DisputeGameFactory and the factory's `gameImpls` mapping slot.
    address internal constant INK_PORTAL = 0x5c1d29C6c9C8b0800692acC95D700bcb4966A1d7;
    address internal constant INK_SYSTEM_CONFIG = 0x05C993e60179f28bF649a2Bb5b00b5F4283bD525;
    address internal constant INK_DISPUTE_GAME_FACTORY = 0x860e626c700AF381133D9f4aF31412A2d1DB3D5d;
    address internal constant INK_SUPER_CANNON_KONA_IMPL = 0x4dEB67dfFB9030d8cbf8F067dF7b1a99db4cb7e8;
    uint256 internal constant GAME_IMPLS_SLOT = 101;

    address internal constant MINATO_PORTAL = 0x65ea1489741A5D72fFdD8e6485B216bBdcC15Af3;
    address internal constant UNICHAIN_PORTAL = 0x0d83dab629f0e0F9d36c0Cbc89B69a489f0751bD;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("sepolia"), FORK_BLOCK_NUMBER);
    }

    /// @notice Setup reads each chain's SUPER_PERMISSIONED proposer from its live game, each chain's `bridgeHook`
    /// from the config, and each portal's hook before the upgrade.
    function test_setup_succeeds_and_reads_live_proposers() public {
        OPCMUpgradeV1100SetupHarness harness = new OPCMUpgradeV1100SetupHarness();
        harness.setupForTest(CONFIG);
        assertEq(harness.chainsToUpgrade(0), 763373);
        assertEq(harness.chainsToUpgrade(1), 1946);
        assertEq(address(harness.opcm()), OPCM);
        assertEq(harness.superPermissionedProposer(763373), 0x2282d49d805333D8cd6ddda52B32aC07d6e4e51B);
        assertEq(harness.superPermissionedProposer(1946), 0x2D26BC523C27F698De9A0eFccd301bbeA2152e0F);
        assertEq(harness.bridgeHookOf(763373), HOOK);
        assertEq(harness.bridgeHookOf(1946), address(0));
        assertEq(harness.preUpgradeBridgeHook(763373), address(0));
        assertEq(harness.preUpgradeBridgeHook(1946), address(0));
    }

    /// @dev The upgrade re-sets the SUPER_CANNON_KONA bond from config: a value that differs from the chain's
    /// current bond is rejected, not applied.
    function test_rejects_super_cannon_kona_bond_that_differs_from_chain() public {
        _assertSetupReverts(
            "wrong-sck-bond",
            "superCannonKonaInitBond = 80000000000000000",
            "superCannonKonaInitBond = 90000000000000000",
            "OPCMUpgradeV1100: superCannonKonaInitBond must equal the chain's current SUPER_CANNON_KONA bond"
        );
    }

    function test_rejects_cannon_kona_prestate_not_in_registry_as_cannon64_kona_interop() public {
        _assertSetupReverts(
            "op-program-prestate",
            EXAMPLE_PRESTATE,
            OP_PROGRAM_INTEROP_PRESTATE,
            "OPCMUpgradeV1100: cannonKonaPrestate is not a cannon64-kona-interop prestate in the registry for chain 763373"
        );
    }

    /// @dev ZK_DISPUTE_GAME is refused, even with a kona-sp1 vkey.
    function test_rejects_zk_dispute_game() public {
        string memory config =
            _enableZK(vm.readFile(CONFIG), "0x0073def5ff73ea4fa3adb828fa0839943e1fbf439e669779c66dcea387d71562");
        _expectSetupRevert(
            _write("zk-enabled", config),
            "OPCMUpgradeV1100: ZK_DISPUTE_GAME cannot be enabled: the OPCM's SP1 verifier uses BN254"
        );
    }

    /// @dev Chains listed in `skipPrestateRegistryCheckChainIds` (custom prestates) bypass the check.
    function test_skip_list_bypasses_registry_prestate_check() public {
        string memory config = _edit(vm.readFile(CONFIG), EXAMPLE_PRESTATE, OP_PROGRAM_INTEROP_PRESTATE);
        config = _edit(
            config, TEMPLATE_NAME, string.concat(TEMPLATE_NAME, "\nskipPrestateRegistryCheckChainIds = [763373, 1946]")
        );
        OPCMUpgradeV1100SetupHarness harness = new OPCMUpgradeV1100SetupHarness();
        string memory path = _write("skip-prestate-check", config);
        harness.setupForTest(path);
        MultisigTaskTestHelper.removeFile(path);
        assertEq(harness.chainsToUpgrade(0), 763373);
    }

    /// @dev The template always disables CANNON_KONA (8), so a chain still running it is refused rather than losing the
    /// game silently. A fake type 0 or 1 game would fail earlier, in the address registry that reads their args.
    function test_rejects_chain_with_legacy_game() public {
        bytes32 sckSlot = keccak256(abi.encode(uint256(9), GAME_IMPLS_SLOT));
        assertEq(
            address(uint160(uint256(vm.load(INK_DISPUTE_GAME_FACTORY, sckSlot)))),
            INK_SUPER_CANNON_KONA_IMPL,
            "gameImpls slot"
        );
        vm.store(
            INK_DISPUTE_GAME_FACTORY,
            keccak256(abi.encode(uint256(8), GAME_IMPLS_SLOT)),
            bytes32(uint256(uint160(INK_SUPER_CANNON_KONA_IMPL)))
        );
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: legacy game types (0, 1, 8) must already be retired");
    }

    /// @dev v11 cannot deploy an ETHLockbox, so a chain without one is refused.
    function test_rejects_chain_without_lockbox() public {
        vm.mockCall(INK_PORTAL, abi.encodeWithSignature("ethLockbox()"), abi.encode(address(0)));
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: chain has no ETHLockbox");
    }

    /// @dev With the ETH_LOCKBOX feature off, the OPCM would also move the portal's ETH.
    function test_rejects_chain_with_lockbox_feature_off() public {
        vm.mockCall(
            INK_SYSTEM_CONFIG,
            abi.encodeWithSignature("isFeatureEnabled(bytes32)", bytes32("ETH_LOCKBOX")),
            abi.encode(false)
        );
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: ETH_LOCKBOX feature not enabled");
    }

    /// @dev The v10 OPCM is a real contract on Sepolia, so the version gate is what rejects it.
    function test_rejects_non_v11_opcm() public {
        _assertSetupReverts("v10-opcm", EXAMPLE_OPCM, SEPOLIA_OPCM_V1000, "OPCMUpgradeV1100: incorrect OPCM version");
    }

    /// @dev Only the exact release version is accepted: a dev build with a higher patch passes the on-chain sequence
    /// gate and would lock the chains out of the release OPCM.
    function test_rejects_other_v11_opcm_version() public {
        vm.mockCall(OPCM, abi.encodeWithSignature("version()"), abi.encode("11.0.4"));
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: incorrect OPCM version");
    }

    function test_rejects_opcm_with_dev_features() public {
        vm.mockCall(OPCM, abi.encodeWithSignature("devFeatureBitmap()"), abi.encode(bytes32(uint256(1))));
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: OPCM has dev features enabled");
    }

    function test_rejects_chain_the_opcm_does_not_permit() public {
        vm.mockCall(
            OPCM, abi.encodeWithSignature("isPermittedUpgradeSequence(address)", INK_SYSTEM_CONFIG), abi.encode(false)
        );
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: OPCM does not permit upgrading this chain");
    }

    /// @dev Replacing a hook is out of scope: a portal with a hook refuses a new one; leaving `bridgeHook` out keeps it.
    function test_rejects_new_hook_on_portal_with_a_hook() public {
        vm.mockCall(INK_PORTAL, abi.encodeWithSignature("bridgeHook()"), abi.encode(address(0xB00C)));
        _expectSetupRevert(
            CONFIG, "OPCMUpgradeV1100: portal already has a bridge hook; omit bridgeHook in config to keep it"
        );
    }

    function test_rejects_hook_without_code() public {
        _assertSetupReverts(
            "hook-without-code",
            EXAMPLE_HOOK,
            'bridgeHook = "0x000000000000000000000000000000000000dEaD"',
            "OPCMUpgradeV1100: bridgeHook has no code"
        );
    }

    /// @dev Ink Sepolia's real module configured on Minato: no mock needed.
    function test_rejects_hook_bound_to_another_portal() public {
        _assertSetupReverts(
            "hook-other-portal",
            "# No bridgeHook: the portal keeps its current hook (none).",
            EXAMPLE_HOOK,
            "OPCMUpgradeV1100: bridgeHook is bound to another portal"
        );
    }

    function test_rejects_hook_on_custom_gas_token_chain() public {
        vm.mockCall(
            INK_SYSTEM_CONFIG,
            abi.encodeWithSignature("isFeatureEnabled(bytes32)", bytes32("CUSTOM_GAS_TOKEN")),
            abi.encode(true)
        );
        _expectSetupRevert(CONFIG, "OPCMUpgradeV1100: bridge hook not supported with a custom gas token");
    }

    /// @dev Unichain Sepolia (051) really has INTEROP. The module is bound to Ink Sepolia, so its `portal()` is
    /// mocked to Unichain's to get past the wiring check and reach the INTEROP one.
    function test_rejects_new_hook_on_interop_chain() public {
        vm.mockCall(HOOK, abi.encodeWithSignature("portal()"), abi.encode(UNICHAIN_PORTAL));
        string memory config = _edit(
            vm.readFile(INTEROP_CONFIG),
            "[[opcmUpgrades]]\nchainId = 1301\n",
            string.concat("[[opcmUpgrades]]\nchainId = 1301\n", EXAMPLE_HOOK, "\n")
        );
        _expectSetupRevert(
            _write("hook-on-interop", config), "OPCMUpgradeV1100: bridge hook not supported on INTEROP chains"
        );
    }

    /// @dev The OPCM checks INTEROP only for a new hook. The template also refuses a hook set earlier.
    function test_rejects_kept_hook_on_interop_chain() public {
        vm.mockCall(UNICHAIN_PORTAL, abi.encodeWithSignature("bridgeHook()"), abi.encode(HOOK));
        _expectSetupRevert(INTEROP_CONFIG, "OPCMUpgradeV1100: bridge hook not supported on INTEROP chains");
    }

    /// @dev On an eligible chain, a hook set earlier is kept without a `bridgeHook` entry.
    function test_accepts_kept_hook_on_eligible_chain() public {
        vm.mockCall(MINATO_PORTAL, abi.encodeWithSignature("bridgeHook()"), abi.encode(address(0xB00C)));
        OPCMUpgradeV1100SetupHarness harness = new OPCMUpgradeV1100SetupHarness();
        harness.setupForTest(CONFIG);
        assertEq(harness.preUpgradeBridgeHook(1946), address(0xB00C));
    }

    /// @dev The OPCM only requires the SuperchainConfig not to be behind its SuperchainConfig implementation (2.5.0 in
    /// v11). Setup accepts one at that version or one a later release moved ahead, and refuses one that is behind.
    function test_skipUpgradeSuperchain_requires_superchain_config_not_behind_opcm() public {
        string memory path =
            _write("skip-upgrade-superchain", _edit(vm.readFile(CONFIG), TEMPLATE_NAME, SKIP_UPGRADE_SUPERCHAIN));
        OPCMUpgradeV1100SetupHarness harness = new OPCMUpgradeV1100SetupHarness();
        harness.setupForTest(path);
        assertTrue(harness.skipUpgradeSuperchain());

        vm.mockCall(SUPERCHAIN_CONFIG, abi.encodeWithSignature("version()"), abi.encode("2.6.0"));
        new OPCMUpgradeV1100SetupHarness().setupForTest(path);

        vm.mockCall(SUPERCHAIN_CONFIG, abi.encodeWithSignature("version()"), abi.encode("2.4.9"));
        _expectSetupRevert(path, SKIP_UPGRADE_SUPERCHAIN_ERR);
    }

    /// @notice With `skipUpgradeSuperchain`, the task only calls upgrade() for each chain and leaves the
    /// SuperchainConfig off the storage-write allowlist. simulate() fails on any write outside the allowlist, so it
    /// also shows that nothing writes to the SuperchainConfig.
    function test_skipUpgradeSuperchain_build_omits_upgradeSuperchain() public {
        string memory path =
            _write("skip-upgrade-superchain-build", _edit(vm.readFile(CONFIG), TEMPLATE_NAME, SKIP_UPGRADE_SUPERCHAIN));
        address[] memory childSafes = new address[](1);
        childSafes[0] = FOUNDATION_UPGRADE_SAFE;
        OPCMUpgradeV1100 task = new OPCMUpgradeV1100();
        (, Action[] memory actions,,) = task.simulate(path, childSafes);
        MultisigTaskTestHelper.removeFile(path);

        assertEq(actions.length, 2);
        for (uint256 i = 0; i < actions.length; i++) {
            assertEq(bytes4(actions[i].arguments), IOPContractsManagerV1100.upgrade.selector);
        }
        assertEq(task.superchainAddrRegistry().getAddress("SuperchainConfig", 763373), SUPERCHAIN_CONFIG);
        address[] memory allowed = task.getAllowedStorageAccess();
        for (uint256 i = 0; i < allowed.length; i++) {
            assertTrue(allowed[i] != SUPERCHAIN_CONFIG, "SuperchainConfig is allowlisted");
        }
    }

    /// @notice The actions are upgradeSuperchain, then one upgrade per chain. Ink Sepolia's carries the hook
    /// instruction and Minato's does not.
    function test_build_sends_hook_only_for_hooked_chain() public {
        address[] memory childSafes = new address[](1);
        childSafes[0] = FOUNDATION_UPGRADE_SAFE;
        OPCMUpgradeV1100 task = new OPCMUpgradeV1100();
        (, Action[] memory actions,,) = task.simulate(CONFIG, childSafes);
        assertEq(actions.length, 3);
        assertEq(bytes4(actions[0].arguments), IOPContractsManagerV1100.upgradeSuperchain.selector);
        IOPContractsManagerV1100.UpgradeInput memory ink = _decodeUpgrade(actions[1].arguments);
        IOPContractsManagerV1100.UpgradeInput memory minato = _decodeUpgrade(actions[2].arguments);
        assertEq(address(ink.systemConfig), INK_SYSTEM_CONFIG);
        assertEq(ink.extraInstructions.length, 2);
        assertEq(ink.extraInstructions[1].key, "overrides.cfg.bridgeHook");
        assertEq(abi.decode(ink.extraInstructions[1].data, (address)), HOOK);
        assertEq(minato.extraInstructions.length, 1);
    }

    /// @dev A game's fields default to zero when omitted, so an enabled game missing one is refused rather than
    /// upgraded with a zero value.
    function test_rejects_enabled_game_with_omitted_field() public {
        _assertSetupReverts(
            "omitted-sck-bond",
            "superCannonKonaInitBond = 80000000000000000 # 0.08 ETH, the chain's current SUPER_CANNON_KONA bond\n",
            "",
            "OPCMUpgradeV1100: superCannonKonaInitBond is zero"
        );
    }

    /// @dev Narrow fields are range-checked, not truncated: 2^32 + 9 would otherwise read as 9.
    function test_rejects_out_of_range_respected_game_type() public {
        _assertSetupReverts(
            "respected-game-type-overflow",
            "startingRespectedGameType = 9 # SUPER_CANNON_KONA, unchanged",
            "startingRespectedGameType = 4294967305",
            "SafeCast: value doesn't fit in 32 bits"
        );
    }

    /// @notice Strips the selector from an `upgrade` call and decodes its input.
    function _decodeUpgrade(bytes memory data) internal pure returns (IOPContractsManagerV1100.UpgradeInput memory) {
        assertEq(bytes4(data), IOPContractsManagerV1100.upgrade.selector);
        bytes memory args = new bytes(data.length - 4);
        for (uint256 i = 0; i < args.length; i++) {
            args[i] = data[i + 4];
        }
        return abi.decode(args, (IOPContractsManagerV1100.UpgradeInput));
    }

    /// @notice Turns ZK_DISPUTE_GAME on in every entry of the 050 config, with placeholder values and `prestate`.
    function _enableZK(string memory config, string memory prestate) internal pure returns (string memory) {
        return _edit(
            config,
            "zkEnabled = false",
            string.concat(
                "zkChallengerBond = 1000000000000000000\nzkEnabled = true\nzkInitBond = 80000000000000000\n",
                "zkMaxChallengeDuration = 604800\nzkMaxProveDuration = 259200\nzkPrestate = \"",
                prestate,
                "\""
            )
        );
    }

    /// @notice Writes the example config with `from` replaced by `to`, then expects setup to revert with `reason`.
    function _assertSetupReverts(string memory name, string memory from, string memory to, string memory reason)
        internal
    {
        _expectSetupRevert(_write(name, _edit(vm.readFile(CONFIG), from, to)), reason);
    }

    /// @notice Expects setup with the config at `path` to revert with `reason`, then deletes a temporary config.
    function _expectSetupRevert(string memory path, string memory reason) internal {
        OPCMUpgradeV1100SetupHarness harness = new OPCMUpgradeV1100SetupHarness();
        vm.expectRevert(bytes(reason));
        harness.setupForTest(path);
        if (
            keccak256(bytes(path)) != keccak256(bytes(CONFIG))
                && keccak256(bytes(path)) != keccak256(bytes(INTEROP_CONFIG))
        ) {
            MultisigTaskTestHelper.removeFile(path);
        }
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
