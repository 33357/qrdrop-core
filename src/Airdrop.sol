// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import {MerkleProof} from "lib/openzeppelin-contracts/contracts/utils/cryptography/MerkleProof.sol";
import {ECDSA} from "lib/openzeppelin-contracts/contracts/utils/cryptography/ECDSA.sol";
import {EIP712} from "lib/openzeppelin-contracts/contracts/utils/cryptography/EIP712.sol";

contract Airdrop is EIP712 {
    using SafeERC20 for IERC20;

    event Created(bytes32 indexed bagHash, address indexed owner);
    event Claimed(
        bytes32 indexed bagHash, address indexed to, address indexed singer, address token, uint128 claimAmount
    );
    event Withdrawn(bytes32 indexed bagHash, uint128 withdrawAmount);

    struct Bag {
        address token;
        uint96 deadline;
        uint128 totalAmount;
        uint128 claimedAmount;
        bytes32 merkleRoot;
    }

    mapping(bytes32 => Bag) public bagMap;
    mapping(address => uint96) public bagNumMap;
    mapping(bytes32 => bytes32) public claimedSigner;
    bytes32 public constant CLAIM_TYPEHASH = keccak256("Claim(bytes32 bagHash,address to,uint128 amount)");

    constructor() EIP712("Airdrop", "1") {}

    function create(address _token, uint96 _deadline, uint128 _totalAmount, bytes32 _merkleRoot) external payable {
        require(_totalAmount > 0, "Invalid total amount");
        require(_merkleRoot != bytes32(0), "Invalid merkle root");
        require(_deadline > block.timestamp, "Invalid Deadline");

        bytes32 bagHash = bytes32(abi.encodePacked(msg.sender, bagNumMap[msg.sender]++));
        Bag storage newBag = bagMap[bagHash];

        newBag.token = _token;
        newBag.totalAmount = _totalAmount;
        newBag.merkleRoot = _merkleRoot;
        newBag.deadline = _deadline;
        if (_token == address(0)) {
            require(msg.value == _totalAmount, "Insufficient totalAmount");
        } else {
            IERC20(_token).safeTransferFrom(msg.sender, address(this), _totalAmount);
        }

        emit Created(bagHash, msg.sender);
    }

    function claim(
        bytes32 bagHash,
        uint128 claimAmount,
        address to,
        bytes32[] calldata merkleProof,
        bytes calldata signature
    ) external {
        Bag storage bag = bagMap[bagHash];
        require(block.timestamp < bag.deadline, "Expired");
        require(bag.claimedAmount + claimAmount <= bag.totalAmount, "Exceeds");
        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(CLAIM_TYPEHASH, bagHash, to, claimAmount)));
        address signer = ECDSA.recover(digest, signature);
        bytes32 leaf = keccak256(abi.encode(claimAmount, signer));
        require(MerkleProof.verifyCalldata(merkleProof, bag.merkleRoot, leaf), "Bad proof");
        bytes32 claimedHash = keccak256(abi.encode(bagHash, signer));
        require(claimedSigner[claimedHash] == 0, "Already Claimed");

        claimedSigner[claimedHash] = bytes32(abi.encodePacked(to, uint96(block.timestamp)));
        bag.claimedAmount += claimAmount;
        if (bag.token == address(0)) {
            (bool success,) = to.call{value: claimAmount}("");
            require(success, "ETH Transfer Failed");
        } else {
            IERC20(bag.token).safeTransfer(to, claimAmount);
        }

        emit Claimed(bagHash, to, signer, bag.token, claimAmount);
    }

    function withdraw(bytes32 bagHash) external {
        require(msg.sender == address(bytes20(bagHash)), "Not Bag Owner");
        Bag storage bag = bagMap[bagHash];
        require(block.timestamp > bag.deadline, "Not Deadline Expired");
        require(bag.totalAmount > bag.claimedAmount, "Claimed Out");
        uint128 withdrawAmount = bag.totalAmount - bag.claimedAmount;

        bag.claimedAmount = bag.totalAmount;
        if (bag.token == address(0)) {
            (bool success,) = msg.sender.call{value: withdrawAmount}("");
            require(success, "ETH Transfer Failed");
        } else {
            IERC20(bag.token).safeTransfer(msg.sender, withdrawAmount);
        }

        emit Withdrawn(bagHash, withdrawAmount);
    }

    function getClaimedSigner(bytes32 bagHash, address signer) external view returns (address to, uint96 timestamp) {
        bytes32 claimedHash = keccak256(abi.encode(bagHash, signer));
        bytes32 data = claimedSigner[claimedHash];
        to = address(bytes20(data));
        timestamp = uint96(uint256(data));
    }
}
