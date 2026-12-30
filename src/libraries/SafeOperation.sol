// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {LibSort} from "@solady/utils/LibSort.sol";
import {IGnosisSafe, Enum} from "@base-contracts/script/universal/IGnosisSafe.sol";
import {Signatures} from "@base-contracts/script/universal/Signatures.sol";
import {Vm, VmSafe} from "forge-std/Vm.sol";

/// @notice ERC-4337 v0.7 user operation, as the EntryPoint takes it.
struct PackedUserOperation {
    address sender;
    uint256 nonce;
    bytes initCode;
    bytes callData;
    bytes32 accountGasLimits;
    uint256 preVerificationGas;
    bytes32 gasFees;
    bytes paymasterAndData;
    bytes signature;
}

interface IEntryPoint {
    function handleOps(PackedUserOperation[] calldata ops, address payable beneficiary) external;
    function getNonce(address sender, uint192 key) external view returns (uint256);
}

interface ISafe4337Module {
    function executeUserOp(address to, uint256 value, bytes memory data, uint8 operation) external;
    function getOperationHash(PackedUserOperation calldata userOp) external view returns (bytes32);
    function domainSeparator() external view returns (bytes32);
    function encodeMessageDataForSafe(address safe, bytes memory message) external view returns (bytes memory);
}

