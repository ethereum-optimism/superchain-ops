// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Claim, GameType} from "@eth-optimism-bedrock/src/dispute/lib/Types.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {stdToml} from "forge-std/StdToml.sol";
import {LibString} from "solady/utils/LibString.sol";
import {EnumerableSet} from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";

import {OPCMTaskBase} from "src/tasks/types/OPCMTaskBase.sol";
import {SuperchainAddressRegistry} from "src/SuperchainAddressRegistry.sol";
import {Action} from "src/libraries/MultisigTypes.sol";

/// @notice Upgrades OP Stack chains through OPContractsManagerV2 11.0.3 (Upgrade 23).
/// Supports: op-contracts/v11.0.0-rc.1 (OPContractsManagerV2 11.0.3)
/// @dev Upgrades v10 chains to v11 and re-runs on v11 chains, whether or not they are migrated
/// (INTEROP). Every run sets the chain's dispute games and respected game type from the config:
/// it can disable SUPER_CANNON_KONA and rotate the respected game type, including a
/// SUPER_PERMISSIONED fallback. On a migrated chain it re-initializes the interop set's
/// shared DisputeGameFactory, AnchorStateRegistry, ETHLockbox and DelayedWETH.
/// @dev Optionally sets a bridge hook on a chain's portal through `overrides.cfg.bridgeHook`:
/// only on a portal without one, and never on a chain with a custom gas token, INTEROP or
/// pre-Bedrock history. Leaving `bridgeHook` out keeps the portal's current hook.
/// @dev ZK_DISPUTE_GAME is never enabled: the OPCM wires it to its bundled SP1 PLONK verifier, which
/// relies on the BN254 curve (https://blog.ethereum.org/2026/12/06/bn254-security-warning).
/// `_checkConfigFields` refuses `zkEnabled = true`, so every run leaves game 10 unregistered and
/// unregisters it on a chain that has it.
contract OPCMUpgradeV1100 is OPCMTaskBase {
    using stdToml for string;
    using LibString for string;
    using EnumerableSet for EnumerableSet.AddressSet;

    /// @notice Per-chain upgrade inputs.
    /// @dev Read field by field in `_readUpgrade`. `chainId`, `expectedValidationErrors`,
    /// `startingRespectedGameType`, `superCannonKonaEnabled` and `zkEnabled` are required. A game's other
    /// fields default to zero when omitted, so a disabled game may leave them out.
    /// @dev No anchor-root input: v11 rejects the `startingAnchorRoot` override and carries the
    /// anchor root forward from the AnchorStateRegistry.
    /// @dev A live game's bond (and, for ZK_DISPUTE_GAME, its durations and challenger bond) must
    /// equal the config: the upgrade never silently changes them. Prestates may change. Change
    /// the others in a SetDisputeGameArgs task.
    struct OPCMUpgrade {
        // Bridge hook to set on this chain's portal. Zero keeps the portal's current hook.
        address bridgeHook;
        // SUPER_CANNON_KONA prestate; zero iff SUPER_CANNON_KONA is disabled.
        Claim cannonKonaPrestate;
        uint256 chainId;
        // StandardValidator codes this chain's run accepts. Include PORTAL-110 when the portal has a
        // bridge hook after the upgrade, new or kept.
        string expectedValidationErrors;
        // 5 or 9; must be an enabled game. May differ from the live respected game type.
        uint32 startingRespectedGameType;
        bool superCannonKonaEnabled;
        // Zero iff SUPER_CANNON_KONA is disabled.
        uint256 superCannonKonaInitBond;
        // ZK_DISPUTE_GAME fields: ZK_DISPUTE_GAME is always disabled, so all zero.
        uint256 zkChallengerBond;
        bool zkEnabled;
        uint256 zkInitBond;
        uint64 zkMaxChallengeDuration;
        uint64 zkMaxProveDuration;
        // SP1 program verification key (superchain-registry prestate type "kona-sp1").
        Claim zkPrestate;
    }

    uint256[] public chainsToUpgrade;
    /// @notice Mapping of L2 chain IDs to their respective OPCMUpgrade structs.
    mapping(uint256 => OPCMUpgrade) internal upgrades;

    IOPContractsManagerV1100 public opcm;
    IOPContractsManagerStandardValidator public standardValidator;
    /// @notice Set by `skipUpgradeSuperchain = true` in the task config. `_build` then omits
    /// `OPCM.upgradeSuperchain`, which calls the SuperchainConfig's ProxyAdmin even when nothing changes, so
    /// the executing Safe would have to own that ProxyAdmin. For chains on a shared SuperchainConfig that
    /// another task has already upgraded, when the executing Safe does not own its ProxyAdmin (e.g. a chain
    /// owned by the Foundation Upgrade Safe on the Mainnet SuperchainConfig, which the L1PAO owns).
    /// `_templateSetup` requires the SuperchainConfig to be at or above the OPCM's SuperchainConfig
    /// implementation version, and `_setAllowedStorageAccesses` leaves it off the storage-write allowlist.
    bool public skipUpgradeSuperchain;

    // Game type constants (from GameTypes library in op-contracts v11.0.0).
    // SUPER_CANNON (4) is retired since v8: the OPCM does not accept a config for it.
    uint32 internal constant CANNON = 0;
    uint32 internal constant PERMISSIONED_CANNON = 1;
    uint32 internal constant SUPER_PERMISSIONED = 5;
    uint32 internal constant CANNON_KONA = 8;
    uint32 internal constant SUPER_CANNON_KONA = 9;
    uint32 internal constant ZK_DISPUTE_GAME = 10;

    // Feature keys (from the Features library in op-contracts v11.0.0).
    bytes32 internal constant ETH_LOCKBOX = "ETH_LOCKBOX";
    bytes32 internal constant CUSTOM_GAS_TOKEN = "CUSTOM_GAS_TOKEN";
    bytes32 internal constant INTEROP = "INTEROP";

    /// @notice ERC-1967 implementation slot: bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1).
    bytes32 internal constant ERC1967_IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    /// @notice Per-chain lockbox recorded in `_templateSetup`, before the upgrade. v11 never deploys
    /// a lockbox, so the upgrade must keep it.
    mapping(uint256 => address) public preUpgradeLockbox;

    /// @notice Per-chain starting anchor root recorded in `_templateSetup`; the upgrade carries it forward.
    mapping(uint256 => bytes32) public preUpgradeAnchorRoot;
    mapping(uint256 => uint256) public preUpgradeAnchorL2SequenceNumber;

    /// @notice Per-chain anchor game recorded in `_templateSetup`. Chains past their first resolved
    /// game read the anchor from `anchorGame`, not the starting anchor root, so it must survive too.
    mapping(uint256 => address) public preUpgradeAnchorGame;

    /// @notice Per-chain withdrawal delays recorded in `_templateSetup`. v11 carries them forward
    /// from live state and rejects overrides; the template pins them itself.
    mapping(uint256 => uint256) public preUpgradeWethDelay;
    mapping(uint256 => uint256) public preUpgradeProofMaturityDelay;
    mapping(uint256 => uint256) public preUpgradeFinalityDelay;

    /// @notice Per-chain SUPER_PERMISSIONED proposer, read from the live game in `_templateSetup`
    /// and carried forward. On a migrated chain it is the shared proposer `migrate()` set.
    mapping(uint256 => address) public superPermissionedProposer;

    /// @notice Per-chain bridge hook recorded in `_templateSetup`, before the upgrade. A chain with no
    /// `bridgeHook` in its config must keep it.
    mapping(uint256 => address) public preUpgradeBridgeHook;

    /// @notice Names in the SuperchainAddressRegistry that are expected to be written during this task.
    /// @dev ProtocolVersions is absent: op-contracts/v8.0.0 removed the ProtocolVersions
    /// contract and its OPCM integration. SuperchainConfig, each chain's DelayedWETH and its
    /// dispute contracts are resolved in `_setAllowedStorageAccesses`.
    function _taskStorageWrites() internal pure virtual override returns (string[] memory) {
        string[] memory storageWrites = new string[](7);
        storageWrites[0] = "SystemConfigProxy";
        storageWrites[1] = "OptimismPortalProxy";
        storageWrites[2] = "OptimismMintableERC20FactoryProxy";
        storageWrites[3] = "AddressManager";
        storageWrites[4] = "L1StandardBridgeProxy";
        storageWrites[5] = "L1ERC721BridgeProxy";
        storageWrites[6] = "L1CrossDomainMessengerProxy";
        return storageWrites;
    }

    /// @notice Returns an array of strings that refer to contract names in the address registry.
    /// Contracts with these names are expected to have their balance changes during the task.
    /// @dev Empty: no ETH moves (see `preUpgradeLockbox`).
    function _taskBalanceChanges() internal view virtual override returns (string[] memory) {}

    /// @notice Allowlist storage writes for the upgrade.
    /// @dev `SuperchainConfig` is resolved separately because the base implementation checks
    /// global or sentinel addresses before per-chain discovery. It is left out with
    /// `skipUpgradeSuperchain`, since nothing may then write to it. The DelayedWETH, DisputeGameFactory,
    /// AnchorStateRegistry and ETHLockbox the upgrade re-initializes are read live from the chain:
    /// the registry only derives a WETH name from game types a chain may no longer run, and after
    /// `migrate()` the dispute contracts are the interop set's shared ones, which a fallback
    /// addresses JSON predates.
    function _setAllowedStorageAccesses() internal virtual override {
        super._setAllowedStorageAccesses();
        SuperchainAddressRegistry.ChainInfo[] memory chains = superchainAddrRegistry.getChains();
        for (uint256 i = 0; i < chains.length; i++) {
            uint256 chainId = chains[i].chainId;
            if (!skipUpgradeSuperchain) {
                _allowedStorageAccesses.add(superchainAddrRegistry.getAddress("SuperchainConfig", chainId));
            }

            address delayedWETH =
                ISystemConfigV1100(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId)).delayedWETH();
            require(delayedWETH != address(0), "OPCMUpgradeV1100: SystemConfig has no DelayedWETH");
            require(delayedWETH.code.length > 0, "OPCMUpgradeV1100: DelayedWETH has no code");
            _allowedStorageAccesses.add(delayedWETH);
            vm.label(delayedWETH, string.concat("DelayedWETH-", vm.toString(chainId)));

            IOptimismPortalView portal =
                IOptimismPortalView(superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId));
            _allowedStorageAccesses.add(address(_liveFactory(chainId)));
            _allowedStorageAccesses.add(portal.anchorStateRegistry());
            _allowedStorageAccesses.add(portal.ethLockbox());
        }
    }

    /// @notice Sets up the template with implementation configurations from a TOML file.
    /// State overrides are already applied, but registry discovery ran before them.
    function _templateSetup(string memory taskConfigFilePath, address rootSafe) internal override {
        super._templateSetup(taskConfigFilePath, rootSafe);
        string memory tomlContent = vm.readFile(taskConfigFilePath);
        SuperchainAddressRegistry.ChainInfo[] memory chains = superchainAddrRegistry.getChains();

        require(chains.length > 0, "OPCMUpgradeV1100: no chains configured");

        OPCMUpgrade[] memory _upgrades = _readUpgrades(tomlContent);
        require(_upgrades.length == chains.length, "OPCMUpgradeV1100: opcmUpgrades length mismatch");
        for (uint256 i = 0; i < _upgrades.length; i++) {
            require(_upgrades[i].chainId != 0, "OPCMUpgradeV1100: chainId cannot be zero");
            require(upgrades[_upgrades[i].chainId].chainId == 0, "OPCMUpgradeV1100: duplicate chain config");
            _checkConfigFields(_upgrades[i]);
            chainsToUpgrade.push(_upgrades[i].chainId);
            upgrades[_upgrades[i].chainId] = _upgrades[i];
        }

        address superchainConfig = superchainAddrRegistry.getAddress("SuperchainConfig", chains[0].chainId);
        require(superchainConfig != address(0), "OPCMUpgradeV1100: SuperchainConfig not found");
        require(superchainConfig.code.length > 0, "OPCMUpgradeV1100: SuperchainConfig has no code");
        for (uint256 i = 0; i < chains.length; i++) {
            uint256 chainId = chains[i].chainId;
            require(upgrades[chainId].chainId != 0, "OPCMUpgradeV1100: config not found for chain");
            require(
                superchainAddrRegistry.getAddress("SuperchainConfig", chainId) == superchainConfig,
                "OPCMUpgradeV1100: all chains must share the same SuperchainConfig"
            );
            _recordPreUpgradeState(chainId);
            _checkBridgeHook(chainId);
            _checkGameState(chainId, tomlContent);
        }

        _checkSharedFactories(chains);
        _loadOPCM(tomlContent, chains);

        // Optional: skip OPCM.upgradeSuperchain when another task already upgraded the shared SuperchainConfig.
        // OPCM.upgrade reverts with SuperchainConfigNeedsUpgrade while the SuperchainConfig is below the OPCM's
        // SuperchainConfig implementation version; fail here with a clear message instead.
        skipUpgradeSuperchain =
            tomlContent.keyExists(".skipUpgradeSuperchain") && tomlContent.readBool(".skipUpgradeSuperchain");
        if (skipUpgradeSuperchain) {
            require(
                !_versionLt(
                    ISuperchainConfigView(superchainConfig).version(),
                    ISuperchainConfigView(opcm.implementations().superchainConfigImpl).version()
                ),
                "OPCMUpgradeV1100: skipUpgradeSuperchain requires SuperchainConfig at or above the OPCM's version"
            );
        }
    }

    /// @notice Reads every `[[opcmUpgrades]]` entry.
    function _readUpgrades(string memory tomlContent) internal view returns (OPCMUpgrade[] memory upgrades_) {
        uint256 n;
        while (tomlContent.keyExists(string.concat(".opcmUpgrades[", vm.toString(n), "]"))) n++;
        upgrades_ = new OPCMUpgrade[](n);
        for (uint256 i = 0; i < n; i++) {
            upgrades_[i] = _readUpgrade(tomlContent, string.concat(".opcmUpgrades[", vm.toString(i), "]."));
        }
    }

    /// @notice Reads the `[[opcmUpgrades]]` entry whose key prefix is `p`. A game's fields other than its
    /// `*Enabled` flag default to zero when omitted; `_checkConfigFields` rejects a zero field of an enabled game.
    function _readUpgrade(string memory toml, string memory p) internal view returns (OPCMUpgrade memory u) {
        u.chainId = toml.readUint(string.concat(p, "chainId"));
        u.expectedValidationErrors = toml.readString(string.concat(p, "expectedValidationErrors"));
        u.startingRespectedGameType = SafeCast.toUint32(toml.readUint(string.concat(p, "startingRespectedGameType")));
        u.superCannonKonaEnabled = toml.readBool(string.concat(p, "superCannonKonaEnabled"));
        u.zkEnabled = toml.readBool(string.concat(p, "zkEnabled"));
        u.cannonKonaPrestate = Claim.wrap(toml.readBytes32Or(string.concat(p, "cannonKonaPrestate"), bytes32(0)));
        u.superCannonKonaInitBond = toml.readUintOr(string.concat(p, "superCannonKonaInitBond"), 0);
        u.zkChallengerBond = toml.readUintOr(string.concat(p, "zkChallengerBond"), 0);
        u.zkInitBond = toml.readUintOr(string.concat(p, "zkInitBond"), 0);
        u.zkMaxChallengeDuration = SafeCast.toUint64(toml.readUintOr(string.concat(p, "zkMaxChallengeDuration"), 0));
        u.zkMaxProveDuration = SafeCast.toUint64(toml.readUintOr(string.concat(p, "zkMaxProveDuration"), 0));
        u.zkPrestate = Claim.wrap(toml.readBytes32Or(string.concat(p, "zkPrestate"), bytes32(0)));
        u.bridgeHook = toml.readAddressOr(string.concat(p, "bridgeHook"), address(0));
    }

    /// @notice Whether version `a` is lower than version `b`, comparing major, minor and patch numerically as the
    /// OPCM's `SemverComp.lt` does. A version that is not plain `MAJOR.MINOR.PATCH` is refused.
    function _versionLt(string memory a, string memory b) internal pure returns (bool) {
        string[] memory pa = vm.split(a, ".");
        string[] memory pb = vm.split(b, ".");
        require(pa.length == 3 && pb.length == 3, "OPCMUpgradeV1100: unsupported version format");
        for (uint256 i = 0; i < 3; i++) {
            uint256 x = vm.parseUint(pa[i]);
            uint256 y = vm.parseUint(pb[i]);
            if (x != y) return x < y;
        }
        return false;
    }

    /// @notice Static checks on one `[[opcmUpgrades]]` entry. The non-zero bonds mirror the OPCM's
    /// rule that every enabled game other than SUPER_PERMISSIONED carries a bond. ZK_DISPUTE_GAME
    /// must be disabled (see the contract notes).
    function _checkConfigFields(OPCMUpgrade memory u) internal pure {
        uint32 rgt = u.startingRespectedGameType;
        require(
            rgt == SUPER_PERMISSIONED || (rgt == SUPER_CANNON_KONA && u.superCannonKonaEnabled)
                || (rgt == ZK_DISPUTE_GAME && u.zkEnabled),
            "OPCMUpgradeV1100: startingRespectedGameType must be an enabled super game type (5, 9 or 10)"
        );

        if (u.superCannonKonaEnabled) {
            require(Claim.unwrap(u.cannonKonaPrestate) != bytes32(0), "OPCMUpgradeV1100: cannonKonaPrestate is zero");
            require(u.superCannonKonaInitBond != 0, "OPCMUpgradeV1100: superCannonKonaInitBond is zero");
        } else {
            require(
                Claim.unwrap(u.cannonKonaPrestate) == bytes32(0) && u.superCannonKonaInitBond == 0,
                "OPCMUpgradeV1100: disabled SUPER_CANNON_KONA must have zero cannonKonaPrestate and superCannonKonaInitBond"
            );
        }

        require(!u.zkEnabled, "OPCMUpgradeV1100: ZK_DISPUTE_GAME cannot be enabled: the OPCM's SP1 verifier uses BN254");
        require(
            Claim.unwrap(u.zkPrestate) == bytes32(0) && u.zkMaxChallengeDuration == 0 && u.zkMaxProveDuration == 0
                && u.zkChallengerBond == 0 && u.zkInitBond == 0,
            "OPCMUpgradeV1100: disabled ZK_DISPUTE_GAME must have zero zk fields"
        );
    }

    /// @notice Records the state the upgrade must carry forward. On migrated chains these reads
    /// resolve to the interop set's shared contracts.
    function _recordPreUpgradeState(uint256 chainId) internal {
        IOptimismPortalView portal =
            IOptimismPortalView(superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId));
        IAnchorStateRegistryView asr = IAnchorStateRegistryView(portal.anchorStateRegistry());
        address sysCfg = superchainAddrRegistry.getAddress("SystemConfigProxy", chainId);

        (preUpgradeAnchorRoot[chainId], preUpgradeAnchorL2SequenceNumber[chainId]) = asr.getStartingAnchorRoot();
        preUpgradeAnchorGame[chainId] = asr.anchorGame();
        preUpgradeFinalityDelay[chainId] = asr.disputeGameFinalityDelaySeconds();
        preUpgradeProofMaturityDelay[chainId] = portal.proofMaturityDelaySeconds();
        preUpgradeWethDelay[chainId] = IDelayedWETHView(ISystemConfigV1100(sysCfg).delayedWETH()).delay();

        // v11 rejects `PermittedProxyDeployment`, so a chain must already have a lockbox. With the
        // ETH_LOCKBOX feature off the OPCM would also move the portal's ETH.
        address lockbox = portal.ethLockbox();
        require(lockbox != address(0), "OPCMUpgradeV1100: chain has no ETHLockbox");
        require(
            ISystemConfigV1100(sysCfg).isFeatureEnabled(ETH_LOCKBOX),
            "OPCMUpgradeV1100: ETH_LOCKBOX feature not enabled"
        );
        preUpgradeLockbox[chainId] = lockbox;
        superPermissionedProposer[chainId] = _liveProposer(_liveFactory(chainId));
        preUpgradeBridgeHook[chainId] = portal.bridgeHook();
    }

    /// @notice Checks the chain's bridge hook before the upgrade. Ensures a hook can be set only on a portal that
    /// has none. A chain that will have a hook after the upgrade must not use a custom gas
    /// token or INTEROP and must not carry pre-Bedrock history.
    /// A new hook must have code and be bound to this chain's portal.
    function _checkBridgeHook(uint256 chainId) internal view {
        address hook = upgrades[chainId].bridgeHook;
        address current = preUpgradeBridgeHook[chainId];
        if (hook != address(0)) {
            require(
                current == address(0),
                "OPCMUpgradeV1100: portal already has a bridge hook; omit bridgeHook in config to keep it"
            );
            require(hook.code.length > 0, "OPCMUpgradeV1100: bridgeHook has no code");
            require(
                IComplianceModuleView(hook).portal()
                    == superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId),
                "OPCMUpgradeV1100: bridgeHook is bound to another portal"
            );
        }
        // Check the features and withdrawal history on a chain that will end up with a hook set after the upgrade.
        if (hook == address(0) && current == address(0)) return;
        ISystemConfigV1100 sysCfg = ISystemConfigV1100(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId));
        require(
            !sysCfg.isFeatureEnabled(CUSTOM_GAS_TOKEN),
            "OPCMUpgradeV1100: bridge hook not supported with a custom gas token"
        );
        require(!sysCfg.isFeatureEnabled(INTEROP), "OPCMUpgradeV1100: bridge hook not supported on INTEROP chains");
        require(
            !_hasPreBedrockHistory(chainId),
            "OPCMUpgradeV1100: bridge hook not supported on chains with pre-Bedrock history"
        );
    }

    /// @notice Superchain-registry chains whose L2 genesis is not block 0: their history predates their
    /// Bedrock genesis and may carry migrated pre-Bedrock withdrawals
    /// (https://github.com/ethereum-optimism/optimism/issues/24397).
    function _hasPreBedrockHistory(uint256 chainId) internal pure returns (bool) {
        // id 10 = OP Mainnet
        // id 288 = Boba Mainnet
        // id 1875 = Whitechain
        // id 28882 = Boba Sepolia Testnet
        // id 42220 = Celo
        return chainId == 10 || chainId == 288 || chainId == 1875 || chainId == 28882 || chainId == 42220;
    }

    /// @notice The chain's live DisputeGameFactory, read from its SystemConfig rather than the
    /// registry: after `migrate()` it is the interop set's shared factory, which a fallback
    /// addresses JSON predates.
    function _liveFactory(uint256 chainId) internal view returns (IDisputeGameFactory) {
        return IDisputeGameFactory(
            ISystemConfigV1100(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId)).disputeGameFactory()
        );
    }

    /// @notice Reads the proposer from the live SUPER_PERMISSIONED game args:
    /// anchorStateRegistry(20) | proposer(20).
    function _liveProposer(IDisputeGameFactory factory) internal view returns (address proposer) {
        bytes memory args = factory.gameArgs(GameType.wrap(SUPER_PERMISSIONED));
        require(args.length == 40, "OPCMUpgradeV1100: SUPER_PERMISSIONED must be registered");
        assembly {
            proposer := shr(96, mload(add(args, 52)))
        }
    }

    /// @notice Checks the config against the chain's live dispute games.
    /// @dev The template always disables CANNON, PERMISSIONED_CANNON and CANNON_KONA, so a chain
    /// still running one is refused rather than losing a live game the config cannot name.
    function _checkGameState(uint256 chainId, string memory tomlContent) internal view {
        OPCMUpgrade memory u = upgrades[chainId];
        IDisputeGameFactory factory = _liveFactory(chainId);
        require(
            address(factory.gameImpls(GameType.wrap(CANNON))) == address(0)
                && address(factory.gameImpls(GameType.wrap(PERMISSIONED_CANNON))) == address(0)
                && address(factory.gameImpls(GameType.wrap(CANNON_KONA))) == address(0),
            "OPCMUpgradeV1100: legacy game types (0, 1, 8) must already be retired"
        );

        if (u.superCannonKonaEnabled) {
            if (address(factory.gameImpls(GameType.wrap(SUPER_CANNON_KONA))) != address(0)) {
                require(
                    factory.initBonds(GameType.wrap(SUPER_CANNON_KONA)) == u.superCannonKonaInitBond,
                    "OPCMUpgradeV1100: superCannonKonaInitBond must equal the chain's current SUPER_CANNON_KONA bond"
                );
            }
            _checkPrestateInRegistry(
                chainId, Claim.unwrap(u.cannonKonaPrestate), "cannonKonaPrestate", "cannon64-kona-interop", tomlContent
            );
        }

        if (u.zkEnabled) {
            if (address(factory.gameImpls(GameType.wrap(ZK_DISPUTE_GAME))) != address(0)) {
                _checkZKCarriedForward(factory, u);
            }
            _checkPrestateInRegistry(chainId, Claim.unwrap(u.zkPrestate), "zkPrestate", "kona-sp1", tomlContent);
        }
    }

    /// @notice Requires a live ZK_DISPUTE_GAME's bond, durations and challenger bond to equal the
    /// config. Only the prestate may change in an upgrade.
    function _checkZKCarriedForward(IDisputeGameFactory factory, OPCMUpgrade memory u) internal view {
        require(
            factory.initBonds(GameType.wrap(ZK_DISPUTE_GAME)) == u.zkInitBond,
            "OPCMUpgradeV1100: zkInitBond must equal the chain's current ZK_DISPUTE_GAME bond"
        );
        (uint64 maxChallengeDuration, uint64 maxProveDuration, uint256 challengerBond) =
            _decodeZKTiming(factory.gameArgs(GameType.wrap(ZK_DISPUTE_GAME)));
        require(
            maxChallengeDuration == u.zkMaxChallengeDuration,
            "OPCMUpgradeV1100: zkMaxChallengeDuration must equal the chain's current value"
        );
        require(
            maxProveDuration == u.zkMaxProveDuration,
            "OPCMUpgradeV1100: zkMaxProveDuration must equal the chain's current value"
        );
        require(
            challengerBond == u.zkChallengerBond,
            "OPCMUpgradeV1100: zkChallengerBond must equal the chain's current value"
        );
    }

    /// @notice Decodes the timing fields of the 140-byte packed ZK_DISPUTE_GAME game args:
    /// prestate(32) | verifier(20) | maxChallengeDuration(8) | maxProveDuration(8) |
    /// challengerBond(32) | anchorStateRegistry(20) | weth(20). Offsets match
    /// `SetDisputeGameArgs._decodeZKArgs`.
    function _decodeZKTiming(bytes memory args)
        internal
        pure
        returns (uint64 maxChallengeDuration, uint64 maxProveDuration, uint256 challengerBond)
    {
        require(args.length == 140, "OPCMUpgradeV1100: unexpected ZK_DISPUTE_GAME gameArgs length");
        assembly {
            maxChallengeDuration := shr(192, mload(add(args, 0x54)))
            maxProveDuration := shr(192, mload(add(args, 0x5c)))
            challengerBond := mload(add(args, 0x64))
        }
    }

    /// @notice Requires every pair of listed chains that shares a DisputeGameFactory (a migrated
    /// interop set) to carry identical game configs. Each member's `upgrade()` re-initializes the
    /// shared DisputeGameFactory, AnchorStateRegistry, ETHLockbox and DelayedWETH. The game configs
    /// set the factory's games and the registry's respected game type, so with differing configs the
    /// last call would silently win; the lockbox and DelayedWETH get the same values from every
    /// member. List every member of the set: an unlisted member's shared contracts are rewritten but
    /// its chain is not validated.
    function _checkSharedFactories(SuperchainAddressRegistry.ChainInfo[] memory chains) internal view {
        for (uint256 i = 0; i < chains.length; i++) {
            address factory = address(_liveFactory(chains[i].chainId));
            for (uint256 j = i + 1; j < chains.length; j++) {
                if (address(_liveFactory(chains[j].chainId)) != factory) {
                    continue;
                }
                require(
                    _gameConfigHash(upgrades[chains[i].chainId]) == _gameConfigHash(upgrades[chains[j].chainId]),
                    "OPCMUpgradeV1100: chains sharing a DisputeGameFactory must use identical game configs"
                );
            }
        }
    }

    /// @notice Hash of an entry's game config, excluding `chainId` and `expectedValidationErrors`.
    /// Split in two to keep each `abi.encode` shallow.
    function _gameConfigHash(OPCMUpgrade memory u) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256(
                    abi.encode(
                        u.cannonKonaPrestate,
                        u.startingRespectedGameType,
                        u.superCannonKonaEnabled,
                        u.superCannonKonaInitBond
                    )
                ),
                keccak256(
                    abi.encode(
                        u.zkChallengerBond,
                        u.zkEnabled,
                        u.zkInitBond,
                        u.zkMaxChallengeDuration,
                        u.zkMaxProveDuration,
                        u.zkPrestate
                    )
                )
            )
        );
    }

    /// @notice Loads the OPCM from TOML and its StandardValidator. Must be the op-contracts/v11.0.0
    /// OPCM: a dev build with a higher patch version passes the on-chain sequence gate, and a chain
    /// upgraded with it is then refused by the release OPCM.
    function _loadOPCM(string memory tomlContent, SuperchainAddressRegistry.ChainInfo[] memory chains) internal {
        opcm = IOPContractsManagerV1100(tomlContent.readAddress(".addresses.OPCM"));
        OPCM_TARGETS.push(address(opcm));
        require(address(opcm).code.length > 0, "OPCMUpgradeV1100: OPCM has no code");
        require(opcm.version().eq("11.0.3"), "OPCMUpgradeV1100: incorrect OPCM version");
        require(opcm.devFeatureBitmap() == bytes32(0), "OPCMUpgradeV1100: OPCM has dev features enabled");
        // v11 permits upgrading a v10 chain and re-running the same OPCM on a v11 chain.
        for (uint256 i = 0; i < chains.length; i++) {
            require(
                opcm.isPermittedUpgradeSequence(
                    ISystemConfig(superchainAddrRegistry.getAddress("SystemConfigProxy", chains[i].chainId))
                ),
                "OPCMUpgradeV1100: OPCM does not permit upgrading this chain"
            );
        }
        vm.label(address(opcm), "OPCM");

        // Fetch the validator directly from OPCM so it doesn't need to be configured in TOML
        standardValidator = opcm.opcmStandardValidator();
        require(address(standardValidator) != address(0), "OPCMUpgradeV1100: OPCM returned zero validator");
        require(address(standardValidator).code.length > 0, "OPCMUpgradeV1100: validator has no code");
        vm.label(address(standardValidator), "OPCMStandardValidator");
    }

    /// @notice Returns whether a dispute game is enabled by the config. The base game types
    /// (0, 1, 8) are retired and always disabled.
    function _isGameTypeEnabled(uint32 gt, OPCMUpgrade memory u) internal pure returns (bool) {
        if (gt == SUPER_PERMISSIONED) return true;
        if (gt == SUPER_CANNON_KONA) return u.superCannonKonaEnabled;
        if (gt == ZK_DISPUTE_GAME) return u.zkEnabled;
        return false;
    }

    /// @notice Builds a single DisputeGameConfig entry. A disabled game gets empty args and a zero bond.
    /// @dev SUPER_PERMISSIONED (5): proposer-only args; the OPCM requires its bond to be zero.
    /// SUPER_CANNON_KONA (9): `FaultDisputeGameConfig{absolutePrestate}`.
    /// ZK_DISPUTE_GAME (10): `ZKDisputeGameConfig{absolutePrestate, maxChallengeDuration,
    /// maxProveDuration, challengerBond}`, exactly 128 bytes; the OPCM rejects any other length.
    function _buildOneGameConfig(address proposer, uint32 gt, OPCMUpgrade memory u)
        internal
        pure
        returns (IOPContractsManagerV1100.DisputeGameConfig memory cfg)
    {
        cfg.gameType = gt;
        if (!_isGameTypeEnabled(gt, u)) return cfg;
        cfg.enabled = true;
        if (gt == SUPER_PERMISSIONED) {
            cfg.gameArgs = abi.encode(proposer);
        } else if (gt == SUPER_CANNON_KONA) {
            cfg.gameArgs = abi.encode(u.cannonKonaPrestate);
            cfg.initBond = u.superCannonKonaInitBond;
        } else {
            cfg.gameArgs = abi.encode(u.zkPrestate, u.zkMaxChallengeDuration, u.zkMaxProveDuration, u.zkChallengerBond);
            cfg.initBond = u.zkInitBond;
        }
    }

    /// @notice Builds DisputeGameConfig[] for a chain from its config and live proposer.
    /// @dev The OPCM requires exactly these six game configs, in exactly this order (v11
    /// `VALID_GAME_TYPES`).
    function _buildGameConfigs(uint256 chainId)
        internal
        view
        returns (IOPContractsManagerV1100.DisputeGameConfig[] memory cfgs)
    {
        address proposer = superPermissionedProposer[chainId];
        OPCMUpgrade memory u = upgrades[chainId];

        cfgs = new IOPContractsManagerV1100.DisputeGameConfig[](6);
        uint32[6] memory gts =
            [CANNON, PERMISSIONED_CANNON, CANNON_KONA, SUPER_PERMISSIONED, SUPER_CANNON_KONA, ZK_DISPUTE_GAME];
        for (uint256 i = 0; i < 6; i++) {
            cfgs[i] = _buildOneGameConfig(proposer, gts[i], u);
        }
    }

    /// @dev Sends the `startingRespectedGameType` override for every chain, which re-states or rotates
    /// the chain's respected game type. The OPCM requires it to be an enabled game. A chain with a
    /// `bridgeHook` also gets `overrides.cfg.bridgeHook`, which sets that hook on its portal; without
    /// it the OPCM keeps the portal's current hook. The anchor root and withdrawal delays carry forward
    /// from live state; v11 rejects overrides for them.
    /// @dev Rotating away from a game type does not retire games already created while it was
    /// respected: the AnchorStateRegistry only sets `retirementTimestamp` when it is zero, so
    /// those games can still finalize and advance the anchor. A fallback after a ZK_DISPUTE_GAME
    /// incident must be paired with a Guardian `updateRetirementTimestamp()` (or blacklisting of
    /// the affected games).
    function _buildExtraInstructions(uint256 chainId)
        internal
        view
        returns (IOPContractsManagerV1100.ExtraInstruction[] memory)
    {
        address hook = upgrades[chainId].bridgeHook;
        IOPContractsManagerV1100.ExtraInstruction[] memory extraInstructions =
            new IOPContractsManagerV1100.ExtraInstruction[](hook == address(0) ? 1 : 2);
        extraInstructions[0] = IOPContractsManagerV1100.ExtraInstruction({
            key: "overrides.cfg.startingRespectedGameType",
            data: abi.encode(upgrades[chainId].startingRespectedGameType)
        });
        if (hook != address(0)) {
            extraInstructions[1] =
                IOPContractsManagerV1100.ExtraInstruction({key: "overrides.cfg.bridgeHook", data: abi.encode(hook)});
        }
        return extraInstructions;
    }

    /// @notice Builds the actions for executing the operations.
    /// @dev OPCMTaskBase uses Multicall3DelegateCall, so calls to OPCM must use delegatecall.
    /// Any state written in this function is discarded after build completes.
    function _build(address) internal override {
        SuperchainAddressRegistry.ChainInfo[] memory chains = superchainAddrRegistry.getChains();
        require(chains.length > 0, "OPCMUpgradeV1100: no chains configured");

        // upgradeSuperchain must precede every upgrade(): the OPCM reverts if SuperchainConfig is behind.
        // Skipped when the task config says another task already upgraded it (`skipUpgradeSuperchain`).
        if (!skipUpgradeSuperchain) {
            address sc = superchainAddrRegistry.getAddress("SuperchainConfig", chains[0].chainId);
            _delegatecallOPCM(
                abi.encodeCall(
                    IOPContractsManagerV1100.upgradeSuperchain,
                    (
                        IOPContractsManagerV1100.SuperchainUpgradeInput({
                            superchainConfig: ISuperchainConfig(sc),
                            extraInstructions: new IOPContractsManagerV1100.ExtraInstruction[](0)
                        })
                    )
                ),
                "upgradeSuperchain"
            );
        }

        for (uint256 i = 0; i < chains.length; i++) {
            uint256 chainId = chains[i].chainId;
            require(upgrades[chainId].chainId != 0, "OPCMUpgradeV1100: Config not found for chain");

            IOPContractsManagerV1100.UpgradeInput memory inp = IOPContractsManagerV1100.UpgradeInput({
                systemConfig: ISystemConfig(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId)),
                disputeGameConfigs: _buildGameConfigs(chainId),
                extraInstructions: _buildExtraInstructions(chainId)
            });

            _delegatecallOPCM(abi.encodeCall(IOPContractsManagerV1100.upgrade, (inp)), "upgrade");
        }
    }

    /// @notice Delegatecalls the OPCM and re-raises its revert data, so an OPCM error surfaces as itself.
    function _delegatecallOPCM(bytes memory data, string memory context) internal {
        (bool ok, bytes memory returnData) = address(opcm).delegatecall(data);
        if (ok) return;
        if (returnData.length > 0) {
            assembly {
                revert(add(returnData, 32), mload(returnData))
            }
        }
        revert(string.concat("OPCMUpgradeV1100: ", context, " delegatecall failed"));
    }

    /// @notice This method performs all validations and assertions that verify the calls executed as expected.
    function _validate(VmSafe.AccountAccess[] memory, Action[] memory, address) internal view override {
        SuperchainAddressRegistry.ChainInfo[] memory chains = superchainAddrRegistry.getChains();

        address standardL1PAO = standardValidator.l1PAOMultisig();
        address standardChallenger = standardValidator.challenger();

        for (uint256 i = 0; i < chains.length; i++) {
            uint256 chainId = chains[i].chainId;
            OPCMUpgrade memory u = upgrades[chainId];

            _validateAnchorState(chainId, u.startingRespectedGameType);
            _validateDisputeGames(chainId, u);
            _validateWithdrawalDelays(chainId);
            _validateDelayedWETH(chainId);
            _validateLockbox(chainId);
            _validateBridgeHook(chainId);

            string memory errors = _runStandardValidator(chainId, u, standardL1PAO, standardChallenger);
            string memory expErrors = u.expectedValidationErrors;
            require(errors.eq(expErrors), string.concat("Unexpected errors: ", errors, "; expected: ", expErrors));
        }
    }

    /// @notice The upgrade re-initializes the portal's AnchorStateRegistry; asserts the respected
    /// game type was applied and the starting anchor root and anchor game were carried forward.
    function _validateAnchorState(uint256 chainId, uint32 rgt) internal view {
        IAnchorStateRegistryView asr = IAnchorStateRegistryView(
            IOptimismPortalView(superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId)).anchorStateRegistry()
        );
        require(asr.respectedGameType() == rgt, "OPCMUpgradeV1100: startingRespectedGameType not applied");
        (bytes32 anchorRoot, uint256 anchorL2SequenceNumber) = asr.getStartingAnchorRoot();
        require(
            anchorRoot == preUpgradeAnchorRoot[chainId]
                && anchorL2SequenceNumber == preUpgradeAnchorL2SequenceNumber[chainId],
            "OPCMUpgradeV1100: starting anchor root changed"
        );
        require(asr.anchorGame() == preUpgradeAnchorGame[chainId], "OPCMUpgradeV1100: anchor game changed");
    }

    /// @notice Pins the factory's registrations and bonds to the config. For ZK_DISPUTE_GAME it
    /// also pins the full game args: the validator only bounds-checks its durations and challenger
    /// bond.
    function _validateDisputeGames(uint256 chainId, OPCMUpgrade memory u) internal view {
        IDisputeGameFactory factory = _liveFactory(chainId);
        require(
            address(factory.gameImpls(GameType.wrap(SUPER_PERMISSIONED))) != address(0),
            "OPCMUpgradeV1100: SUPER_PERMISSIONED not registered"
        );
        require(
            (address(factory.gameImpls(GameType.wrap(SUPER_CANNON_KONA))) != address(0)) == u.superCannonKonaEnabled,
            "OPCMUpgradeV1100: SUPER_CANNON_KONA registration does not match config"
        );
        require(
            factory.initBonds(GameType.wrap(SUPER_CANNON_KONA)) == u.superCannonKonaInitBond,
            "OPCMUpgradeV1100: SUPER_CANNON_KONA bond not applied"
        );
        require(
            (address(factory.gameImpls(GameType.wrap(ZK_DISPUTE_GAME))) != address(0)) == u.zkEnabled,
            "OPCMUpgradeV1100: ZK_DISPUTE_GAME registration does not match config"
        );
        require(
            factory.initBonds(GameType.wrap(ZK_DISPUTE_GAME)) == u.zkInitBond,
            "OPCMUpgradeV1100: ZK_DISPUTE_GAME bond not applied"
        );
        if (u.zkEnabled) {
            require(
                keccak256(factory.gameArgs(GameType.wrap(ZK_DISPUTE_GAME)))
                    == keccak256(_expectedZKGameArgs(chainId, u)),
                "OPCMUpgradeV1100: ZK_DISPUTE_GAME gameArgs mismatch"
            );
        }
    }

    /// @notice The packed ZK_DISPUTE_GAME game args the OPCM writes, mirroring
    /// `OPContractsManagerUtils.makeGameArgs`. Its verifier is the OPCM's `sp1PlonkAdapterImpl`,
    /// which the StandardValidator exposes.
    function _expectedZKGameArgs(uint256 chainId, OPCMUpgrade memory u) internal view returns (bytes memory) {
        address portal = superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId);
        address sysCfg = superchainAddrRegistry.getAddress("SystemConfigProxy", chainId);
        return abi.encodePacked(
            Claim.unwrap(u.zkPrestate),
            standardValidator.sp1PlonkAdapterImpl(),
            u.zkMaxChallengeDuration,
            u.zkMaxProveDuration,
            u.zkChallengerBond,
            IOptimismPortalView(portal).anchorStateRegistry(),
            ISystemConfigV1100(sysCfg).delayedWETH()
        );
    }

    /// @notice Pins the withdrawal delays the upgrade carries forward from live state.
    function _validateWithdrawalDelays(uint256 chainId) internal view {
        IOptimismPortalView portal =
            IOptimismPortalView(superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId));
        address sysCfg = superchainAddrRegistry.getAddress("SystemConfigProxy", chainId);
        require(
            portal.proofMaturityDelaySeconds() == preUpgradeProofMaturityDelay[chainId],
            "OPCMUpgradeV1100: proof maturity delay changed"
        );
        require(
            IAnchorStateRegistryView(portal.anchorStateRegistry()).disputeGameFinalityDelaySeconds()
                == preUpgradeFinalityDelay[chainId],
            "OPCMUpgradeV1100: dispute game finality delay changed"
        );
        require(
            IDelayedWETHView(ISystemConfigV1100(sysCfg).delayedWETH()).delay() == preUpgradeWethDelay[chainId],
            "OPCMUpgradeV1100: DelayedWETH delay changed"
        );
    }

    /// @notice Requires the prestate to be a `prestateType` entry in the pinned superchain-registry
    /// `standard-prestates.toml`. Variants share version keys there, so a hash from the wrong variant
    /// is easy to pick and nothing else catches it: the validator compares the on-chain args against
    /// this same input. Chains outside the registry (custom prestates) are exempted by listing them
    /// in `skipPrestateRegistryCheckChainIds`, which covers every prestate of the chain.
    function _checkPrestateInRegistry(
        uint256 chainId,
        bytes32 prestate,
        string memory field,
        string memory prestateType,
        string memory tomlContent
    ) internal view {
        if (tomlContent.keyExists(".skipPrestateRegistryCheckChainIds")) {
            uint256[] memory skip = tomlContent.readUintArray(".skipPrestateRegistryCheckChainIds");
            for (uint256 j = 0; j < skip.length; j++) {
                if (skip[j] == chainId) return;
            }
        }
        string memory prestates = vm.readFile("lib/superchain-registry/validation/standard/standard-prestates.toml");
        string memory entry = string.concat("type=\"", prestateType, "\"\nhash=\"", vm.toString(prestate), "\"");
        require(
            prestates.contains(entry),
            string.concat(
                "OPCMUpgradeV1100: ",
                field,
                " is not a ",
                prestateType,
                " prestate in the registry for chain ",
                vm.toString(chainId)
            )
        );
    }

    /// @notice Pins a chain's DelayedWETH after the upgrade: the proxy points at the OPCM's
    /// implementation and is wired to the chain's ETHLockbox (its pause identifier). Covers chains
    /// where the validator skips it (neither SUPER_CANNON_KONA nor ZK_DISPUTE_GAME registered).
    function _validateDelayedWETH(uint256 chainId) internal view {
        address sysCfg = superchainAddrRegistry.getAddress("SystemConfigProxy", chainId);
        address portal = superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId);
        IDelayedWETHView weth = IDelayedWETHView(ISystemConfigV1100(sysCfg).delayedWETH());
        require(
            address(uint160(uint256(vm.load(address(weth), ERC1967_IMPLEMENTATION_SLOT))))
                == standardValidator.delayedWETHImpl(),
            "OPCMUpgradeV1100: DelayedWETH not upgraded"
        );
        require(
            weth.ethLockbox() == IOptimismPortalView(portal).ethLockbox(),
            "OPCMUpgradeV1100: DelayedWETH not wired to the chain's ETHLockbox"
        );
    }

    /// @notice Pins a chain's lockbox wiring after the upgrade: the existing lockbox is kept and
    /// still authorizes the portal.
    function _validateLockbox(uint256 chainId) internal view {
        address portal = superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId);
        ISystemConfigV1100 sysCfg = ISystemConfigV1100(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId));
        address lockbox = IOptimismPortalView(portal).ethLockbox();
        require(lockbox == preUpgradeLockbox[chainId], "OPCMUpgradeV1100: existing lockbox was replaced");
        require(
            IETHLockboxView(lockbox).authorizedPortals(portal), "OPCMUpgradeV1100: portal not authorized on lockbox"
        );
        require(sysCfg.isFeatureEnabled(ETH_LOCKBOX), "OPCMUpgradeV1100: ETH_LOCKBOX feature not enabled");
    }

    /// @notice Checks the chain's bridge hook after the upgrade. A chain with a `bridgeHook` in its config
    /// must have that hook set on its portal and bound to it. Any other chain keeps the hook it had.
    function _validateBridgeHook(uint256 chainId) internal view {
        address portal = superchainAddrRegistry.getAddress("OptimismPortalProxy", chainId);
        address hook = upgrades[chainId].bridgeHook;
        address portalHook = IOptimismPortalView(portal).bridgeHook();
        if (hook == address(0)) {
            require(portalHook == preUpgradeBridgeHook[chainId], "OPCMUpgradeV1100: bridge hook changed");
            return;
        }
        require(portalHook == hook, "OPCMUpgradeV1100: bridge hook not set");
        require(IComplianceModuleView(hook).portal() == portal, "OPCMUpgradeV1100: bridge hook bound to another portal");
    }

    /// @notice Runs the OPCM's StandardValidator for one chain and returns its error string.
    /// @dev The validator skips unregistered SUPER_CANNON_KONA and ZK_DISPUTE_GAME games, so the
    /// zero prestates of disabled games are never read.
    function _runStandardValidator(
        uint256 chainId,
        OPCMUpgrade memory u,
        address standardL1PAO,
        address standardChallenger
    ) internal view returns (string memory) {
        IOPContractsManagerStandardValidator.ValidationInputDev memory input = IOPContractsManagerStandardValidator
            .ValidationInputDev({
            sysCfg: ISystemConfig(superchainAddrRegistry.getAddress("SystemConfigProxy", chainId)),
            // The validator only reads cannonPrestate on its non-super path. This template
            // always leaves the chain respecting a super game type, so the value is unused.
            cannonPrestate: bytes32(0),
            cannonKonaPrestate: Claim.unwrap(u.cannonKonaPrestate),
            zkPrestate: Claim.unwrap(u.zkPrestate),
            l2ChainID: chainId,
            proposer: superPermissionedProposer[chainId]
        });

        // Compute overrides: non-zero only if chain differs from standard. Chains run super
        // games only, and the super permissioned game carries no challenger, so the registry
        // has no `Challenger` entry for them: no override.
        address l1PAOOverride = superchainAddrRegistry.getAddress("ProxyAdminOwner", chainId);
        address challengerOverride = _tryGetAddress("Challenger", chainId);

        l1PAOOverride = l1PAOOverride != standardL1PAO ? l1PAOOverride : address(0);
        challengerOverride = challengerOverride != standardChallenger ? challengerOverride : address(0);

        if (l1PAOOverride != address(0) || challengerOverride != address(0)) {
            return standardValidator.validateWithOverrides({
                _input: input,
                _allowFailure: true,
                _overrides: IOPContractsManagerStandardValidator.ValidationOverrides({
                    l1PAOMultisig: l1PAOOverride,
                    challenger: challengerOverride
                })
            });
        }
        return standardValidator.validate({_input: input, _allowFailure: true});
    }

    /// @notice Registry lookup that returns zero instead of reverting when the entry is absent.
    function _tryGetAddress(string memory name, uint256 chainId) internal view returns (address) {
        try superchainAddrRegistry.getAddress(name, chainId) returns (address found) {
            return found;
        } catch {
            return address(0);
        }
    }

    /// @notice Override to return a list of addresses that should not be checked for code length.
    /// @dev The upgrade reinitializes SystemConfig, re-writing storage slots whose values are
    /// legitimately EOAs.
    function _getCodeExceptions() internal view virtual override returns (address[] memory) {
        SuperchainAddressRegistry.ChainInfo[] memory chains = superchainAddrRegistry.getChains();
        address[] memory exceptions = new address[](chains.length * 3);
        uint256 cursor;
        for (uint256 i = 0; i < chains.length; i++) {
            ISystemConfigV1100 sysCfg =
                ISystemConfigV1100(superchainAddrRegistry.getAddress("SystemConfigProxy", chains[i].chainId));
            // Only include true, non-zero EOAs (no code). Contract addresses (e.g. multisig
            // owners) must not be in the exceptions list — they are handled by the normal
            // allowed storage accesses check instead — and a zero entry makes
            // `Utils.isLikelyAddressThatShouldHaveCode` revert.
            address[3] memory candidates =
                [sysCfg.owner(), sysCfg.unsafeBlockSigner(), address(uint160(uint256(sysCfg.batcherHash())))];
            for (uint256 j = 0; j < candidates.length; j++) {
                if (candidates[j] != address(0) && candidates[j].code.length == 0) exceptions[cursor++] = candidates[j];
            }
        }
        address[] memory result = new address[](cursor);
        for (uint256 i = 0; i < cursor; i++) {
            result[i] = exceptions[i];
        }
        return result;
    }
}

