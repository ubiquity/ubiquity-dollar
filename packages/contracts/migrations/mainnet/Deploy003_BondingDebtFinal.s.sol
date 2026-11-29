// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Script} from "forge-std/Script.sol";
import {BondingDebtFinal} from "../../src/dollar/core/BondingDebtFinal.sol";

/// @notice Deploys the reviewed, reconciled final investor payout schedule
contract Deploy003_BondingDebtFinal is Script {
    /// @notice Dry run first and verify every constructor argument
    /// @param expectedChainId Chain used for the post-expiry simulation
    /// @param snapshotBlock Block used for the post-expiry simulation
    /// @param token UBQ token on that chain
    /// @param recipients Recipients from the final debt reconciliation
    /// @param amounts Remaining amounts from the final debt reconciliation
    function run(
        uint256 expectedChainId,
        uint256 snapshotBlock,
        address token,
        address[] memory recipients,
        uint256[] memory amounts
    ) external returns (BondingDebtFinal debt) {
        require(block.chainid == expectedChainId, "Wrong chain");
        require(
            snapshotBlock > 0 && snapshotBlock <= block.number,
            "Invalid snapshot block"
        );

        vm.startBroadcast();
        debt = new BondingDebtFinal(IERC20(token), recipients, amounts);
        vm.stopBroadcast();
    }
}
