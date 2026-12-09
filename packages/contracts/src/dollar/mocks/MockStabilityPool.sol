// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/**
 * @title MockStabilityPool
 * @notice Test double for the Liquity V1 Stability Pool.
 * @dev Tracks deposits and pays ETH/LQTY gains on deposit/withdraw, mirroring
 * the behavior the AMO relies on. Gains are injected with `setGains`.
 */
contract MockStabilityPool {
    using SafeERC20 for ERC20;

    ERC20 public immutable lusd;
    ERC20 public immutable lqty;

    mapping(address => uint256) public deposits;
    mapping(address => uint256) public ethGains;
    mapping(address => uint256) public lqtyGains;

    constructor(address _lusd, address _lqty) {
        lusd = ERC20(_lusd);
        lqty = ERC20(_lqty);
    }

    function provideToSP(uint256 amount, address) external {
        require(amount > 0, "Amount must be greater than zero");

        lusd.safeTransferFrom(msg.sender, address(this), amount);
        deposits[msg.sender] += amount;

        _payGains(msg.sender);
    }

    function withdrawFromSP(uint256 amount) external {
        require(deposits[msg.sender] > 0, "No deposit");

        uint256 toWithdraw = amount == 0
            ? 0
            : (amount < deposits[msg.sender] ? amount : deposits[msg.sender]);

        deposits[msg.sender] -= toWithdraw;
        if (toWithdraw > 0) {
            lusd.safeTransfer(msg.sender, toWithdraw);
        }

        _payGains(msg.sender);
    }

    function setGains(address who, uint256 ethGain, uint256 lqtyGain) external {
        ethGains[who] = ethGain;
        lqtyGains[who] = lqtyGain;
    }

    function getCompoundedLUSDDeposit(
        address who
    ) external view returns (uint256) {
        return deposits[who];
    }

    function getDepositorETHGain(address who) external view returns (uint256) {
        return ethGains[who];
    }

    function getDepositorLQTYGain(address who) external view returns (uint256) {
        return lqtyGains[who];
    }

    function _payGains(address who) internal {
        uint256 ethGain = ethGains[who];
        if (ethGain > 0) {
            ethGains[who] = 0;
            (bool success, ) = who.call{value: ethGain}("");
            require(success, "ETH transfer failed");
        }

        uint256 lqtyGain = lqtyGains[who];
        if (lqtyGain > 0) {
            lqtyGains[who] = 0;
            lqty.safeTransfer(who, lqtyGain);
        }
    }

    receive() external payable {}
}
