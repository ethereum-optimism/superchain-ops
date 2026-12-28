// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {IGnosisSafe, Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {Signatures} from "@base-contracts/script/universal/Signatures.sol";

import {MigrateToLiveness2} from "src/template/MigrateToLiveness2.sol";
import {UpgradeSafe} from "src/template/UpgradeSafe.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

interface ISaferSafesLiveness {
    function challenge(address _safe) external;
    function respond() external;
    function challengeStartTime(address _safe) external view returns (uint256);
}

/// @notice Runs the example task against the real Security Council on a mainnet fork. The template checks the Safe after
/// the upgrade, so these tests cover what the Safe can do next, and what the template refuses.
contract UpgradeSafeTest is Test {
    string constant CONFIG = "test/tasks/example/eth/052-upgrade-safe/config.toml";
    uint256 constant FORK_BLOCK = 26728864;

    IGnosisSafe constant COUNCIL = IGnosisSafe(0xc2819DC788505Aac350142A7A707BF9D03E3Bd03);
    address constant FOUNDATION = 0x847B5c174615B1B7fDF770882256e2D3E95b9D92;
    ISaferSafesLiveness constant SAFER_SAFES = ISaferSafesLiveness(0xA8447329e52F64AED2bFc9E7a2506F7D369f483a);

    function setUp() public {
        vm.createSelectFork("mainnet", FORK_BLOCK);
    }

    /// @notice The Security Council upgrades, moves to SaferSafes with MigrateToLiveness2, and can then respond to a
    /// challenge from the Foundation with a transaction signed by its current owners.
    function test_upgradeThenMigrateToLiveness2_succeeds() public {
        bytes32 domainSeparator = COUNCIL.domainSeparator();
        uint256 nonce = COUNCIL.nonce();

        new UpgradeSafe().simulate(CONFIG);

        // Signers see the same domain hash on their Ledger after the upgrade.
        assertEq(COUNCIL.domainSeparator(), domainSeparator);

        string memory migrateConfig = _migrateToLiveness2Config();
        new MigrateToLiveness2().simulate(migrateConfig);
        MultisigTaskTestHelper.removeFile(migrateConfig);
        assertEq(COUNCIL.nonce(), nonce + 2);

        vm.prank(FOUNDATION);
        SAFER_SAFES.challenge(address(COUNCIL));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), block.timestamp);

        _execFromCouncil(address(SAFER_SAFES), abi.encodeCall(ISaferSafesLiveness.respond, ()));
        assertEq(SAFER_SAFES.challengeStartTime(address(COUNCIL)), 0);
    }

    /// @notice A Safe on the L2 singleton, as the Security Council on Sepolia, stays on the L2 variant.
    function test_l2Singleton_succeeds() public {
        UpgradeSafe task = new UpgradeSafe();
        vm.store(address(COUNCIL), bytes32(0), bytes32(uint256(uint160(task.SAFE_L2_SINGLETON_130_EIP155()))));

        task.simulate(CONFIG);

        assertTrue(task.isL2Singleton());
        address singleton = address(uint160(uint256(vm.load(address(COUNCIL), bytes32(0)))));
        assertEq(singleton, task.safeMigration().SAFE_L2_SINGLETON());
    }

    /// @notice The task can't run twice.
    function test_alreadyUpgraded_reverts() public {
        new UpgradeSafe().simulate(CONFIG);

        UpgradeSafe task = new UpgradeSafe();
        vm.expectRevert("UpgradeSafe: unsupported current singleton");
        task.simulate(CONFIG);
    }

    /// @notice The template only accepts versions that it has an official migration contract for.
    function test_unsupportedVersion_reverts() public {
        string memory config = MultisigTaskTestHelper.createTempTomlFile(
            'templateName = "UpgradeSafe"\nsafeAddressString = "SecurityCouncil"\ntargetVersion = "1.5.0"\n',
            "UpgradeSafe",
            "unsupported-version"
        );

        UpgradeSafe task = new UpgradeSafe();
        vm.expectRevert("UpgradeSafe: unsupported target version");
        task.simulate(config);
        MultisigTaskTestHelper.removeFile(config);
    }

    function _migrateToLiveness2Config() internal returns (string memory) {
        return MultisigTaskTestHelper.createTempTomlFile(
            string.concat(
                'templateName = "MigrateToLiveness2"\n',
                'safeAddressString = "SecurityCouncil"\n',
                "[addresses]\n",
                'saferSafes = "0xA8447329e52F64AED2bFc9E7a2506F7D369f483a"\n',
                'currentLivenessModule = "0x0454092516c9A4d636d3CAfA1e82161376C8a748"\n',
                "[livenessModule]\n",
                "livenessResponsePeriod = 2592000\n",
                'fallbackOwner = "0x847B5c174615B1B7fDF770882256e2D3E95b9D92"\n'
            ),
            "UpgradeSafe",
            "migrate-to-liveness-2"
        );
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
