//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IRebaseToken} from "./interfaces/iRebaseToken.sol";

/**
 * =======================================================================================================================
 * ?                                                     ABOUT
 * @author         : ALtera21
 * @title          : Vault
 * @notice         : This is a cross-chain rebase token that incentivises users to deposit into a vault and gain interest in rewards
 * @notice         : The interest rate in the smart contract can only decrease
 * @notice         : foundry.toml exclude_lints = ["mixed-case-variable", "screaming-snake-case-immutable", "unsafe-typecast", "mixed-case-function", "unwrapped-modifier-logic"]
 *!@notice         : known limitation #01 - it is a good idea to limit how much a user can deposits (or a mechanism that only fives rewards to users based on the amount of rewards in the vaut) so that we can make sure the amount of rewards in the contracts are enough to distribute to uers
 *!@notice         : known limitation #02 - invariant (rewards in vault > minted token) the rewards will come from borrowers with a feature like: setting automatic adjustable interest rate based on the amount of rewards
 *=======================================================================================================================*
 */
contract Vault {
    // we need to pass the token address to the constructor
    // create a deposit function that mints tokens to the user equal to the amount ETH the user has sent
    // create a redeem function that burns tokens from the user and sends the user ETH
    // create a way to add rewards to the vault

    /**
     * =======================================================================================================================
     *                                                    STATE VARIBLES
     *=======================================================================================================================*
     */

    IRebaseToken private immutable i_rebaseToken;

    /**
     * =======================================================================================================================
     *                                                    EVENTS
     *=======================================================================================================================*
     */

    event Deposit(address indexed sender, uint256 indexed amountDeposited);
    event Redeemed(address indexed redeemer, uint256 indexed amountRedeemed);

    /**
     * =======================================================================================================================
     *                                                    ERRORS
     *=======================================================================================================================*
     */

    error Vault__TransferFailed(address to, uint256 amount);
    error Vault__MustBeMoreThanZero();
    error Vault__DepositAmountAndBalanceAreTooSmallToAccruedAnyInterest(uint256 currentBalance, uint256 depositBalance);

    /**
     * =======================================================================================================================
     *                                                    MODIFIERS
     *=======================================================================================================================*
     */

    modifier moreThanZero(uint256 _amount) {
        if (_amount <= 0) {
            revert Vault__MustBeMoreThanZero();
        }
        _;
    }

    /**
     * =======================================================================================================================
     *                                                    FUNCTIONS
     *=======================================================================================================================*
     */

    constructor(IRebaseToken _rebaseToken) {
        i_rebaseToken = _rebaseToken;
    }

    receive() external payable {}
    fallback() external payable {}

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                    EXTERNAL FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  depositAndMint
     *?  Allows users to deposit ETH in order to mint rebase token
     *=======================================================================================================================*
     */
    function depositAndMint() external payable {
        if(i_rebaseToken.balanceOf(msg.sender) < 1e5 && msg.value < 1e5){
            revert Vault__DepositAmountAndBalanceAreTooSmallToAccruedAnyInterest(i_rebaseToken.balanceOf(msg.sender), msg.value);
        }
        // 1. we need to use the amount of eth the user has sent to mint tokens to the user
        uint256 _userInterestRate = i_rebaseToken.getCurrentGlobalInterestRate();
        i_rebaseToken.mintTo(msg.sender, msg.value, _userInterestRate);
        emit Deposit(msg.sender, msg.value);
    }

    /**
     * =======================================================================================================================
     **                                                  redeemAndBurn
     *?  Allows anyone to deposit eth in order to mint rebase token
     *@param _amountToRedeemed amount the user(msg.sender) wanted to redeemed
     *=======================================================================================================================*
     */
    function redeemAndBurn(uint256 _amountToRedeemed) external moreThanZero(_amountToRedeemed){
        if (_amountToRedeemed == type(uint256).max) {
            _amountToRedeemed = i_rebaseToken.balanceOf(msg.sender);
        }
        // 1. burn the tokens from the user
        i_rebaseToken.burnFrom(msg.sender, _amountToRedeemed);
        // 2. we need to send the user ETH
        (bool success,) = payable(msg.sender).call{value: _amountToRedeemed}("");
        if (!success) revert Vault__TransferFailed(msg.sender, _amountToRedeemed);

        emit Redeemed(msg.sender, _amountToRedeemed);
    }

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                   PUBLIC & EXTERNAL VIEW & PURE GETTER FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  getRebaseTokenAddress
     *?  Get the rebase token address
     *@return rebaseTokenAddress the address of the rebase token
     *=======================================================================================================================*
     */
    function getRebaseTokenAddress() external view returns (address rebaseTokenAddress) {
        rebaseTokenAddress = address(i_rebaseToken);
    }
}