/// @title SafeOperation
/// @notice Builds and encodes the operations that a Safe executes in a lane, through the EntryPoint and Safe's
/// 4337 module, instead of with its own nonce.
library SafeOperation {
    Vm private constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    /// @notice EntryPoint v0.7. Same address on mainnet and Sepolia.
    IEntryPoint internal constant ENTRY_POINT = IEntryPoint(0x0000000071727De22E5E9d8BAf0edAc6f37da032);

    /// @notice Safe4337Module v0.3.0. Same address on mainnet and Sepolia.
    ISafe4337Module internal constant MODULE = ISafe4337Module(0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226);

    /// @notice Gas limits that the owners sign. The call can't use more than the 15M that other tasks are limited to.
    uint128 private constant CALL_GAS_LIMIT = 15_000_000;
    uint128 private constant VERIFICATION_GAS_LIMIT = 1_000_000;

    /// @notice Gas limit of the transaction. The EntryPoint requires all of the signed gas (~15.6M) to be available,
    /// however little the task uses. Stays below the 16,777,216 gas cap of EIP-7825.
    uint256 internal constant TRANSACTION_GAS_LIMIT = 16_500_000;

    /// @notice Storage slot of the EntryPoint's `nonceSequenceNumber` mapping.
    uint256 internal constant NONCE_SEQUENCE_SLOT = 1;

    /// @notice Length in bytes of an owner signature, packed as (r, s, v).
    uint256 private constant SIGNATURE_LENGTH = 65;

    /// @notice Topic of the event in which the EntryPoint reports if the operation succeeded.
    bytes32 private constant USER_OPERATION_EVENT =
        keccak256("UserOperationEvent(bytes32,address,address,uint256,bool,uint256,uint256)");

    bytes32 private constant SAFE_OP_TYPEHASH = keccak256(
        "SafeOp(address safe,uint256 nonce,bytes initCode,bytes callData,uint128 verificationGasLimit,uint128 callGasLimit,uint256 preVerificationGas,uint128 maxPriorityFeePerGas,uint128 maxFeePerGas,bytes paymasterAndData,uint48 validAfter,uint48 validUntil,address entryPoint)"
    );

    /// @notice Builds the operation in which `safe` delegatecalls `target`. Returned as the batch that `handleOps` takes.
    /// All fees are zero: whoever sends the transaction pays for it.
    function build(
        address safe,
        address target,
        bytes memory data,
        uint256 nonce,
        uint48 validAfter,
        uint48 validUntil,
        bytes memory signatures
    ) internal pure returns (PackedUserOperation[] memory ops_) {
        ops_ = new PackedUserOperation[](1);
        ops_[0].sender = safe;
        ops_[0].nonce = nonce;
        ops_[0].callData =
            abi.encodeCall(ISafe4337Module.executeUserOp, (target, 0, data, uint8(Enum.Operation.DelegateCall)));
        ops_[0].accountGasLimits = bytes32(abi.encodePacked(VERIFICATION_GAS_LIMIT, CALL_GAS_LIMIT));
        ops_[0].signature = abi.encodePacked(validAfter, validUntil, signatures);
    }

    /// @notice Returns the EIP-712 data whose hash the owners of the Safe sign, checked against the deployed module.
    function encode(PackedUserOperation memory op, uint48 validAfter, uint48 validUntil)
        internal
        view
        returns (bytes memory data_)
    {
        bytes32 emptyHash = keccak256("");
        // Encoded in two halves to avoid a "stack too deep" error. The zeros are preVerificationGas and the two fees.
        bytes32 structHash = keccak256(
            bytes.concat(
                abi.encode(
                    SAFE_OP_TYPEHASH, op.sender, op.nonce, emptyHash, keccak256(op.callData), VERIFICATION_GAS_LIMIT
                ),
                abi.encode(CALL_GAS_LIMIT, 0, 0, 0, emptyHash, validAfter, validUntil, ENTRY_POINT)
            )
        );
        data_ = abi.encodePacked(hex"1901", MODULE.domainSeparator(), structHash);
        require(keccak256(data_) == MODULE.getOperationHash(op), "SafeOperation: hash mismatch");
    }

    /// @notice Returns true if the EntryPoint reports in the logs that the operation succeeded.
    function isSuccessful(VmSafe.Log[] memory logs) internal pure returns (bool success_) {
        for (uint256 i; i < logs.length; i++) {
            if (logs[i].emitter == address(ENTRY_POINT) && logs[i].topics[0] == USER_OPERATION_EVENT) {
                (, success_,,) = abi.decode(logs[i].data, (uint256, bool, uint256, uint256));
            }
        }
    }

    /// @notice Packs the signatures of the child safes' owners as one contract signature (EIP-1271) per child safe.
    /// The signatures of all the child safes can be mixed and in any order.
    /// @param message The data returned by `encode`, which each child safe signs as a message.
    function packContractSignatures(address rootSafe, bytes memory message, bytes memory signatures)
        internal
        view
        returns (bytes memory)
    {
        address[] memory childSafes = IGnosisSafe(rootSafe).getOwners();
        LibSort.sort(childSafes);

        // Safe's format: a (safe, offset, v = 0) entry per child safe, then each child safe's signatures at its offset.
        bytes memory head;
        bytes memory tail;
        for (uint256 i; i < childSafes.length; i++) {
            bytes32 hash = keccak256(MODULE.encodeMessageDataForSafe(childSafes[i], message));
            bytes memory childSignatures = selectSignatures(childSafes[i], hash, signatures);
            head = bytes.concat(
                head, abi.encode(childSafes[i], childSafes.length * SIGNATURE_LENGTH + tail.length), hex"00"
            );
            tail = bytes.concat(tail, abi.encode(childSignatures.length), childSignatures);
        }
        return bytes.concat(head, tail);
    }

    /// @notice Returns `threshold` signatures of `hash` by owners of the Safe, sorted by owner.
    /// Reverts with the number of missing signatures if there aren't enough.
    function selectSignatures(address safe, bytes32 hash, bytes memory signatures)
        internal
        view
        returns (bytes memory selected_)
    {
        address[] memory owners = IGnosisSafe(safe).getOwners();
        LibSort.sort(owners);
        uint256 missing = IGnosisSafe(safe).getThreshold();
        for (uint256 i; i < owners.length && missing > 0; i++) {
            for (uint256 j; j < signatures.length / SIGNATURE_LENGTH; j++) {
                (uint8 v, bytes32 r, bytes32 s) = Signatures.signatureSplit(signatures, j);
                if (Signatures.extractOwner(hash, r, s, v) != owners[i]) continue;
                selected_ = abi.encodePacked(selected_, r, s, v);
                missing--;
                break;
            }
        }
        require(
            missing == 0,
            string.concat("SafeOperation: signatures missing for ", vm.toString(safe), ": ", vm.toString(missing))
        );
    }
}
