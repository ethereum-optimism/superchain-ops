// SPDX-License-Identifier: MIT
pragma solidity ^0.8.15;

import {VmSafe} from "forge-std/Vm.sol";
import {Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {Action} from "src/libraries/MultisigTypes.sol";
import {AccountAccessParser} from "src/libraries/AccountAccessParser.sol";
import {GnosisSafeHashes} from "src/libraries/GnosisSafeHashes.sol";

/// @notice Renders the `bundle.json` of a task: one JSON document with the task inputs, the calldata, the hashes
/// to sign and the expected state changes, so that a tool (or a person) can read everything from a single file.
///
/// @dev The output is deterministic. Keys are written in a fixed order, no timestamps, paths or links are included,
/// and every value comes from the simulation or from `config.toml`. Running the same task at the same fork block
/// produces the same bytes. `vm.writeJson` pretty prints the result with a two space indent.
///
/// Numbers that can exceed 2^53 (nonces, values, wei amounts) are written as decimal strings.
library TaskBundle {
    VmSafe private constant vm = VmSafe(address(uint160(uint256(keccak256("hevm cheat code")))));

    /// @notice Version of the bundle format. Bump it when a key is renamed, removed or changes meaning.
    uint256 internal constant SCHEMA_VERSION = 1;

    /// @notice A safe taking part in the task. Ordered from the root safe (depth 0) downwards.
    /// @param safe The safe address.
    /// @param nonce The nonce the transaction is built with.
    /// @param multicall The Multicall3 flavour used by the safe (`DelegateCall` variant for the root).
    /// @param callData The calldata the safe executes (`aggregate3` for the root, `approveHash` for child safes).
    /// @param txHash The Safe transaction hash for `callData` at `nonce`.
    struct BundleSafe {
        address safe;
        uint256 nonce;
        address multicall;
        bytes callData;
        bytes32 txHash;
    }

    /// @notice A safe whose owners sign for it. `dataToSign` is `0x1901 || domainSeparator || safeTxHash`.
    struct BundleSigner {
        address safe;
        bytes dataToSign;
    }

    /// @notice Everything that goes into the bundle.
    struct BundleInput {
        string network;
        string taskName;
        string template;
        bytes32 configHash;
        uint256 chainId;
        uint256 forkBlockNumber; // 0 when the fork block is not pinned.
        BundleSafe[] safes;
        BundleSigner[] signers;
        Action[] actions;
        AccountAccessParser.DecodedTransfer[] transfers;
        AccountAccessParser.DecodedStateDiff[] stateDiffs;
    }

    /// @notice Returns the compact JSON of the bundle. Write it with `vm.writeJson` to get the pretty printed file.
    function render(BundleInput memory _in) internal pure returns (string memory) {
        string memory task = string.concat(
            '{"network":',
            _str(_in.network),
            ',"name":',
            _str(_in.taskName),
            ',"template":',
            _str(_in.template),
            ',"configKeccak256":',
            _str(vm.toString(_in.configHash)),
            ',"chainId":',
            vm.toString(_in.chainId)
        );
        if (_in.forkBlockNumber != 0) {
            task = string.concat(task, ',"forkBlockNumber":', vm.toString(_in.forkBlockNumber));
        }
        task = string.concat(task, "}");

        return string.concat(
            '{"schemaVersion":',
            vm.toString(SCHEMA_VERSION),
            ',"task":',
            task,
            ',"safes":',
            _safes(_in.safes),
            ',"signing":',
            _signers(_in.signers),
            ',"actions":',
            _actions(_in.actions),
            ',"stateChanges":',
            _stateChanges(_in.stateDiffs),
            ',"transfers":',
            _transfers(_in.transfers),
            "}"
        );
    }

    // ---------------------------------------------------------------
    // Sections
    // ---------------------------------------------------------------

    function _safes(BundleSafe[] memory _safeList) private pure returns (string memory out_) {
        out_ = "[";
        for (uint256 i; i < _safeList.length; i++) {
            BundleSafe memory s = _safeList[i];
            out_ = string.concat(
                out_,
                i == 0 ? "" : ",",
                '{"depth":',
                vm.toString(i),
                ',"address":',
                _str(vm.toString(s.safe)),
                ',"nonce":',
                _str(vm.toString(s.nonce)),
                ',"multicall":',
                _str(vm.toString(s.multicall)),
                ',"calldata":',
                _str(vm.toString(s.callData)),
                ',"safeTxHash":',
                _str(vm.toString(s.txHash)),
                "}"
            );
        }
        out_ = string.concat(out_, "]");
    }

    function _signers(BundleSigner[] memory _signerList) private pure returns (string memory out_) {
        out_ = "[";
        for (uint256 i; i < _signerList.length; i++) {
            (bytes32 domainHash, bytes32 messageHash) =
                GnosisSafeHashes.getDomainAndMessageHashFromEncodedTransactionData(_signerList[i].dataToSign);
            out_ = string.concat(
                out_,
                i == 0 ? "" : ",",
                '{"safe":',
                _str(vm.toString(_signerList[i].safe)),
                ',"dataToSign":',
                _str(vm.toString(_signerList[i].dataToSign)),
                ',"domainHash":',
                _str(vm.toString(domainHash)),
                ',"messageHash":',
                _str(vm.toString(messageHash)),
                "}"
            );
        }
        out_ = string.concat(out_, "]");
    }

    function _actions(Action[] memory _actionList) private pure returns (string memory out_) {
        out_ = "[";
        for (uint256 i; i < _actionList.length; i++) {
            Action memory a = _actionList[i];
            out_ = string.concat(
                out_,
                i == 0 ? "" : ",",
                '{"target":',
                _str(vm.toString(a.target)),
                ',"value":',
                _str(vm.toString(a.value)),
                ',"operation":',
                _str(a.operation == Enum.Operation.DelegateCall ? "delegatecall" : "call"),
                ',"data":',
                _str(vm.toString(a.arguments)),
                ',"description":',
                _str(a.description),
                "}"
            );
        }
        out_ = string.concat(out_, "]");
    }

    function _stateChanges(AccountAccessParser.DecodedStateDiff[] memory _diffs)
        private
        pure
        returns (string memory out_)
    {
        out_ = "[";
        for (uint256 i; i < _diffs.length; i++) {
            AccountAccessParser.DecodedStateDiff memory d = _diffs[i];
            out_ = string.concat(
                out_,
                i == 0 ? "" : ",",
                '{"address":',
                _str(vm.toString(d.who)),
                ',"contract":',
                _str(d.contractName),
                ',"l2ChainId":',
                _str(vm.toString(d.l2ChainId)),
                ',"slot":',
                _str(vm.toString(d.raw.slot)),
                ',"oldValue":',
                _str(vm.toString(d.raw.oldValue)),
                ',"newValue":',
                _str(vm.toString(d.raw.newValue))
            );
            out_ = string.concat(out_, ',"summary":', _str(d.decoded.summary), "}");
        }
        out_ = string.concat(out_, "]");
    }

    function _transfers(AccountAccessParser.DecodedTransfer[] memory _list) private pure returns (string memory out_) {
        out_ = "[";
        for (uint256 i; i < _list.length; i++) {
            AccountAccessParser.DecodedTransfer memory t = _list[i];
            out_ = string.concat(
                out_,
                i == 0 ? "" : ",",
                '{"from":',
                _str(vm.toString(t.from)),
                ',"to":',
                _str(vm.toString(t.to)),
                ',"token":',
                _str(vm.toString(t.tokenAddress)),
                ',"value":',
                _str(vm.toString(t.value)),
                "}"
            );
        }
        out_ = string.concat(out_, "]");
    }

    // ---------------------------------------------------------------
    // JSON helpers
    // ---------------------------------------------------------------

    /// @notice Quotes and escapes a string as a JSON string literal.
    function _str(string memory _s) private pure returns (string memory) {
        bytes memory b = bytes(_s);
        bytes memory out = new bytes(b.length * 6 + 2); // Worst case: every byte becomes a six byte escape.
        uint256 n;
        out[n++] = '"';
        bytes16 hexChars = "0123456789abcdef";
        for (uint256 i; i < b.length; i++) {
            bytes1 c = b[i];
            if (c == '"' || c == "\\") {
                out[n++] = "\\";
                out[n++] = c;
            } else if (c == 0x0a) {
                out[n++] = "\\";
                out[n++] = "n";
            } else if (c == 0x0d) {
                out[n++] = "\\";
                out[n++] = "r";
            } else if (c == 0x09) {
                out[n++] = "\\";
                out[n++] = "t";
            } else if (uint8(c) < 0x20) {
                out[n++] = "\\";
                out[n++] = "u";
                out[n++] = "0";
                out[n++] = "0";
                out[n++] = hexChars[uint8(c) >> 4];
                out[n++] = hexChars[uint8(c) & 0x0f];
            } else {
                out[n++] = c;
            }
        }
        out[n++] = '"';
        assembly {
            mstore(out, n)
        }
        return string(out);
    }
}
