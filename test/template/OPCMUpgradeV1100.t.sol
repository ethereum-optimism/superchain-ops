// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {LibString} from "solady/utils/LibString.sol";
import {Claim} from "@eth-optimism-bedrock/src/dispute/lib/Types.sol";
import {OPCMUpgradeV1100, IOPContractsManagerV1100} from "src/template/OPCMUpgradeV1100.sol";

contract OPCMUpgradeV1100PureHarness is OPCMUpgradeV1100 {
    function checkConfigFields(OPCMUpgrade memory u) external pure {
        _checkConfigFields(u);
    }

    function buildOneGameConfig(address proposer, uint32 gt, OPCMUpgrade memory u)
        external
        pure
        returns (IOPContractsManagerV1100.DisputeGameConfig memory)
    {
        return _buildOneGameConfig(proposer, gt, u);
    }

    function decodeZKTiming(bytes memory args) external pure returns (uint64, uint64, uint256) {
        return _decodeZKTiming(args);
    }

    function gameConfigHash(OPCMUpgrade memory u) external pure returns (bytes32) {
        return _gameConfigHash(u);
    }

    function versionLt(string memory a, string memory b) external pure returns (bool) {
        return _versionLt(a, b);
    }

    function hasPreBedrockHistory(uint256 chainId) external pure returns (bool) {
        return _hasPreBedrockHistory(chainId);
    }

    /// @dev `_buildExtraInstructions` reads `upgrades`, which `_templateSetup` fills from the task config.
    function setUpgrade(OPCMUpgrade memory u) external {
        upgrades[u.chainId] = u;
    }

    function buildExtraInstructions(uint256 chainId)
        external
        view
        returns (IOPContractsManagerV1100.ExtraInstruction[] memory)
    {
        return _buildExtraInstructions(chainId);
    }
}

