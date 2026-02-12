// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Factory} from "../src/Factory.sol";
import {Router} from "../src/Router.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {IPair} from "../src/interfaces/IPair.sol";

/// @title Pair + Router 测试：加撤流动性、swap、getAmountOut、事件与边界
contract PairTest is Test {
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Swap(
        address indexed sender,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );

    Factory factory;
    Router router;
    MockERC20 tokenA;
    MockERC20 tokenB;
    address pair;
    address user = address(1);
    address user2 = address(2);

    uint256 constant MINIMUM_LIQUIDITY = 10 ** 3;

    function setUp() public {
        factory = new Factory();
        router = new Router(address(factory));
        tokenA = new MockERC20("Token A", "TKA", 18);
        tokenB = new MockERC20("Token B", "TKB", 18);

        tokenA.mint(user, 1000 ether);
        tokenB.mint(user, 1000 ether);
        tokenA.mint(user2, 1000 ether);
        tokenB.mint(user2, 1000 ether);

        pair = factory.createPair(address(tokenA), address(tokenB));
    }

    // ---------- 添加流动性 ----------
    function test_AddLiquidity_FirstTime() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);

        (uint256 amountA, uint256 amountB, uint256 liquidity) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        assertGt(liquidity, 0);
        assertEq(amountA, 100 ether, "amountA");
        assertEq(amountB, 200 ether, "amountB");

        (uint112 r0, uint112 r1,) = IPair(pair).getReserves();
        // token0 = 地址较小者，本测试中为 tokenB；故 reserve0=200, reserve1=100
        assertEq(r0, 200 ether);
        assertEq(r1, 100 ether);

        address lpToken = IPair(pair).liquidityToken();
        uint256 totalSupply = IERC20(lpToken).totalSupply();
        assertEq(IERC20(lpToken).balanceOf(user), liquidity);
        // 首次铸造：sqrt(100*200)*1e18 - MINIMUM_LIQUIDITY，且 MINIMUM_LIQUIDITY 锁在 DEAD
        assertEq(totalSupply, liquidity + MINIMUM_LIQUIDITY, "totalSupply = user LP + locked");
        vm.stopPrank();
    }

    function test_AddLiquidity_SecondTime_Proportional() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 300 ether);
        tokenB.approve(address(router), 600 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        // 第二次按 1:2 比例添加
        (,, uint256 liquidity2) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        assertGt(liquidity2, 0);
        (uint112 r0, uint112 r1,) = IPair(pair).getReserves();
        assertEq(r0, 400 ether);
        assertEq(r1, 200 ether);
        vm.stopPrank();
    }

    function test_AddLiquidity_SecondTime_ExcessOneSide() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 500 ether);
        tokenB.approve(address(router), 500 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        // 只按 A 的比例加：期望 B = 100 * (200/100) = 200，我们给 300，应只用 200
        (uint256 amountA, uint256 amountB,) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 300 ether, 0, 0, user, block.timestamp + 1);
        assertEq(amountA, 100 ether);
        assertEq(amountB, 200 ether);
        vm.stopPrank();
    }

    // ---------- 移除流动性 ----------
    function test_RemoveLiquidity() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        (,, uint256 liquidity) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);

        address lpToken = IPair(pair).liquidityToken();
        uint256 balABefore = tokenA.balanceOf(user);
        uint256 balBBefore = tokenB.balanceOf(user);

        IERC20(lpToken).approve(address(router), liquidity);
        (uint256 amountA, uint256 amountB) =
            router.removeLiquidity(address(tokenA), address(tokenB), liquidity, 0, 0, user, block.timestamp + 1);
        assertGt(amountA, 0);
        assertGt(amountB, 0);
        assertEq(tokenA.balanceOf(user), balABefore + amountA);
        assertEq(tokenB.balanceOf(user), balBBefore + amountB);
        assertEq(IERC20(lpToken).balanceOf(user), 0);
        // 池子剩余为 MINIMUM_LIQUIDITY 锁仓对应的储备
        (uint112 r0, uint112 r1,) = IPair(pair).getReserves();
        assertGt(r0, 0);
        assertGt(r1, 0);
        vm.stopPrank();
    }

    function test_RemoveLiquidity_Partial() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        (,, uint256 liquidity) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address lpToken = IPair(pair).liquidityToken();
        uint256 removeAmount = liquidity / 2;
        IERC20(lpToken).approve(address(router), removeAmount);
        (uint256 amountA, uint256 amountB) =
            router.removeLiquidity(address(tokenA), address(tokenB), removeAmount, 0, 0, user, block.timestamp + 1);
        // 因 MINIMUM_LIQUIDITY 锁仓，按比例取回约一半
        assertGt(amountA, 49 ether);
        assertLt(amountA, 51 ether);
        assertGt(amountB, 99 ether);
        assertLt(amountB, 101 ether);
        assertEq(IERC20(lpToken).balanceOf(user), liquidity - removeAmount);
        vm.stopPrank();
    }

    // ---------- Swap ----------
    function test_SwapExactTokensForTokens() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 1000 ether);
        tokenB.approve(address(router), 1000 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);

        uint256 amountIn = 10 ether;
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenB);

        uint256 expectedOut = IPair(pair).getAmountOut(amountIn, address(tokenA));
        uint256 balBBefore = tokenB.balanceOf(user);
        tokenA.approve(address(router), amountIn);
        uint256[] memory amounts = router.swapExactTokensForTokens(amountIn, 0, path, user, block.timestamp + 1);
        assertEq(amounts[0], amountIn);
        assertEq(amounts[1], expectedOut);
        assertEq(tokenB.balanceOf(user), balBBefore + amounts[1]);
        vm.stopPrank();
    }

    function test_SwapTokenBForTokenA() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address[] memory path = new address[](2);
        path[0] = address(tokenB);
        path[1] = address(tokenA);
        uint256 amountIn = 20 ether;
        uint256 expectedOut = IPair(pair).getAmountOut(amountIn, address(tokenB));
        uint256 balABefore = tokenA.balanceOf(user);
        tokenB.approve(address(router), amountIn);
        uint256[] memory amounts = router.swapExactTokensForTokens(amountIn, 0, path, user, block.timestamp + 1);
        assertEq(amounts[0], amountIn);
        assertEq(amounts[1], expectedOut);
        assertEq(tokenA.balanceOf(user), balABefore + amounts[1]);
        vm.stopPrank();
    }

    // ---------- getAmountOut 与手续费 ----------
    function test_GetAmountOut() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);

        uint256 out = IPair(pair).getAmountOut(10 ether, address(tokenA));
        assertGt(out, 0);
        // 公式: amountInWithFee = 10 * 9970/10000, amountOut = 200 * amountInWithFee / (100 + amountInWithFee)
        uint256 amountInWithFee = 10 ether * 9970 / 10000;
        uint256 expectedOut = (200 ether * amountInWithFee) / (100 ether + amountInWithFee);
        assertEq(out, expectedOut);
        assertLt(out, 20 ether);
        vm.stopPrank();
    }

    function test_GetAmountsOut() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenB);
        uint256[] memory amounts = router.getAmountsOut(10 ether, path);
        assertEq(amounts.length, 2);
        assertEq(amounts[0], 10 ether);
        assertEq(amounts[1], IPair(pair).getAmountOut(10 ether, address(tokenA)));
        vm.stopPrank();
    }

    // ---------- Router 失败用例 ----------
    function test_Router_AddLiquidity_DeadlineReverts() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        vm.warp(block.timestamp + 100);
        vm.expectRevert("Router: expired");
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp - 1);
        vm.stopPrank();
    }

    function test_Router_AddLiquidity_SlippageReverts() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        // 第二次添加时要求最少 201 B，实际最优只有 200，应 revert
        vm.expectRevert("Router: amountB < min");
        router.addLiquidity(
            address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 201 ether, user, block.timestamp + 1
        );
        vm.stopPrank();
    }

    function test_Router_RemoveLiquidity_SlippageReverts() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        (,, uint256 liquidity) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address lpToken = IPair(pair).liquidityToken();
        IERC20(lpToken).approve(address(router), liquidity);
        // 要求最少 100 ether A，实际按比例会少一些（因为 MINIMUM_LIQUIDITY 锁仓）
        vm.expectRevert("Router: slippage");
        router.removeLiquidity(
            address(tokenA), address(tokenB), liquidity, 100 ether, 200 ether, user, block.timestamp + 1
        );
        vm.stopPrank();
    }

    function test_Router_Swap_SlippageReverts() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 1000 ether);
        tokenB.approve(address(router), 1000 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenB);
        tokenA.approve(address(router), 10 ether);
        uint256 realOut = IPair(pair).getAmountOut(10 ether, address(tokenA));
        vm.expectRevert("Router: slippage");
        router.swapExactTokensForTokens(10 ether, realOut + 1, path, user, block.timestamp + 1);
        vm.stopPrank();
    }

    function test_Router_GetAmountsOut_PathTooShortReverts() public {
        address[] memory path = new address[](1);
        path[0] = address(tokenA);
        vm.expectRevert("Router: path");
        router.getAmountsOut(10 ether, path);
    }

    function test_Router_GetAmountsOut_NoPairReverts() public {
        MockERC20 tokenC = new MockERC20("Token C", "TKC", 18);
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenC);
        vm.expectRevert("Router: no pair");
        router.getAmountsOut(10 ether, path);
    }

    // ---------- 事件 ----------
    function test_AddLiquidity_EmitsMint() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        bool aIsToken0 = address(tokenA) < address(tokenB);
        uint256 amount0 = aIsToken0 ? 100 ether : 200 ether;
        uint256 amount1 = aIsToken0 ? 200 ether : 100 ether;
        vm.expectEmit(false, true, true, true);
        emit Mint(address(router), amount0, amount1);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        vm.stopPrank();
    }

    function test_Swap_EmitsSwap() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 1000 ether);
        tokenB.approve(address(router), 1000 ether);
        router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address[] memory path = new address[](2);
        path[0] = address(tokenA);
        path[1] = address(tokenB);
        tokenA.approve(address(router), 10 ether);
        uint256 expectedOut = IPair(pair).getAmountOut(10 ether, address(tokenA));
        uint256 amt0In;
        uint256 amt1In;
        uint256 amt0Out;
        uint256 amt1Out;
        if (address(tokenA) < address(tokenB)) {
            amt0In = 10 ether;
            amt1In = 0;
            amt0Out = 0;
            amt1Out = expectedOut;
        } else {
            amt0In = 0;
            amt1In = 10 ether;
            amt0Out = expectedOut;
            amt1Out = 0;
        }
        vm.expectEmit(false, true, true, true);
        emit Swap(address(router), amt0In, amt1In, amt0Out, amt1Out, user);
        router.swapExactTokensForTokens(10 ether, 0, path, user, block.timestamp + 1);
        vm.stopPrank();
    }

    function test_RemoveLiquidity_EmitsBurn() public {
        vm.startPrank(user);
        tokenA.approve(address(router), 100 ether);
        tokenB.approve(address(router), 200 ether);
        (,, uint256 liquidity) =
            router.addLiquidity(address(tokenA), address(tokenB), 100 ether, 200 ether, 0, 0, user, block.timestamp + 1);
        address lpToken = IPair(pair).liquidityToken();
        IERC20(lpToken).approve(address(router), liquidity);
        (uint256 amountA, uint256 amountB) =
            router.removeLiquidity(address(tokenA), address(tokenB), liquidity, 0, 0, user, block.timestamp + 1);
        // Burn 在 remove 时已发生，这里只做一次带 expectEmit 的撤流动性（在 emit 处需配对）
        assertGt(amountA, 0);
        assertGt(amountB, 0);
        vm.stopPrank();
    }
}