/* ---------- Interfaces ---------- */
/// @notice OPCM Interface (op-contracts/v11.0.0 OPContractsManagerV2), reduced to what upgrade needs.
interface IOPContractsManagerV1100 {
    struct DisputeGameConfig {
        bool enabled;
        uint256 initBond;
        uint32 gameType; // GameType
        bytes gameArgs;
    }

    struct ExtraInstruction {
        string key;
        bytes data;
    }

    struct SuperchainUpgradeInput {
        ISuperchainConfig superchainConfig;
        ExtraInstruction[] extraInstructions;
    }

    struct UpgradeInput {
        ISystemConfig systemConfig;
        DisputeGameConfig[] disputeGameConfigs;
        ExtraInstruction[] extraInstructions;
    }

    /// @dev op-contracts/v11.0.0 `IOPContractsManagerContainer.Implementations`, in declaration order.
    struct Implementations {
        address superchainConfigImpl;
        address l1ERC721BridgeImpl;
        address optimismPortalImpl;
        address ethLockboxImpl;
        address systemConfigImpl;
        address optimismMintableERC20FactoryImpl;
        address l1CrossDomainMessengerImpl;
        address l1StandardBridgeImpl;
        address disputeGameFactoryImpl;
        address anchorStateRegistryImpl;
        address delayedWETHImpl;
        address mipsImpl;
        address faultDisputeGameImpl;
        address permissionedDisputeGameImpl;
        address superFaultDisputeGameImpl;
        address superPermissionedDisputeGameImpl;
        address zkDisputeGameImpl;
        address storageSetterImpl;
        address sp1PlonkAdapterImpl;
    }

