// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";


library lib{
    function stalePrice(AggregatorV3Interface priceFeed) internal view returns (bool) {
        (, int256 price, , uint256 updatedAt, ) = priceFeed.latestRoundData();
        // If the price is 0 or the last update was more than 1 hour ago, consider it stale
        return (price == 0 || block.timestamp - updatedAt > 3600);
    }
}


