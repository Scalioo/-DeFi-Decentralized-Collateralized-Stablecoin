// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {DeploySCT} from "../../script/DeployDSC.s.sol";
import {DSC} from "../../src/DSC.sol";
import {Engine} from "../../src/Engine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";

contract TestSCT is Test {
    DSC public dsc;
    Engine public engine;
    HelperConfig public config;
    address public weth;
    address public USER = makeAddr("USER");

    function setUp() public {
        DeploySCT deployer = new DeploySCT();
        (dsc, engine, config) = deployer.run();
        (,, weth,,) = config.active();

        ERC20Mock(weth).mint(USER, 100);
    }

    function testGetUsdValue() public view {
        uint256 value = engine.getUsdValue(weth, 10);
        assertEq(value, 20000);
    }

    modifier DepositCollateral(uint256 amount) {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), amount);
        engine.deposit_collateral(weth, amount);
        vm.stopPrank();
        _;
    }

    function testdepositcollateralzero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        vm.expectRevert(Engine.Amount_ShouldBeGreaterThanZero.selector);
        engine.deposit_collateral(weth, 0);
        vm.stopPrank();
    }

    address[] public tokens;
    address[] public pricefeeds;

    function testrevertTokenLengthMismatchPriceFeed() public {
        tokens = [weth];
        pricefeeds = [address(0), address(0)];
        vm.expectRevert(Engine.Tokens_pricessfeeds_dont_match.selector);
        engine = new Engine(tokens, pricefeeds, address(dsc));
    }

    function testrevertNotAllowedToken() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        vm.expectRevert(Engine.Not_Allowed_Token.selector);
        engine.deposit_collateral(address(0), 10);
        vm.stopPrank();
    }

    /* ---------------- Test Deposit Collateral and Mint -------------------- */
    function testCanDepositCollateralandAccountInformation() public DepositCollateral(10) {
        (uint256 totalCollateral, uint256 totalMinted) = engine.getAccountInformation(USER);
        assertEq(engine.getTokenAmountFromusd(weth, totalCollateral), 10);
        assertEq(totalMinted, 0);
    }

    function testCanDepositCollateralAndCheckEvents() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 10);
        vm.expectEmit(true, true, true, true);
        emit Engine.Collateral_Deposited(USER, weth, 10);
        engine.deposit_collateral(weth, 10);
        vm.stopPrank();
    }

    function testTransfertokenFromUserToEngine() public DepositCollateral(10) {
        uint256 balanceBeforeEngine = ERC20Mock(weth).balanceOf(address(engine));
        uint256 balanceBeforeUser = ERC20Mock(weth).balanceOf(address(USER));

        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 10);
        engine.deposit_collateral(weth, 10);
        vm.stopPrank();
        uint256 balanceAfterEngine = ERC20Mock(weth).balanceOf(address(engine));
        uint256 balanceAfterUser = ERC20Mock(weth).balanceOf(address(USER));
        assertEq(balanceAfterEngine - balanceBeforeEngine, 10);
        assertEq(balanceBeforeUser - balanceAfterUser, 10);
    }

    function testRevertsIfMintAmountIsZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 10);
        engine.deposit_collateral(weth, 10);
        vm.expectRevert(Engine.Amount_ShouldBeGreaterThanZero.selector);
        engine.mintstc(0);
        vm.stopPrank();
    }

    function testDepositAndMint() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 1000);
        vm.stopPrank();
        (uint256 totalCollateral, uint256 totalMinted) = engine.getAccountInformation(USER);
        assertEq(totalCollateral, engine.getUsdValue(weth, 10));
        assertEq(totalMinted, 1000);
    }
    /* --------------- Test Health Factor  ----------------- */

    function testhealthFactorFine() public DepositCollateral(10) {
        uint256 healthFactor = engine._healthfactor(USER);
        assertGt(healthFactor, 1e18);
    }

    function testhealtfactorexceeded() public {
        vm.startPrank(USER);

        ERC20Mock(weth).approve(address(engine), 20);
        vm.expectRevert(Engine.Health_factor_exceeded.selector);
        engine.DepositAndMint(weth, 1, 1500);
        vm.stopPrank();
    }

    /* ---------------- Test redeem Collateral and Burn DSC ----------------- */

    function testRevertsIfBurnAmountIsZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 10);
        engine.DepositAndMint(weth, 10, 9000);
        vm.expectRevert(Engine.Amount_ShouldBeGreaterThanZero.selector);
        engine.burnSCT(0);
        vm.stopPrank();
    }

    function testCantBurnMoreThanHave() public {
        vm.prank(USER);
        vm.expectRevert();
        engine.burnSCT(1);
    }

    function testcanActuallyBurn() public DepositCollateral(10) {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 5000);
        dsc.approve(address(engine), 3000);
        engine.burnSCT(2000);
        vm.stopPrank();

        assertEq(dsc.balanceOf(USER), 3000);
    }

    function testredeemcollateralHasTobeMoreThanZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 10);
        engine.DepositAndMint(weth, 10, 1000);
        vm.expectRevert(Engine.Amount_ShouldBeGreaterThanZero.selector);
        engine.redeemcollateral(weth, 0);
        vm.stopPrank();
    }

    function testCantredeemMoreThanHave() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 5000);
        vm.expectRevert();
        engine.redeemcollateral(weth, 10000);
        vm.stopPrank();
    }

    function testemittedEventsOnRedeem() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 1000);
        vm.expectEmit(true, true, true, true);
        emit Engine.Collateral_Redeemed(USER, USER, weth, 5);
        engine.redeemcollateral(weth, 5);
        vm.stopPrank();
    }

    function testHealthFactorExceededOnRedeem() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 1000);
        vm.expectRevert(Engine.Health_factor_exceeded.selector);
        engine.redeemcollateral(weth, 10);
        vm.stopPrank();
    }

    function testColateralGoesDownOnRedeem() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 20);
        engine.DepositAndMint(weth, 10, 1000);
        uint256 collateralBefore = engine.getCollateralBalanceOfUser(USER, weth);
        engine.redeemcollateral(weth, 5);
        uint256 collateralAfter = engine.getCollateralBalanceOfUser(USER, weth);
        assertEq(collateralAfter, collateralBefore - 5);
        vm.stopPrank();
    }

    function testCanRedeemCollateralAndBurn() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(engine), 100);
        engine.DepositAndMint(weth, 100, 1000);
        dsc.approve(address(engine), 5000);
        engine.redeemcollateralandburn(weth, 1, 1000);
        vm.stopPrank();
        assertEq(dsc.balanceOf(USER), 0);
        assertEq(ERC20Mock(weth).balanceOf(address(engine)), 99);
        assertEq(ERC20Mock(weth).balanceOf(USER), 1);
    }
}