    function version() external view returns (string memory);

    function implementations() external view returns (Implementations memory);

    function devFeatureBitmap() external view returns (bytes32);

    function upgrade(UpgradeInput memory _inp) external;

    function isPermittedUpgradeSequence(ISystemConfig _systemConfig) external view returns (bool);

    function upgradeSuperchain(SuperchainUpgradeInput memory _input) external;

    function opcmStandardValidator() external view returns (IOPContractsManagerStandardValidator);
}

/// @notice Validator interface (op-contracts/v11.0.0 StandardValidator) for validateWithOverrides usage.
interface IOPContractsManagerStandardValidator {
    struct ValidationInputDev {
        ISystemConfig sysCfg;
        bytes32 cannonPrestate;
        bytes32 cannonKonaPrestate;
        bytes32 zkPrestate;
        uint256 l2ChainID;
        address proposer;
    }

    struct ValidationOverrides {
        address l1PAOMultisig;
        address challenger;
    }

    function validate(ValidationInputDev memory _input, bool _allowFailure) external view returns (string memory);
    function l1PAOMultisig() external view returns (address);
    function challenger() external view returns (address);
    function sp1PlonkAdapterImpl() external view returns (address);
    function delayedWETHImpl() external view returns (address);
    function validateWithOverrides(
        ValidationInputDev memory _input,
        bool _allowFailure,
        ValidationOverrides memory _overrides
    ) external view returns (string memory);
}

