// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

/**
 * @notice Interface for the Stability Pool AMO.
 * @dev The AMO deposits collateral into the Liquity Stability Pool, harvests the
 * ETH/LQTY rewards it accrues there, and returns collateral to the AMO minter.
 */
interface IStabilityPoolAmo {
    /**
     * @notice Deposits collateral into the Stability Pool.
     * @param amount Amount of collateral to deposit
     */
    function stabilityPoolDeposit(uint256 amount) external;

    /**
     * @notice Withdraws collateral from the Stability Pool.
     * @dev Also pays out accrued ETH and LQTY gains. `amount == 0` withdraws all
     * compounded collateral.
     * @param amount Amount of collateral to withdraw
     */
    function stabilityPoolWithdraw(uint256 amount) external;

    /**
     * @notice Harvests accrued ETH and LQTY rewards without touching the principal.
     */
    function harvestRewards() external;

    /**
     * @notice Returns collateral back to the AMO minter.
     * @param collateralAmount Amount to return, or `0` for the full balance
     */
    function returnCollateralToMinter(uint256 collateralAmount) external;

    /**
     * @notice Sets the AMO minter address.
     * @param _amoMinterAddress New AMO minter address
     */
    function setAmoMinter(address _amoMinterAddress) external;

    /// @notice Returns the AMO's compounded Stability Pool deposit.
    function getCompoundedDeposit() external view returns (uint256);

    /// @notice Returns the ETH gain pending in the Stability Pool for the AMO.
    function getPendingETHGain() external view returns (uint256);

    /// @notice Returns the LQTY gain pending in the Stability Pool for the AMO.
    function getPendingLQTYGain() external view returns (uint256);

    /**
     * @notice Recovers ERC20 tokens held by the contract.
     * @param tokenAddress Address of the token to recover
     * @param tokenAmount Amount to recover
     */
    function recoverERC20(address tokenAddress, uint256 tokenAmount) external;

    /**
     * @notice Recovers ETH held by the contract.
     * @param amount Amount of ETH to recover
     */
    function recoverETH(uint256 amount) external;

    event Deposited(uint256 amount);
    event Withdrawn(uint256 amount);
    event RewardsHarvested(uint256 ethGain, uint256 lqtyGain);
    event CollateralReturnedToMinter(uint256 amount);
    event AmoMinterSet(address indexed newMinter);
    event ERC20Recovered(address tokenAddress, uint256 tokenAmount);
    event ETHRecovered(uint256 amount);
}
