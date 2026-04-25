//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

//! these scirpts are abandoned

import {RegistryModuleOwnerCustom} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {IRebaseToken} from "../src/interfaces/iRebaseToken.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Script} from "forge-std/Script.sol";
import {Vault} from "../src/Vault.sol";

contract MyTokenAndPoolDeployer is Script {
    RebaseToken localRebaseToken;
    RebaseToken destinationRebaseToken;

    RebaseTokenPool localRebasePool;
    RebaseTokenPool destinationRebasePool;

    CCIPLocalSimulatorFork ccip;

    Register.NetworkDetails localNetworkDetails;
    Register.NetworkDetails destinationNetworkDetails;

    uint256 sepoliaFork;
    uint256 bnbTestFork;

    function run() public {
        address[] memory allowList = new address[](0);

        sepoliaFork = vm.createSelectFork("sepolia-eth");
        bnbTestFork = vm.createFork("bnb-testnet");
        
        vm.startBroadcast();
        
        // 1. Create ccipLocal and made it persistent across multiple chains
        ccip = new CCIPLocalSimulatorFork();
        vm.makePersistent(address(ccip));
        
        // 2. Deploy the token, the pool, get the network details, grant mint and burn role for the pool (localFork)
        localRebaseToken = new RebaseToken();
        localRebasePool = new RebaseTokenPool(IERC20(address(localRebaseToken)), allowList, localNetworkDetails.rmnProxyAddress, localNetworkDetails.routerAddress);
        localNetworkDetails = ccip.getNetworkDetails(block.chainid);
        localRebaseToken.grantMintAndBurnRole(address(localRebasePool));

        // 3. Register admin role and accept admin role via owner, and setPool (localFork)
        RegistryModuleOwnerCustom(localNetworkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(address(localRebaseToken));
        TokenAdminRegistry(localNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(localRebaseToken));
        TokenAdminRegistry(localNetworkDetails.tokenAdminRegistryAddress).setPool(address(localRebaseToken), address(localRebasePool));

        // 4. switch to bnbTestFork and do the step 1 to 3
        vm.selectFork(bnbTestFork);
        destinationRebaseToken = new RebaseToken();
        destinationRebasePool = new RebaseTokenPool(IERC20(address(destinationRebaseToken)), allowList, destinationNetworkDetails.rmnProxyAddress, destinationNetworkDetails.routerAddress);
        destinationNetworkDetails = ccip.getNetworkDetails(block.chainid);
        destinationRebaseToken.grantMintAndBurnRole(address(destinationRebasePool));

        RegistryModuleOwnerCustom(destinationNetworkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(address(destinationRebaseToken));
        TokenAdminRegistry(destinationNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(destinationRebaseToken));
        TokenAdminRegistry(destinationNetworkDetails.tokenAdminRegistryAddress).setPool(address(destinationRebaseToken), address(destinationRebasePool));

        // 5. configure the tokenPool (don;t need to switch chains for both of these)
        poolConfig(
            sepoliaFork,
            destinationNetworkDetails.chainSelector,
            address(localRebasePool),
            address(destinationRebasePool),
            address(destinationRebaseToken)
        );
        poolConfig(
            bnbTestFork,
            localNetworkDetails.chainSelector,
            address(destinationRebasePool),
            address(localRebasePool),
            address(localRebaseToken)
        );

        vm.stopBroadcast();
    }

    function poolConfig( 
        uint256 _fork,
        uint64 _remoteChainSelector,
        address _localPoolAddresses,
        address _remotePoolAddresses,
        address _remoteTokenAddress
    ) public {
        vm.selectFork(_fork);

        uint64[] memory remoteChainSelectorsToRemove = new uint64[](0);

        bytes[] memory _remotePoolAddressesBytes = new bytes[](1);
        _remotePoolAddressesBytes[0] = abi.encode(_remotePoolAddresses);
        
        RebaseTokenPool.ChainUpdate[] memory updates = new RebaseTokenPool.ChainUpdate[](1);
        // updates[0] = RebaseTokenPool.ChainUpdate({ //? Why dis don't work...
        updates[0] = TokenPool.ChainUpdate({ //? ... but dis is
            remoteChainSelector: _remoteChainSelector,
            remotePoolAddresses: _remotePoolAddressesBytes,
            remoteTokenAddress: abi.encode(_remoteTokenAddress),
            outboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0}),
            inboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0}) 
        });
        RebaseTokenPool(_localPoolAddresses).applyChainUpdates(remoteChainSelectorsToRemove, updates);
    }
}

//?The reason we wanted to seperate the contract is because we only wanted to dpeloy the Vault on the source chain
contract VaultDeployer is Script {
    uint256 sepoliaFork;
    // uint256 bnbTestFork;    
    function run(address _rebaseToken) public returns(Vault vault){
        vm.createSelectFork("sepolia-eth");
        vm.startBroadcast();
        vault = new Vault(IRebaseToken(_rebaseToken));
        IRebaseToken(_rebaseToken).grantMintAndBurnRole(address(vault));
        vm.stopBroadcast();
    }
}