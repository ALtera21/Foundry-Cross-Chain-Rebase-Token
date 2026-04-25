//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

// //? this entire mess is my unsuccessful attempt on looking for the right dependecies...
// // // import {Test, console} from "forge-std/Test.sol";
// // // import {RebaseToken} from "../src/RebaseToken.sol";
// // // import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
// // // // import {TokenPool, RateLimiter} from "@chainlink/contracts/src/v0.8/ccip/pools/TokenPool.sol";
// // // import {TokenPool, RateLimiter} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
// // // // import {RateLimiter} from "@chainlink/contracts/src/v0.8/ccip/libraries/RateLimiter.sol"; //! revised
// // // import {IRebaseToken} from "../src/interfaces/iRebaseToken.sol";
// // // import {Vault} from "../src/Vault.sol"; // ? <== Only wanted to be deployed on the source chain??
// // // // import {CCIPLocalSimulatorFork, Register, Client} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol"; 
// // // import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol"; 
// // // import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol";
// // // // import {Client} from "@chainlink/contracts/src/v0.8/ccip/libraries/Client.sol";
// // // // import {IERC20} from "@chainlink/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol"; //? must ued the same as the TokenPool contract
// // // import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";

// // // // import {RegistryModuleOwnerCustom} from "@chainlink-contracts-ccip/contracts/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
// // // // import {TokenAdminRegistry}from "@chainlink-contracts-ccip/contracts/tokenAdminRegistry/TokenAdminRegistry.sol";
// // // import {
// // //     RegistryModuleOwnerCustom
// // // } from "@chainlink/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol"; //? used the chainlink-brownie-contracts
// // // // import {TokenAdminRegistry} from "@chainlink/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol"; //? used the chainlink-brownie-contracts
// // // import {TokenAdminRegistry} from "@chainlink-contracts-ccip/contracts/tokenAdminRegistry/TokenAdminRegistry.sol";
// // // // import {IRouterClient} from "@chainlink/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
// // // import {IRouterClient} from "@chainlink-contracts-ccip/contracts/interfaces/IRouterClient.sol";

//? ...until i realized that i could just copy pasted dependencies from the original cyfrin rebase token lessons
import {console, Test} from "forge-std/Test.sol";

import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {RegistryModuleOwnerCustom} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";
import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol";

import {RebaseToken} from "../src/RebaseToken.sol";

import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";

import {Vault} from "../src/Vault.sol";
import {IRebaseToken} from "../src/interfaces/iRebaseToken.sol";

