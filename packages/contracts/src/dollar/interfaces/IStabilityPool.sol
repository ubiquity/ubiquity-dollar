// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

/**
 * @notice Minimal subset of the Liquity V1 `StabilityPool` used by the Stability Pool AMO.
 * @dev Source: https://github.com/liquity/dev/blob/main/packages/contracts/contracts/StabilityPool.sol
 */
interface IStabilityPool {
    /**
     * @notice Adds `_amount` LUSD to the caller's Stability Pool deposit.
     * @dev Also pays out the caller's accrued ETH and LQTY gains.
     * @param _amount Amount of LUSD to deposit
     * @param _frontEndTag Registered front end address, or `address(0)` for none
     */
    function provideToSP(uint256 _amount, address _frontEndTag) external;

    /**
     * @notice Withdraws `_amount` LUSD from the caller's deposit and pays out accrued gains.
     * @dev `_amount == 0` withdraws nothing while still paying out ETH and LQTY gains.
     * @param _amount Amount of LUSD to withdraw, capped at the compounded deposit
     */
    function withdrawFromSP(uint256 _amount) external;

    /// @notice Returns the caller's deposit, adjusted for liquidations.
    function getCompoundedLUSDDeposit(address _depositor) external view returns (uint256);

    /// @notice Returns the ETH gain accrued to `_depositor`.
    function getDepositorETHGain(address _depositor) external view returns (uint256);

    /// @notice Returns the LQTY gain accrued to `_depositor`.
    function getDepositorLQTYGain(address _depositor) external view returns (uint256);
}
