// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IERC20} from "openzeppelin-contracts/contracts/interfaces/IERC20.sol";

import {IGovernance} from "../src/interfaces/IGovernance.sol";
import {ICurveStableswapFactoryNG} from "../src/interfaces/ICurveStableswapFactoryNG.sol";
import {ICurveStableswapNG} from "../src/interfaces/ICurveStableswapNG.sol";
import {ILiquidityGauge} from "./../src/interfaces/ILiquidityGauge.sol";

import {CurveV2GaugeRewards} from "../src/CurveV2GaugeRewards.sol";
import {Governance} from "../src/Governance.sol";

contract ForkedCurveV2GaugeRewardsClaimTest is Test {
    IERC20 private constant lqty = IERC20(address(0x6DEA81C8171D0bA574754EF6F8b412F2Ed88c54D));
    IERC20 private constant lusd = IERC20(address(0x5f98805A4E8be255a32880FDeC7F6728C6568bA0));
    IERC20 private constant bold = IERC20(0x6440f144b7e50D6a8439336510312d2F54beB01D);
    IERC20 private constant usdc = IERC20(0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48);
    address private constant stakingV1 = address(0x4f9Fbb3f1E99B56e0Fe2892e623Ed36A76Fc605d);
    address private constant user = address(0xF977814e90dA44bFA03b6295A0616a897441aceC);
    address private constant lusdHolder = address(0xcA7f01403C4989d2b1A9335A2F09dD973709957c);
    ICurveStableswapFactoryNG private constant curveFactory =
        ICurveStableswapFactoryNG(address(0x6A8cbed756804B16E05E741eDaBd5cB544AE21bf));

    ILiquidityGauge private constant gaugeUsdc = ILiquidityGauge(0x07a01471fA544D9C6531B631E6A96A79a9AD05E9);
    ILiquidityGauge private constant gaugeLusd = ILiquidityGauge(0xa37cdce0207127204682D3235EAd2c7a4C5D6C5C);

    uint128 private constant REGISTRATION_FEE = 1e18;
    uint128 private constant REGISTRATION_THRESHOLD_FACTOR = 0.01e18;
    uint128 private constant UNREGISTRATION_THRESHOLD_FACTOR = 4e18;
    uint16 private constant UNREGISTRATION_AFTER_EPOCHS = 4;
    uint128 private constant VOTING_THRESHOLD_FACTOR = 0.04e18;
    uint256 private constant MIN_CLAIM = 500e18;
    uint256 private constant MIN_ACCRUAL = 1000e18;
    uint32 private constant EPOCH_DURATION = 604800;
    uint32 private constant EPOCH_VOTING_CUTOFF = 518400;

    Governance private governance;
    CurveV2GaugeRewards private curveV2UsdcGaugeRewards;
    CurveV2GaugeRewards private curveV2LusdGaugeRewards;
    address[] private initialInitiatives;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("mainnet"), 25260251);

        IGovernance.Configuration memory config = IGovernance.Configuration({
            registrationFee: REGISTRATION_FEE,
            registrationThresholdFactor: REGISTRATION_THRESHOLD_FACTOR,
            unregistrationThresholdFactor: UNREGISTRATION_THRESHOLD_FACTOR,
            unregistrationAfterEpochs: UNREGISTRATION_AFTER_EPOCHS,
            votingThresholdFactor: VOTING_THRESHOLD_FACTOR,
            minClaim: MIN_CLAIM,
            minAccrual: MIN_ACCRUAL,
            epochStart: uint32(block.timestamp),
            epochDuration: EPOCH_DURATION,
            epochVotingCutoff: EPOCH_VOTING_CUTOFF
        });

        governance = new Governance(
            address(lqty), address(bold), stakingV1, address(bold), config, address(this), initialInitiatives
        );

        curveV2UsdcGaugeRewards = new CurveV2GaugeRewards(
            // address(vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 1)),
            address(governance),
            address(bold),
            address(lqty),
            address(gaugeUsdc),
            604800
        );

        curveV2LusdGaugeRewards = new CurveV2GaugeRewards(
            // address(vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 1)),
            address(governance),
            address(bold),
            address(lqty),
            address(gaugeLusd),
            604800
        );

        initialInitiatives.push(address(curveV2UsdcGaugeRewards));
        initialInitiatives.push(address(curveV2LusdGaugeRewards));
        governance.registerInitialInitiatives(initialInitiatives);

        // Switch depositor for each gauge
        vm.prank(gaugeUsdc.manager());
        gaugeUsdc.set_reward_distributor(address(bold), address(curveV2UsdcGaugeRewards));
        vm.prank(gaugeLusd.manager());
        gaugeLusd.set_reward_distributor(address(bold), address(curveV2LusdGaugeRewards));
    }

    function test_claimAndDepositIntoGaugeFuzz(uint128 amt) public {
        deal(address(bold), address(governance), amt);
        vm.assume(amt > 604800);

        // Pretend a Proposal has passed
        vm.startPrank(address(governance));
        bold.transfer(address(curveV2UsdcGaugeRewards), amt);

        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), amt);
        curveV2UsdcGaugeRewards.onClaimForInitiative(0, amt);
        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), curveV2UsdcGaugeRewards.remainder());
    }

    /// @dev If the amount rounds down below 1 per second it reverts
    function test_claimAndDepositIntoGaugeGrief() public {
        uint256 amt = 604800 - 1;
        deal(address(bold), address(governance), amt);

        // Pretend a Proposal has passed
        vm.startPrank(address(governance));
        bold.transfer(address(curveV2UsdcGaugeRewards), amt);

        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), amt);
        curveV2UsdcGaugeRewards.onClaimForInitiative(0, amt);
        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), curveV2UsdcGaugeRewards.remainder());
    }

    /// @dev Fuzz test that shows that given a total = amt + dust, the dust is lost permanently
    function test_noDustGriefFuzz(uint128 amt, uint128 dust) public {
        uint256 total = uint256(amt) + uint256(dust);
        deal(address(bold), address(governance), total);

        // Pretend a Proposal has passed
        vm.startPrank(address(governance));
        // Dust amount
        bold.transfer(address(curveV2UsdcGaugeRewards), amt);
        // Rest
        bold.transfer(address(curveV2UsdcGaugeRewards), dust);

        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), total);
        curveV2UsdcGaugeRewards.onClaimForInitiative(0, amt);
        assertEq(bold.balanceOf(address(curveV2UsdcGaugeRewards)), curveV2UsdcGaugeRewards.remainder() + dust);
    }
}
