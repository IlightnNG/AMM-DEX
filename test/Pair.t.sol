// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {IPair} from "../src/interfaces/IPair.sol";

/// @title Pair + Router 测试：加撤流动性、swap、getAmountOut
contract PairTest is Test {
    Factory factory;
    Router router;
    MockERC20 tokenA;
    MockERC20 tokenB;
    address pair;
    address user = address(1);

    function setUp() public {
        factory = new Factory();
        router = new Router(address(factory));
        tokenA = new MockERC20("Token A", "TKA", 18);
        tokenB = new MockERC20("Token B", "TKB", 18);

        tokenA.mint(user, 1000 ether);
        tokenB.mint(user, 1000 ether);

        pair = factory.createPair(address(tokenA), address(tokenB));
    }

    function test_AddLiquidity_FirstTime() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);

        (uint256 amountA, uint256 amountB, uint256 liquidity) = router.addLiquidity(
            address(tokenA),
            address(tokenB),
            100 ether,
            200 ether,
            0,
            0,
            user,
            block.timestamp + 1
        );
        assertGt(liquidity, 0);
        assertEq(amountA, 100 ether, "amountA");
        assertEq(amountB, 200 ether, "amountB");

        (uint112 r0, uint112 r1,) = IPair(pair).getReserves();
        // token0 = 地址较小者，本测试中为 tokenB；故 reserve0=200, reserve1=100
        assertEq(r0, 200 ether);
        assertEq(r1, 100 ether);
        vm.stopPrank();
    }

    function test_SwapExactTokensForTokens() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 1000 ether);
        tokenB.approve(address(router), 1000 ether);
        router.addLiquidity(
            address(tokenA),
            address(tokenB),
            100 ether,
            200 ether,
            0,
            0,
            user,
            block.timestamp + 1
        );

        uint256 outMin = 0;
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenB);

        tokenA.approve(address(router), 10 ether);
        uint256[] memory amounts = router.swapExactTokensForTokens(
            10 ether,
            outMin,
            path,
            user,
            block.timestamp + 1
        );
        assertEq(amounts[0], 10 ether);
        assertGt(amounts[1], 0);
        vm.stopPrank();
    }

    function test_GetAmountOut() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        router.addLiquidity(
            address(tokenA),
            address(tokenB),
            100 ether,
            200 ether,
            0,
            0,
            user,
            block.timestamp + 1
        );

        uint256 out = IPair(pair).getAmountOut(10 ether, address(tokenA));
        assertGt(out, 0);
        // 粗略：10 * 200 / (100 + 10*0.997) ≈ 18.x，扣费后应略小
        assertLt(out, 20 ether);
        vm.stopPrank();
    }

    function test_RemoveLiquidity() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        (, , uint256 liquidity) = router.addLiquidity(
            address(tokenA),
            address(tokenB),
            100 ether,
            200 ether,
            0,
            0,
            user,
            block.timestamp + 1
        );

        address lpToken = IPair(pair).liquidityToken();
        IERC20(lpToken).approve(address(router), liquidity);
        (uint256 amountA, uint256 amountB) = router.removeLiquidity(
            address(tokenA),
            address(tokenB),
            liquidity,
            0,
            0,
            user,
            block.timestamp + 1
        );
        assertGt(amountA, 0);
        assertGt(amountB, 0);
        vm.stopPrank();
    }
}
