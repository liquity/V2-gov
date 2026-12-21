// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IERC20} from "openzeppelin-contracts/contracts/interfaces/IERC20.sol";

import {IGovernance} from "../src/interfaces/IGovernance.sol";
import {ICurveStableswapFactoryNG} from "../src/interfaces/ICurveStableswapFactoryNG.sol";
import {ICurveStableswapNG} from "../src/interfaces/ICurveStableswapNG.sol";
import {IVotium} from "../src/interfaces/IVotium.sol";

import {VotiumNoBribesInitiative} from "../src/VotiumNoBribesInitiative.sol";
import {Governance} from "../src/Governance.sol";

contract ForkedVotiumNoBribesInitiativeDeployedTest is Test {
    IERC20 private constant lqty = IERC20(0x6DEA81C8171D0bA574754EF6F8b412F2Ed88c54D);
    IERC20 private constant bold = IERC20(0x6440f144b7e50D6a8439336510312d2F54beB01D);
    address private constant stakingV1 = 0x4f9Fbb3f1E99B56e0Fe2892e623Ed36A76Fc605d;
    //address private constant boldHolder = 0xabF2A7d999d7eBF2A0e29F267E6Bc93198818a96;
    address constant GOVERNANCE_WHALE = 0xF30da4E4e7e20Dbf5fBE9adCD8699075D62C60A4;
    address public constant votium = 0x63942E31E98f1833A234077f47880A66136a2D1e;
    //address private constant gauge = 0x07a01471fA544D9C6531B631E6A96A79a9AD05E9;
    Governance private constant governance = Governance(0x807DEf5E7d057DF05C796F4bc75C3Fe82Bd6EeE1);
    VotiumNoBribesInitiative private constant votiumNoBribesInitiative =
        VotiumNoBribesInitiative(0x09e37D52FaBe33665a439EA543189bBF66EA1B14);

    uint32 private constant EPOCH_DURATION = 604800;
    uint256 private constant DEPOSIT_THRESHOLD = 1 ether;
    uint256 private constant VOTIUM_FEE = 0.02 ether; // 2%
    uint256 private constant DECIMAL_PRECISION = 1e18;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("mainnet"), 26679724);

        uint256 REGISTRATION_FEE = governance.REGISTRATION_FEE();

        deal(address(bold), GOVERNANCE_WHALE, REGISTRATION_FEE);
        vm.startPrank(GOVERNANCE_WHALE);
        bold.approve(address(governance), REGISTRATION_FEE);
        governance.registerInitiative(address(votiumNoBribesInitiative));
        vm.stopPrank();

        vm.warp(block.timestamp + 1 weeks);
    }

    function test_claimAndDepositIntoGaugeFuzz(uint128 amt) public {
        deal(address(bold), address(governance), amt);
        vm.assume(amt > DEPOSIT_THRESHOLD);

        // Pretend a Proposal has passed
        vm.startPrank(address(governance));
        bold.transfer(address(votiumNoBribesInitiative), amt);

        uint256 votiumBalanceBefore = bold.balanceOf(address(votium));
        assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), amt);
        votiumNoBribesInitiative.claimForInitiative();
        assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), 0);
        assertApproxEqAbs(bold.balanceOf(address(votium)), votiumBalanceBefore + getNetAmount(amt), 1);
    }

    function test_claimAndDepositIntoGaugeGrief() public {
        uint256 amt = DEPOSIT_THRESHOLD - 1;
        deal(address(bold), address(governance), amt);

        // Pretend a Proposal has passed
        vm.startPrank(address(governance));
        bold.transfer(address(votiumNoBribesInitiative), amt);

        uint256 votiumBalanceBefore = bold.balanceOf(address(votium));
        assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), amt);
        votiumNoBribesInitiative.claimForInitiative();
        assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), amt);
        assertEq(bold.balanceOf(address(votium)), votiumBalanceBefore);
    }

    /// @dev Fuzz test that shows that given a total = amt + dust, the dust is not lost
    function test_noDustGriefFuzz(uint128 amt, uint128 dust) public {
        uint256 total = uint256(amt) + uint256(dust);
        vm.assume(total > 0);
        deal(address(bold), address(governance), total);

        // Pretend a Proposal has passed
        // Dust amount
        vm.prank(address(governance));
        bold.transfer(address(votiumNoBribesInitiative), amt);
        // Rest
        vm.prank(address(governance));
        bold.transfer(address(votiumNoBribesInitiative), dust);

        uint256 votiumBalanceBefore = bold.balanceOf(address(votium));
        assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), total);
        votiumNoBribesInitiative.claimForInitiative();

        if (total >= DEPOSIT_THRESHOLD) {
            assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), 0);
            assertApproxEqAbs(bold.balanceOf(address(votium)), votiumBalanceBefore + getNetAmount(total), 1);
        } else {
            assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), total);
            // Next week it can be claimed
            vm.warp(block.timestamp + 1 weeks);
            uint256 remainderAmount = DEPOSIT_THRESHOLD - total;
            deal(address(bold), address(governance), remainderAmount);
            vm.prank(address(governance));
            bold.transfer(address(votiumNoBribesInitiative), remainderAmount);
            votiumNoBribesInitiative.claimForInitiative();
            assertEq(bold.balanceOf(address(votiumNoBribesInitiative)), 0);
            assertApproxEqAbs(
                bold.balanceOf(address(votium)), votiumBalanceBefore + getNetAmount(total + remainderAmount), 1
            );
        }
    }

    function getNetAmount(uint256 _amount) internal pure returns (uint256) {
        return (DECIMAL_PRECISION - VOTIUM_FEE) * _amount / DECIMAL_PRECISION;
    }
}
