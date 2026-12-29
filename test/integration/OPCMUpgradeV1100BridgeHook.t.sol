// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {LibString} from "solady/utils/LibString.sol";
import {OPCMUpgradeV1100} from "src/template/OPCMUpgradeV1100.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

interface IPortalBridgeHookV1100 {
    function bridgeHook() external view returns (address);
    function ethLockbox() external view returns (address);
    function version() external view returns (string memory);
    function depositTransaction(address _to, uint256 _value, uint64 _gasLimit, bool _isCreation, bytes memory _data)
        external
        payable;
}

interface IComplianceModulePortalV1100 {
    function portal() external view returns (address);
}

interface ISystemConfigOPCMVersionV1100 {
    function lastUsedOPCMVersion() external view returns (string memory);
}

/// @notice Runs U23 with the 050 example task on a Sepolia fork, then checks the result on the fork: the hook is
/// wired on Ink Sepolia and absent on Minato, deposits through Ink's portal are held except the ProxyAdmin owner's,
/// and re-running the same OPCM keeps the hook but refuses to set it again.
contract OPCMUpgradeV1100BridgeHookTest is Test {
    using LibString for string;

    string constant CONFIG = "test/tasks/example/sep/050-opcm-upgrade-v1100/config.toml";
    string constant TESTING_DIRECTORY = "opcm-upgrade-v1100-bridge-hook";
    uint256 internal constant FORK_BLOCK_NUMBER = 12_439_370;

    address internal constant FOUNDATION_UPGRADE_SAFE = 0xDEe57160aAfCF04c34C887B5962D0a69676d3C8B;
    address internal constant PROXY_ADMIN_OWNER = 0x1Eb2fFc903729a0F03966B917003800b145F56E2;

    // 050's ComplianceModule, configured for Ink Sepolia's portal.
    address internal constant HOOK = 0x8bF9845dD1D705dE016cd6D09c4b466473E4C447;
    address internal constant INK_PORTAL = 0x5c1d29C6c9C8b0800692acC95D700bcb4966A1d7;
    address internal constant INK_SYSTEM_CONFIG = 0x05C993e60179f28bF649a2Bb5b00b5F4283bD525;
    address internal constant MINATO_PORTAL = 0x65ea1489741A5D72fFdD8e6485B216bBdcC15Af3;

    // Ink Sepolia's `bridgeHook` entry in the 050 config.
    string constant INK_HOOK_LINES =
        "# The ComplianceModule above, bound to this chain's portal.\nbridgeHook = \"0x8bF9845dD1D705dE016cd6D09c4b466473E4C447\"\n";
    bytes32 internal constant DEPOSIT_HELD = keccak256("DepositHeld(bytes32)");
    uint256 internal constant DEPOSIT_VALUE = 0.1 ether;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("sepolia"), FORK_BLOCK_NUMBER);
    }

    /// @notice upgrade (050) -> deposits through Ink's portal -> re-runs of the same OPCM.
    function test_u23_with_bridge_hook() public {
        new OPCMUpgradeV1100().simulate(CONFIG, FOUNDATION_UPGRADE_SAFE);

        // 1. Wiring and versions.
        assertEq(IPortalBridgeHookV1100(INK_PORTAL).bridgeHook(), HOOK, "Ink hook");
        assertEq(IComplianceModulePortalV1100(HOOK).portal(), INK_PORTAL, "module portal");
        assertEq(IPortalBridgeHookV1100(INK_PORTAL).version(), "7.13.0", "Ink portal version");
        assertEq(IPortalBridgeHookV1100(MINATO_PORTAL).bridgeHook(), address(0), "Minato hook");
        assertEq(IPortalBridgeHookV1100(MINATO_PORTAL).version(), "7.13.0", "Minato portal version");
        assertEq(ISystemConfigOPCMVersionV1100(INK_SYSTEM_CONFIG).lastUsedOPCMVersion(), "11.0.3", "Ink OPCM version");

        // 2. A user's deposit is screened and held: its ETH goes to the module, not the lockbox.
        _assertDepositHeld(makeAddr("user"));

        // 3. The ProxyAdmin owner's direct deposit skips the hook: its ETH is locked as usual.
        _assertDepositNotHeld(PROXY_ADMIN_OWNER);

        // 4. Re-running the same OPCM without `bridgeHook` keeps the hook. The run's own validation also requires
        //    Ink's StandardValidator output to still be exactly PORTAL-110.
        string memory rerun = _withoutStateOverrides(vm.readFile(CONFIG));
        _simulateEdited("rerun-keeps-hook", _edit(rerun, INK_HOOK_LINES, ""));
        assertEq(IPortalBridgeHookV1100(INK_PORTAL).bridgeHook(), HOOK, "re-run changed the hook");

        // 5. Re-running with `bridgeHook` set again is refused on the real state, with no mock.
        _assertSimulateReverts(
            "rerun-sets-hook-again",
            rerun,
            "OPCMUpgradeV1100: portal already has a bridge hook; omit bridgeHook in config to keep it"
        );
    }

    /// @notice Deposits from an EOA through Ink's portal and expects the hook to hold it.
    function _assertDepositHeld(address user) internal {
        uint256 moduleBefore = HOOK.balance;
        uint256 lockboxBefore = _lockbox().balance;
        vm.deal(user, 1 ether);
        vm.recordLogs();
        vm.prank(user, user);
        IPortalBridgeHookV1100(INK_PORTAL).depositTransaction{value: DEPOSIT_VALUE}(
            user, DEPOSIT_VALUE, 100_000, false, ""
        );
        assertTrue(_emitted(INK_PORTAL, DEPOSIT_HELD), "DepositHeld not emitted");
        assertEq(HOOK.balance, moduleBefore + DEPOSIT_VALUE, "module did not receive the held ETH");
        assertEq(_lockbox().balance, lockboxBefore, "held ETH reached the lockbox");
    }

    /// @notice Deposits from `sender` through Ink's portal and expects it to skip the hook.
    function _assertDepositNotHeld(address sender) internal {
        uint256 moduleBefore = HOOK.balance;
        uint256 lockboxBefore = _lockbox().balance;
        vm.deal(sender, 1 ether);
        vm.recordLogs();
        vm.prank(sender);
        IPortalBridgeHookV1100(INK_PORTAL).depositTransaction{value: DEPOSIT_VALUE}(
            sender, DEPOSIT_VALUE, 100_000, false, ""
        );
        assertFalse(_emitted(INK_PORTAL, DEPOSIT_HELD), "ProxyAdmin owner deposit was held");
        assertEq(HOOK.balance, moduleBefore, "module received the ProxyAdmin owner's ETH");
        assertEq(_lockbox().balance, lockboxBefore + DEPOSIT_VALUE, "deposit was not locked");
    }

    /// @notice Whether `emitter` emitted an event with `topic0` since the last `vm.recordLogs()`.
    function _emitted(address emitter, bytes32 topic0) internal returns (bool) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == emitter && logs[i].topics.length > 0 && logs[i].topics[0] == topic0) return true;
        }
        return false;
    }

    function _lockbox() internal view returns (address) {
        return IPortalBridgeHookV1100(INK_PORTAL).ethLockbox();
    }

    /// @notice Simulates an edited config from a temporary file, then deletes the file.
    function _simulateEdited(string memory name, string memory config) internal {
        string memory path = _write(name, config);
        new OPCMUpgradeV1100().simulate(path, FOUNDATION_UPGRADE_SAFE);
        MultisigTaskTestHelper.removeFile(path);
    }

    /// @notice Simulates `config` from a temporary file and expects it to revert with `reason`.
    function _assertSimulateReverts(string memory name, string memory config, string memory reason) internal {
        string memory path = _write(name, config);
        OPCMUpgradeV1100 task = new OPCMUpgradeV1100();
        vm.expectRevert(bytes(reason));
        task.simulate(path, FOUNDATION_UPGRADE_SAFE);
        MultisigTaskTestHelper.removeFile(path);
    }

    /// @notice Drops the `[stateOverrides]` section, which pins the safe nonces at FORK_BLOCK_NUMBER.
    function _withoutStateOverrides(string memory config) internal pure returns (string memory) {
        uint256 start = config.indexOf("\n[stateOverrides]");
        assertTrue(start != LibString.NOT_FOUND, "no stateOverrides section");
        return config.slice(0, start + 1);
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
