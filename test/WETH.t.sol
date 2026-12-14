// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {WETH} from "../src/WETH.sol";

// Forge cheatcodes ka minimal interface, taake project ko koi external
// dependency (forge-std) na chahiye aur `forge test` seedha chal jaye.
interface Vm {
    function deal(address account, uint256 newBalance) external;
    function prank(address msgSender) external;
    function startPrank(address msgSender) external;
    function stopPrank() external;
    function expectRevert(bytes4 revertData) external;
}

/// Reentrancy ki koshish karne wala attacker: ETH milte hi dobara
/// withdraw() call karta hai taake ek hi WETH par do dafa ETH le sakay.
contract ReentrantAttacker {
    WETH public weth;
    bool public attacked;

    constructor(WETH _weth) {
        weth = _weth;
    }

    function attack() external payable {
        weth.deposit{value: msg.value}();
        weth.withdraw(msg.value);
    }

    receive() external payable {
        if (!attacked) {
            attacked = true;
            // Dobara unwrap ki koshish — balance pehle hi burn ho chuka
            // hai, is liye ye revert hona chahiye.
            try weth.withdraw(msg.value) {} catch {}
        }
    }
}

contract WETHTest {
    Vm constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    WETH weth;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        weth = new WETH();
        vm.deal(alice, 5 ether);
        vm.deal(bob, 5 ether);
    }

    /// Assignment ka pehla hissa: 1 ETH deposit = 1 WETH mint.
    function testDepositMintsOneToOne() public {
        vm.prank(alice);
        weth.deposit{value: 2 ether}();

        require(weth.balanceOf(alice) == 2 ether, "2 ETH par 2 WETH milna chahiye");
        require(weth.totalSupply() == 2 ether, "totalSupply 2 honi chahiye");
        require(address(weth).balance == 2 ether, "contract mein 2 ETH lock hona chahiye");
        require(alice.balance == 3 ether, "alice ke paas 3 ETH rehna chahiye");
    }

    /// Assignment ka dusra hissa: balance ka hissa unwrap karo —
    /// 2 WETH mein se 0.5 burn, 0.5 ETH wapas, 1.5 WETH baaki.
    function testPartialUnwrap() public {
        vm.startPrank(alice);
        weth.deposit{value: 2 ether}();
        weth.withdraw(0.5 ether);
        vm.stopPrank();

        require(weth.balanceOf(alice) == 1.5 ether, "1.5 WETH baaki rehna chahiye");
        require(alice.balance == 3.5 ether, "0.5 ETH wapas milna chahiye");
        require(weth.totalSupply() == 1.5 ether, "supply 1.5 rehni chahiye");
        require(address(weth).balance == 1.5 ether, "lock ETH bhi 1.5 rehna chahiye");
    }

    /// Poora balance ek saath unwrap karna bhi mumkin hai.
    function testFullUnwrap() public {
        vm.startPrank(alice);
        weth.deposit{value: 2 ether}();
        weth.withdraw(2 ether);
        vm.stopPrank();

        require(weth.balanceOf(alice) == 0, "WETH zero hona chahiye");
        require(alice.balance == 5 ether, "saara ETH wapas milna chahiye");
        require(weth.totalSupply() == 0, "supply zero honi chahiye");
        require(address(weth).balance == 0, "contract khaali hona chahiye");
    }

    /// Seedha ETH bhejna (receive) bhi wrap kar deta hai.
    function testDirectEthTransferWraps() public {
        vm.prank(alice);
        (bool success,) = address(weth).call{value: 1 ether}("");

        require(success, "ETH transfer kamyab hona chahiye");
        require(weth.balanceOf(alice) == 1 ether, "1 WETH mint hona chahiye");
    }

    /// WETH asal ERC-20 hai: transfer, approve aur transferFrom chalte hain.
    /// Yehi wo cheez hai jo native ETH nahi kar sakta tha.
    function testErc20TransferApproveTransferFrom() public {
        vm.startPrank(alice);
        weth.deposit{value: 3 ether}();
        weth.transfer(bob, 1 ether);
        weth.approve(bob, 0.75 ether);
        vm.stopPrank();

        vm.prank(bob);
        weth.transferFrom(alice, bob, 0.75 ether);

        require(weth.balanceOf(alice) == 1.25 ether, "alice ke paas 1.25 WETH");
        require(weth.balanceOf(bob) == 1.75 ether, "bob ke paas 1.75 WETH");
        require(weth.allowance(alice, bob) == 0, "allowance khatam ho jani chahiye");
    }

    /// Do users ek saath: har WETH ke peeche lock ETH maujood hai.
    function testMultipleUsersBackingInvariant() public {
        vm.prank(alice);
        weth.deposit{value: 2 ether}();
        vm.prank(bob);
        weth.deposit{value: 1 ether}();

        vm.prank(alice);
        weth.withdraw(0.25 ether);

        require(weth.totalSupply() == 2.75 ether, "supply 2.75 honi chahiye");
        require(
            address(weth).balance == weth.totalSupply(),
            "lock ETH hamesha totalSupply ke barabar"
        );
        require(
            weth.balanceOf(alice) + weth.balanceOf(bob) == weth.totalSupply(),
            "sab ke balances ka majmua supply ke barabar"
        );
    }

    /// Balance se zyada unwrap nahi ho sakta.
    function testWithdrawMoreThanBalanceReverts() public {
        vm.startPrank(alice);
        weth.deposit{value: 1 ether}();
        vm.expectRevert(WETH.InsufficientBalance.selector);
        weth.withdraw(2 ether);
        vm.stopPrank();
    }

    /// Zero deposit aur zero withdraw dono revert hotay hain.
    function testZeroAmountsRevert() public {
        vm.startPrank(alice);
        vm.expectRevert(WETH.ZeroAmount.selector);
        weth.deposit{value: 0}();

        vm.expectRevert(WETH.ZeroAmount.selector);
        weth.withdraw(0);
        vm.stopPrank();
    }

    /// Reentrancy: attacker ek WETH par do dafa ETH nahi le sakta,
    /// kyunke withdraw pehle burn karta hai, phir ETH bhejta hai.
    function testReentrancyCannotDoubleWithdraw() public {
        ReentrantAttacker attacker = new ReentrantAttacker(weth);
        vm.deal(address(this), 1 ether);

        attacker.attack{value: 1 ether}();

        require(attacker.attacked(), "attacker ne dobara koshish ki thi");
        require(address(attacker).balance == 1 ether, "sirf 1 ETH wapas milna chahiye");
        require(weth.balanceOf(address(attacker)) == 0, "attacker ka WETH zero");
        require(weth.totalSupply() == 0, "supply zero rehni chahiye");
        require(address(weth).balance == 0, "contract se extra ETH nahi gaya");
    }

    receive() external payable {}
}
