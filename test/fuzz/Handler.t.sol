// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeploySCT} from "../../script/DeployDSC.s.sol";
import {DSC} from "../../src/DSC.sol";
import {Engine} from "../../src/Engine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";


contract Handler is Test {
    DSC sct;
    Engine engine;
    HelperConfig public config;
    ERC20Mock public weth;
    ERC20Mock public wbtc;

    uint256 public timesminteiscalled = 0;
    address[] public users;

    constructor(Engine _engine, DSC _sct) {
        sct = _sct;
        engine = _engine;
        address[] memory activeTokens = engine.getCollateralTokens();
        weth = ERC20Mock(activeTokens[0]);
        wbtc = ERC20Mock(activeTokens[1]);
    }

    function depositCollateral(uint256 collateralSeed, uint256 amount) public {
        address collateral = _getCollateralFromSeed(collateralSeed);
        amount = bound(amount, 1, type(uint96).max);
        vm.startPrank(msg.sender);
        ERC20Mock(collateral).mint(msg.sender, amount);
        ERC20Mock(collateral).approve(address(engine), amount);
        engine.deposit_collateral(collateral, amount);

        vm.stopPrank();
        users.push(msg.sender);
    }

    // function redeemCollateral(uint256 collateralSeed, uint256 amount) public {
    //     address collateral = _getCollateralFromSeed(collateralSeed);
    //     uint256 collateralBalance = engine.getCollateralBalanceOfUser(msg.sender, collateral);
    //     amount = bound(amount, 0, collateralBalance);
    //     if (amount == 0) {
    //         return;
    //     }
    //     vm.prank(msg.sender);
    //     engine.redeemcollateral(collateral, amount);
    // }

    function mintSCT(uint256 amount, uint256 user) public {
        if (users.length == 0) {
            return;
        }
        address userAddress = users[user % users.length];

        uint256 maxToMint = _maxMintable(userAddress);
        if (maxToMint == 0) {
            return;
        }

        amount = bound(amount, 0, maxToMint);
        if (amount == 0) {
            return;
        }

        vm.startPrank(userAddress);
        engine.mintstc(amount);
        vm.stopPrank();
        timesminteiscalled++;
    }

    function _getCollateralFromSeed(uint256 collateralSeed) public view returns (address) {
        if (collateralSeed % 2 == 0) {
            return address(weth);
        }
        return address(wbtc);
    }

    function _maxMintable(address user) public view returns (uint256) {
        (uint256 collateralValueInUsd, uint256 totalDscMinted) = engine.getAccountInformation(user);
        uint256 maxAllowedDebt = (collateralValueInUsd * engine.getLiquidationThreshold()) / 100;
        if (maxAllowedDebt <= totalDscMinted) {
            return 0;
        }
        return maxAllowedDebt - totalDscMinted;
    }
}
