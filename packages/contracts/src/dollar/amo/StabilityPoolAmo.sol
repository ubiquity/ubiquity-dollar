// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity 0.8.19;

import {UbiquityAmoMinter} from "../core/UbiquityAmoMinter.sol";
import {IAmo} from "../interfaces/IAmo.sol";
import {IStabilityPool} from "../interfaces/IStabilityPool.sol";
import {IStabilityPoolAmo} from "../interfaces/IStabilityPoolAmo.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title StabilityPoolAmo
 * @notice AMO that deposits collateral into the Liquity V1 Stability Pool and
 * harvests the ETH/LQTY rewards it earns there.
 * @notice Receives collateral from `UbiquityAmoMinter` and can return it.
 */
contract StabilityPoolAmo is IAmo, IStabilityPoolAmo, Ownable {
    using SafeERC20 for ERC20;

    /// @notice UbiquityAmoMinter instance
    UbiquityAmoMinter public amoMinter;

    /// @notice Liquity Stability Pool instance
    IStabilityPool public immutable stabilityPool;

    /* ========== CONSTRUCTOR ========== */

    /**
     * @notice Initializes the AMO.
     * @param _ownerAddress Address of the contract owner
     * @param _amoMinterAddress Address of the Ubiquity AMO minter
     * @param _stabilityPoolAddress Address of the Liquity Stability Pool
     */
    constructor(
        address _ownerAddress,
        address _amoMinterAddress,
        address _stabilityPoolAddress
    ) {
        require(_ownerAddress != address(0), "Owner address cannot be zero");
        require(
            _amoMinterAddress != address(0),
            "Amo minter address cannot be zero"
        );
        require(
            _stabilityPoolAddress != address(0),
            "Stability pool address cannot be zero"
        );

        // Set contract owner
        transferOwnership(_ownerAddress);

        // Set the AMO minter and Stability Pool
        amoMinter = UbiquityAmoMinter(_amoMinterAddress);
        stabilityPool = IStabilityPool(_stabilityPoolAddress);
    }

    /* ========== STABILITY POOL ========== */

    /**
     * @notice Deposits collateral into the Stability Pool.
     * @param amount Amount of collateral to deposit
     */
    function stabilityPoolDeposit(uint256 amount) public override onlyOwner {
        require(amount > 0, "Amount must be greater than zero");

        ERC20 collateralToken = amoMinter.collateralToken();
        collateralToken.safeApprove(address(stabilityPool), amount);
        stabilityPool.provideToSP(amount, address(0));

        emit Deposited(amount);
    }

    /**
     * @notice Withdraws collateral from the Stability Pool.
     * @dev Pays out accrued ETH and LQTY gains. `amount == 0` withdraws everything.
     * @param amount Amount of collateral to withdraw
     */
    function stabilityPoolWithdraw(uint256 amount) public override onlyOwner {
        stabilityPool.withdrawFromSP(amount);

        emit Withdrawn(amount);
    }

    /**
     * @notice Harvests accrued ETH and LQTY rewards without withdrawing principal.
     * @dev Requires an active deposit, since the Stability Pool only pays gains
     * to existing depositors.
     */
    function harvestRewards() external override onlyOwner {
        uint256 ethGain = stabilityPool.getDepositorETHGain(address(this));
        uint256 lqtyGain = stabilityPool.getDepositorLQTYGain(address(this));

        // `withdrawFromSP(0)` withdraws nothing but pays out both gains.
        stabilityPool.withdrawFromSP(0);

        emit RewardsHarvested(ethGain, lqtyGain);
    }

    /* ========== RESTRICTED GOVERNANCE FUNCTIONS ========== */

    /**
     * @notice Returns collateral back to the AMO minter.
     * @param collateralAmount Amount to return, or `0` for the full balance
     */
    function returnCollateralToMinter(
        uint256 collateralAmount
    ) public override(IAmo, IStabilityPoolAmo) onlyOwner {
        ERC20 collateralToken = amoMinter.collateralToken();

        if (collateralAmount == 0) {
            collateralAmount = collateralToken.balanceOf(address(this));
        }

        collateralToken.approve(address(amoMinter), collateralAmount);
        amoMinter.receiveCollateralFromAmo(collateralAmount);

        emit CollateralReturnedToMinter(collateralAmount);
    }

    /**
     * @notice Sets the AMO minter address.
     * @param _amoMinterAddress New AMO minter address
     */
    function setAmoMinter(
        address _amoMinterAddress
    ) external override(IAmo, IStabilityPoolAmo) onlyOwner {
        amoMinter = UbiquityAmoMinter(_amoMinterAddress);

        emit AmoMinterSet(_amoMinterAddress);
    }

    /**
     * @notice Recovers ERC20 tokens held by the contract.
     * @param tokenAddress Address of the token to recover
     * @param tokenAmount Amount to recover
     */
    function recoverERC20(
        address tokenAddress,
        uint256 tokenAmount
    ) external override onlyOwner {
        ERC20(tokenAddress).safeTransfer(msg.sender, tokenAmount);

        emit ERC20Recovered(tokenAddress, tokenAmount);
    }

    /**
     * @notice Recovers ETH held by the contract.
     * @param amount Amount of ETH to recover
     */
    function recoverETH(uint256 amount) external override onlyOwner {
        (bool success, ) = msg.sender.call{value: amount}("");
        require(success, "ETH transfer failed");

        emit ETHRecovered(amount);
    }

    /* ========== VIEWS ========== */

    /// @inheritdoc IStabilityPoolAmo
    function getCompoundedDeposit() external view override returns (uint256) {
        return stabilityPool.getCompoundedLUSDDeposit(address(this));
    }

    /// @inheritdoc IStabilityPoolAmo
    function getPendingETHGain() external view override returns (uint256) {
        return stabilityPool.getDepositorETHGain(address(this));
    }

    /// @inheritdoc IStabilityPoolAmo
    function getPendingLQTYGain() external view override returns (uint256) {
        return stabilityPool.getDepositorLQTYGain(address(this));
    }

    /* ========== RECEIVE ========== */

    /// @notice Accepts ETH rewards paid out by the Stability Pool.
    receive() external payable {}
}
