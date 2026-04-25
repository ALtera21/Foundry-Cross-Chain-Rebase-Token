// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

// import {IERC20} from "@chainlink/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol"; //? must ued the same as the TokenPool contract
// import {TokenPool} from "@chainlink/contracts/src/v0.8/ccip/pools/TokenPool.sol";
// import {Pool} from "lib/chainlink-ccip/chains/evm/contracts/libraries/Pool.sol"; //! <== deprecated
// import {TokenPool} from "@ccip/contracts/pools/TokenPool.sol"; //! <== deprecated
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {Pool} from "@ccip/contracts/src/v0.8/ccip/libraries/Pool.sol";
import {IRebaseToken} from "./interfaces/iRebaseToken.sol";

/**
 * =======================================================================================================================
 * ?                                                     ABOUT
 * @author         : ALtera21
 * @title          : RebaseTokenPool
 * @notice         : Usage of IERC20 must be the same as the inherited TokenPool contract
 * @notice         : foundry.toml exclude_lints = ["mixed-case-variable", "screaming-snake-case-immutable", "unsafe-typecast", "mixed-case-function", "unwrapped-modifier-logic"]
 *=======================================================================================================================*
 */

contract RebaseTokenPool is TokenPool {
    constructor(IERC20 _token, address[] memory _allowList, address _rmnProxy, address _router)
        TokenPool(_token, 18, _allowList, _rmnProxy, _router) //? <== the _token must be the same as inherited TokenPool contract
    {}

    function lockOrBurn(Pool.LockOrBurnInV1 calldata lockOrBurnIn)
        external
        override
        returns (Pool.LockOrBurnOutV1 memory lockOrBurnOut)
    {
        _validateLockOrBurn(lockOrBurnIn);
        address originalSender = lockOrBurnIn.originalSender;
        uint256 userInterestRate = IRebaseToken(address(i_token)).getUserInterestRate(originalSender);
        // IRebaseToken(address(i_token)).burn(receiver, lockOrBurnIn.amount); //? CCIP work by sending our token approval => and the CCIP send our token to this pool contract => meaning the one we need to burn the token from was the balance of this pool contract
        IRebaseToken(address(i_token)).burnFrom(address(this), lockOrBurnIn.amount);
        lockOrBurnOut = Pool.LockOrBurnOutV1({
            destTokenAddress: getRemoteToken(lockOrBurnIn.remoteChainSelector),
            destPoolData: abi.encode(userInterestRate)
        });
    }

    function releaseOrMint(Pool.ReleaseOrMintInV1 calldata releaseOrMintIn)
        external
        override
        returns (Pool.ReleaseOrMintOutV1 memory releaseOrMintOut)
    {
        _validateReleaseOrMint(releaseOrMintIn);
        address receiver = releaseOrMintIn.receiver;
        // uint256 userInterestRate = IRebaseToken(address(i_token)).getUserInterestRate(receiver);
        uint256 userInterestRate = abi.decode(releaseOrMintIn.sourcePoolData, (uint256));
        //? remeber the feature of rebaseToken:
        //? we need TO NOT meddle with others interest rates when we transfer (if dest is 0, then same as sender. else as not changing)
        //? but for minting, it changes the interest rate
        //! If a bad person, sents tokesn cross chain => meaning calling mint on the other chain => meaning the interest rate of dest address is also set to lower
        IRebaseToken(address(i_token)).mintTo(receiver, releaseOrMintIn.amount, userInterestRate);
        releaseOrMintOut = Pool.ReleaseOrMintOutV1({
            destinationAmount: releaseOrMintIn.amount
        });
    }
}
