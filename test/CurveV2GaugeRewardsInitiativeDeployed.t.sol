// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IERC20} from "openzeppelin-contracts/contracts/interfaces/IERC20.sol";

import {IGovernance} from "../src/interfaces/IGovernance.sol";
import {ICurveStableswapFactoryNG} from "../src/interfaces/ICurveStableswapFactoryNG.sol";
import {ICurveStableswapNG} from "../src/interfaces/ICurveStableswapNG.sol";
import {ILiquidityGauge} from "../src/interfaces/ILiquidityGauge.sol";

import {CurveV2GaugeRewards} from "../src/CurveV2GaugeRewards.sol";
import {Governance} from "../src/Governance.sol";

contract ForkedCurveV2GaugeRewardsInitiativeDeployedTest is Test {
    IERC20 private constant lqty = IERC20(address(0x6DEA81C8171D0bA574754EF6F8b412F2Ed88c54D));
    IERC20 private constant lusd = IERC20(address(0x5f98805A4E8be255a32880FDeC7F6728C6568bA0));
    IERC20 private constant bold = IERC20(0x6440f144b7e50D6a8439336510312d2F54beB01D);
    IERC20 private constant usdc = IERC20(0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48);
    address private constant stakingV1 = address(0x4f9Fbb3f1E99B56e0Fe2892e623Ed36A76Fc605d);
    address private constant user = address(0xF977814e90dA44bFA03b6295A0616a897441aceC);
    address constant GOVERNANCE_WHALE = 0xF30da4E4e7e20Dbf5fBE9adCD8699075D62C60A4;
    ICurveStableswapNG private constant curvePool = ICurveStableswapNG(0xEFc6516323FbD28e80B85A497B65A86243a54B3E);
    ILiquidityGauge private constant gaugeUsdc = ILiquidityGauge(0x07a01471fA544D9C6531B631E6A96A79a9AD05E9);
    ILiquidityGauge private constant gaugeLusd = ILiquidityGauge(0xa37cdce0207127204682D3235EAd2c7a4C5D6C5C);
    address private constant boldHolder = address(0xabF2A7d999d7eBF2A0e29F267E6Bc93198818a96);
    ICurveStableswapFactoryNG private constant curveFactory =
        ICurveStableswapFactoryNG(address(0x6A8cbed756804B16E05E741eDaBd5cB544AE21bf));

    Governance private constant governance = Governance(0x807DEf5E7d057DF05C796F4bc75C3Fe82Bd6EeE1);
    CurveV2GaugeRewards private constant curveV2UsdcGaugeRewards =
        CurveV2GaugeRewards(0xbA415Afa8fCD65196764B5E08cb4dBF90BEE33B4);
    CurveV2GaugeRewards private constant curveV2LusdGaugeRewards =
        CurveV2GaugeRewards(0x0c76eaE597AfA2Aa163A8C845F7E7e870256aC7E);

    uint32 private constant EPOCH_DURATION = 604800;
    uint256 private constant DEPOSIT_THRESHOLD = EPOCH_DURATION * 1000;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("mainnet"), 26686150);

        /*
        uint256 REGISTRATION_FEE = governance.REGISTRATION_FEE();

        deal(address(bold), GOVERNANCE_WHALE, 2 * REGISTRATION_FEE);
        vm.startPrank(GOVERNANCE_WHALE);
        bold.approve(address(governance), 2 * REGISTRATION_FEE);
        governance.registerInitiative(address(curveV2UsdcGaugeRewards));
        governance.registerInitiative(address(curveV2LusdGaugeRewards));
        vm.stopPrank();

        // Switch depositor for each gauge
        vm.prank(gaugeUsdc.manager());
        gaugeUsdc.set_reward_distributor(address(bold), address(curveV2UsdcGaugeRewards));
        vm.prank(gaugeLusd.manager());
        gaugeLusd.set_reward_distributor(address(bold), address(curveV2LusdGaugeRewards));
        */

        vm.warp(block.timestamp + 1 weeks);
    }

    function testCorrectGaugeUsdc() public view {
        assertEq(curveV2UsdcGaugeRewards.gauge().symbol(), "BOLDUSDC-gauge");
    }

    function testCorrectGaugeLusd() public view {
        assertEq(curveV2LusdGaugeRewards.gauge().symbol(), "BOLDLUSD-gauge");
    }

    function test_claimAndDepositIntoUsdcGaugeFuzz(uint128 _amt) public {
        _test_claimAndDepositIntoGaugeFuzz(curveV2UsdcGaugeRewards, address(gaugeUsdc), _amt);
    }

    function test_claimAndDepositIntoLusdGaugeFuzz(uint128 _amt) public {
        _test_claimAndDepositIntoGaugeFuzz(curveV2LusdGaugeRewards, address(gaugeLusd), _amt);
    }

    function _test_claimAndDepositIntoGaugeFuzz(
        CurveV2GaugeRewards _initiative,
        address _gaugeAddress,
        uint128 _amt
    ) internal {
        deal(address(bold), address(governance), _amt);
        vm.assume(_amt > DEPOSIT_THRESHOLD);

        // Pretend a Proposal has passed
        vm.prank(address(governance));
        bold.transfer(address(_initiative), _amt);

        assertEq(bold.balanceOf(address(_initiative)), _amt);
        uint256 gaugeBalanceBefore = bold.balanceOf(_gaugeAddress);

        vm.prank(address(governance));
        _initiative.onClaimForInitiative(0, _amt);
        assertEq(bold.balanceOf(address(_initiative)), 0);
        assertEq(bold.balanceOf(_gaugeAddress) - gaugeBalanceBefore, _amt);
    }

    function test_claimAndDepositIntoUsdcGaugeGrief() public {
        _test_claimAndDepositIntoGaugeGrief(curveV2UsdcGaugeRewards);
    }

    function test_claimAndDepositIntoLusdGaugeGrief() public {
        _test_claimAndDepositIntoGaugeGrief(curveV2LusdGaugeRewards);
    }

    function _test_claimAndDepositIntoGaugeGrief(CurveV2GaugeRewards _initiative) internal {
        uint256 amt = DEPOSIT_THRESHOLD - 1;
        deal(address(bold), address(governance), amt);

        // Pretend a Proposal has passed
        vm.prank(address(governance));
        bold.transfer(address(_initiative), amt);

        assertEq(bold.balanceOf(address(_initiative)), amt);
        vm.prank(address(governance));
        _initiative.onClaimForInitiative(0, amt);
        assertEq(bold.balanceOf(address(_initiative)), amt);
    }
}