interface ISuperchainConfig {}

interface ISuperchainConfigView {
    function version() external view returns (string memory);
}

interface IDisputeGameFactory {
    function gameImpls(GameType gameType) external view returns (address);
    function initBonds(GameType gameType) external view returns (uint256);
    function gameArgs(GameType gameType) external view returns (bytes memory);
}

/// @notice Read-only AnchorStateRegistry accessors. `getStartingAnchorRoot` returns a
/// `Proposal` struct, which ABI-decodes as its two fields.
interface IAnchorStateRegistryView {
    function getStartingAnchorRoot() external view returns (bytes32 root, uint256 l2SequenceNumber);
    function respectedGameType() external view returns (uint32);
    function anchorGame() external view returns (address);
    function disputeGameFinalityDelaySeconds() external view returns (uint256);
}

interface IDelayedWETHView {
    function ethLockbox() external view returns (address);
    function delay() external view returns (uint256);
}

interface ISystemConfig {}

/// @notice Read-only SystemConfig accessors.
interface ISystemConfigV1100 {
    function owner() external view returns (address);
    function unsafeBlockSigner() external view returns (address);
    function batcherHash() external view returns (bytes32);
    function isFeatureEnabled(bytes32) external view returns (bool);
    function delayedWETH() external view returns (address);
    function disputeGameFactory() external view returns (address);
}

interface IOptimismPortalView {
    function anchorStateRegistry() external view returns (address);
    function ethLockbox() external view returns (address);
    function proofMaturityDelaySeconds() external view returns (uint256);
    function bridgeHook() external view returns (address);
}

/// @notice Read-only ComplianceModule accessors.
interface IComplianceModuleView {
    function portal() external view returns (address);
}

interface IETHLockboxView {
    function authorizedPortals(address) external view returns (bool);
}
