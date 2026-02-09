// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./interfaces/IFactory.sol";
import "./interfaces/IPair.sol";

/// @title 路由：面向用户的加撤流动性、swap，带滑点与 deadline
contract Router {
    using SafeERC20 for IERC20;

    address public immutable factory;

    constructor(address _factory) {
        factory = _factory;
    }

    /// @notice 添加流动性：将 tokenA/tokenB 按比例转入 pair 并铸造 LP 给 to
    /// @param amountADesired 期望投入的 tokenA 数量
    /// @param amountBDesired 期望投入的 tokenB 数量
    /// @param amountAMin / amountBMin 最小接受（滑点保护）
    function addLiquidity(
        address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin,
        address to,
        uint256 deadline
    ) external ensure(deadline) returns (uint256 amountA, uint256 amountB, uint256 liquidity) {
        address pair = IFactory(factory).getPair(tokenA, tokenB);
        require(pair != address(0), "Router: pair not exists");

        (uint256 reserve0, uint256 reserve1,) = IPair(pair).getReserves();
        (address token0,) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        (uint256 reserveA, uint256 reserveB) = tokenA == token0 ? (reserve0, reserve1) : (reserve1, reserve0);

        if (reserveA == 0 && reserveB == 0) {
            (amountA, amountB) = (amountADesired, amountBDesired);
        } else {
            uint256 amountBOptimal = (amountADesired * reserveB) / reserveA;
            if (amountBOptimal <= amountBDesired) {
                require(amountBOptimal >= amountBMin, "Router: amountB < min");
                (amountA, amountB) = (amountADesired, amountBOptimal);
            } else {
                uint256 amountAOptimal = (amountBDesired * reserveA) / reserveB;
                require(amountAOptimal <= amountADesired && amountAOptimal >= amountAMin, "Router: amountA");
                (amountA, amountB) = (amountAOptimal, amountBDesired);
            }
        }

        IERC20(tokenA).safeTransferFrom(msg.sender, pair, amountA);
        IERC20(tokenB).safeTransferFrom(msg.sender, pair, amountB);
        liquidity = IPair(pair).mint(to);
        require(amountA >= amountAMin && amountB >= amountBMin, "Router: slippage");
    }

    /// @notice 移除流动性：将 LP 转给 pair 后销毁，取回 token0/token1 给 to
    function removeLiquidity(
        address tokenA,
        address tokenB,
        uint256 liquidity,
        uint256 amountAMin,
        uint256 amountBMin,
        address to,
        uint256 deadline
    ) external ensure(deadline) returns (uint256 amountA, uint256 amountB) {
        address pair = IFactory(factory).getPair(tokenA, tokenB);
        require(pair != address(0), "Router: pair not exists");

        address lpToken = IPair(pair).liquidityToken();
        IERC20(lpToken).safeTransferFrom(msg.sender, pair, liquidity);
        (uint256 amount0, uint256 amount1) = IPair(pair).burn(to);

        (address token0,) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        (amountA, amountB) = tokenA == token0 ? (amount0, amount1) : (amount1, amount0);
        require(amountA >= amountAMin && amountB >= amountBMin, "Router: slippage");
    }

    /// @notice 精确输入 swap：用 amountIn 的 path[0] 换 path[last]，至少得 amountOutMin
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external ensure(deadline) returns (uint256[] memory amounts) {
        amounts = getAmountsOut(amountIn, path);
        require(amounts[amounts.length - 1] >= amountOutMin, "Router: slippage");

        IERC20(path[0]).safeTransferFrom(msg.sender, _pairFor(path[0], path[1]), amountIn);
        _swap(amounts, path, to);
    }

    /// @dev 多跳 swap 执行：中间 hop 的 output 转给下一对 pair，最后一 hop 转给 to
    function _swap(uint256[] memory amounts, address[] memory path, address to) internal {
        for (uint256 i = 0; i < path.length - 1; i++) {
            (address input, address output) = (path[i], path[i + 1]);
            address pair = _pairFor(input, output);
            address receiver = i == path.length - 2 ? to : _pairFor(path[i + 1], path[i + 2]);
            (uint256 amount0Out, uint256 amount1Out) = input < output
                ? (uint256(0), amounts[i + 1])
                : (amounts[i + 1], uint256(0));
            IPair(pair).swap(amount0Out, amount1Out, receiver, "");
        }
    }

    /// @dev 只读：根据 path 计算各段输出
    function getAmountsOut(uint256 amountIn, address[] memory path) public view returns (uint256[] memory amounts) {
        require(path.length >= 2, "Router: path");
        amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        for (uint256 i = 0; i < path.length - 1; i++) {
            address pair = _pairFor(path[i], path[i + 1]);
            if (pair == address(0)) revert("Router: no pair");
            amounts[i + 1] = IPair(pair).getAmountOut(amounts[i], path[i]);
        }
    }

    function _pairFor(address tokenA, address tokenB) internal view returns (address) {
        return IFactory(factory).getPair(tokenA, tokenB);
    }

    modifier ensure(uint256 deadline) {
        require(block.timestamp <= deadline, "Router: expired");
        _;
    }
}
