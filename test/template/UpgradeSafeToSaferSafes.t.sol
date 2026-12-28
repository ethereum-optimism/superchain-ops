// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {IGnosisSafe, Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {Signatures} from "@base-contracts/script/universal/Signatures.sol";

import {UpgradeSafeToSaferSafes} from "src/template/UpgradeSafeToSaferSafes.sol";

interface ISaferSafesLiveness {
    function challenge(address _safe) external;
    function respond() external;
    function challengeStartTime(address _safe) external view returns (uint256);
}

/// @notice Runs the example task against the real Security Council on a mainnet fork. The template checks the
/// configuration of the Safe after the move, so these tests cover what the Safe can do next, and what the template refuses.
contract UpgradeSafeToSaferSafesTest is Test {
    string constant CONFIG = "test/tasks/example/eth/052-upgrade-safe-to-safer-safes/config.toml";
    uint256 constant FORK_BLOCK = 26728864;

    IGnosisSafe constant COUNCIL = IGnosisSafe(0xc2819DC788505Aac350142A7A707BF9D03E3Bd03);
    address constant FOUNDATION = 0x847B5c174615B1B7fDF770882256e2D3E95b9D92;
    ISaferSafesLiveness constant SAFER_SAFES = ISaferSafesLiveness(0xA8447329e52F64AED2bFc9E7a2506F7D369f483a);

    function setUp() public {
        vm.createSelectFork("mainnet", FORK_BLOCK);
    }

    /// @notice The Foundation can challenge the Security Council after the move, and the Security Council can respond
    /// with a transaction signed by its current owners.
    function test_councilRespondsToChallenge_succeeds() public {
        bytes32 domainSeparator = COUNCIL.domainSeparator();
        uint256 nonce = COUNCIL.nonce();

        new UpgradeSafeToSaferSafes().simulate(CONFIG);

        // Signers see the same domain hash on their Ledger, and the move uses a single nonce.
        assertEq(COUNCIL.domainSeparator(), domainSeparator);
        assertEq(COUNCIL.nonce(), nonce + 1);

        vm.prank(FOUNDATION);
        SAFER_SAFES.challenge(address(COUNCIL));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), block.timestamp);

        _execFromCouncil(address(SAFER_SAFES), abi.encodeCall(ISaferSafesLiveness.respond, ()));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), 0);
    }

    /// @notice A Safe on the L2 singleton, as the Security Council on Sepolia, stays on the L2 variant.
    function test_l2Singleton_succeeds() public {
        UpgradeSafeToSaferSafes task = new UpgradeSafeToSaferSafes();
        vm.store(address(COUNCIL), bytes32(0), bytes32(uint256(uint160(task.SAFE_L2_SINGLETON_130_EIP155()))));

        task.simulate(CONFIG);

        assertTrue(task.isL2Singleton());
        address singleton = address(uint160(uint256(vm.load(address(COUNCIL), bytes32(0)))));
        assertEq(singleton, task.SAFE_MIGRATION().SAFE_L2_SINGLETON());
    }

    /// @notice The task can't run twice.
    function test_alreadyUpgraded_reverts() public {
        new UpgradeSafeToSaferSafes().simulate(CONFIG);

        UpgradeSafeToSaferSafes task = new UpgradeSafeToSaferSafes();
        vm.expectRevert("SafeUpgradeTaskBase: Safe is not on 1.3.0");
        task.simulate(CONFIG);
    }

    /// @notice A module that the task doesn't know about would keep its access to the Safe.
    function test_unexpectedModule_reverts() public {
        vm.prank(address(COUNCIL));
        COUNCIL.enableModule(makeAddr("module"));

        UpgradeSafeToSaferSafes task = new UpgradeSafeToSaferSafes();
        vm.expectRevert("Unexpected modules on the Safe");
        task.simulate(CONFIG);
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
