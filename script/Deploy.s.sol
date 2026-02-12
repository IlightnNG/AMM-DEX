// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Script} from "forge-std/Script.sol";
import "forge-std/console.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {MockERC20} from "../src/MockERC20.sol";

/// @title 部署脚本：Factory -> Router -> 测试代币 -> createPair
/// @notice Sepolia: 设置 PRIVATE_KEY 与 RPC，仅向 deployer 铸币；本地 Anvil 可设 USE_ANVIL_FAUCET=1 向默认账户铸币
contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0));
        address deployer = vm.addr(deployerPrivateKey); // 显式用私钥推导部署者，避免 msg.sender 在脚本中与广播账户不一致
        vm.startBroadcast(deployerPrivateKey);

        Factory factory = new Factory();
        Router router = new Router(address(factory));

        // 测试网/本地演示：多代币 + 多交易对
        MockERC20 tokenA = new MockERC20("Token A", "TKA", 18);
        MockERC20 tokenB = new MockERC20("Token B", "TKB", 18);
        MockERC20 weth = new MockERC20("Wrapped Ether", "WETH", 18);
        MockERC20 usdc = new MockERC20("USD Coin", "USDC", 6);

        uint256 amount18 = 1000 ether;
        uint256 amount6 = 1000 * 10 ** 6;
        tokenA.mint(deployer, amount18);
        tokenB.mint(deployer, amount18);
        weth.mint(deployer, amount18);
        usdc.mint(deployer, amount6);

        // 可选：向指定地址额外铸币（便于前端用另一钱包测试）。环境变量 MINT_TO=0x...
        address mintTo = vm.envOr("MINT_TO", address(0));
        if (mintTo != address(0)) {
            tokenA.mint(mintTo, amount18);
            tokenB.mint(mintTo, amount18);
            weth.mint(mintTo, amount18);
            usdc.mint(mintTo, amount6);
        }

        // 仅本地 Anvil 时可选：向默认账户铸币便于测试（USE_ANVIL_FAUCET=1）
        if (vm.envOr("USE_ANVIL_FAUCET", uint256(0)) == 1) {
            address anvilDefault = 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
            tokenA.mint(anvilDefault, amount18);
            tokenB.mint(anvilDefault, amount18);
            weth.mint(anvilDefault, amount18);
            usdc.mint(anvilDefault, amount6);
        }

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
