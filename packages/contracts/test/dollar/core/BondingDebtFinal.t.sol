// SPDX-License-Identifier: MIT
pragma solidity 0.8.19;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {BondingDebtFinal} from "../../../src/dollar/core/BondingDebtFinal.sol";
import {MockERC20} from "../../../src/dollar/mocks/MockERC20.sol";

contract BondingDebtFinalTest is Test {
    MockERC20 internal token;
    BondingDebtFinal internal debt;
    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address[] internal recipients;
    uint256[] internal amounts;

    event Claimed(address indexed recipient, uint256 amount);

    function setUp() public {
        token = new MockERC20("UBQ", "UBQ", 18);
        recipients.push(alice);
        recipients.push(bob);
        amounts.push(100 ether);
        amounts.push(200 ether);
        debt = new BondingDebtFinal(token, recipients, amounts);
    }

    function testConstructorRecordsFinalSchedule() public {
        assertEq(address(debt.token()), address(token));
        assertEq(debt.totalDebt(), 300 ether);
        assertEq(debt.totalOutstanding(), 300 ether);
        assertEq(debt.claimable(alice), 100 ether);
        assertEq(debt.claimable(bob), 200 ether);
    }

    function testClaimPaysOnlyTheCallerAndEmitsEvent() public {
        token.mint(address(debt), 300 ether);
        vm.expectEmit(true, false, false, true, address(debt));
        emit Claimed(alice, 100 ether);
        vm.prank(alice);
        debt.claim();

        assertEq(token.balanceOf(alice), 100 ether);
        assertEq(token.balanceOf(bob), 0);
        assertEq(debt.claimable(alice), 0);
        assertEq(debt.claimable(bob), 200 ether);
        assertEq(debt.totalOutstanding(), 200 ether);
        assertEq(debt.totalDebt(), 300 ether);

        vm.prank(bob);
        debt.claim();
        assertEq(token.balanceOf(bob), 200 ether);
        assertEq(token.balanceOf(address(debt)), 0);
        assertEq(debt.totalOutstanding(), 0);
    }

    function testCannotClaimTwice() public {
        token.mint(address(debt), 300 ether);
        vm.startPrank(alice);
        debt.claim();
        vm.expectRevert(BondingDebtFinal.NothingToClaim.selector);
        debt.claim();
        vm.stopPrank();
        assertEq(token.balanceOf(alice), 100 ether);
    }

    function testUnknownCallerCannotClaim() public {
        token.mint(address(debt), 300 ether);
        vm.expectRevert(BondingDebtFinal.NothingToClaim.selector);
        debt.claim();
        assertEq(debt.totalOutstanding(), 300 ether);
    }

    function testUnfundedClaimCanBeRetriedAfterFunding() public {
        vm.prank(alice);
        vm.expectRevert("ERC20: transfer amount exceeds balance");
        debt.claim();
        assertEq(debt.claimable(alice), 100 ether);
        assertEq(debt.totalOutstanding(), 300 ether);

        token.mint(address(debt), 300 ether);
        vm.prank(alice);
        debt.claim();
        assertEq(token.balanceOf(alice), 100 ether);
    }

    function testFalseTransferDoesNotConsumeClaim() public {
        token.mint(address(debt), 300 ether);
        vm.mockCall(
            address(token),
            abi.encodeWithSelector(IERC20.transfer.selector, alice, 100 ether),
            abi.encode(false)
        );
        vm.prank(alice);
        vm.expectRevert("SafeERC20: ERC20 operation did not succeed");
        debt.claim();
        assertEq(debt.claimable(alice), 100 ether);
        assertEq(debt.totalOutstanding(), 300 ether);
    }

    function testRejectsInvalidToken() public {
        vm.expectRevert(BondingDebtFinal.InvalidToken.selector);
        new BondingDebtFinal(IERC20(address(0)), recipients, amounts);
        vm.expectRevert(BondingDebtFinal.InvalidToken.selector);
        new BondingDebtFinal(IERC20(alice), recipients, amounts);
    }

    function testRejectsEmptyOrMismatchedSchedule() public {
        vm.expectRevert(BondingDebtFinal.InvalidPayouts.selector);
        new BondingDebtFinal(token, new address[](0), new uint256[](0));
        vm.expectRevert(BondingDebtFinal.InvalidPayouts.selector);
        new BondingDebtFinal(token, recipients, new uint256[](1));
    }

    function testRejectsTotalOverflow() public {
        amounts[0] = type(uint256).max;
        amounts[1] = 1;
        vm.expectRevert(abi.encodeWithSignature("Panic(uint256)", 0x11));
        new BondingDebtFinal(token, recipients, amounts);
    }

    function testRejectsZeroRecipient() public {
        recipients[0] = address(0);
        vm.expectRevert(
            abi.encodeWithSelector(
                BondingDebtFinal.InvalidRecipient.selector,
                address(0)
            )
        );
        new BondingDebtFinal(token, recipients, amounts);
    }

    function testRejectsZeroAmount() public {
        amounts[0] = 0;
        vm.expectRevert(
            abi.encodeWithSelector(
                BondingDebtFinal.InvalidAmount.selector,
                alice
            )
        );
        new BondingDebtFinal(token, recipients, amounts);
    }

    function testRejectsDuplicateRecipient() public {
        recipients[1] = alice;
        vm.expectRevert(
            abi.encodeWithSelector(
                BondingDebtFinal.DuplicateRecipient.selector,
                alice
            )
        );
        new BondingDebtFinal(token, recipients, amounts);
    }

    function testFuzzClaimsPreserveExactAmounts(
        uint256 first,
        uint256 second
    ) public {
        first = bound(first, 1, type(uint128).max);
        second = bound(second, 1, type(uint128).max);
        amounts[0] = first;
        amounts[1] = second;
        debt = new BondingDebtFinal(token, recipients, amounts);
        token.mint(address(debt), first + second);

        vm.prank(alice);
        debt.claim();
        vm.prank(bob);
        debt.claim();

        assertEq(token.balanceOf(alice), first);
        assertEq(token.balanceOf(bob), second);
        assertEq(debt.totalOutstanding(), 0);
        assertEq(debt.totalDebt(), first + second);
    }
}