contract CrossChainTest is Test {
    address owner = makeAddr("owner");
    address user = makeAddr("user");
    uint256 SEND_VALUE = 1e5;

    uint256 sepoliaFork;
    uint256 arbSepoliaFork;

    CCIPLocalSimulatorFork ccipLocalSimulatorFork;
    RebaseToken sepoliaToken;
    RebaseToken arbSepoliaToken;

    Vault vault;

    RebaseTokenPool sepoliaPool;
    RebaseTokenPool arbSepoliaPool;

    Register.NetworkDetails sepoliaNetworkDetails;
    Register.NetworkDetails arbSepoliaNetworkDetails;

    function setUp() public {
        // 1. Create an select fork fo
        sepoliaFork = vm.createSelectFork("sepolia-eth");
        arbSepoliaFork = vm.createFork("bnb-testnet");//! i did not want to renamed every single arbitrum sepolia related variable name. 

        ccipLocalSimulatorFork = new CCIPLocalSimulatorFork();

        vm.makePersistent(address(ccipLocalSimulatorFork));
        //? We need to depoy our token, vault, and pool on the sosurce chain and destination chain and enable everything for ccip

        // 1. Deploy and configure on sepolia
        sepoliaNetworkDetails = ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        console.log(block.chainid);

        vm.startPrank(owner);
        sepoliaToken = new RebaseToken();
        vault = new Vault(IRebaseToken(address(sepoliaToken)));
        //? we only deploy the vault in the sepolia because we want people to only deposit and redeem this token on the source chain
        sepoliaPool = new RebaseTokenPool(
            IERC20(address(sepoliaToken)),
            new address[](0),
            sepoliaNetworkDetails.rmnProxyAddress,
            sepoliaNetworkDetails.routerAddress
        );

        vm.deal(address(vault), 1e18); //!added
        sepoliaToken.grantMintAndBurnRole(address(vault));
        sepoliaToken.grantMintAndBurnRole(address(sepoliaPool));

        // Register Admin Via Owner
        RegistryModuleOwnerCustom(sepoliaNetworkDetails.registryModuleOwnerCustomAddress)
            .registerAdminViaOwner(address(sepoliaToken));
        // accept the admin role
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(sepoliaToken));
        //set the tokens to the pool
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress)
            .setPool(address(sepoliaToken), address(sepoliaPool));
        // call applyChainUpdate to configure the token pool
        // chainUpdate.push(
        //     TokenPool.ChainUpdate({

        //     })
        // );
        vm.stopPrank();

        // 2. Deploy and configure on arbitrum sepolia
        vm.selectFork(arbSepoliaFork);
        vm.startPrank(owner);
        arbSepoliaNetworkDetails = ccipLocalSimulatorFork.getNetworkDetails(block.chainid); //? since we have selected arbSepoliaFork, we can used block.chainid for this
        console.log(block.chainid);
        arbSepoliaToken = new RebaseToken();
        arbSepoliaPool = new RebaseTokenPool(
            IERC20(address(arbSepoliaToken)),
            new address[](0),
            arbSepoliaNetworkDetails.rmnProxyAddress,
            arbSepoliaNetworkDetails.routerAddress
        );
        arbSepoliaToken.grantMintAndBurnRole(address(arbSepoliaPool));

        RegistryModuleOwnerCustom(arbSepoliaNetworkDetails.registryModuleOwnerCustomAddress)
            .registerAdminViaOwner(address(arbSepoliaToken));
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(arbSepoliaToken));
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress)
            .setPool(address(arbSepoliaToken), address(arbSepoliaPool));
        
        vm.stopPrank();
        
        configureTokenPool(
            sepoliaFork,
            address(sepoliaPool),
            arbSepoliaNetworkDetails.chainSelector,
            address(arbSepoliaPool),
            address(arbSepoliaToken)
        );
        configureTokenPool(
            arbSepoliaFork,
            address(arbSepoliaPool),
            sepoliaNetworkDetails.chainSelector,
            address(sepoliaPool),
            address(sepoliaToken)
        );
    }

    // function configureTokenPool(
    //     uint256 _fork,
    //     address _localPool,
    //     uint64 _remoteChainselector,
    //     bool _allowed,
    //     address _remotePoolAddress,
    //     address _remoteTokenAddress
    // ) public {
    //     vm.selectFork(_fork);
    //     vm.startPrank(owner);
    //     bytes memory remotePoolAddressBytes = abi.encode(_remotePoolAddress);
    //     bytes memory remoteTokenAddressBytes = abi.encode(_remoteTokenAddress);
    //     TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);
    //     chainsToAdd[0] = TokenPool.ChainUpdate({
    //         remoteChainSelector: _remoteChainselector, // ──╮ Remote chain selector
    //         allowed: _allowed, // ────────────────╯ Whether the chain should be enabled
    //         remotePoolAddress: remotePoolAddressBytes, //        Address of the remote pool, ABI encoded in the case of a remote EVM chain.
    //         remoteTokenAddress: remoteTokenAddressBytes, //       Address of the remote token, ABI encoded in the case of a remote EVM chain.
    //         outboundRateLimiterConfig: RateLimiter.Config({
    //             isEnabled: false, // Indication whether the rate limiting should be enabled
    //             capacity: 0, // ────╮ Specifies the capacity of the rate limiter
    //             rate: 0 //  ───────╯ Specifies the rate of the rate limiter
    //         }), // Outbound rate limited config, meaning the rate limits for all of the onRamps for the given chain
    //         inboundRateLimiterConfig: RateLimiter.Config({
    //             isEnabled: false, // Indication whether the rate limiting should be enabled
    //             capacity: 0, // ────╮ Specifies the capacity of the rate limiter
    //             rate: 0 //  ───────╯ Specifies the rate of the rate limiter
    //         }) // Outbound rate limited config, meaning the rate limits for all of the onRamps for the given chain// Inbound rate limited config, meaning the rate limits for all of the offRamps for the given chain
    //     });
    //     TokenPool(_localPool).applyChainUpdates(chainsToAdd);
    //     vm.stopPrank();
    // }

    function configureTokenPool(
        uint256 _fork,
        address _localPool,
        uint64 _remoteChainselector,
        address _remotePoolAddress,
        address _remoteTokenAddress
    ) public {
        vm.selectFork(_fork);
        vm.startPrank(owner);

        bytes[] memory remotePoolAddressBytes = new bytes[](1);
        remotePoolAddressBytes[0] = abi.encode(_remotePoolAddress);

        TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);

        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: _remoteChainselector, // ──╮ Remote chain selector
            remotePoolAddresses: remotePoolAddressBytes,
            remoteTokenAddress: abi.encode(_remoteTokenAddress), //       Address of the remote token, ABI encoded in the case of a remote EVM chain.
            outboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false, // Indication whether the rate limiting should be enabled
                capacity: 0, // ────╮ Specifies the capacity of the rate limiter
                rate: 0 //  ───────╯ Specifies the rate of the rate limiter
            }), // Outbound rate limited config, meaning the rate limits for all of the onRamps for the given chain
            inboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false, // Indication whether the rate limiting should be enabled
                capacity: 0, // ────╮ Specifies the capacity of the rate limiter
                rate: 0 //  ───────╯ Specifies the rate of the rate limiter
            }) // Outbound rate limited config, meaning the rate limits for all of the onRamps for the given chain// Inbound rate limited config, meaning the rate limits for all of the offRamps for the given chain
        });
        // uint64[] memory selectorToRemove;
        uint64[] memory selectorToRemove = new uint64[](0);
        TokenPool(_localPool).applyChainUpdates(selectorToRemove, chainsToAdd);
        vm.stopPrank();
    }

    // function bridgeToken(
    //     uint256 _amountToBridge,
    //     uint256 _localFork,
    //     uint256 _remoteFork,
    //     Register.NetworkDetails memory _localNetworkDetails,
    //     Register.NetworkDetails memory _remoteNetworkDetails,
    //     RebaseToken _localToken,
    //     RebaseToken _remoteToken
    // ) public {
    //     vm.selectFork(_localFork);
    //     Client.EVMTokenAmount[] memory localTokenAmount = new Client.EVMTokenAmount[](1);
    //     localTokenAmount[0] = Client.EVMTokenAmount({
    //         token: address(_localToken),
    //         amount: _amountToBridge
    //     });

    //     Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
    //         receiver: abi.encode(user), // abi.encode(receiver address) for dest EVM chains.
    //         data: "",// Data payload.
    //         tokenAmounts: localTokenAmount, // Token transfers.
    //         feeToken: _localNetworkDetails.linkAddress, // Address of feeToken. address(0) means you will send msg.value.
    //         extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 500_000})) // Populate this with _argsToBytes(EVMExtraArgsV2).
    //     });
    //     uint256 fee = IRouterClient(_localNetworkDetails.routerAddress).getFee(_remoteNetworkDetails.chainSelector , message);
    //     ccipLocalSimulatorFork.requestLinkFromFaucet(user, fee);
    //     vm.prank(user);
    //     IERC20(_localNetworkDetails.linkAddress).approve(_localNetworkDetails.routerAddress, fee);
    //     vm.prank(user);
    //     IERC20(address(_localToken)).approve(_localNetworkDetails.routerAddress, _amountToBridge);
    //     uint256 localBalanceBefore = _localToken.balanceOf(user);
    //     vm.prank(user);
    //     IRouterClient(_localNetworkDetails.routerAddress).ccipSend(_remoteNetworkDetails.chainSelector, message);
    //     uint256 localBalanceAfter = _localToken.balanceOf(user);
    //     assertEq(localBalanceAfter, localBalanceBefore - _amountToBridge);
    //     uint256 localUserInterestRate = _localToken.getUserInterestRate(user);

    //     vm.selectFork(_remoteFork);
    //     vm.warp(block.timestamp + 20 minutes);

    //     uint256 remoteBalanceBefore = _remoteToken.balanceOf(user);
    //     ccipLocalSimulatorFork.switchChainAndRouteMessage(_remoteFork);

    //     uint256 remoteBalanceAfter = _remoteToken.balanceOf(user);
    //     assertEq(remoteBalanceAfter, remoteBalanceBefore + _amountToBridge);
    //     uint256 remoteUserInterestRate = _remoteToken.getUserInterestRate(user);
    //     assertEq(remoteUserInterestRate, localUserInterestRate);
    // }

    function bridgeToken(
        uint256 _amountToBridge,
        uint256 _localFork,
        uint256 _remoteFork,
        Register.NetworkDetails memory _localNetworkDetails,
        Register.NetworkDetails memory _remoteNetworkDetails,
        RebaseToken _localToken,
        RebaseToken _remoteToken
    ) public {
        vm.selectFork(_localFork);
        vm.startPrank(user);
        Client.EVMTokenAmount[] memory localTokenAmount = new Client.EVMTokenAmount[](1);
        localTokenAmount[0] = Client.EVMTokenAmount({
            token: address(_localToken),
            amount: _amountToBridge 
        });
        // approve router to burn token
        
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(user), // abi.encode(receiver address) for dest EVM chains.
            data: "",// Data payload.
            tokenAmounts: localTokenAmount, // Token transfers.
            feeToken: _localNetworkDetails.linkAddress, // Address of feeToken. address(0) means you will send msg.value.
            // extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 500_000})) // Populate this with _argsToBytes(EVMExtraArgsV2).
            extraArgs: ""
        });
        vm.stopPrank();
        ccipLocalSimulatorFork.requestLinkFromFaucet(user, IRouterClient(_localNetworkDetails.routerAddress).getFee(_remoteNetworkDetails.chainSelector , message));
        
        vm.startPrank(user);
        // IERC20(_localNetworkDetails.linkAddress).approve(_localNetworkDetails.routerAddress, IRouterClient(_localNetworkDetails.routerAddress).getFee(_remoteNetworkDetails.chainSelector , message));
        IERC20(_localNetworkDetails.linkAddress).approve(_localNetworkDetails.routerAddress, IRouterClient(_localNetworkDetails.routerAddress).getFee(_remoteNetworkDetails.chainSelector , message));
        IERC20(address(_localToken)).approve(_localNetworkDetails.routerAddress, _amountToBridge);
        
        uint256 localBalanceBefore = _localToken.balanceOf(user);

        IRouterClient(_localNetworkDetails.routerAddress).ccipSend(_remoteNetworkDetails.chainSelector, message);

        uint256 localBalanceAfter = _localToken.balanceOf(user);
        assertEq(localBalanceAfter, localBalanceBefore - _amountToBridge);
        uint256 localUserInterestRate = _localToken.getUserInterestRate(user);
        vm.stopPrank();

        vm.selectFork(_remoteFork);
        vm.warp(block.timestamp + 20 minutes);

        uint256 remoteBalanceBefore = _remoteToken.balanceOf(user);
        vm.selectFork(_localFork);
        ccipLocalSimulatorFork.switchChainAndRouteMessage(_remoteFork);
        // vm.selectFork(_remoteFork);
        uint256 remoteBalanceAfter = _remoteToken.balanceOf(user);
        console.log(remoteBalanceBefore);
        console.log(remoteBalanceAfter);
        assertEq(remoteBalanceAfter, remoteBalanceBefore + _amountToBridge);
        uint256 remoteUserInterestRate = _remoteToken.getUserInterestRate(user);
        assertEq(remoteUserInterestRate, localUserInterestRate);
    }

    function testBridgeAllToken() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).depositAndMint{value: SEND_VALUE}();
        // assertEq(sepoliaToken.balanceOf(user), SEND_VALUE);
        bridgeToken(SEND_VALUE, sepoliaFork, arbSepoliaFork, sepoliaNetworkDetails, arbSepoliaNetworkDetails, sepoliaToken, arbSepoliaToken);

        vm.selectFork(arbSepoliaFork);
        vm.warp(block.timestamp + 20 minutes);
        bridgeToken(SEND_VALUE, arbSepoliaFork, sepoliaFork, arbSepoliaNetworkDetails, sepoliaNetworkDetails, arbSepoliaToken, sepoliaToken);
    }
}
