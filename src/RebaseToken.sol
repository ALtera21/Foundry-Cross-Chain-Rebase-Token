//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * =======================================================================================================================
 * ?                                                     ABOUT
 * @author         : ALtera21
 * @title          : RebaseToken
 * @notice         : This is a cross-chain rebase token that incentivises users to deposit into a vault and gain interest in rewards
 * @notice         : The interest rate in the smart contract can only decrease
 * @notice         : Each user will have their own interest rate that is the global interest rate at the time of depositing
 * @notice         : foundry.toml exclude_lints = ["mixed-case-variable", "screaming-snake-case-immutable", "unsafe-typecast", "mixed-case-function", "unwrapped-modifier-logic"]
 *!@notice         : known bug #01 - Owner can grant MINT_AND_BURN_ROLE to self (centralized);
 *!@notice         : known bug #02 - user can create both wallets, deposit a huge amount later, transfer it to the early smaller amount of deposited wallet and get the larger interest rates
 *=======================================================================================================================*
 */
contract RebaseToken is ERC20, Ownable, AccessControl {
    /**
     * =======================================================================================================================
     *                                                    STATE VARIBLES
     *=======================================================================================================================*
     */
    bytes32 private constant MINT_AND_BURN_ROLE = keccak256("MINT_AND_BURN_ROLE");
    // uint256 private constant PRECISION_FACTOR = 1e27;                // The assert value of testInterestIsLinear() function is still delta 1
    uint256 private constant PRECISION_FACTOR = 1e18;
    // uint256 private s_interestRate = (5 * PRECISION_FACTOR) / 1e8;   // What is the point of this one again?
    uint256 private s_interestRate = 5e10; // => this is 0,000000005 * 100%=> 0,0000005% of tokens per second => more accurately it is + 0,000000005 tokens per second (no compounding)
    mapping(address user => uint256 timeStampt) private s_usersLastUpdatedTimestamp;
    mapping(address user => uint256 interestRate) private s_userInterestRate;

    /**
     * =======================================================================================================================
     *                                                    EVENTS
     *=======================================================================================================================*
     */

    event InterestRateUpdates(uint256 indexed oldInterestRate, uint256 indexed newInterestRate);
    event TimestampUpdated(address indexed user, uint256 indexed timestampUpdatedTo);

    /**
     * =======================================================================================================================
     *                                                    ERRORS
     *=======================================================================================================================*
     */

    error RebaseToken__InterestRateCanOnlyDecrease(uint256 oldInterestRate, uint256 newInterestRate);
    error RebaseToken__MustBeMoreThanZero();

    /**
     * =======================================================================================================================
     *                                                    MODIFIERS
     *=======================================================================================================================*
     */

    modifier moreThanZero(uint256 _amount) {
        if (_amount <= 0) {
            revert RebaseToken__MustBeMoreThanZero();
        }
        _;
    }

    /**
     * =======================================================================================================================
     *                                                    FUNCTIONS
     *=======================================================================================================================*
     */

    constructor() ERC20("RebaseToken", "RBT") Ownable(msg.sender) {}

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                    EXTERNAL FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  grantMintAndBurnRole
     *?  grants an address to have MINT_AND_BURN_ROLE role
     * @param _account an account to grant MINT_AND_BURN_ROLE role to
     *=======================================================================================================================*
     */
    function grantMintAndBurnRole(address _account) external onlyOwner {
        _grantRole(MINT_AND_BURN_ROLE, _account);
    }

    /**
     * =======================================================================================================================
     **                                                  setInterestRate
     *?  set a new interest rate globally
     * @param _newInterestRate a new interest rate that will be set
     * @dev The interest rate can only decrease
     *=======================================================================================================================*
     */
    function setInterestRate(uint256 _newInterestRate) external moreThanZero(_newInterestRate) onlyOwner {
        if (_newInterestRate >= s_interestRate) {
            revert RebaseToken__InterestRateCanOnlyDecrease(s_interestRate, _newInterestRate);
        }
        s_interestRate = _newInterestRate;
        emit InterestRateUpdates(s_interestRate, _newInterestRate);
    }

    /**
     * =======================================================================================================================
     **                                                  principleBalanceOf
     *?  get the principle balance of user
     * @notice This is the number of tokens that have currently been minted to the user, not including any interest that has accrued since the last time the user interacted with the protocol.
     * @param _user a new interest rate that will be set
     * @return principleBalance the principle balance, not including the accrued interest that has not been minted by _mintAccruedInterest() function
     *=======================================================================================================================*
     */
    function principleBalanceOf(address _user) external view returns (uint256 principleBalance) {
        return super.balanceOf(_user);
    }

    /**
     * =======================================================================================================================
     **                                                  mintTo
     *?  Mint the user tokens when they deposit into the vault
     * @param _to The user to mint the token to
     * @param _mintAmount The amount of tokens to mint
     *=======================================================================================================================*
     */
    function mintTo(address _to, uint256 _mintAmount, uint256 _userInterestRate) external moreThanZero(_mintAmount) onlyRole(MINT_AND_BURN_ROLE) {
        _mintAccruedInterest(_to);
        s_userInterestRate[_to] = _userInterestRate;
        _mint(_to, _mintAmount);
    }

    /**
     * =======================================================================================================================
     **                                                  burnFrom
     *?  burns the user tokens when they withdrawed from the vault
     * @param _from The user to burn the token from
     * @param _burnAmount The amount of tokens to burn
     *=======================================================================================================================*
     */
    function burnFrom(address _from, uint256 _burnAmount)
        external
        moreThanZero(_burnAmount)
        onlyRole(MINT_AND_BURN_ROLE)
    {
        // if (_burnAmount == type(uint256).max) {
        //     _burnAmount = balanceOf(_from); // <== dust mitigation
        // }
        _mintAccruedInterest(_from);
        _burn(_from, _burnAmount);
    }

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                    PUBLIC FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  balanceOf
     *?  calculate the balance for the user including the interest that has accumulated since the last update
     * (principle balance) + some interest that has accrued
     * @param _user The user to calculate the balance for
     * @return userBalances The balance of the user including the interest that has accumulated in the time
     *=======================================================================================================================*
     */
    function balanceOf(address _user) public view override returns (uint256 userBalances) {
        // get the current principle balance of the user (the number of tokens that have actually been minted to the user)
        // multiply the principle balance by the interest rate that has accumulated in the time since the balance was last updated
        userBalances =
            (super.balanceOf(_user) * _calculateUserAccumulatedInterestRateSinceLastUpdate(_user)) / PRECISION_FACTOR; // <== these entire thing is just calculation (aka floating, not yet realized value)
    }

    /**
     * =======================================================================================================================
     **                                                  transfer
     *?  transfer tokens from one user to another
     * @param _recipient The user to tranfer the tokens to
     * @param _amountSend The amount of tokens to tranfer
     * @return success True if the transfer was successful
     *=======================================================================================================================*
     */
    function transfer(address _recipient, uint256 _amountSend)
        public
        override
        moreThanZero(_amountSend)
        returns (bool success)
    {
        // success = transferFrom(msg.sender, _recipient, _amountSend);
        _mintAccruedInterest(msg.sender);
        _mintAccruedInterest(_recipient);
        if (_amountSend == type(uint256).max) {
            _amountSend = balanceOf(msg.sender);
        }
        if (balanceOf(_recipient) == 0) {
            s_userInterestRate[_recipient] = s_userInterestRate[msg.sender];
        }
        success = super.transfer(_recipient, _amountSend);
    }

    /**
     * =======================================================================================================================
     **                                                  transferFrom
     *?  transfer tokens from one user to another
     * @param _sender The user to tranfer the tokens from
     * @param _recipient The user to tranfer the tokens to
     * @param _amountSend The amount of tokens to tranfer
     * @return success True if the transfer was successful
     *=======================================================================================================================*
     */
    function transferFrom(address _sender, address _recipient, uint256 _amountSend)
        public
        override
        moreThanZero(_amountSend)
        returns (bool success)
    {
        _mintAccruedInterest(_sender);
        _mintAccruedInterest(_recipient);
        if (_amountSend == type(uint256).max) {
            _amountSend = balanceOf(_sender);
        }
        if (balanceOf(_recipient) == 0) {
            s_userInterestRate[_recipient] = s_userInterestRate[_sender];
        }
        success = super.transferFrom(_sender, _recipient, _amountSend);
    }

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                    INTERNAL FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  _calculateUserAccumulatedInterestRateSinceLastUpdate
     *?  calculate the interest that has accumulated since the last update
     * @param _user The user to calculate the interest accumulated for
     * @return linearInterest The interest that has accumulated since the last update
     *=======================================================================================================================*
     */
    function _calculateUserAccumulatedInterestRateSinceLastUpdate(address _user)
        internal
        view
        returns (uint256 linearInterest)
    {
        // we need to calculate the interest that has accumulated since the last update
        // this is going to be linear growth with tiem
        // 1. calculate the time since the last update
        // 2. calculate the amount of linear growth
        // (principle amount + (principle amount * user interest rates * time elapsed)) // selftake: was it not supposed to be compounding? like interest rates ** time? guess not since it said linear
        // deposit: 10 tokens
        // interest rates : 0.5 tokens per second (correction: 50% of the users balance per second);
        // time elapse: 2 sec
        // 10 + (10 * 0.5 * 2)
        // 10 + (5 * 2) =  10 + 10 = 20, yes;
        uint256 timeElapsed = block.timestamp - s_usersLastUpdatedTimestamp[_user];
        linearInterest = (PRECISION_FACTOR + (s_userInterestRate[_user] * timeElapsed));
        // (1e18 + (5e17 * 2)) = 1e18 + 1e18 = 2e18 * (deposited 1e18 weth) = 2e1818 / 1e18 = 2e18;

        /**
         * @dev the linearity came from the interest rate, taken from a percentages of users principle balance. and keep adding the same amount, without compounding.
         * NOT adding the same amount across diffeernt amount of deposits (e.g. adding the same 0.5 tokens amount to every users)
         *
         * @dev linearity is dead the moment the user kept doing an activity, since the super.balanceOf(_user) returns the principle amount AND the accumulated interest rate.
         * unless: the super.balanceOf is still returning the real non affected interest rate regardless of how many the amount calculate from the interest rate is accumulated;
         * linearity is still dead if the user repeatedly called, transferFrom but to self OR mint only a single amount (1 not 1e18) of the token every second // <== deprecated thought // <== no more deprecated thought because the boss had acknoledge such flaws exist
         */
    }

    /**
     * =======================================================================================================================
     **                                                  _mintAccruedInterest
     *?  mint (realized the value) the accrued interest (floating) to the user since the last time they interacted with the protocol (e.g. burn, mint, transfer)
     * @param _user The user to mint the accrued interest to
     *=======================================================================================================================*
     */
    function _mintAccruedInterest(address _user) internal {
        // find their current balance of rebase tokens that have been minted to the user => principle balance
        uint256 previousPrincipleBalance = super.balanceOf(_user);
        // calculate their current balance including any interest. => balanceOf
        uint256 currentBalance = balanceOf(_user);
        // calculate the number of tokens that need to be minted to the user
        uint256 balanceIncrease = currentBalance - previousPrincipleBalance;
        // set the users last updated timestamp
        s_usersLastUpdatedTimestamp[_user] = block.timestamp;
        emit TimestampUpdated(_user, s_usersLastUpdatedTimestamp[_user]);
        // mint the user balance increase
        _mint(_user, balanceIncrease);
    }

    /**
     * -----------------------------------------------------------------------------------------------------------------------
     *                                                   PUBLIC & EXTERNAL VIEW & PURE GETTER FUNCTIONS
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    /**
     * =======================================================================================================================
     **                                                  getUserInterestRate
     *?  get the interst rate for the _user
     * @param _user the user to get the interest rate for
     * @return interestRate interest rate for the user
     *=======================================================================================================================*
     */
    function getUserInterestRate(address _user) public view returns (uint256 interestRate) {
        interestRate = s_userInterestRate[_user];
    }

    /**
     * =======================================================================================================================
     **                                                  getMyInterestRate
     *?  get the interst rate for self
     * @return myInterestRate interest rate for self
     *=======================================================================================================================*
     */
    function getMyInterestRate() external view returns (uint256 myInterestRate) {
        myInterestRate = getUserInterestRate(msg.sender);
    }

    /**
     * =======================================================================================================================
     **                                                  getCurrentGlobalInterestRate
     *?  get the current global interest rata
     * @notice Get the interest rate tht is currently set for the contract. Any future depositors will receive this iterest rate
     * @return globalInterestRate the currrent global interest rate
     *=======================================================================================================================*
     */
    function getCurrentGlobalInterestRate() external view returns (uint256 globalInterestRate) {
        globalInterestRate = s_interestRate;
    }
}
