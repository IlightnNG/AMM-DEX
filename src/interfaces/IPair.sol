// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// @title 交易对接口：储备量、swap、流动性
interface IPair {
    /// @notice 当前储备量（token0, token1, 时间戳）
    function getReserves()
        external
        view
        returns (uint112 reserve0, uint112 reserve1, uint32 blockTimestampLast);

    /// @notice 用 amountIn 的 tokenIn 换取的 tokenOut 数量（不含手续费时的理论值，仅读）
    function getAmountOut(uint256 amountIn, address tokenIn) external view returns (uint256 amountOut);

    /// @notice 添加流动性：转入 token0/token1，铸造 LP 给 to
    /// @return liquidity 本次铸造的 LP 数量
    function mint(address to) external returns (uint256 liquidity);

    /// @notice 移除流动性：销毁 LP，转出 token0/token1 给 to
    function burn(address to) external returns (uint256 amount0, uint256 amount1);

    /// @notice 交换：转出 amount0Out/amount1Out 给 to（其一为 0）
    /// @param amount0Out 转出的 token0 数量
    /// @param amount1Out 转出的 token1 数量
    /// @param to 接收地址
    /// @param data 若长度>0 则对 to 做闪电贷回调（本阶段可传 ""）
    function swap(
        uint256 amount0Out,
        uint256 amount1Out,
        address to,
        bytes calldata data
    ) external;

    /// @notice LP 代币地址（Router 撤流动性时需将 LP 转给 Pair）
    function liquidityToken() external view returns (address);

    /// @notice 将合约内多余代币转给 to（用于与 Router 配合校正储备）
    function skim(address to) external;

    /// @notice 将余额同步为当前 reserve（用于与 Router 配合）
    function sync() external;
}
