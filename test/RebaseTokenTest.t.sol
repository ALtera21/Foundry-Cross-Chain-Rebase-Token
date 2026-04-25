//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {IRebaseToken} from "../src/interfaces/iRebaseToken.sol";
import {Vault} from "../src/Vault.sol";

contract RebaseTokenTest is Test{
    error RebaseTokenTest__DepositFailed(uint256 amount);

    RebaseToken rebaseToken;
    IRebaseToken iRebaseToken;
    Vault vault;

    address vaultAddress;
    address public owner  = makeAddr("Owner");
    address public user = makeAddr("User");
    address public richPpl = makeAddr("rich");
    
    uint256 private constant INITIAL_DEPOSIT = 1e18;
    uint256 private constant WALLET_AMOUNT = 100e18;
    
    function setUp() public {
        deal(owner, INITIAL_DEPOSIT);
        deal(user, WALLET_AMOUNT);
        deal(richPpl, type(uint256).max);
        vm.startPrank(owner);
        
        rebaseToken = new RebaseToken();
        iRebaseToken = IRebaseToken(address(rebaseToken));
        vault = new Vault(iRebaseToken);
        vaultAddress = address(vault);

        rebaseToken.grantMintAndBurnRole(vaultAddress);
        vm.stopPrank();
    }

    function _deposit(uint256 _amount) public {
        vm.startPrank(user);
        vault.depositAndMint{value: _amount}();
        vm.stopPrank();
    }

    function _addRewardToTheVault(uint256 _amount) public {
        (bool success, ) = payable(vaultAddress).call{value: _amount}("");
        if(!success) revert RebaseTokenTest__DepositFailed(_amount);
    }

    function testInterestIsLinear(uint256 _amount) public {
        // 1. deposit
        _amount = bound(_amount, 1e5, WALLET_AMOUNT);
        _deposit(_amount);

        // 2. check the rebase token balance
        uint256 principleRebaseBalance = rebaseToken.balanceOf(user);
        assertEq(principleRebaseBalance, _amount);

        // 3. warp time and check balance again
        uint256 timestampt = block.timestamp + 10_000 seconds;
        vm.warp(timestampt);
        // vm.roll(block.number + 1);
        uint256 currentBalance = rebaseToken.balanceOf(user);
        assertGt(currentBalance, principleRebaseBalance);

        // 4. warp the time again by the same amount and check the balance again
        vm.warp(timestampt + 10_000 seconds);
        // vm.roll(block.number + 1);
        uint256 laterBalance = rebaseToken.balanceOf(user);
        assertGt(laterBalance, currentBalance);

        console.log(laterBalance);
        console.log(currentBalance);
        console.log(principleRebaseBalance);
        vm.stopPrank();

        assertApproxEqAbs((currentBalance - principleRebaseBalance), (laterBalance - currentBalance), 1);
    }

    function testRedeemStraightAway(uint256 _amount) public {
        vm.startPrank(user);
        (bool success,) = payable(address(0)).call{value: WALLET_AMOUNT}("");
        if(!success) revert();
        vm.stopPrank();

        _amount = bound(_amount, 1e5, WALLET_AMOUNT);
        vm.deal(user, _amount);
        _deposit(_amount);
        uint256 principleRebaseBalance = rebaseToken.balanceOf(user);
        uint256 ethBalance = user.balance;
        assertEq(principleRebaseBalance, _amount);

        vm.startPrank(user);
        vault.redeemAndBurn(type(uint256).max);

        uint256 balanceAfterRedeemed = rebaseToken.balanceOf(user);
        uint256 ethBalanceAfter = user.balance;
        assertEq(balanceAfterRedeemed, 0);

        assertEq(ethBalanceAfter - ethBalance, _amount);
    }

    function testRedeemAfterTimePassed(uint256 _amount, uint256 _time) public {
        _amount = bound(_amount, 1e5, WALLET_AMOUNT);
        vm.deal(user, _amount);
        _deposit(_amount);
        uint256 principleRebaseBalance = rebaseToken.balanceOf(user);
        uint256 ethBalance = user.balance;
        assertEq(principleRebaseBalance, _amount);

        _time = bound(_time, 1000, type(uint32).max);
        vm.warp(_time);
        
        uint256 balanceAfterSometime = rebaseToken.balanceOf(user);
        // add the reward to the vautlt
        vm.startPrank(richPpl);
        _addRewardToTheVault(balanceAfterSometime - _amount);
        vm.stopPrank();

        vm.startPrank(user);
        vault.redeemAndBurn(type(uint256).max);

        uint256 balanceAfterRedeemed = rebaseToken.balanceOf(user);
        uint256 ethBalanceAfter = user.balance;
        assertEq(balanceAfterRedeemed, 0);

        assertGt(ethBalanceAfter - ethBalance, _amount);
        // assertGt(ethBalanceAfter, WALLET_AMOUNT);
    }

    function testTransfer(uint256 _amount, uint256 amountToSend) public {
        _amount = bound(_amount, 1e5 + 1e5, WALLET_AMOUNT);
        amountToSend = bound(amountToSend, 1e5, _amount - 1e5);
        _deposit(_amount);
        uint256 userBalanceBeforeTransfer = rebaseToken.balanceOf(user);
        assertEq(userBalanceBeforeTransfer, _amount);
        
        address user2 = makeAddr("user2");
        uint256 user2Balance = rebaseToken.balanceOf(user2);

        assertEq(user2Balance, 0);

        //owner reduces the interest rate
        vm.startPrank(owner);
        rebaseToken.setInterestRate(4e10);
        vm.stopPrank();

        vm.startPrank(user);
        // rebaseToken.approve(user2, amountToSend);
        rebaseToken.transfer(user2, amountToSend);/// forge-lint: disable-line(all)
        vm.stopPrank();

        uint256 userBalanceAfterTransfer = rebaseToken.balanceOf(user);
        uint256 user2BalanceAfterTransfer = rebaseToken.balanceOf(user2);
        assertEq(userBalanceBeforeTransfer - userBalanceAfterTransfer , amountToSend);
        assertEq(user2BalanceAfterTransfer - user2Balance, amountToSend);

        assertEq(rebaseToken.getUserInterestRate(user), 5e10);
        assertEq(rebaseToken.getUserInterestRate(user2), 5e10);
    }

    function testInterestratesCantBeChangedIfNotOwner(address _randoPpl) public {
        vm.prank(_randoPpl);
        vm.expectRevert();
        rebaseToken.setInterestRate(1e5);
    }

    function testCannotCallMintAndBurnIfNotGivenRole(address _randoPpl, uint256 amount) public {
        amount = bound(amount, 1e5, type(uint256).max);
        vm.prank(_randoPpl);
        vm.expectRevert();
        rebaseToken.mintTo(_randoPpl, amount, 1);

        vm.prank(owner);
        vm.expectRevert();
        rebaseToken.mintTo(_randoPpl, amount, 1);
    }

    function testGetPrincipleAmount(uint256 _amount) public {
        _amount = bound(_amount, 1e5, WALLET_AMOUNT);
        _deposit(_amount);
        uint256 userBalanceBeforeTransfer = rebaseToken.balanceOf(user);
        assertEq(userBalanceBeforeTransfer, _amount);

        vm.startPrank(user);
        uint256 princpleAmount = iRebaseToken.principleBalanceOf(user);

        assertEq(userBalanceBeforeTransfer, princpleAmount);

        vm.warp(block.timestamp + 10_000 seconds);
        vm.roll(block.number + 1);

        uint256 princpleAmountAfterSomeTime = iRebaseToken.principleBalanceOf(user);
        uint256 balanceOfAfter = iRebaseToken.balanceOf(user);

        assertEq(princpleAmountAfterSomeTime, princpleAmount);
        assertEq(princpleAmountAfterSomeTime, _amount);
        assertGt(balanceOfAfter, princpleAmountAfterSomeTime);
    }

    function testGetRebaseTokenAddress() public view {
        address actualRebaseAddress = vault.getRebaseTokenAddress();
        address expectedRebaseAddress = address(rebaseToken);

        assertEq(actualRebaseAddress, expectedRebaseAddress);
    }

    function testInterestRateCanOnlyDecrease(uint256 _interestRates) public {
        _interestRates = bound(_interestRates, iRebaseToken.getCurrentGlobalInterestRate() + 1, type(uint256).max);
        vm.prank(owner);
        vm.expectPartialRevert(RebaseToken.RebaseToken__InterestRateCanOnlyDecrease.selector);
        iRebaseToken.setInterestRate(_interestRates);
    }
}