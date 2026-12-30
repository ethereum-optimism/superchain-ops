// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {SafeOperation} from "src/libraries/SafeOperation.sol";
import {GnosisSafeRemoveOwner} from "src/template/GnosisSafeRemoveOwner.sol";
import {OPCMUpgradeV1000} from "src/template/OPCMUpgradeV1000.sol";
import {SetBatcherAndOrSigner} from "src/template/SetBatcherAndOrSigner.sol";
import {HighGasMultisigTask} from "test/tasks/mock/HighGasMultisigTask.sol";
import {MockMultisigTask} from "test/tasks/mock/MockMultisigTask.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

interface ISafeSetup {
    function enableModule(address module) external;
    function setFallbackHandler(address handler) external;
    function setGuard(address guard) external;
    function addOwnerWithThreshold(address owner, uint256 threshold) external;
}

/// @notice Tests for tasks that run in a lane: signed as a SafeOp and executed through the EntryPoint, with Safe's
/// 4337 module, instead of with the nonces of the safes.
contract LaneTaskTest is Test {
    IGnosisSafe constant L1PAO = IGnosisSafe(0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A);
    IGnosisSafe constant FOUNDATION = IGnosisSafe(0x847B5c174615B1B7fDF770882256e2D3E95b9D92);
    IGnosisSafe constant COUNCIL = IGnosisSafe(0xc2819DC788505Aac350142A7A707BF9D03E3Bd03);

    /// @notice Current guard of the COUNCIL.
    address constant LIVENESS_GUARD = 0x24424336F04440b1c28685a38303aC33C9D14a25;
    bytes32 constant SAFE_NONCE_SLOT = bytes32(uint256(5));

    /// @notice Executed by the FOUNDATION alone.
    string constant SINGLE = "l2chains = [{name = \"Soneium\", chainId = 1868}]\n"
        "safeAddressString = \"FoundationUpgradeSafe\"\n" "[sequencerConfig]\n"
        "batcherAddress = \"0x0000000000000000000000000000000000012345\"\n"
        "unsafeBlockSigner = \"0x0000000000000000000000000000000000012345\"\n";

    /// @notice Executed by the L1PAO, whose owners are the FOUNDATION and the COUNCIL.
    string constant NESTED = "l2chains = [{name = \"OP Mainnet\", chainId = 10}]\n";

    string constant UPGRADE = "l2chains = [{name = \"Soneium\", chainId = 1868}]\n" "skipOPCMVersionCheck = true\n"
        "[[opcmUpgrades]]\n" "chainId = 1868\n"
        "cannonKonaPrestate = \"0x0000000000000000000000000000000000000000000000000000000000000000\"\n"
        "expectedValidationErrors = \"DF-60\"\n" "startingRespectedGameType = 5\n" "superCannonKonaEnabled = false\n"
        "superCannonKonaInitBond = 0\n" "zkChallengerBond = 0\n" "zkEnabled = false\n" "zkInitBond = 0\n"
        "zkMaxChallengeDuration = 0\n" "zkMaxProveDuration = 0\n"
        "zkPrestate = \"0x0000000000000000000000000000000000000000000000000000000000000000\"\n" "[addresses]\n"
        "OPCM = \"0x7d060B2f703c7A32Bb0D3775DA2E6c4Cc0cDdd56\"\n" "[storageCodeExceptions]\n"
        "\"0x7A8Ed66B319911A0F3E7288BDdAB30d9c0C875c3\" = [\"0x000000000000000000000000000000000000000000000000000000000000006c\"]\n";

    address[] noChildSafes;

    function setUp() public {
        vm.createSelectFork("mainnet", 26735687);
        _enableLanes(L1PAO);
        _enableLanes(FOUNDATION);
        // The LivenessGuard doesn't see contract signatures, so lanes need the COUNCIL to have moved to SaferSafes.
        vm.prank(address(COUNCIL));
        ISafeSetup(address(COUNCIL)).setGuard(address(0));
    }

    /// @notice A real upgrade, signed by the owners of both child safes and executed in one transaction.
    function test_nested_executesUpgradeWithSignatures() public {
        string memory config = _config("lane = \"upgrade\"\n", UPGRADE);
        _setSigners(FOUNDATION, "foundation1", "foundation2");
        _setSigners(COUNCIL, "council1", "council2");
        uint256[3] memory nonces = [L1PAO.nonce(), FOUNDATION.nonce(), COUNCIL.nonce()];

        uint256 snapshot = vm.snapshotState();
        (,, bytes[] memory dataToSign,) = new OPCMUpgradeV1000().simulate(config, _childSafes(COUNCIL));
        vm.revertToState(snapshot);

        // Mixed, unsorted, and with a duplicate.
        address[] memory owners = L1PAO.getOwners();
        (bytes memory forFoundation, bytes memory forCouncil) =
            owners[0] == address(FOUNDATION) ? (dataToSign[0], dataToSign[1]) : (dataToSign[1], dataToSign[0]);
        bytes memory signatures = bytes.concat(
            _sign("council1", forCouncil),
            _sign("foundation1", forFoundation),
            _sign("foundation1", forFoundation),
            _sign("council2", forCouncil),
            _sign("foundation2", forFoundation)
        );
        new OPCMUpgradeV1000().execute(config, signatures, noChildSafes);

        assertEq(L1PAO.nonce(), nonces[0], "L1PAO nonce changed");
        assertEq(FOUNDATION.nonce(), nonces[1], "FOUNDATION nonce changed");
        assertEq(COUNCIL.nonce(), nonces[2], "COUNCIL nonce changed");
    }

    /// @notice What the owners sign depends neither on the nonces of the safes nor on the child safe that simulates.
    function test_nested_dataToSignDoesNotChange() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        uint256 snapshot = vm.snapshotState();
        (,, bytes[] memory dataToSign,) = new MockMultisigTask().simulate(config, _childSafes(COUNCIL));
        vm.revertToState(snapshot);

        vm.store(address(L1PAO), SAFE_NONCE_SLOT, bytes32(L1PAO.nonce() + 1));
        vm.store(address(COUNCIL), SAFE_NONCE_SLOT, bytes32(COUNCIL.nonce() + 1));
        (,, bytes[] memory laterDataToSign,) = new MockMultisigTask().simulate(config, _childSafes(FOUNDATION));

        assertEq(dataToSign.length, 2);
        assertEq(dataToSign[0], laterDataToSign[0]);
        assertEq(dataToSign[1], laterDataToSign[1]);
    }

    function test_single_executesWithSignatures() public {
        string memory config = _config("lane = \"task\"\n", SINGLE);
        _setSigners(FOUNDATION, "signer1", "signer2");
        uint256 nonce = FOUNDATION.nonce();

        uint256 snapshot = vm.snapshotState();
        (,, bytes[] memory dataToSign,) = new SetBatcherAndOrSigner().simulate(config, noChildSafes);
        vm.revertToState(snapshot);
        bytes memory signatures = bytes.concat(_sign("signer1", dataToSign[0]), _sign("signer2", dataToSign[0]));
        new SetBatcherAndOrSigner().execute(config, signatures, noChildSafes);

        assertEq(FOUNDATION.nonce(), nonce, "nonce changed");
    }

    /// @notice A rollback can be signed before its task is executed, and can't be executed twice.
    function test_sequence_signsRollbackInAdvance() public {
        string memory task = _config("lane = \"task\"\n", SINGLE);
        string memory rollback = _config("lane = \"task\"\nsequence = 1\n", vm.replace(SINGLE, "12345", "54321"));

        uint256 snapshot = vm.snapshotState();
        (,, bytes[] memory dataToSign,) = new SetBatcherAndOrSigner().simulate(rollback, noChildSafes);
        vm.revertToState(snapshot);

        new SetBatcherAndOrSigner().simulate(task, noChildSafes);
        (,, bytes[] memory laterDataToSign,) = new SetBatcherAndOrSigner().simulate(rollback, noChildSafes);
        assertEq(dataToSign[0], laterDataToSign[0]);

        SetBatcherAndOrSigner again = new SetBatcherAndOrSigner();
        vm.expectRevert("MultisigTask: the place in the lane was already used");
        again.simulate(rollback, noChildSafes);
    }

    function test_validAfter_simulatesBeforeStart() public {
        uint256 start = block.timestamp + 1 days;
        string memory config =
            _config(string.concat("lane = \"task\"\nvalidAfter = ", vm.toString(start), "\n"), SINGLE);
        new SetBatcherAndOrSigner().simulate(config, noChildSafes);
        assertEq(block.timestamp, start);
    }

    function test_operationFails_reverts() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        HighGasMultisigTask task = new HighGasMultisigTask();
        vm.expectRevert("MultisigTask: execute failed");
        task.simulate(config, _childSafes(COUNCIL));
    }

    function test_rootSafeChanges_reverts() public {
        string memory config = _config(
            "lane = \"task\"\n",
            string.concat(
                "safeAddressString = \"FoundationUpgradeSafe\"\n",
                "ownerToRemove = \"",
                vm.toString(FOUNDATION.getOwners()[1]),
                "\"\nnewThreshold = 5\nthreshold = 5\n"
            )
        );
        GnosisSafeRemoveOwner task = new GnosisSafeRemoveOwner();
        vm.expectRevert("MultisigTask: lane tasks can't change the root safe");
        task.simulate(config, noChildSafes);
    }

    function test_moduleNotEnabled_reverts() public {
        vm.mockCall(address(L1PAO), abi.encodeWithSelector(IGnosisSafe.isModuleEnabled.selector), abi.encode(false));
        _expectNestedRevert("MultisigTask: the root safe has no 4337 module");
    }

    function test_childSafeHasGuard_reverts() public {
        vm.prank(address(COUNCIL));
        ISafeSetup(address(COUNCIL)).setGuard(LIVENESS_GUARD);
        _expectNestedRevert("MultisigTask: a child safe has a guard");
    }

    function test_nestedNestedSafe_reverts() public {
        vm.mockCall(address(COUNCIL), abi.encodeCall(IGnosisSafe.getOwners, ()), abi.encode(_childSafes(L1PAO)));
        _expectNestedRevert("MultisigTask: lanes don't support nested-nested safes");
    }

    function test_validUntilInPast_reverts() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        vm.warp(block.timestamp + 21 days);
        MockMultisigTask task = new MockMultisigTask();
        vm.expectRevert("MultisigTask: validUntil must be within the next year");
        task.simulate(config, _childSafes(COUNCIL));
    }

    function test_validUntilTooFar_reverts() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        vm.warp(block.timestamp - 345 days); // The expiry is now 366 days ahead.
        MockMultisigTask task = new MockMultisigTask();
        vm.expectRevert("MultisigTask: validUntil must be within the next year");
        task.simulate(config, _childSafes(COUNCIL));
    }

    function test_approve_reverts() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        MockMultisigTask task = new MockMultisigTask();
        vm.expectRevert("MultisigTask: lane tasks are approved with signatures only");
        task.approve(config, _childSafes(COUNCIL), "");
    }

    function test_executeWithoutSignatures_reverts() public {
        string memory config = _config("lane = \"task\"\n", NESTED);
        MockMultisigTask task = new MockMultisigTask();
        vm.expectRevert("MultisigTask: lane tasks need signatures to execute");
        task.execute(config, "", noChildSafes);
    }

    function test_executeWithMissingSignatures_reverts() public {
        string memory config = _config("lane = \"task\"\n", SINGLE);
        _setSigners(FOUNDATION, "signer1", "signer2");
        uint256 snapshot = vm.snapshotState();
        (,, bytes[] memory dataToSign,) = new SetBatcherAndOrSigner().simulate(config, noChildSafes);
        vm.revertToState(snapshot);

        bytes memory signatures = _sign("signer1", dataToSign[0]);
        SetBatcherAndOrSigner task = new SetBatcherAndOrSigner();
        vm.expectRevert(
            bytes(string.concat("SafeOperation: signatures missing for ", vm.toString(address(FOUNDATION)), ": 1"))
        );
        task.execute(config, signatures, noChildSafes);
    }

    function _expectNestedRevert(string memory error) internal {
        string memory config = _config("lane = \"task\"\n", NESTED);
        MockMultisigTask task = new MockMultisigTask();
        vm.expectRevert(bytes(error));
        task.simulate(config, _childSafes(COUNCIL));
    }

    /// @notice Writes a task config, with an expiry in 21 days.
    function _config(string memory lane, string memory toml) internal returns (string memory) {
        string memory validUntil = string.concat("validUntil = ", vm.toString(block.timestamp + 21 days), "\n");
        string memory salt = string.concat(vm.toString(bytes32(msg.sig)), lane); // Different for every test.
        return MultisigTaskTestHelper.createTempTomlFile(string.concat(lane, validUntil, toml), "lane-task", salt);
    }

    function _enableLanes(IGnosisSafe safe) internal {
        vm.startPrank(address(safe));
        ISafeSetup(address(safe)).enableModule(address(SafeOperation.MODULE));
        ISafeSetup(address(safe)).setFallbackHandler(address(SafeOperation.MODULE));
        vm.stopPrank();
    }

    /// @notice Adds two owners to the safe that are enough to reach its threshold.
    function _setSigners(IGnosisSafe safe, string memory signer1, string memory signer2) internal {
        vm.startPrank(address(safe));
        ISafeSetup(address(safe)).addOwnerWithThreshold(makeAddr(signer1), 2);
        ISafeSetup(address(safe)).addOwnerWithThreshold(makeAddr(signer2), 2);
        vm.stopPrank();
    }

    function _sign(string memory signer, bytes memory dataToSign) internal returns (bytes memory) {
        (, uint256 key) = makeAddrAndKey(signer);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, keccak256(dataToSign));
        return abi.encodePacked(r, s, v);
    }

    function _childSafes(IGnosisSafe safe) internal pure returns (address[] memory safes_) {
        safes_ = new address[](1);
        safes_[0] = address(safe);
    }
}
