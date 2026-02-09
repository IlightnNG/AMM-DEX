// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// @title 工厂接口：创建并查询交易对
interface IFactory {
    /// @notice 创建 tokenA/tokenB 交易对，若已存在则返回已有地址
    /// @param tokenA 代币 A
    /// @param tokenB 代币 B
    /// @return pair 交易对合约地址
    function createPair(address tokenA, address tokenB) external returns (address pair);

    /// @notice 查询已存在的交易对地址
    /// @param tokenA 代币 A
    /// @param tokenB 代币 B
    /// @return pair 交易对地址，0 表示不存在
    function getPair(address tokenA, address tokenB) external view returns (address pair);
}
