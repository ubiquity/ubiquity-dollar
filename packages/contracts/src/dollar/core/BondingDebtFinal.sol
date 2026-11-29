// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title Final investor bonding debt
/// @notice Distributes only the remaining UBQ debt after prior disbursements.
/// @dev Fund with UBQ transfers after deployment. Payouts cannot be changed.
contract BondingDebtFinal {
    using SafeERC20 for IERC20;

    /// @notice UBQ token used for all payouts
    IERC20 public immutable token;
    /// @notice Total UBQ required to fund the final payout schedule
    uint256 public immutable totalDebt;
    /// @notice UBQ still owed to all recipients
    uint256 public totalOutstanding;
    /// @notice Remaining UBQ claim for each recipient, in token base units
    mapping(address => uint256) public claimable;

    error InvalidToken();
    error InvalidPayouts();
    error InvalidRecipient(address recipient);
    error InvalidAmount(address recipient);
    error DuplicateRecipient(address recipient);
    error NothingToClaim();

    event Claimed(address indexed recipient, uint256 amount);

    /// @param token_ UBQ token address
    /// @param recipients Unique holders with nonzero remaining debt
    /// @param amounts Final amounts after subtracting all previous payouts
    constructor(
        IERC20 token_,
        address[] memory recipients,
        uint256[] memory amounts
    ) {
        if (address(token_).code.length == 0) revert InvalidToken();
        if (recipients.length == 0 || recipients.length != amounts.length) {
            revert InvalidPayouts();
        }

        token = token_;
        uint256 total;
        for (uint256 i; i < recipients.length; ++i) {
            address recipient = recipients[i];
            uint256 amount = amounts[i];
            if (recipient == address(0)) revert InvalidRecipient(recipient);
            if (amount == 0) revert InvalidAmount(recipient);
            if (claimable[recipient] != 0) revert DuplicateRecipient(recipient);
            claimable[recipient] = amount;
            total += amount;
        }
        totalDebt = total;
        totalOutstanding = total;
    }

    /// @notice Claims the caller's remaining debt exactly once
    /// @dev Failed transfers revert the claim, allowing a retry after funding.
    function claim() external {
        uint256 amount = claimable[msg.sender];
        if (amount == 0) revert NothingToClaim();

        claimable[msg.sender] = 0;
        totalOutstanding -= amount;
        token.safeTransfer(msg.sender, amount);
        emit Claimed(msg.sender, amount);
    }
}
