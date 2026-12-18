// SPDX-License-Identifier: MIT
pragma solidity ^0.8.15;

import {Test} from "forge-std/Test.sol";
import {Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {TaskBundle} from "src/libraries/TaskBundle.sol";
import {Action} from "src/libraries/MultisigTypes.sol";
import {AccountAccessParser} from "src/libraries/AccountAccessParser.sol";
import {GnosisSafeHashes} from "src/libraries/GnosisSafeHashes.sol";

contract TaskBundle_Render_Test is Test {
    address internal constant ROOT = address(0x1111111111111111111111111111111111111111);
    address internal constant CHILD = address(0x2222222222222222222222222222222222222222);
    address internal constant MULTICALL = address(0xcA11bde05977b3631167028862bE2a173976CA11);

    function _input() internal pure returns (TaskBundle.BundleInput memory in_) {
        in_.network = "sep";
        in_.taskName = "001-example";
        in_.template = "ExampleTemplate";
        in_.configHash = keccak256("config");
        in_.chainId = 11155111;

        in_.safes = new TaskBundle.BundleSafe[](2);
        in_.safes[0] = TaskBundle.BundleSafe({
            safe: ROOT,
            nonce: 7,
            multicall: MULTICALL,
            callData: hex"174dea71",
            txHash: keccak256("root")
        });
        in_.safes[1] = TaskBundle.BundleSafe({
            safe: CHILD,
            nonce: 2 ** 200,
            multicall: MULTICALL,
            callData: hex"6a761202",
            txHash: keccak256("child")
        });

        in_.signers = new TaskBundle.BundleSigner[](1);
        in_.signers[0] = TaskBundle.BundleSigner({
            safe: CHILD,
            dataToSign: abi.encodePacked(hex"1901", keccak256("domain"), keccak256("message"))
        });

        in_.actions = new Action[](1);
        in_.actions[0] = Action({
            target: ROOT,
            value: 0,
            arguments: hex"deadbeef",
            operation: Enum.Operation.DelegateCall,
            description: "Quote \" backslash \\ newline \n tab \t control \x01 end"
        });

        in_.transfers = new AccountAccessParser.DecodedTransfer[](1);
        in_.transfers[0] =
            AccountAccessParser.DecodedTransfer({from: ROOT, to: CHILD, value: 1 ether, tokenAddress: address(0)});

        in_.stateDiffs = new AccountAccessParser.DecodedStateDiff[](1);
        in_.stateDiffs[0] = AccountAccessParser.DecodedStateDiff({
            who: ROOT,
            l2ChainId: 10,
            contractName: "Example",
            raw: AccountAccessParser.StateDiff({
                slot: bytes32(uint256(5)),
                oldValue: bytes32(uint256(1)),
                newValue: bytes32(uint256(2))
            }),
            decoded: AccountAccessParser.DecodedSlot({
                kind: "uint256",
                oldValue: "1",
                newValue: "2",
                summary: "nonce",
                detail: "ignored"
            })
        });
    }

    /// @notice The output is valid JSON and exposes the values under the documented keys.
    function test_render_validJsonWithExpectedKeys_succeeds() public {
        string memory json = TaskBundle.render(_input());

        assertEq(vm.parseJsonUint(json, ".schemaVersion"), 1);
        assertEq(vm.parseJsonString(json, ".task.network"), "sep");
        assertEq(vm.parseJsonString(json, ".task.name"), "001-example");
        assertEq(vm.parseJsonString(json, ".task.template"), "ExampleTemplate");
        assertEq(vm.parseJsonBytes32(json, ".task.configKeccak256"), keccak256("config"));
        assertEq(vm.parseJsonUint(json, ".task.chainId"), 11155111);

        assertEq(vm.parseJsonUint(json, ".safes[0].depth"), 0);
        assertEq(vm.parseJsonAddress(json, ".safes[0].address"), ROOT);
        assertEq(vm.parseJsonUint(json, ".safes[1].depth"), 1);
        assertEq(vm.parseJsonAddress(json, ".safes[1].address"), CHILD);
        assertEq(vm.parseJsonBytes32(json, ".safes[0].safeTxHash"), keccak256("root"));
        assertEq(vm.parseJsonBytes(json, ".safes[0].calldata"), hex"174dea71");

        assertEq(vm.parseJsonString(json, ".actions[0].operation"), "delegatecall");
        assertEq(vm.parseJsonBytes(json, ".actions[0].data"), hex"deadbeef");

        assertEq(vm.parseJsonAddress(json, ".stateChanges[0].address"), ROOT);
        assertEq(vm.parseJsonBytes32(json, ".stateChanges[0].slot"), bytes32(uint256(5)));
        assertEq(vm.parseJsonString(json, ".stateChanges[0].summary"), "nonce");

        assertEq(vm.parseJsonUint(json, ".transfers[0].value"), 1 ether);
    }

    /// @notice The domain and message hashes of a signer are derived from its data to sign.
    function test_render_signerHashes_succeeds() public {
        TaskBundle.BundleInput memory input = _input();
        string memory json = TaskBundle.render(input);

        assertEq(vm.parseJsonBytes(json, ".signing[0].dataToSign"), input.signers[0].dataToSign);
        assertEq(vm.parseJsonBytes32(json, ".signing[0].domainHash"), keccak256("domain"));
        assertEq(vm.parseJsonBytes32(json, ".signing[0].messageHash"), keccak256("message"));
        (bytes32 domainHash, bytes32 messageHash) =
            GnosisSafeHashes.getDomainAndMessageHashFromEncodedTransactionData(input.signers[0].dataToSign);
        assertEq(domainHash, keccak256("domain"));
        assertEq(messageHash, keccak256("message"));
    }

    /// @notice Values above 2^53 are written as decimal strings so JSON readers do not round them.
    function test_render_largeNumbers_areExactStrings() public {
        string memory json = TaskBundle.render(_input());
        assertEq(vm.parseJsonString(json, ".safes[1].nonce"), vm.toString(uint256(2 ** 200)));
    }

    /// @notice Quotes, backslashes and control characters in free text survive a round trip.
    function test_render_escapesFreeText_succeeds() public {
        string memory json = TaskBundle.render(_input());
        assertEq(
            vm.parseJsonString(json, ".actions[0].description"),
            "Quote \" backslash \\ newline \n tab \t control \x01 end"
        );
    }

    /// @notice The fork block is only written when it is pinned.
    function test_render_forkBlock_onlyWhenPinned() public {
        TaskBundle.BundleInput memory input = _input();
        assertFalse(vm.keyExistsJson(TaskBundle.render(input), ".task.forkBlockNumber"));

        input.forkBlockNumber = 12345;
        assertEq(vm.parseJsonUint(TaskBundle.render(input), ".task.forkBlockNumber"), 12345);
    }

    /// @notice Rendering the same input twice gives the same bytes.
    function test_render_isDeterministic_succeeds() public {
        assertEq(TaskBundle.render(_input()), TaskBundle.render(_input()));
    }

    /// @notice Empty lists render as empty arrays, not as missing keys.
    function test_render_emptyLists_succeeds() public {
        TaskBundle.BundleInput memory input;
        input.network = "eth";
        input.taskName = "000-empty";
        input.template = "T";
        string memory json = TaskBundle.render(input);
        assertTrue(vm.keyExistsJson(json, ".safes"));
        assertTrue(vm.keyExistsJson(json, ".signing"));
        assertTrue(vm.keyExistsJson(json, ".actions"));
        assertTrue(vm.keyExistsJson(json, ".stateChanges"));
        assertTrue(vm.keyExistsJson(json, ".transfers"));
    }
}
