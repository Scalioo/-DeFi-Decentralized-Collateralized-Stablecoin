// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {DSC} from "../src/DSC.sol";
import {Engine} from "../src/Engine.sol";
import {HelperConfig} from "./HelperConfig.s.sol";

contract DeploySCT is Script {
    address[] public tokens;
    address[] public pricefeeds;

    function run() external returns (DSC, Engine, HelperConfig) {
        HelperConfig config = new HelperConfig();

        (address wethprice, address wbtcprice, address weth, address wbtc, uint256 deploykey) = config.active();

        tokens = [weth, wbtc];
        pricefeeds = [wethprice, wbtcprice];

        vm.startBroadcast(deploykey);
        DSC dsc = new DSC(vm.addr(deploykey));
        Engine engine = new Engine(tokens, pricefeeds, address(dsc));
        dsc.transferOwnership(address(engine));
        vm.stopBroadcast();

        return (dsc, engine, config);
    }
}
