# Decentralized Collateralized Stablecoin

## Overview
This project implements a decentralized, algorithmic stablecoin pegged to **$1.00**, backed by exogenous crypto collateral.

## Features
1. **Relative Stability**  
   - Pegged to $1.00 using Chainlink price feeds for ETH and BTC.  
   - Includes exchange function for ETH & BTC → USD value.

2. **Stability Mechanism (Minting)**  
   - Algorithmic control with collateral requirements.  
   - Minting allowed only with sufficient collateral.

3. **Collateral**  
   - wETH  
   - wBTC  

## Tech Stack
- Solidity
- Chainlink Price Feeds
- Foundry 

