// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {DSC} from "./DSC.sol";
import {ReentrancyGuard} from "@openzeppelin-contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/interfaces/AggregatorV3Interface.sol";
import {lib} from "./lib.sol";

contract Engine is ReentrancyGuard {

    using lib for AggregatorV3Interface; 

    error Amount_ShouldBeGreaterThanZero();
    error Tokens_pricessfeeds_dont_match();
    error Not_Allowed_Token();
    error Transfer_Failed();
    error Health_factor_exceeded();
    error Mint_Failed();
    error Health_Factor_Fine();
    error Price_is_Stale();


    DSC private immutable i_sct;
    mapping(address token => address pricefeed) private s_priceFeed;
    mapping(address user => mapping(address token => uint256 amount)) private s_collateral;
    mapping(address user => uint256 minted) private s_minted;
    address[] private s_tokens;
    uint256 private constant LIQUIDITAION_THRESHHOLD = 50;
    uint256 private constant LIQUIDITAION_BONUS = 10;

    event Collateral_Deposited(address indexed user, address indexed token, uint256 amount);
    event Collateral_Redeemed(
        address indexed redeemedfrom, address indexed redeemedto, address indexed token, uint256 amount
    );

    modifier moreThanZero(uint256 amount) {
        if (amount == 0) {
            revert Amount_ShouldBeGreaterThanZero();
        }
        _;
    }

    modifier isAllowedToken(address token) {
        if (s_priceFeed[token] == address(0)) {
            revert Not_Allowed_Token();
        }
        _;
    }

    constructor(address[] memory tokens, address[] memory pricefeeds, address sct_address) {
        if (tokens.length != pricefeeds.length) {
            revert Tokens_pricessfeeds_dont_match();
        }

        for (uint256 i = 0; i < tokens.length; i++) {
            s_priceFeed[tokens[i]] = pricefeeds[i];
            s_tokens.push(tokens[i]);
        }
        i_sct = DSC(sct_address);
    }

    /* ---------  Redeem and Burn functionalities ------------   */

    function redeemcollateralandburn(address tokenaddress, uint256 amount, uint256 amountotburn) external {
        burnSCT(amountotburn);
        redeemcollateral(tokenaddress, amount);
    }

    function redeemcollateral(address tokenaddress, uint256 amount) public moreThanZero(amount) nonReentrant {
        _redeemcollateral(tokenaddress, amount, msg.sender, msg.sender);
        _CheckIfThreshhold(msg.sender);
    }

    function burnSCT(uint256 amountotburn) public moreThanZero(amountotburn) {
        _burnSCT(amountotburn, msg.sender, msg.sender);
    }

    function _redeemcollateral(address tokenaddress, uint256 amount, address from, address to) private {
        s_collateral[from][tokenaddress] -= amount;
        emit Collateral_Redeemed(from, to, tokenaddress, amount);
        bool success = IERC20(tokenaddress).transfer(to, amount);
        if (!success) {
            revert Transfer_Failed();
        }
    }

    function _burnSCT(uint256 amountDscToBurn, address onBehalfOf, address dscFrom) private {
        s_minted[onBehalfOf] -= amountDscToBurn;
        bool success = i_sct.transferFrom(dscFrom, address(this), amountDscToBurn);
        if (!success) {
            revert Transfer_Failed();
        }
        i_sct.burn(amountDscToBurn);
    }

    /* -------  Deposit and Mint functionalities  -------  */

    function DepositAndMint(address tokenaddress, uint256 amountColateral, uint256 amounttomint) external {
        deposit_collateral(tokenaddress, amountColateral);
        mintstc(amounttomint);
    }

    function deposit_collateral(address tokenaddress, uint256 amount)
        public
        moreThanZero(amount)
        isAllowedToken(tokenaddress)
        nonReentrant
    {
        s_collateral[msg.sender][tokenaddress] += amount;
        emit Collateral_Deposited(msg.sender, tokenaddress, amount);
        bool success = IERC20(tokenaddress).transferFrom(msg.sender, address(this), amount);
        if (!success) {
            revert Transfer_Failed();
        }
    }

    function mintstc(uint256 amounttomint) public moreThanZero(amounttomint) nonReentrant {
        s_minted[msg.sender] += amounttomint;
        _CheckIfThreshhold(msg.sender);
        bool success = i_sct.mint(msg.sender, amounttomint);
        if (!success) {
            revert Mint_Failed();
        }
    }

    /* ---------   Health Factor and Liquidation functionalities  -----------   */

    function liquidate(address token, address user, uint256 debt) external moreThanZero(debt) nonReentrant {
        uint256 healthfactoruser = _healthfactor(user);
        if (healthfactoruser < 1e18) {
            revert Health_Factor_Fine();
        }

        uint256 tokenamounfromdebt = getTokenAmountFromusd(token, debt);
        uint256 bonus = (tokenamounfromdebt * LIQUIDITAION_BONUS / 100);
        _redeemcollateral(token, tokenamounfromdebt + bonus, user, msg.sender);
        _burnSCT(debt, user, msg.sender);
        uint256 healthfactoruserafter = _healthfactor(user);
        if (healthfactoruserafter <= healthfactoruser) {
            revert Health_factor_exceeded();
        }
        _CheckIfThreshhold(msg.sender);
    }

    function _CheckIfThreshhold(address user) internal view {
        uint256 healthfactor = _healthfactor(user);
        if (healthfactor < 1e18) {
            revert Health_factor_exceeded();
        }
    }

    function _healthfactor(address user) public view returns (uint256) {
        uint256 totalDscMinted = s_minted[user];
        if (totalDscMinted == 0) {
            return type(uint256).max;
        }
        uint256 collateralValueInUsd = getAccountcollateralValue(user);
        uint256 adjusted_per_threshhold = (collateralValueInUsd * LIQUIDITAION_THRESHHOLD) / 100;
        return (adjusted_per_threshhold * 1e18) / totalDscMinted;
    }

    /*    -------------- Helper Functions ----------------- */

    function getTokenAmountFromusd(address token, uint256 amount) public view returns (uint256) {
        AggregatorV3Interface pricefeed = AggregatorV3Interface(s_priceFeed[token]);
        if (pricefeed.stalePrice()) {
            revert Price_is_Stale();
        }
        (, int256 price,,,) = pricefeed.latestRoundData();
        return (amount * 1e18) / (uint256(price) * 1e10);
    }

    function getAccountcollateralValue(address user) private view returns (uint256 total) {
        for (uint256 i = 0; i < s_tokens.length; i++) {
            address token = s_tokens[i];
            uint256 amount = s_collateral[user][token];
            total += getUsdValue(token, amount);
        }
    }

    function getUsdValue(address token, uint256 amount) public view returns (uint256) {
        AggregatorV3Interface pricefeed = AggregatorV3Interface(s_priceFeed[token]);
        (, int256 price,,,) = pricefeed.latestRoundData();
        return ((uint256(price) * 1e10) * amount) / 1e18;
    }

    /*   ----------------- Getters -----------------   */

    function getAccountInformation(address user) external view returns (uint256, uint256) {
        return (getAccountcollateralValue(user), s_minted[user]);
    }

    function getCollateralBalanceOfUser(address user, address token) external view returns (uint256) {
        return s_collateral[user][token];
    }

    function getCollateralTokens() external view returns (address[] memory) {
        return s_tokens;
    }

    function getLiquidationThreshold() external pure returns (uint256) {
        return LIQUIDITAION_THRESHHOLD;
    }
}