/// @notice Fork-free checks of the template's config rules, ZK_DISPUTE_GAME encodings, pre-Bedrock chain list and
/// bridge hook instruction. The fork tests in OPCMUpgradeV1100Setup.t.sol and
/// test/integration/OPCMUpgradeV1100BridgeHook.t.sol run the template against the v11 OPCM on Sepolia.
contract OPCMUpgradeV1100Test is Test {
    using stdToml for string;

    string constant RGT_ERR =
        "OPCMUpgradeV1100: startingRespectedGameType must be an enabled super game type (5, 9 or 10)";
    string constant SCK_DISABLED_ERR =
        "OPCMUpgradeV1100: disabled SUPER_CANNON_KONA must have zero cannonKonaPrestate and superCannonKonaInitBond";
    string constant ZK_DISABLED_ERR = "OPCMUpgradeV1100: disabled ZK_DISPUTE_GAME must have zero zk fields";
    string constant ZK_REFUSED_ERR =
        "OPCMUpgradeV1100: ZK_DISPUTE_GAME cannot be enabled: the OPCM's SP1 verifier uses BN254";

    OPCMUpgradeV1100PureHarness internal harness;

    function setUp() public {
        harness = new OPCMUpgradeV1100PureHarness();
    }

    /// @dev Both games enabled, respecting ZK_DISPUTE_GAME: well-formed for the OPCM, but the template refuses ZK.
    function _valid() internal pure returns (OPCMUpgradeV1100.OPCMUpgrade memory u) {
        u.cannonKonaPrestate = Claim.wrap(bytes32(uint256(0x03)));
        u.chainId = 10;
        u.startingRespectedGameType = 10;
        u.superCannonKonaEnabled = true;
        u.superCannonKonaInitBond = 0.08 ether;
        u.zkChallengerBond = 1 ether;
        u.zkEnabled = true;
        u.zkInitBond = 0.08 ether;
        u.zkMaxChallengeDuration = 604800;
        u.zkMaxProveDuration = 259200;
        u.zkPrestate = Claim.wrap(bytes32(uint256(0x007a)));
    }

    function _sckOff(OPCMUpgradeV1100.OPCMUpgrade memory u)
        internal
        pure
        returns (OPCMUpgradeV1100.OPCMUpgrade memory)
    {
        u.superCannonKonaEnabled = false;
        u.cannonKonaPrestate = Claim.wrap(bytes32(0));
        u.superCannonKonaInitBond = 0;
        return u;
    }

    function _zkOff(OPCMUpgradeV1100.OPCMUpgrade memory u)
        internal
        pure
        returns (OPCMUpgradeV1100.OPCMUpgrade memory)
    {
        u.zkEnabled = false;
        u.zkPrestate = Claim.wrap(bytes32(0));
        u.zkMaxChallengeDuration = 0;
        u.zkMaxProveDuration = 0;
        u.zkChallengerBond = 0;
        u.zkInitBond = 0;
        return u;
    }

    function _expectConfigRevert(OPCMUpgradeV1100.OPCMUpgrade memory u, string memory err) internal {
        vm.expectRevert(bytes(err));
        harness.checkConfigFields(u);
    }

    /// @notice The respected game type must be SUPER_PERMISSIONED or an enabled SUPER_CANNON_KONA.
    function test_checkConfigFields_respectedGameTypeMustBeEnabled() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        harness.checkConfigFields(u);
        u.startingRespectedGameType = 5;
        harness.checkConfigFields(_zkOff(_sckOff(u)));

        u = _zkOff(_valid());
        _expectConfigRevert(u, RGT_ERR);

        u = _sckOff(_valid());
        u.startingRespectedGameType = 9;
        _expectConfigRevert(u, RGT_ERR);

        u = _valid();
        u.startingRespectedGameType = 1;
        _expectConfigRevert(u, RGT_ERR);
    }

    /// @notice An enabled SUPER_CANNON_KONA needs a prestate and a bond; a disabled one must have neither.
    function test_checkConfigFields_superCannonKonaFields() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _valid();
        u.cannonKonaPrestate = Claim.wrap(bytes32(0));
        _expectConfigRevert(u, "OPCMUpgradeV1100: cannonKonaPrestate is zero");

        u = _valid();
        u.superCannonKonaInitBond = 0;
        _expectConfigRevert(u, "OPCMUpgradeV1100: superCannonKonaInitBond is zero");

        u = _sckOff(_valid());
        u.cannonKonaPrestate = Claim.wrap(bytes32(uint256(1)));
        _expectConfigRevert(u, SCK_DISABLED_ERR);

        u = _sckOff(_valid());
        u.superCannonKonaInitBond = 1;
        _expectConfigRevert(u, SCK_DISABLED_ERR);
    }

    /// @notice ZK_DISPUTE_GAME is refused whether or not it would be respected: the OPCM would wire it to its bundled
    /// SP1 PLONK verifier, which relies on BN254.
    function test_checkConfigFields_rejectsZKDisputeGame() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _valid();
        _expectConfigRevert(u, ZK_REFUSED_ERR);
        u.startingRespectedGameType = 9;
        _expectConfigRevert(u, ZK_REFUSED_ERR);
    }

    /// @notice A disabled ZK_DISPUTE_GAME must leave every ZK field at zero.
    function test_checkConfigFields_disabledZKMustBeZero() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        harness.checkConfigFields(u);

        u.zkInitBond = 1;
        _expectConfigRevert(u, ZK_DISABLED_ERR);
        u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        u.zkMaxProveDuration = 1;
        _expectConfigRevert(u, ZK_DISABLED_ERR);
        u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        u.zkPrestate = Claim.wrap(bytes32(uint256(1)));
        _expectConfigRevert(u, ZK_DISABLED_ERR);
    }

    /// @notice The ZK_DISPUTE_GAME config is the 128-byte `ZKDisputeGameConfig` the OPCM requires, and a disabled
    /// game is sent with empty args and no bond.
    function test_buildOneGameConfig_zkEncoding() public view {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _valid();
        IOPContractsManagerV1100.DisputeGameConfig memory cfg = harness.buildOneGameConfig(address(1), 10, u);
        assertTrue(cfg.enabled);
        assertEq(cfg.gameType, 10);
        assertEq(cfg.initBond, u.zkInitBond);
        assertEq(cfg.gameArgs.length, 128);
        (bytes32 prestate, uint64 maxChallenge, uint64 maxProve, uint256 challengerBond) =
            abi.decode(cfg.gameArgs, (bytes32, uint64, uint64, uint256));
        assertEq(prestate, Claim.unwrap(u.zkPrestate));
        assertEq(maxChallenge, u.zkMaxChallengeDuration);
        assertEq(maxProve, u.zkMaxProveDuration);
        assertEq(challengerBond, u.zkChallengerBond);

        cfg = harness.buildOneGameConfig(address(1), 10, _zkOff(u));
        assertFalse(cfg.enabled);
        assertEq(cfg.initBond, 0);
        assertEq(cfg.gameArgs.length, 0);
    }

    /// @notice `_decodeZKTiming` reads the durations and challenger bond from the 140-byte args the OPCM packs in
    /// `OPContractsManagerUtils.makeGameArgs`: prestate | verifier | maxChallengeDuration | maxProveDuration |
    /// challengerBond | anchorStateRegistry | weth.
    function test_decodeZKTiming_readsOPCMPackedArgs() public view {
        bytes memory packed = abi.encodePacked(
            bytes32(uint256(0x007a)),
            address(0x1111111111111111111111111111111111111111),
            uint64(604800),
            uint64(259200),
            uint256(1 ether),
            address(0x2222222222222222222222222222222222222222),
            address(0x3333333333333333333333333333333333333333)
        );
        (uint64 maxChallenge, uint64 maxProve, uint256 challengerBond) = harness.decodeZKTiming(packed);
        assertEq(maxChallenge, 604800);
        assertEq(maxProve, 259200);
        assertEq(challengerBond, 1 ether);
    }

    function test_decodeZKTiming_rejectsOtherLengths() public {
        vm.expectRevert(bytes("OPCMUpgradeV1100: unexpected ZK_DISPUTE_GAME gameArgs length"));
        harness.decodeZKTiming(new bytes(128));
    }

    /// @notice Chains sharing a DisputeGameFactory are compared by this hash: it covers every game field and ignores
    /// `chainId` and `expectedValidationErrors`.
    function test_gameConfigHash_coversGameFieldsOnly() public view {
        OPCMUpgradeV1100.OPCMUpgrade memory a = _valid();
        OPCMUpgradeV1100.OPCMUpgrade memory b = _valid();
        b.chainId = 130;
        b.expectedValidationErrors = "SYSCON-130";
        b.bridgeHook = address(0xB00C);
        bytes32 base = harness.gameConfigHash(a);
        assertEq(harness.gameConfigHash(b), base);

        for (uint256 i = 0; i < 10; i++) {
            b = _valid();
            if (i == 0) b.cannonKonaPrestate = Claim.wrap(bytes32(uint256(0x04)));
            if (i == 1) b.startingRespectedGameType = 9;
            if (i == 2) b.superCannonKonaEnabled = false;
            if (i == 3) b.superCannonKonaInitBond = 0.09 ether;
            if (i == 4) b.zkChallengerBond = 2 ether;
            if (i == 5) b.zkEnabled = false;
            if (i == 6) b.zkInitBond = 0.09 ether;
            if (i == 7) b.zkMaxChallengeDuration = 1;
            if (i == 8) b.zkMaxProveDuration = 1;
            if (i == 9) b.zkPrestate = Claim.wrap(bytes32(uint256(0x007b)));
            assertTrue(harness.gameConfigHash(b) != base, vm.toString(i));
        }
    }

    /// @notice The `skipUpgradeSuperchain` gate compares versions numerically per component, as the OPCM's
    /// `SemverComp.lt` does, not as strings.
    function test_versionLt_comparesNumerically() public view {
        assertTrue(harness.versionLt("2.4.0", "2.5.0"));
        assertTrue(harness.versionLt("2.5.0", "2.5.1"));
        assertTrue(harness.versionLt("1.99.99", "2.0.0"));
        assertTrue(harness.versionLt("2.9.0", "2.10.0"));
        assertFalse(harness.versionLt("2.5.0", "2.5.0"));
        assertFalse(harness.versionLt("2.10.0", "2.9.0"));
        assertFalse(harness.versionLt("3.0.0", "2.5.0"));
    }

    function test_versionLt_rejectsTaggedOrPartialVersions() public {
        vm.expectRevert(bytes("OPCMUpgradeV1100: unsupported version format"));
        harness.versionLt("2.5.0-beta.1", "2.5.0");
        vm.expectRevert(bytes("OPCMUpgradeV1100: unsupported version format"));
        harness.versionLt("2.5.0", "2.5");
    }

    /// @notice The five chains are refused; chains with a Bedrock genesis, including the example tasks' chains, are not.
    function test_hasPreBedrockHistory_listedChains() public view {
        uint256[5] memory listed = [uint256(10), 288, 1875, 28882, 42220];
        for (uint256 i = 0; i < listed.length; i++) {
            assertTrue(harness.hasPreBedrockHistory(listed[i]), vm.toString(listed[i]));
        }
        uint256[6] memory bedrock = [uint256(8453), 11155420, 763373, 1946, 1301, 420130026];
        for (uint256 i = 0; i < bedrock.length; i++) {
            assertFalse(harness.hasPreBedrockHistory(bedrock[i]), vm.toString(bedrock[i]));
        }
    }

    /// @notice The list equals every chain in the pinned superchain-registry whose L2 genesis is not block 0, so a
    /// legacy chain added to the registry fails here until it is added to `_hasPreBedrockHistory`.
    function test_hasPreBedrockHistory_matchesRegistry() public view {
        Vm.DirEntry[] memory entries = vm.readDir("lib/superchain-registry/superchain/configs", 2);
        uint256 legacy;
        for (uint256 i = 0; i < entries.length; i++) {
            if (entries[i].isDir || !LibString.endsWith(entries[i].path, ".toml")) continue;
            string memory toml = vm.readFile(entries[i].path);
            if (!toml.keyExists(".chain_id") || !toml.keyExists(".genesis.l2.number")) continue;
            uint256 chainId = toml.readUint(".chain_id");
            bool hasHistory = toml.readUint(".genesis.l2.number") != 0;
            assertEq(harness.hasPreBedrockHistory(chainId), hasHistory, entries[i].path);
            if (hasHistory) legacy++;
        }
        assertEq(legacy, 5, "registry chains with a non-zero L2 genesis");
    }

    /// @notice A chain without a hook gets only the respected-game-type override, so its calldata keeps V1000's shape.
    function test_buildExtraInstructions_withoutHook() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        harness.setUpgrade(u);
        IOPContractsManagerV1100.ExtraInstruction[] memory ins = harness.buildExtraInstructions(u.chainId);
        assertEq(ins.length, 1);
        assertEq(ins[0].key, "overrides.cfg.startingRespectedGameType");
        assertEq(ins[0].data, abi.encode(uint32(9)));
    }

    /// @notice A chain with a hook also gets `overrides.cfg.bridgeHook`, ABI-encoded as the address the OPCM decodes
    /// with `abi.decode(data, (IBridgeHook))`.
    function test_buildExtraInstructions_withHook() public {
        OPCMUpgradeV1100.OPCMUpgrade memory u = _zkOff(_valid());
        u.startingRespectedGameType = 9;
        u.bridgeHook = address(0xB00C);
        harness.setUpgrade(u);
        IOPContractsManagerV1100.ExtraInstruction[] memory ins = harness.buildExtraInstructions(u.chainId);
        assertEq(ins.length, 2);
        assertEq(ins[0].key, "overrides.cfg.startingRespectedGameType");
        assertEq(ins[1].key, "overrides.cfg.bridgeHook");
        assertEq(ins[1].data, abi.encode(address(0xB00C)));
        assertEq(abi.decode(ins[1].data, (address)), address(0xB00C));
    }
}
