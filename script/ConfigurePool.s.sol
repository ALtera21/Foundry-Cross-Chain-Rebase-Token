//SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {Script} from "forge-std/Script.sol";

contract ConfigurePoolScript is Script {
    function run(
        address _localPoolAddresses,
        uint64 _remoteChainSelector,
        address _remotePoolAddresses,
        address _remoteTokenAddress,
        bool _outboundRateLimiterIsEnabled,
        uint128 _outCapacity,
        uint128 _outRate,
        bool _inboundRateLimiterIsEnabled,
        uint128 _inCapacity,
        uint128 _inRate
    ) public {
        vm.startBroadcast();

        // vm.selectFork(_fork);

        bytes[] memory _remotePoolAddressesBytes = new bytes[](1);
        _remotePoolAddressesBytes[0] = abi.encode(_remotePoolAddresses);
        
        RebaseTokenPool.ChainUpdate[] memory updates = new RebaseTokenPool.ChainUpdate[](1);
        // updates[0] = RebaseTokenPool.ChainUpdate({ //? Why dis don't work...
        updates[0] = TokenPool.ChainUpdate({ //? ... but dis is
            remoteChainSelector: _remoteChainSelector,
            remotePoolAddresses: _remotePoolAddressesBytes,
            remoteTokenAddress: abi.encode(_remoteTokenAddress),
            outboundRateLimiterConfig: RateLimiter.Config({isEnabled: _outboundRateLimiterIsEnabled, capacity: _outCapacity, rate: _outRate}),
            inboundRateLimiterConfig: RateLimiter.Config({isEnabled: _inboundRateLimiterIsEnabled, capacity: _inCapacity, rate: _inRate}) 
        });
        RebaseTokenPool(_localPoolAddresses).applyChainUpdates(new uint64[](0), updates);

        vm.stopBroadcast();
    }
}
