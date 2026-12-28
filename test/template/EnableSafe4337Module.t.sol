// SPDX-License-Identifier: MIT
pragma solidity 0.8.15;

import {Test} from "forge-std/Test.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {IGnosisSafe} from "@base-contracts/script/universal/IGnosisSafe.sol";

import {MultisigTask} from "src/tasks/MultisigTask.sol";
import {DisableModule} from "src/template/DisableModule.sol";
import {EnableSafe4337Module} from "src/template/EnableSafe4337Module.sol";
import {MigrateToLiveness2} from "src/template/MigrateToLiveness2.sol";
import {UpgradeSafe} from "src/template/UpgradeSafe.sol";
import {MultisigTaskTestHelper} from "test/tasks/MultisigTask.t.sol";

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

interface IModule {
    function executeUserOp(address to, uint256 value, bytes memory data, uint8 operation) external;
    function getOperationHash(PackedUserOperation calldata userOp) external view returns (bytes32);
    function domainSeparator() external view returns (bytes32);
    function getMessageHashForSafe(address safe, bytes memory message) external view returns (bytes32);
}

interface IProxyAdmin {
    function setUpgrading(bool upgrading) external;
    function isUpgrading() external view returns (bool);
}

/// @notice Runs the templates against the real Safes on a mainnet fork, in the order of the rollout.
contract EnableSafe4337ModuleTest is Test {
    uint256 constant FORK_BLOCK = 26729800;

    IGnosisSafe constant L1PAO = IGnosisSafe(0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A);
    IGnosisSafe constant FOUNDATION = IGnosisSafe(0x847B5c174615B1B7fDF770882256e2D3E95b9D92);
    IGnosisSafe constant COUNCIL = IGnosisSafe(0xc2819DC788505Aac350142A7A707BF9D03E3Bd03);
    IProxyAdmin constant PROXY_ADMIN = IProxyAdmin(0x543bA4AADBAb8f9025686Bd03993043599c6fB04);
    IModule constant MODULE = IModule(0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226);
    IEntryPoint constant ENTRY_POINT = IEntryPoint(0x0000000071727De22E5E9d8BAf0edAc6f37da032);

    /// @notice Typehash of the operation that the module makes Safes sign.
    bytes32 constant SAFE_OP_TYPEHASH = 0xc03dfc11d8b10bf9cf703d558958c8c42777f785d998c62060d85a4f0ef6ea7f;
    bytes32 constant USER_OPERATION_EVENT =
        keccak256("UserOperationEvent(bytes32,address,address,uint256,bool,uint256,uint256)");
    uint128 constant GAS_LIMIT = 1_000_000;

    /// @notice Lane of the operations. Any other key is an independent lane.
    uint192 constant LANE = 141;

    string constant SECURITY_COUNCIL_CONFIG = 'safeAddressString = "SecurityCouncil"\n';
    string constant FOUNDATION_CONFIG = 'safeAddressString = "FoundationUpgradeSafe"\n';
    string constant L1PAO_CONFIG =
        'safeAddressString = "ProxyAdminOwner"\naddresses.ProxyAdminOwner = "0x5a0Aae59D09fccBdDb6C6CcEB07B7279367C3d2A"\n';
    string constant DISABLE_CONFIG =
        'moduleToDisable = "0x75cf11467937ce3F2f357CE24ffc3DBF8fD5c226"\npreviousModule = "0x0000000000000000000000000000000000000001"\n';

    function setUp() public {
        vm.createSelectFork("mainnet", FORK_BLOCK);
    }

    /// @notice After the rollout, the L1PAO executes an operation approved with contract signatures from its owners, and
    /// the Foundation executes one signed by its own owners. No Safe nonce moves. Then the module can be disabled.
    function test_rollout_succeeds() public {
        _simulate(new UpgradeSafe(), string.concat(SECURITY_COUNCIL_CONFIG, 'targetVersion = "1.4.1"\n'));
        _simulate(
            new MigrateToLiveness2(),
            string.concat(
                SECURITY_COUNCIL_CONFIG,
                'addresses.saferSafes = "0xA8447329e52F64AED2bFc9E7a2506F7D369f483a"\n',
                'addresses.currentLivenessModule = "0x0454092516c9A4d636d3CAfA1e82161376C8a748"\n',
                "livenessModule.livenessResponsePeriod = 2592000\n",
                'livenessModule.fallbackOwner = "0x847B5c174615B1B7fDF770882256e2D3E95b9D92"\n'
            )
        );
        _simulate(new UpgradeSafe(), string.concat(L1PAO_CONFIG, 'targetVersion = "1.4.1"\n'));
        _simulate(new EnableSafe4337Module(), L1PAO_CONFIG);
        _simulate(new EnableSafe4337Module(), FOUNDATION_CONFIG);

        uint256[3] memory nonces = [L1PAO.nonce(), FOUNDATION.nonce(), COUNCIL.nonce()];
        VmSafe.Wallet memory foundationOwner = _addTestOwner(FOUNDATION, "foundation owner");
        VmSafe.Wallet memory councilOwner = _addTestOwner(COUNCIL, "council owner");

        // The L1PAO is the only account that can call this function.
        PackedUserOperation memory op =
            _operation(L1PAO, address(PROXY_ADMIN), abi.encodeCall(IProxyAdmin.setUpgrading, (true)));
        bytes memory opData = _operationData(op);
        assertEq(keccak256(opData), MODULE.getOperationHash(op));
        op.signature = abi.encodePacked(
            op.signature,
            _contractSignatures(
                _sign(foundationOwner, MODULE.getMessageHashForSafe(address(FOUNDATION), opData)),
                _sign(councilOwner, MODULE.getMessageHashForSafe(address(COUNCIL), opData))
            )
        );
        _execute(op);
        assertTrue(PROXY_ADMIN.isUpgrading());

        // The Foundation can also use its own lane, for example to approve a hash on the L1PAO.
        bytes32 hash = keccak256("hash");
        op = _operation(FOUNDATION, address(L1PAO), abi.encodeCall(IGnosisSafe.approveHash, (hash)));
        op.signature = abi.encodePacked(op.signature, _sign(foundationOwner, MODULE.getOperationHash(op)));
        _execute(op);
        assertEq(L1PAO.approvedHashes(address(FOUNDATION), hash), 1);

        assertEq(L1PAO.nonce(), nonces[0]);
        assertEq(FOUNDATION.nonce(), nonces[1]);
        assertEq(COUNCIL.nonce(), nonces[2]);

        _simulate(new DisableModule(), string.concat(DISABLE_CONFIG, L1PAO_CONFIG));
        _simulate(new DisableModule(), string.concat(DISABLE_CONFIG, FOUNDATION_CONFIG));
        assertFalse(L1PAO.isModuleEnabled(address(MODULE)));
        assertFalse(FOUNDATION.isModuleEnabled(address(MODULE)));
    }

    /// @notice The L1PAO is on 1.3.0 until it runs UpgradeSafe.
    function test_safeOn130_reverts() public {
        EnableSafe4337Module task = new EnableSafe4337Module();
        string memory config = _writeConfig(L1PAO_CONFIG);
        vm.expectRevert("EnableSafe4337Module: Safe is not on 1.4.1");
        task.simulate(config);
        MultisigTaskTestHelper.removeFile(config);
    }

    /// @notice Operations of the module would bypass a guard. The Security Council has one until it moves to SaferSafes.
    function test_safeWithGuard_reverts() public {
        _simulate(new UpgradeSafe(), string.concat(SECURITY_COUNCIL_CONFIG, 'targetVersion = "1.4.1"\n'));

        EnableSafe4337Module task = new EnableSafe4337Module();
        string memory config = _writeConfig(SECURITY_COUNCIL_CONFIG);
        vm.expectRevert("EnableSafe4337Module: Safe has a guard");
        task.simulate(config);
        MultisigTaskTestHelper.removeFile(config);
    }

    /// @notice Simulates a task, which leaves its changes on the fork.
    function _simulate(MultisigTask _task, string memory _toml) internal {
        string memory config = _writeConfig(_toml);
        _task.simulate(config);
        MultisigTaskTestHelper.removeFile(config);
    }

    function _writeConfig(string memory _toml) internal returns (string memory) {
        return MultisigTaskTestHelper.createTempTomlFile(_toml, "EnableSafe4337Module", _toml);
    }

    /// @notice Adds an owner that the test can sign with, and lowers the threshold so that its signature is enough.
    function _addTestOwner(IGnosisSafe _safe, string memory _name) internal returns (VmSafe.Wallet memory wallet_) {
        wallet_ = vm.createWallet(_name);
        vm.prank(address(_safe));
        _safe.addOwnerWithThreshold(wallet_.addr, 1);
    }

    /// @notice Returns an operation without its owner signatures. It costs nothing to the Safe, as the executor pays the gas.
    function _operation(IGnosisSafe _safe, address _to, bytes memory _data)
        internal
        view
        returns (PackedUserOperation memory op_)
    {
        op_.sender = address(_safe);
        op_.nonce = ENTRY_POINT.getNonce(address(_safe), LANE);
        op_.callData = abi.encodeCall(IModule.executeUserOp, (_to, 0, _data, 0));
        op_.accountGasLimits = bytes32(abi.encodePacked(GAS_LIMIT, GAS_LIMIT));
        op_.signature = abi.encodePacked(uint48(0), _validUntil());
    }

    /// @notice Returns the EIP-712 data that the module makes the owners of the Safe sign.
    function _operationData(PackedUserOperation memory _op) internal view returns (bytes memory) {
        bytes memory operation = abi.encode(
            SAFE_OP_TYPEHASH,
            _op.sender,
            _op.nonce,
            keccak256(_op.initCode),
            keccak256(_op.callData),
            GAS_LIMIT,
            GAS_LIMIT
        );
        // No gas is paid by the Safe: preVerificationGas, maxPriorityFeePerGas and maxFeePerGas are 0.
        bytes memory gasAndValidity =
            abi.encode(0, 0, 0, keccak256(_op.paymasterAndData), uint48(0), _validUntil(), address(ENTRY_POINT));
        bytes32 operationHash = keccak256(abi.encodePacked(operation, gasAndValidity));
        return abi.encodePacked(hex"1901", MODULE.domainSeparator(), operationHash);
    }

    /// @notice Signatures of the two owners of the L1PAO, sorted by address. Each one has a fixed part with the owner, the
    /// offset of its data and type 0 (contract signature), and a dynamic part with a signature from that Safe's owner.
    function _contractSignatures(bytes memory _foundation, bytes memory _council)
        internal
        pure
        returns (bytes memory)
    {
        uint256 offset = 2 * 65;
        return abi.encodePacked(
            abi.encode(address(FOUNDATION), offset),
            uint8(0),
            abi.encode(address(COUNCIL), offset + 32 + _foundation.length),
            uint8(0),
            abi.encodePacked(_foundation.length, _foundation),
            abi.encodePacked(_council.length, _council)
        );
    }

    /// @notice Executes an operation, and checks that it succeeded and only used its own lane.
    function _execute(PackedUserOperation memory _op) internal {
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = _op;
        address executor = makeAddr("executor");

        vm.recordLogs();
        vm.txGasPrice(0);
        vm.prank(executor, executor);
        ENTRY_POINT.handleOps(ops, payable(executor));

        // The EntryPoint doesn't revert when the call of the operation fails, it reports it in this event.
        VmSafe.Log[] memory logs = vm.getRecordedLogs();
        VmSafe.Log memory log = logs[logs.length - 1];
        assertEq(log.topics[0], USER_OPERATION_EVENT);
        (, bool success,,) = abi.decode(log.data, (uint256, bool, uint256, uint256));
        assertTrue(success);

        assertEq(ENTRY_POINT.getNonce(_op.sender, LANE), _op.nonce + 1);
        assertEq(uint64(ENTRY_POINT.getNonce(_op.sender, LANE + 1)), 0);
    }

    function _sign(VmSafe.Wallet memory _wallet, bytes32 _hash) internal returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(_wallet, _hash);
        return abi.encodePacked(r, s, v);
    }

    function _validUntil() internal view returns (uint48) {
        return uint48(block.timestamp + 1 weeks);
    }
}
