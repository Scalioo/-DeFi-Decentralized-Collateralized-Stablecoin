// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {ERC20, ERC20Burnable} from "@openzeppelin-contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "@openzeppelin-contracts/access/Ownable.sol";

contract DSC is ERC20Burnable, Ownable {
    error Amount_ShouldBeGreaterThanZero();
    error Not_Enough_Coins();
    error Invalid_Address();

    constructor(address initialOwner) ERC20("StableCoinTesting", "SCT") Ownable(initialOwner) {
        _transferOwnership(initialOwner);
    }

    function burn(uint256 amount) public override onlyOwner {
        if (amount <= 0) {
            revert Amount_ShouldBeGreaterThanZero();
        }

        uint256 balance = balanceOf(msg.sender);
        if (balance < amount) {
            revert Not_Enough_Coins();
        }
        super.burn(amount);
    }

    function mint(address to, uint256 amount) external onlyOwner returns (bool) {
        if (amount <= 0) {
            revert Amount_ShouldBeGreaterThanZero();
        }
        if (to == address(0)) {
            revert Invalid_Address();
        }

        _mint(to, amount);
        return true;
    }
}
