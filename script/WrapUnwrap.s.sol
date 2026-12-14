// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {WETH} from "../src/WETH.sol";

// Forge cheatcodes ka minimal interface (forge-std ke baghair).
interface Vm {
    function startBroadcast() external;
    function stopBroadcast() external;
    function envAddress(string calldata name) external view returns (address);
}

/// @notice Assignment ka demo ek hi script mein: pehle 0.01 ETH wrap karo
///         (0.01 WETH mint), phir us ka hissa 0.004 WETH unwrap karo
///         (0.004 ETH wapas). Aakhir mein wallet mein 0.006 WETH baaki
///         rehna chahiye — yehi partial unwrap ka saboot hai.
///
///         Chalane se pehle .env mein WETH_ADDRESS set karo (deploy ke baad
///         jo address mila tha), phir:
///         forge script script/WrapUnwrap.s.sol --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
contract WrapUnwrap {
    Vm constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    uint256 public constant WRAP_AMOUNT = 0.01 ether;
    uint256 public constant UNWRAP_AMOUNT = 0.004 ether;

    function run() public returns (uint256 wrapped, uint256 unwrapped, uint256 remaining) {
        WETH weth = WETH(payable(vm.envAddress("WETH_ADDRESS")));

        vm.startBroadcast();
        weth.deposit{value: WRAP_AMOUNT}();
        weth.withdraw(UNWRAP_AMOUNT);
        vm.stopBroadcast();

        return (WRAP_AMOUNT, UNWRAP_AMOUNT, WRAP_AMOUNT - UNWRAP_AMOUNT);
    }
}
