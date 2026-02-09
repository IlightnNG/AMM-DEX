// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Script} from "forge-std/Script.sol";
import "forge-std/console.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {MockERC20} from "../src/MockERC20.sol";

/// @title 部署脚本：Factory -> Router -> 测试代币 -> createPair
contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0));
        vm.startBroadcast(deployerPrivateKey);

        Factory factory = new Factory();
        Router router = new Router(address(factory));

        // 测试网/本地演示：多代币 + 多交易对，便于前端展示「多 pair / 多跳」
        MockERC20 tokenA = new MockERC20("Token A", "TKA", 18);
        MockERC20 tokenB = new MockERC20("Token B", "TKB", 18);
        MockERC20 weth = new MockERC20("Wrapped Ether", "WETH", 18);
        MockERC20 usdc = new MockERC20("USD Coin", "USDC", 6);

        address anvilDefault = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
        uint256 amount18 = 1000 ether;
        uint256 amount6 = 1000 * 10**6;
        tokenA.mint(msg.sender, amount18);
        tokenB.mint(msg.sender, amount18);
        weth.mint(msg.sender, amount18);
        usdc.mint(msg.sender, amount6);
        tokenA.mint(anvilDefault, amount18);
        tokenB.mint(anvilDefault, amount18);
        weth.mint(anvilDefault, amount18);
        usdc.mint(anvilDefault, amount6);

        factory.createPair(address(tokenA), address(tokenB));
        factory.createPair(address(weth), address(usdc));
        factory.createPair(address(tokenA), address(weth));

        vm.stopBroadcast();

        console.log("Factory", address(factory));
        console.log("Router", address(router));
        console.log("TokenA", address(tokenA));
        console.log("TokenB", address(tokenB));
        console.log("WETH", address(weth));
        console.log("USDC", address(usdc));
    }
}
