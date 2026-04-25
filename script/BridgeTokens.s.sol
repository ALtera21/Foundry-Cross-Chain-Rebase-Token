// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

//! this is a copy pasted code from the original cyfrin repo

import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol";
import {Script} from "forge-std/Script.sol";

contract BridgeTokensScript is Script {
    /**
     * -----------------------------------------------------------------------------------------------------------------------
     * *                                                     INFO
     * 1. we need to deploy the token, pool, vault
     * 2. call config pool
     * 3. Client.EVMTokenAmount ==> address tokenAddress, uint256 tokenAmount
     * 4. get the CLient.EVM2AnyMessage ==> bytes receiver, bytes data, EVMTokenAMount[] tokenamount, address feetoken, bytes extraArgs
     * 5. IRouterClient getFee ==> uint64 destinationChainSelector, address routerAdddress
     * 5. approve router to spend fee and amount send ==> uint256 amounttoBridge
     * 6. IRouterClient ccipSend
     * 7. call the ccipLocalFork and call switchChainAndRouteMessage ==> uint256 remoteFork
     *-----------------------------------------------------------------------------------------------------------------------*
     */

    function run(
        address _receiverAddress,
        uint64 _destinationChainSelector,
        address _localRebaseTokenAddress,
        uint256 _amountToBridge,
        address _feeTokenAddress,
        address _ccipRouterAddress
    ) public {
        vm.startBroadcast();

        Client.EVMTokenAmount[] memory tokenAmount = new Client.EVMTokenAmount[](1);
        tokenAmount[0] = Client.EVMTokenAmount({token: _localRebaseTokenAddress, amount: _amountToBridge});

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiverAddress),
            data: "",
            tokenAmounts: tokenAmount,
            feeToken: _feeTokenAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 0}))
            // extraArgs: ""
        });

        uint256 fee = IRouterClient(_ccipRouterAddress).getFee(_destinationChainSelector, message);
        IERC20(_localRebaseTokenAddress).approve(_ccipRouterAddress, _amountToBridge);
        IERC20(_feeTokenAddress).approve(_ccipRouterAddress, fee);

        IRouterClient(_ccipRouterAddress).ccipSend(_destinationChainSelector, message);

        vm.stopBroadcast();
    }
}
