// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import "forge-std/Test.sol";
import {StabilityPoolAmo} from "../../src/dollar/amo/StabilityPoolAmo.sol";
import {MockStabilityPool} from "../../src/dollar/mocks/MockStabilityPool.sol";
import {MockERC20} from "../../src/dollar/mocks/MockERC20.sol";
import {UbiquityAmoMinter} from "../../src/dollar/core/UbiquityAmoMinter.sol";

contract StabilityPoolAmoTest is Test {
    StabilityPoolAmo amo;
    MockStabilityPool stabilityPool;
    MockERC20 lusd;
    MockERC20 lqty;
    UbiquityAmoMinter amoMinter;

    address owner = address(this);
    address nonOwner = address(0xBEEF);

    function setUp() public {
        lusd = new MockERC20("LUSD", "LUSD", 18);
        lqty = new MockERC20("LQTY", "LQTY", 18);
        stabilityPool = new MockStabilityPool(address(lusd), address(lqty));
        amoMinter = new UbiquityAmoMinter(
            owner,
            address(lusd),
            0,
            address(0x1234)
        );
        amo = new StabilityPoolAmo(
            owner,
            address(amoMinter),
            address(stabilityPool)
        );
    }

    receive() external payable {}

    /* ========== SETUP ========== */

    function testSetup() public {
        assertEq(amo.owner(), owner);
        assertEq(address(amo.amoMinter()), address(amoMinter));
        assertEq(address(amo.stabilityPool()), address(stabilityPool));
    }

    function testConstructorRevertsOnZeroOwner() public {
        vm.expectRevert("Owner address cannot be zero");
        new StabilityPoolAmo(
            address(0),
            address(amoMinter),
            address(stabilityPool)
        );
    }

    function testConstructorRevertsOnZeroAmoMinter() public {
        vm.expectRevert("Amo minter address cannot be zero");
        new StabilityPoolAmo(owner, address(0), address(stabilityPool));
    }

    function testConstructorRevertsOnZeroStabilityPool() public {
        vm.expectRevert("Stability pool address cannot be zero");
        new StabilityPoolAmo(owner, address(amoMinter), address(0));
    }

    /* ========== DEPOSIT ========== */

    function testDeposit() public {
        uint256 amount = 1000e18;
        lusd.mint(address(amo), amount);

        amo.stabilityPoolDeposit(amount);

        assertEq(stabilityPool.deposits(address(amo)), amount);
        assertEq(lusd.balanceOf(address(amo)), 0);
        assertEq(lusd.balanceOf(address(stabilityPool)), amount);
    }

    function testDepositRevertsOnZeroAmount() public {
        vm.expectRevert("Amount must be greater than zero");
        amo.stabilityPoolDeposit(0);
    }

    function testDepositRevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.stabilityPoolDeposit(1e18);
    }

    /* ========== WITHDRAW ========== */

    function testWithdrawPartial() public {
        uint256 amount = 1000e18;
        lusd.mint(address(amo), amount);
        amo.stabilityPoolDeposit(amount);

        amo.stabilityPoolWithdraw(400e18);

        assertEq(stabilityPool.deposits(address(amo)), 600e18);
        assertEq(lusd.balanceOf(address(amo)), 400e18);
    }

    function testWithdrawAllWithZero() public {
        uint256 amount = 1000e18;
        lusd.mint(address(amo), amount);
        amo.stabilityPoolDeposit(amount);

        amo.stabilityPoolWithdraw(0);

        // Mock mirrors Liquity: `0` withdraws nothing from the deposit.
        assertEq(stabilityPool.deposits(address(amo)), amount);
    }

    function testWithdrawRevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.stabilityPoolWithdraw(1e18);
    }

    /* ========== HARVEST ========== */

    function testHarvestRewards() public {
        uint256 amount = 1000e18;
        lusd.mint(address(amo), amount);
        amo.stabilityPoolDeposit(amount);

        // Inject gains the way Liquity would after liquidations.
        vm.deal(address(stabilityPool), 1 ether);
        lqty.mint(address(stabilityPool), 50e18);
        stabilityPool.setGains(address(amo), 1 ether, 50e18);

        amo.harvestRewards();

        assertEq(address(amo).balance, 1 ether);
        assertEq(lqty.balanceOf(address(amo)), 50e18);
        // Principal untouched.
        assertEq(stabilityPool.deposits(address(amo)), amount);
    }

    function testHarvestRevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.harvestRewards();
    }

    /* ========== VIEWS ========== */

    function testViews() public {
        uint256 amount = 1000e18;
        lusd.mint(address(amo), amount);
        amo.stabilityPoolDeposit(amount);

        vm.deal(address(stabilityPool), 2 ether);
        lqty.mint(address(stabilityPool), 10e18);
        stabilityPool.setGains(address(amo), 2 ether, 10e18);

        assertEq(amo.getCompoundedDeposit(), amount);
        assertEq(amo.getPendingETHGain(), 2 ether);
        assertEq(amo.getPendingLQTYGain(), 10e18);
    }

    /* ========== GOVERNANCE / RECOVERY ========== */

    function testSetAmoMinter() public {
        address newMinter = address(0x5555);
        amo.setAmoMinter(newMinter);
        assertEq(address(amo.amoMinter()), newMinter);
    }

    function testSetAmoMinterRevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.setAmoMinter(address(0x5555));
    }

    function testRecoverERC20() public {
        lqty.mint(address(amo), 25e18);
        amo.recoverERC20(address(lqty), 25e18);
        assertEq(lqty.balanceOf(owner), 25e18);
        assertEq(lqty.balanceOf(address(amo)), 0);
    }

    function testRecoverERC20RevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.recoverERC20(address(lqty), 1e18);
    }

    function testRecoverETH() public {
        vm.deal(address(amo), 1 ether);
        uint256 balanceBefore = owner.balance;

        amo.recoverETH(1 ether);

        assertEq(owner.balance, balanceBefore + 1 ether);
    }

    function testRecoverETHRevertsIfNotOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("Ownable: caller is not the owner");
        amo.recoverETH(1 ether);
    }
}
