// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {StackedSimulator} from "src/tasks/StackedSimulator.sol";
import {LibString} from "@solady/utils/LibString.sol";
import {SimpleStorage} from "test/tasks/mock/template/StackSimulationTestTemplate.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {Proxy} from "@eth-optimism-bedrock/src/universal/Proxy.sol";
import {Solarray} from "lib/optimism/packages/contracts-bedrock/scripts/libraries/Solarray.sol";

contract StackedSimulatorUnitTest is Test {
    using LibString for string;

    /// @notice The directory containing the test tasks.
    string internal testDirectory;

    /// @notice The op mainnet address of the optimism portal proxy.
    address internal optimismPortalProxy = 0xbEb5Fc579115071764c7423A4f12eDde41f106Ed;

    address internal rootSafe = 0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A;
    address internal childMultisig = 0x847B5c174615B1B7fDF770882256e2D3E95b9D92; // foundation
    address internal childMultisig2 = 0xc2819DC788505Aac350142A7A707BF9D03E3Bd03; // security council

    /// @notice Invoked before each test case is run.
    function setUp() public {
        testDirectory = "test/tasks/stacked-sim-testing";
        vm.createSelectFork("mainnet", 22162525);
        vm.setEnv("FETCH_TASKS_TEST_DIR", testDirectory);
    }

    function testSimulateStackedTasks_SomeTasks() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_000", 3, 0);
        ss.simulateStack("eth_000", "001-task-name");

        // Assert that the last tasks state change is the latest state change.
        address expectedImpl = makeAddr("001-task-name");
        vm.prank(address(0));
        assertEq(address(Proxy(payable(optimismPortalProxy)).implementation()), expectedImpl);
    }

    function testSimulateStackedTasks_AllTasks() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_001", 3, 100);
        ss.simulateStack("eth_001", "101-task-name");

        // Assert that the last tasks state change is the latest state change.
        address expectedImpl = makeAddr("101-task-name");
        vm.prank(address(0));
        assertEq(address(Proxy(payable(optimismPortalProxy)).implementation()), expectedImpl);
    }

    function testGetNonTerminalTasks_NoTask() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_002", 3, 200);
        StackedSimulator.TaskInfo[] memory tasks = ss.getNonTerminalTasks("eth_002");

        assertEq(tasks.length, 3);
        assertAscendingOrder(tasks);
    }

    function testGetNonTerminalTasks_WithTask() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_003", 3, 300);
        StackedSimulator.TaskInfo[] memory tasks = ss.getNonTerminalTasks("eth_003", "301-task-name");

        assertEq(tasks.length, 2);
        assertEq(tasks[0].name, "300-task-name");
        assertEq(tasks[1].name, "301-task-name");
        assertAscendingOrder(tasks);
    }

    /// #############################################################
    /// ########## END-TO-END STACKED SIMULATION TEST ###############
    /// #############################################################
    /// The tests using SimpleStorage ensure that laters tasks in the stack
    /// need the state changes from previous tasks in the stack to succeed.
    function testSimulateStackedTasks_SimpleStorageFails() public {
        string memory network = "eth_004";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2002;
        createSimpleStorageTaskWithoutNonce(network, address(simpleStorage), 100, firstValue, 0, 1);
        // The old value is now 1, so the second task will fail.
        string memory taskName2 =
            createSimpleStorageTaskWithoutNonce(network, address(simpleStorage), 101, firstValue, 0, 2);

        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("SimpleStorage: oldValue != current");
        ss.simulateStack(network, taskName2);
    }

    function testSimulateStackedTasks_SimpleStoragePasses() public {
        string memory network = "eth_005";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2003;
        createSimpleStorageTaskWithoutNonce(network, address(simpleStorage), 100, firstValue, 0, 1);
        createSimpleStorageTaskWithoutNonce(network, address(simpleStorage), 101, firstValue, 1, 2);
        string memory taskName3 =
            createSimpleStorageTaskWithoutNonce(network, address(simpleStorage), 102, firstValue, 2, 3);

        StackedSimulator ss = new StackedSimulator();
        ss.simulateStack(network, taskName3);

        assertEq(simpleStorage.current(), 3);
    }

    function testSimulateStackedTasks_SimpleStorageFailsWithParentNonceMismanagement() public {
        vm.createSelectFork("mainnet", 22306611); // starting nonce for parent is 12 and for child is 20 at this block.
        string memory network = "eth_006";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2003;
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, parentNonce, ++childNonce, ++childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        string memory expectedPath_006 = string.concat(testDirectory, "/", network, "/", taskName2, "/config.toml");
        vm.expectRevert(
            bytes(
                string.concat(
                    "StateOverrideManager: User-defined nonce (12) is less than current actual nonce (13) for contract: 0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A",
                    " in task config file: ",
                    expectedPath_006
                )
            )
        );
        ss.simulateStack(network, taskName2);
    }

    function testSimulateStackedTasks_SimpleStorageFailsWithFirstChildNonceMismanagement() public {
        vm.createSelectFork("mainnet", 22306611); // starting nonce for parent is 12 and for child is 20 at this block.
        string memory network = "eth_007";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2003;
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, ++parentNonce, childNonce, ++childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        // Child has the wrong nonce, so this should revert.
        string memory expectedPath_007 = string.concat(testDirectory, "/", network, "/", taskName2, "/config.toml");
        vm.expectRevert(
            bytes(
                string.concat(
                    "StateOverrideManager: User-defined nonce (20) is less than current actual nonce (21) for contract: 0x847B5c174615B1B7fDF770882256e2D3E95b9D92",
                    " in task config file: ",
                    expectedPath_007
                )
            )
        );
        ss.simulateStack(network, taskName2);
    }

    function testSimulateStackedTasks_SimpleStorageFailsWithSecondChildNonceMismanagement2() public {
        vm.createSelectFork("mainnet", 22306611);
        string memory network = "eth_008";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2003;
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, ++parentNonce, ++childNonce, childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        // Child has the wrong nonce, so this should revert.
        string memory expectedPath_008 = string.concat(testDirectory, "/", network, "/", taskName2, "/config.toml");
        vm.expectRevert(
            bytes(
                string.concat(
                    "StateOverrideManager: User-defined nonce (22) is less than current actual nonce (23) for contract: 0xc2819DC788505Aac350142A7A707BF9D03E3Bd03",
                    " in task config file: ",
                    expectedPath_008
                )
            )
        );
        ss.simulateStack(network, taskName2);
    }

    function testSimulateStackedTasks_SimpleStoragePassesWithNonceManagement() public {
        vm.createSelectFork("mainnet", 22306611); // Starting nonce for parent is 12 and for child is 20 at this block.
        string memory network = "eth_009";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        uint256 firstValue = 2003;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, ++parentNonce, ++childNonce, ++childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        ss.simulateStack(network, taskName2);
        assertEq(simpleStorage.current(), 2);
        assertEq(IGnosisSafe(rootSafe).nonce(), 14);
        assertEq(IGnosisSafe(childMultisig).nonce(), 22);
        assertEq(IGnosisSafe(childMultisig2).nonce(), 24);
    }

    function testSimulateStackedTasks_SimpleStorageFailsWithWrongOwner() public {
        vm.createSelectFork("mainnet", 22306611); // We know the owners and nonces at this point.
        string memory network = "eth_010";
        SimpleStorage simpleStorage = new SimpleStorage();
        address owner = address(0xb0c4C487C5cf6d67807Bc2008c66fa7e2cE744EC); // Safe but not an owner of the root safe.
        string memory taskName =
            createSimpleStorageTaskWithNonce(network, address(simpleStorage), 100, 2000, 0, 1, 12, 20, 22);
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            bytes(string.concat("Utils: Safe ", vm.toString(owner), " is not an owner of ", vm.toString(rootSafe)))
        );
        ss.simulateStack(network, taskName, owner);
    }
    /// #############################################################
    /// #############################################################
    /// #############################################################

    function testGetNonTerminalTasks_NoTasks() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory tasks = ss.getNonTerminalTasks("fake-network");
        assertEq(tasks.length, 0);
    }

    function testStringConversionValidInput() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("123-task-name");
        assertEq(result, 123, "Expected 123 for input '123-task-name'");

        result = ss.convertPrefixToUint("001-task-name");
        assertEq(result, 1, "Expected 1 for input '001-task-name'");

        result = ss.convertPrefixToUint("999-task-name");
        assertEq(result, 999, "Expected 999 for input '999-task-name'");
    }

    function testStringConversionLeadingZeros() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("000-task-name");
        assertEq(result, 0, "Expected 0 for input '000-task-name'");

        result = ss.convertPrefixToUint("007-task-name");
        assertEq(result, 7, "Expected 7 for input '007-task-name'");
    }

    function testStringConversionShortString() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "StackedSimulator: Invalid task name format. Valid formats are either: 1) A 3-digit prefix followed by a descriptive name (e.g., '123-deploy-contract'), or 2) A date-based format 'YYYY-MM-DD-RN' where YYYY=year, MM=month, DD=day, R=rehearsal indicator (must be 'R'), and N=sequence number (e.g., '2025-01-08-R1')."
        );
        ss.convertPrefixToUint("12"); // Input with less than 3 characters
    }

    function testStringConversionInvalidCharacters() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "vm.parseUint: failed parsing \"12a\" as type `uint256`: missing hex prefix (\"0x\") for hex string"
        );
        ss.convertPrefixToUint("12a-task-name"); // Non-numeric character in the first three characters

        vm.expectRevert(
            "vm.parseUint: failed parsing \"abc\" as type `uint256`: missing hex prefix (\"0x\") for hex string"
        );
        ss.convertPrefixToUint("abc-task-name"); // All invalid characters in the first three characters

        vm.expectRevert("StackedSimulator: Does not support hex strings.");
        ss.convertPrefixToUint("0x1-task-name"); // Hex string
    }

    function testStringConversionEmptyString() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Task name must not be empty.");
        ss.convertPrefixToUint(""); // Empty string
    }

    function testSortTasksAlreadySorted() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](3);
        input[0] = StackedSimulator.TaskInfo({path: "001-task-a", network: "eth", name: "001-task-a"});
        input[1] = StackedSimulator.TaskInfo({path: "002-task-b", network: "eth", name: "002-task-b"});
        input[2] = StackedSimulator.TaskInfo({path: "003-task-c", network: "eth", name: "003-task-c"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertAscendingOrder(sorted);
    }

    function testSortTasksReverseSorted() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](3);
        input[0] = StackedSimulator.TaskInfo({path: "003-task-a", network: "eth", name: "003-task-a"});
        input[1] = StackedSimulator.TaskInfo({path: "002-task-b", network: "eth", name: "002-task-b"});
        input[2] = StackedSimulator.TaskInfo({path: "001-task-c", network: "eth", name: "001-task-c"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertAscendingOrder(sorted);
    }

    function testSortTasksMixedOrder() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](4);
        input[0] = StackedSimulator.TaskInfo({path: "030-task-a", network: "eth", name: "030-task-a"});
        input[1] = StackedSimulator.TaskInfo({path: "005-task-b", network: "eth", name: "005-task-b"});
        input[2] = StackedSimulator.TaskInfo({path: "100-task-c", network: "eth", name: "100-task-c"});
        input[3] = StackedSimulator.TaskInfo({path: "001-task-d", network: "eth", name: "001-task-d"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertAscendingOrder(sorted);
    }

    function testSortTasksDuplicatePrefixes() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](3);
        input[0] = StackedSimulator.TaskInfo({path: "005-task-a", network: "eth", name: "005-task-a"});
        input[1] = StackedSimulator.TaskInfo({path: "005-task-b", network: "eth", name: "005-task-b"});
        input[2] = StackedSimulator.TaskInfo({path: "005-task-c", network: "eth", name: "005-task-c"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertAscendingOrder(sorted);
    }

    function testSortTasksSingleElement() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](1);
        input[0] = StackedSimulator.TaskInfo({path: "999-task", network: "eth", name: "999-task"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertEq(sorted.length, 1);
        assertAscendingOrder(sorted);
    }

    function testSortTasksEmptyArray() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](0);
        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertEq(sorted.length, 0);
    }

    function testListStack_NoTasks() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 taskCount = ss.listStack("fake-network");
        assertEq(taskCount, 0);
    }

    function testListStack_WithTasks() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_011", 2, 400);
        uint256 taskCount = ss.listStack("eth_011");
        assertEq(taskCount, 2);
    }

    function testListStack_WithSpecificTask() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_012", 3, 500);
        uint256 taskCount = ss.listStack("eth_012", "501-task-name");
        assertEq(taskCount, 2); // Should return tasks 500 and 501
    }

    function testListStack_WithSpecificTaskNotFound() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_013", 2, 600);
        vm.expectRevert("StackedSimulator: Task not found in non-terminal tasks");
        ss.listStack("eth_013", "999-task-name");
    }

    function testSimulateStack_WithChildSafe() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_014", 1, 700);
        ss.simulateStack("eth_014", "700-task-name", childMultisig);
    }

    function testSimulateStack_WithZeroAddressChildSafe() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_016", 1, 900);
        vm.expectRevert("StackedSimulator: Child safe must be provided.");
        ss.simulateStack("eth_016", "900-task-name", address(0));
    }

    function testSimulateStack_WithZeroAddressChildSafes() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_017", 1, 950);
        vm.expectRevert("StackedSimulator: Both child safes must be provided.");
        ss.simulateStack("eth_017", "950-task-name", address(0), address(0));
    }

    function testSimulateStack_WithOneZeroAddressChildSafe() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_018", 1, 960);
        vm.expectRevert("StackedSimulator: Both child safes must be provided.");
        ss.simulateStack("eth_018", "960-task-name", address(1), address(0));
    }

    function testSimulateStack_WithOnlyNetwork() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_019", 1, 970);
        ss.simulateStack("eth_019");
    }

    function testGetChildSafePaths_RootSafeWithTwoChildSafes() public {
        vm.createSelectFork("mainnet", 22306611);
        StackedSimulator ss = new StackedSimulator();
        address[][] memory paths = ss.getChildSafePaths(rootSafe);
        assertEq(paths.length, 2, "expected one path per child safe");
        assertEq(paths[0].length, 1, "depth-1 child safes have EOA owners, so paths are single-hop");
        assertEq(paths[1].length, 1, "depth-1 child safes have EOA owners, so paths are single-hop");
        assertTrue(
            (paths[0][0] == childMultisig && paths[1][0] == childMultisig2)
                || (paths[0][0] == childMultisig2 && paths[1][0] == childMultisig),
            "expected the foundation and security council safes"
        );
    }

    function testGetChildSafePaths_ExpandsNestedChildSafeIntoDepth2Paths() public {
        vm.createSelectFork("mainnet", 22306611);
        StackedSimulator ss = new StackedSimulator();
        // Make the foundation safe nested: its only owners are the security council safe and a third Safe.
        address otherSafe = 0x42d27eEA1AD6e22Af6284F609847CB3Cd56B9c64; // A Safe at this block.
        vm.mockCall(
            childMultisig,
            abi.encodeCall(IGnosisSafe.getOwners, ()),
            abi.encode(Solarray.addresses(childMultisig2, otherSafe))
        );
        address[][] memory paths = ss.getChildSafePaths(rootSafe);
        // Expect [council, foundation], [otherSafe, foundation] (depth-2, leaf first) and [council] (depth-1 leaf).
        assertEq(paths.length, 3);
        uint256 depth2Paths;
        for (uint256 i = 0; i < paths.length; i++) {
            if (paths[i].length == 2) {
                depth2Paths++;
                assertEq(paths[i][1], childMultisig, "depth-2 paths go through the nested foundation safe");
                assertTrue(paths[i][0] == childMultisig2 || paths[i][0] == otherSafe);
            } else {
                assertEq(paths[i].length, 1);
                assertEq(paths[i][0], childMultisig2);
            }
        }
        assertEq(depth2Paths, 2);
    }

    function testGetChildSafePaths_NoSafeOwnersMeansNoPaths() public {
        vm.createSelectFork("mainnet", 22306611);
        StackedSimulator ss = new StackedSimulator();
        // Make every owner of the foundation safe an EIP-7702-delegated EOA: nothing is left to simulate as a child.
        address[] memory owners = IGnosisSafe(childMultisig).getOwners();
        for (uint256 i = 0; i < owners.length; i++) {
            vm.etch(owners[i], abi.encodePacked(hex"ef0100", address(0xdead)));
        }
        assertEq(ss.getChildSafePaths(childMultisig).length, 0);
    }

    function testGetChildSafePaths_SkipsEip7702DelegatedOwner() public {
        vm.createSelectFork("mainnet", 22306611);
        StackedSimulator ss = new StackedSimulator();
        address[] memory owners = IGnosisSafe(rootSafe).getOwners();
        // Turn the first child safe into an EIP-7702-delegated EOA (0xef0100 ++ delegate address).
        vm.etch(owners[0], abi.encodePacked(hex"ef0100", address(0xdead)));
        address[][] memory paths = ss.getChildSafePaths(rootSafe);
        assertEq(paths.length, owners.length - 1, "7702-delegated owner must be skipped");
        for (uint256 i = 0; i < paths.length; i++) {
            assertTrue(paths[i][0] != owners[0]);
        }
    }

    function testSimulateStackAllChildSafes_NestedStackPassesAndIsolatesRuns() public {
        vm.createSelectFork("mainnet", 22306611); // Starting nonce for parent is 12 and for child is 20 at this block.
        string memory network = "eth_030";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        uint256 firstValue = 2003;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, ++parentNonce, ++childNonce, ++childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        // Each task is simulated on both child safes. Task 2's nonces only line up if the stack was advanced by
        // exactly one execution of task 1 (i.e. the per-child runs of task 1 were reverted).
        ss.simulateStackAllChildSafes(network, taskName2);

        // The last task's child-safe runs are reverted and it is not re-executed, so the fork is left in the state
        // after task 1 only.
        assertEq(simpleStorage.current(), 1);
        assertEq(IGnosisSafe(rootSafe).nonce(), 13);
        assertEq(IGnosisSafe(childMultisig).nonce(), 21);
        assertEq(IGnosisSafe(childMultisig2).nonce(), 23);
    }

    function testSimulateStackAllChildSafes_FailsWhenAChildSafeRunFails() public {
        vm.createSelectFork("mainnet", 22306611);
        string memory network = "eth_031";
        SimpleStorage simpleStorage = new SimpleStorage();
        uint256 firstValue = 2003;
        uint256 parentNonce = 12;
        uint256 childNonce = 20;
        uint256 childNonce2 = 22;
        createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 100, firstValue, 0, 1, parentNonce, childNonce, childNonce2
        );
        // Second child safe's nonce is not bumped, so task 2 is invalid.
        string memory taskName2 = createSimpleStorageTaskWithNonce(
            network, address(simpleStorage), 101, firstValue, 1, 2, ++parentNonce, ++childNonce, childNonce2
        );

        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: one or more child-safe simulations failed (see summary above).");
        ss.simulateStackAllChildSafes(network, taskName2);
    }

    function testSimulateStackAllChildSafes_RefusesStackedSigningMode() public {
        StackedSimulator ss = new StackedSimulator();
        createTestTasks("eth_032", 1, 970);
        vm.setEnv("STACKED_SIGNING_MODE", "true");
        vm.expectRevert(
            "StackedSimulator: simulateStackAllChildSafes is simulation-only and cannot be used for signing."
        );
        ss.simulateStackAllChildSafes("eth_032", "970-task-name");
        vm.setEnv("STACKED_SIGNING_MODE", "false");
    }

    function testConvertPrefixToUint_ExactThreeCharacters() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("123-task-name");
        assertEq(result, 123, "Should handle exactly 3 characters");
    }

    function testConvertPrefixToUint_LeadingZeros() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("007-task-name");
        assertEq(result, 7, "Should handle leading zeros correctly");
    }

    function testConvertPrefixToUint_ZeroPrefix() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("000-task-name");
        assertEq(result, 0, "Should handle zero prefix correctly");
    }

    function testConvertPrefixToUint_MaxValidPrefix() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("999-task-name");
        assertEq(result, 999, "Should handle maximum valid prefix");
    }

    function testConvertPrefixToUint_InvalidLength() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "StackedSimulator: Invalid task name format. Valid formats are either: 1) A 3-digit prefix followed by a descriptive name (e.g., '123-deploy-contract'), or 2) A date-based format 'YYYY-MM-DD-RN' where YYYY=year, MM=month, DD=day, R=rehearsal indicator (must be 'R'), and N=sequence number (e.g., '2025-01-08-R1')."
        );
        ss.convertPrefixToUint("12-task-name"); // Only 2 characters
    }

    function testConvertPrefixToUint_TooLongPrefix() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "StackedSimulator: Invalid task name format. Valid formats are either: 1) A 3-digit prefix followed by a descriptive name (e.g., '123-deploy-contract'), or 2) A date-based format 'YYYY-MM-DD-RN' where YYYY=year, MM=month, DD=day, R=rehearsal indicator (must be 'R'), and N=sequence number (e.g., '2025-01-08-R1')."
        );
        ss.convertPrefixToUint("1234-task-name"); // 4 characters
    }

    function testConvertPrefixToUint_NoHyphen() public {
        StackedSimulator ss = new StackedSimulator();
        // The validation order is: length check first, then hyphen check
        vm.expectRevert(
            "StackedSimulator: Invalid task name format. Valid formats are either: 1) A 3-digit prefix followed by a descriptive name (e.g., '123-deploy-contract'), or 2) A date-based format 'YYYY-MM-DD-RN' where YYYY=year, MM=month, DD=day, R=rehearsal indicator (must be 'R'), and N=sequence number (e.g., '2025-01-08-R1')."
        );
        ss.convertPrefixToUint("123taskname"); // No hyphen, but also wrong length
    }

    function testConvertPrefixToUint_EmptyString() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Task name must not be empty.");
        ss.convertPrefixToUint(""); // Empty string
    }

    function testConvertPrefixToUint_HexString() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Does not support hex strings.");
        ss.convertPrefixToUint("0x1-task-name"); // Hex string
    }

    // Tests for date-based format
    function testConvertPrefixToUint_ValidDateFormat() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("2025-01-08-R1-welcome");
        // Expected: (2025 * 10000 + 1 * 100 + 8) * 10000 + 1 = 20250108 * 10000 + 1 = 202501080001
        assertEq(result, 202501080001, "Should correctly parse date-based format");
    }

    function testConvertPrefixToUint_DateFormatWithLargerRehearsalNumber() public {
        StackedSimulator ss = new StackedSimulator();
        uint256 result = ss.convertPrefixToUint("2025-07-21-R15-task");
        // Expected: (2025 * 10000 + 7 * 100 + 21) * 10000 + 15 = 20250721 * 10000 + 15 = 202507210015
        assertEq(result, 202507210015, "Should correctly parse date with larger rehearsal number");
    }

    function testConvertPrefixToUint_InvalidYear() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Year must be <= 2100");
        ss.convertPrefixToUint("2101-01-08-R1-task"); // Year > 2100
    }

    function testConvertPrefixToUint_InvalidMonthTooHigh() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Month must be between 1 and 12");
        ss.convertPrefixToUint("2025-13-08-R1-task"); // Month > 12
    }

    function testConvertPrefixToUint_InvalidMonthZero() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Month must be between 1 and 12");
        ss.convertPrefixToUint("2025-00-08-R1-task"); // Month = 0
    }

    function testConvertPrefixToUint_InvalidDayTooHigh() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Day must be between 1 and 31");
        ss.convertPrefixToUint("2025-01-32-R1-task"); // Day > 31
    }

    function testConvertPrefixToUint_InvalidDayZero() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert("StackedSimulator: Day must be between 1 and 31");
        ss.convertPrefixToUint("2025-01-00-R1-task"); // Day = 0
    }

    function testConvertPrefixToUint_MissingRPrefix() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "StackedSimulator: Date-based format requires 'R' prefix in fourth component (e.g., YYYY-MM-DD-RN)"
        );
        ss.convertPrefixToUint("2025-01-08-1-task"); // Missing R prefix
    }

    function testConvertPrefixToUint_LowercaseRPrefix() public {
        StackedSimulator ss = new StackedSimulator();
        vm.expectRevert(
            "StackedSimulator: Date-based format requires 'R' prefix in fourth component (e.g., YYYY-MM-DD-RN)"
        );
        ss.convertPrefixToUint("2025-01-08-r1-task"); // Lowercase r instead of R
    }

    function testSortTasksLargeNumbers() public {
        StackedSimulator ss = new StackedSimulator();
        StackedSimulator.TaskInfo[] memory input = new StackedSimulator.TaskInfo[](3);
        input[0] = StackedSimulator.TaskInfo({path: "999-task", network: "eth", name: "999-task"});
        input[1] = StackedSimulator.TaskInfo({path: "500-task", network: "eth", name: "500-task"});
        input[2] = StackedSimulator.TaskInfo({path: "750-task", network: "eth", name: "750-task"});

        StackedSimulator.TaskInfo[] memory sorted = ss.sortTasksByPrefix(input);
        assertAscendingOrder(sorted);
    }

    function assertAscendingOrder(StackedSimulator.TaskInfo[] memory input) internal {
        StackedSimulator ss = new StackedSimulator();
        for (uint256 i = 0; i < input.length - 1; i++) {
            uint256 uintValueI = ss.convertPrefixToUint(input[i].name);
            uint256 uintValueJ = ss.convertPrefixToUint(input[i + 1].name);
            assertTrue(uintValueI <= uintValueJ);
        }
    }

    /// @notice Creates a set of tasks that can be used to test the StackedSimulator.
    /// This helps asserting that the StackedSimulator is correctly simulating the tasks in the correct order.
    function createTestTasks(string memory network, uint256 amount, uint256 startTaskIndex)
        internal
        returns (string[] memory taskNames_)
    {
        string memory commonToml = "l2chains = [{name = \"OP Mainnet\", chainId = 10}]\n" "\n"
            "templateName = \"SetEIP1967Implementation\"\n contractIdentifier = \"OptimismPortalProxy\"\n";
        vm.prank(address(0));
        bytes memory portalImplCode = address(Proxy(payable(optimismPortalProxy)).implementation()).code;

        taskNames_ = new string[](amount);
        for (uint256 i = 0; i < amount; i++) {
            string memory taskName = getNextTaskName(startTaskIndex + i);
            string memory taskDir = string.concat(testDirectory, "/", network, "/", taskName);
            taskNames_[i] = taskName;
            _setupTaskDir(taskDir);

            address newImplementation = makeAddr(taskName);
            vm.etch(newImplementation, portalImplCode);
            string memory toml =
                string.concat(commonToml, "newImplementation = \"", LibString.toHexString(newImplementation), "\"\n");
            vm.writeFile(string.concat(taskDir, "/config.toml"), toml);
        }
    }

    // Helper to handle common directory setup
    function _setupTaskDir(string memory taskDir) internal {
        vm.createDir(taskDir, true);
        vm.writeFile(string.concat(taskDir, "/README.md"), "This is a test README.md file.");
    }

    // Base TOML configuration builder
    function _buildBaseToml(address simpleStorage, uint256 firstValue, uint256 oldValue, uint256 newValue)
        internal
        view
        returns (string memory)
    {
        return string.concat(
            "templateName = \"StackSimulationTestTemplate\"\n\n",
            "firstValue = ",
            LibString.toString(firstValue),
            "\n",
            "oldValue = ",
            LibString.toString(oldValue),
            "\n",
            "newValue = ",
            LibString.toString(newValue),
            "\n\n",
            "[addresses]\n",
            "SimpleStorage = \"",
            LibString.toHexString(simpleStorage),
            "\"\n",
            "SimpleStorageOwner = \"",
            LibString.toHexString(rootSafe),
            "\"\n"
        );
    }

    // With nonce wrapper
    function createSimpleStorageTaskWithNonce(
        string memory network,
        address simpleStorage,
        uint256 startTaskIndex,
        uint256 firstValue,
        uint256 oldValue,
        uint256 newValue,
        uint256 parentNonce,
        uint256 childNonce1,
        uint256 childNonce2
    ) internal returns (string memory taskName_) {
        string memory taskName = getNextTaskName(startTaskIndex);
        string memory taskDir = string.concat(testDirectory, "/", network, "/", taskName);
        _setupTaskDir(taskDir);

        string memory toml = string.concat(
            _buildBaseToml(simpleStorage, firstValue, oldValue, newValue),
            "\n[stateOverrides]\n",
            LibString.toHexString(rootSafe),
            " = [\n",
            "    {key = 5, value = ",
            vm.toString(parentNonce),
            "}]",
            "\n",
            LibString.toHexString(childMultisig),
            " = [\n",
            "    {key = 5, value = ",
            vm.toString(childNonce1),
            "}]",
            "\n",
            LibString.toHexString(childMultisig2),
            " = [\n",
            "    {key = 5, value = ",
            vm.toString(childNonce2),
            "}",
            "\n]\n"
        );

        vm.writeFile(string.concat(taskDir, "/config.toml"), toml);
        return taskName;
    }

    // Without nonce wrapper
    function createSimpleStorageTaskWithoutNonce(
        string memory network,
        address simpleStorage,
        uint256 startTaskIndex,
        uint256 firstValue,
        uint256 oldValue,
        uint256 newValue
    ) internal returns (string memory taskName_) {
        string memory taskName = getNextTaskName(startTaskIndex);
        string memory taskDir = string.concat(testDirectory, "/", network, "/", taskName);
        _setupTaskDir(taskDir);

        vm.writeFile(
            string.concat(taskDir, "/config.toml"), _buildBaseToml(simpleStorage, firstValue, oldValue, newValue)
        );
        return taskName;
    }

    function getNextTaskName(uint256 startTaskIndex) internal pure returns (string memory taskName_) {
        require(startTaskIndex <= 999, "Task counter exceeded limit");
        // Format the task name as "XXX-task-name" where XXX is a zero-padded number
        taskName_ = string(
            abi.encodePacked(
                startTaskIndex < 10 ? "00" : (startTaskIndex < 100 ? "0" : ""),
                LibString.toString(startTaskIndex),
                "-task-name"
            )
        );
    }
}
