//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * =======================================================================================================================
 * ?                                                     ABOUT
 * @author         : ALtera21
 * @title          : IRebaseToken
 * @notice         : This is a cross-chain rebase token interfaces
 * @notice         : foundry.toml exclude_lints = ["mixed-case-variable", "screaming-snake-case-immutable", "unsafe-typecast", "mixed-case-function", "unwrapped-modifier-logic"]
 *=======================================================================================================================*
 */
interface IRebaseToken {
    function setInterestRate(uint256 _newInterestRate) external;
    function mintTo(address _to, uint256 _mintAmount, uint256 _userInterestRate) external;
    function burnFrom(address _from, uint256 _burnAmount) external;
    function transfer(address _recipient, uint256 _amountSend) external returns (bool success);
    function transferFrom(address _sender, address _recipient, uint256 _amountSend) external returns (bool success);
    // function DEFAULT_ADMIN_ROLE() external view returns (bytes32);
    // function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
    // function transferOwnership(address newOwner) external;
    // function decimals() external view returns (uint8);
    // function getRoleAdmin(bytes32 role) external view returns (bytes32);
    // function grantRole(bytes32 role, address account) external;
    // function hasRole(bytes32 role, address account) external view returns (bool);
    // function renounceOwnership() external;
    // function renounceRole(bytes32 role, address callerConfirmation) external;
    // function revokeRole(bytes32 role, address account) external;
    // function supportsInterface(bytes4 interfaceId) external view returns (bool);
    // function name() external view returns (string memory); //!maybe
    // function owner() external view returns (address); //!maybe
    // function symbol() external view returns (string memory); //!maybe
    // function totalSupply() external view returns (uint256); //!maybe
    function principleBalanceOf(address _user) external view returns (uint256 principleBalance);
    function grantMintAndBurnRole(address _account) external;
    function getMyInterestRate() external view returns (uint256 myInterestRate);
    function getUserInterestRate(address _user) external view returns (uint256 interestRate);
    function getCurrentGlobalInterestRate() external view returns (uint256 globalInterestRate);
    function balanceOf(address _user) external view returns (uint256 userBalances);
}