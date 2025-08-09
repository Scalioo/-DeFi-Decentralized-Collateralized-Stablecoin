// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeploySCT} from "../../script/DeployDSC.s.sol";
import {DSC} from "../../src/DSC.sol";
import {Engine} from "../../src/Engine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Handler} from "./Handler.t.sol";
import "forge-std/console.sol";

contract InvariantTest is StdInvariant, Test {
    DeploySCT deployer;
    DSC public sct;
    Engine public engine;
    HelperConfig public config;
    address public weth;
    address public wbtc;
    Handler public handler;

    function setUp() external {
        deployer = new DeploySCT();
        (sct, engine, config) = deployer.run();
        (,, weth, wbtc,) = config.active();
        handler = new Handler(engine, sct);
        targetContract(address(handler));
    }

    function invariant_totalCollateralAlwaysAboveDebt() public view {
        uint256 totalDebt = sct.totalSupply();
        uint256 totalWethvalue = IERC20(weth).balanceOf(address(engine));
        uint256 totalWbtcvalue = IERC20(wbtc).balanceOf(address(engine));

        totalWethvalue = engine.getUsdValue(weth, totalWethvalue);
        totalWbtcvalue = engine.getUsdValue(wbtc, totalWbtcvalue);

        console.log("wethValue: %s", totalWethvalue);
        console.log("wbtcValue: %s", totalWbtcvalue);
        console.log("totalDebt: %s", totalDebt);
        console.log("Times mint is called: %s", handler.timesminteiscalled());
        assertGe(totalWbtcvalue + totalWethvalue, totalDebt, "Total value must be greater than or equal to total debt");
    }
}
