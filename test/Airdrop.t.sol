// SPDX-License-Identifier: MIT
pragma solidity ^0.8.23;

import {Test} from "forge-std/Test.sol";
import {Airdrop} from "../src/Airdrop.sol";
import {ERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";

contract AirdropTestHelper is Airdrop {
    function hashTypedDataV4(bytes32 structHash) external view returns (bytes32) {
        return _hashTypedDataV4(structHash);
    }
}

contract MockERC20 is ERC20 {
    constructor() ERC20("Mock Token", "MOCK") {
        _mint(msg.sender, 1000000 * 10 ** 18);
    }
}

contract AirdropTest is Test {
    AirdropTestHelper public airdrop;
    MockERC20 public token;

    address public owner = address(0x1);
    address public user1 = address(0x2);
    address public user2 = address(0x3);
    address public user3 = address(0x4);

    bytes32 public merkleRoot;
    bytes32[] public merkleProof1;
    bytes32[] public merkleProof2;

    uint256 public constant TOTAL_AMOUNT = 1000 ether;
    uint256 public constant CLAIM_AMOUNT_1 = 300 ether;
    uint256 public constant CLAIM_AMOUNT_2 = 200 ether;

    uint256 ownerPrivateKey = 0x123;
    uint256 user1PrivateKey = 0x456;
    uint256 user2PrivateKey = 0x789;

    function setUp() public {
        airdrop = new AirdropTestHelper();
        token = new MockERC20();

        owner = vm.addr(ownerPrivateKey);
        user1 = vm.addr(user1PrivateKey);
        user2 = vm.addr(user2PrivateKey);

        vm.deal(owner, 10000 ether);
        require(token.transfer(owner, 10000 ether), "Transfer failed");

        bytes32 leaf1 = keccak256(abi.encode(CLAIM_AMOUNT_1, user1));
        bytes32 leaf2 = keccak256(abi.encode(CLAIM_AMOUNT_2, user2));

        if (leaf1 < leaf2) {
            merkleRoot = keccak256(abi.encodePacked(leaf1, leaf2));
            merkleProof1 = new bytes32[](1);
            merkleProof1[0] = leaf2;
            merkleProof2 = new bytes32[](1);
            merkleProof2[0] = leaf1;
        } else {
            merkleRoot = keccak256(abi.encodePacked(leaf2, leaf1));
            merkleProof1 = new bytes32[](1);
            merkleProof1[0] = leaf2;
            merkleProof2 = new bytes32[](1);
            merkleProof2[0] = leaf1;
        }
    }

    function testCreateETHAirdrop() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);

        vm.expectEmit(true, true, false, true);
        emit Airdrop.Created(bytes32(abi.encodePacked(owner, uint96(0))), owner);

        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));
        (address bagToken, uint96 bagDeadline, uint128 totalAmount, uint128 claimedAmount, bytes32 bagMerkleRoot) =
            airdrop.bagMap(bagHash);

        assertEq(bagToken, address(0));
        assertEq(bagDeadline, deadline);
        assertEq(totalAmount, TOTAL_AMOUNT);
        assertEq(claimedAmount, 0);
        assertEq(bagMerkleRoot, merkleRoot);
        assertEq(airdrop.bagNumMap(owner), 1);

        vm.stopPrank();
    }

    function testCreateERC20Airdrop() public {
        vm.startPrank(owner);
        token.approve(address(airdrop), TOTAL_AMOUNT);
        uint96 deadline = uint96(block.timestamp + 1 days);

        vm.expectEmit(true, true, false, true);
        emit Airdrop.Created(bytes32(abi.encodePacked(owner, uint96(0))), owner);

        airdrop.create(address(token), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));
        (address bagToken, uint96 bagDeadline, uint128 totalAmount, uint128 claimedAmount, bytes32 bagMerkleRoot) =
            airdrop.bagMap(bagHash);

        assertEq(bagToken, address(token));
        assertEq(bagDeadline, deadline);
        assertEq(totalAmount, TOTAL_AMOUNT);
        assertEq(claimedAmount, 0);
        assertEq(bagMerkleRoot, merkleRoot);
        assertEq(token.balanceOf(address(airdrop)), TOTAL_AMOUNT);

        vm.stopPrank();
    }

    function testCreateFailsWithInvalidAmount() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);

        vm.expectRevert("Invalid total amount");
        airdrop.create(address(0), deadline, 0, merkleRoot);

        vm.stopPrank();
    }

    function testCreateFailsWithInvalidMerkleRoot() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);

        vm.expectRevert("Invalid merkle root");
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), bytes32(0));

        vm.stopPrank();
    }

    function testCreateFailsWithPastDeadline() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp - 1);

        vm.expectRevert("Invalid Deadline");
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        vm.stopPrank();
    }

    function testCreateFailsWithInsufficientETH() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);

        vm.expectRevert("Insufficient totalAmount");
        airdrop.create{value: TOTAL_AMOUNT - 1}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        vm.stopPrank();
    }

    function testClaimETH() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        uint256 initialBalance = user1.balance;

        vm.expectEmit(true, true, true, true);
        emit Airdrop.Claimed(bagHash, user1, user1, address(0), uint128(CLAIM_AMOUNT_1));

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);

        assertEq(user1.balance, initialBalance + CLAIM_AMOUNT_1);
        (address claimedTo, uint96 claimedTimestamp) = airdrop.getClaimedSigner(bagHash, user1);
        assertEq(claimedTo, user1);
        assertTrue(claimedTimestamp > 0);

        (,,, uint128 claimedAmount,) = airdrop.bagMap(bagHash);
        assertEq(claimedAmount, CLAIM_AMOUNT_1);
    }

    function testClaimERC20() public {
        vm.startPrank(owner);
        token.approve(address(airdrop), TOTAL_AMOUNT);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create(address(token), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        uint256 initialBalance = token.balanceOf(user1);

        vm.expectEmit(true, true, true, true);
        emit Airdrop.Claimed(bagHash, user1, user1, address(token), uint128(CLAIM_AMOUNT_1));

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);

        assertEq(token.balanceOf(user1), initialBalance + CLAIM_AMOUNT_1);
        (address claimedTo, uint96 claimedTimestamp) = airdrop.getClaimedSigner(bagHash, user1);
        assertEq(claimedTo, user1);
        assertTrue(claimedTimestamp > 0);
    }

    function testClaimFailsAfterDeadline() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        vm.warp(block.timestamp + 2 days);

        vm.expectRevert("Expired");
        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);
    }

    function testClaimFailsWhenExceedsTotal() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, TOTAL_AMOUNT + 1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        bytes32[] memory invalidProof = new bytes32[](0);

        vm.expectRevert("Exceeds");
        airdrop.claim(bagHash, uint128(TOTAL_AMOUNT + 1), user1, invalidProof, signature);
    }

    function testClaimFailsWithInvalidProof() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        bytes32[] memory invalidProof = new bytes32[](1);
        invalidProof[0] = bytes32(uint256(123));

        vm.expectRevert("Bad proof");
        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, invalidProof, signature);
    }

    function testClaimFailsWhenAlreadyClaimed() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);

        vm.expectRevert("Already Claimed");
        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);
    }

    function testWithdrawETH() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);

        vm.warp(block.timestamp + 2 days);

        uint256 initialBalance = owner.balance;
        uint256 expectedWithdraw = TOTAL_AMOUNT - CLAIM_AMOUNT_1;

        vm.startPrank(owner);
        vm.expectEmit(true, false, false, true);
        emit Airdrop.Withdrawn(bagHash, uint128(expectedWithdraw));

        airdrop.withdraw(bagHash);

        assertEq(owner.balance, initialBalance + expectedWithdraw);

        (,, uint128 totalAmount, uint128 claimedAmount,) = airdrop.bagMap(bagHash);
        assertEq(claimedAmount, totalAmount);

        vm.stopPrank();
    }

    function testWithdrawERC20() public {
        vm.startPrank(owner);
        token.approve(address(airdrop), TOTAL_AMOUNT);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create(address(token), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        vm.warp(block.timestamp + 2 days);

        uint256 initialBalance = token.balanceOf(owner);

        vm.startPrank(owner);
        vm.expectEmit(true, false, false, true);
        emit Airdrop.Withdrawn(bagHash, uint128(TOTAL_AMOUNT));

        airdrop.withdraw(bagHash);

        assertEq(token.balanceOf(owner), initialBalance + TOTAL_AMOUNT);

        vm.stopPrank();
    }

    function testWithdrawFailsForNonOwner() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        vm.warp(block.timestamp + 2 days);

        vm.startPrank(user1);
        vm.expectRevert("Not Bag Owner");
        airdrop.withdraw(bagHash);
        vm.stopPrank();
    }

    function testWithdrawFailsBeforeDeadline() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        vm.expectRevert("Not Deadline Expired");
        airdrop.withdraw(bagHash);

        vm.stopPrank();
    }

    function testWithdrawFailsWhenFullyClaimed() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: CLAIM_AMOUNT_1 + CLAIM_AMOUNT_2}(
            address(0), deadline, uint128(CLAIM_AMOUNT_1 + CLAIM_AMOUNT_2), merkleRoot
        );
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        bytes32 digest1 =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v1, bytes32 r1, bytes32 s1) = vm.sign(user1PrivateKey, digest1);
        bytes memory signature1 = abi.encodePacked(r1, s1, v1);

        bytes32 digest2 =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user2, CLAIM_AMOUNT_2)));
        (uint8 v2, bytes32 r2, bytes32 s2) = vm.sign(user2PrivateKey, digest2);
        bytes memory signature2 = abi.encodePacked(r2, s2, v2);

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature1);
        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_2), user2, merkleProof2, signature2);

        vm.warp(block.timestamp + 2 days);

        vm.startPrank(owner);
        vm.expectRevert("Claimed Out");
        airdrop.withdraw(bagHash);
        vm.stopPrank();
    }

    function testGetClaimedSigner() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        vm.stopPrank();

        bytes32 bagHash = bytes32(abi.encodePacked(owner, uint96(0)));

        (address claimedTo1, uint96 claimedTimestamp1) = airdrop.getClaimedSigner(bagHash, user1);
        assertEq(claimedTo1, address(0));
        assertEq(claimedTimestamp1, 0);

        bytes32 digest =
            airdrop.hashTypedDataV4(keccak256(abi.encode(airdrop.CLAIM_TYPEHASH(), bagHash, user1, CLAIM_AMOUNT_1)));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1PrivateKey, digest);
        bytes memory signature = abi.encodePacked(r, s, v);

        airdrop.claim(bagHash, uint128(CLAIM_AMOUNT_1), user1, merkleProof1, signature);

        (address claimedTo2, uint96 claimedTimestamp2) = airdrop.getClaimedSigner(bagHash, user1);
        assertEq(claimedTo2, user1);
        assertTrue(claimedTimestamp2 > 0);

        (address claimedTo3, uint96 claimedTimestamp3) = airdrop.getClaimedSigner(bagHash, user2);
        assertEq(claimedTo3, address(0));
        assertEq(claimedTimestamp3, 0);
    }

    function testMultipleBagsFromSameOwner() public {
        vm.startPrank(owner);
        uint96 deadline = uint96(block.timestamp + 1 days);

        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);
        airdrop.create{value: TOTAL_AMOUNT}(address(0), deadline, uint128(TOTAL_AMOUNT), merkleRoot);

        assertEq(airdrop.bagNumMap(owner), 2);

        bytes32 bagHash1 = bytes32(abi.encodePacked(owner, uint96(0)));
        bytes32 bagHash2 = bytes32(abi.encodePacked(owner, uint96(1)));

        (address token1,,,,) = airdrop.bagMap(bagHash1);
        (address token2,,,,) = airdrop.bagMap(bagHash2);

        assertEq(token1, address(0));
        assertEq(token2, address(0));
        assertTrue(bagHash1 != bagHash2);

        vm.stopPrank();
    }
}
