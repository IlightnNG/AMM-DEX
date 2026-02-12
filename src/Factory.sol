// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "./Pair.sol";
import "./PairERC20.sol";
import "./interfaces/IFactory.sol";
import "./interfaces/IPair.sol";

/// @title 工厂：按 create2 创建交易对，保证地址可预测
contract Factory is IFactory {
    /// @notice 已创建的交易对：仅存 token0<token1 的键
    mapping(address => mapping(address => address)) private _getPair;
    /// @notice 所有交易对列表（便于前端/子图枚举）
    address[] public allPairs;

    /// @notice 交易对数量（前端枚举用）
    function allPairsLength() external view returns (uint256) {
        return allPairs.length;
    }

    /// @notice 查询交易对（任意顺序传入 tokenA/tokenB 均可）
    function getPair(address tokenA, address tokenB) external view override returns (address) {
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        return _getPair[token0][token1];
    }

    /// @notice 创建 tokenA/tokenB 交易对；若已存在则直接返回
    function createPair(address tokenA, address tokenB) external override returns (address pair) {
        require(tokenA != tokenB, "Factory: identical tokens");
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        require(token0 != address(0), "Factory: zero address");
        require(_getPair[token0][token1] == address(0), "Factory: pair exists");

        // 先部署 LP 代币（Pair 构造需要，但 Pair 构造时还没有 LP 地址，所以先部署 Pair 再在 Factory 里部署 LP 并 set）
        // 正确顺序：1) 部署 Pair  2) 部署 PairERC20(name, symbol, pair)  3) pair.setLiquidityToken(lp)
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        Pair pairContract = new Pair{salt: salt}(token0, token1, address(this));

        string memory name = _pairName(token0, token1);
        string memory symbol = _pairSymbol(token0, token1);
        PairERC20 lpToken = new PairERC20{salt: salt}(name, symbol, address(pairContract));
        pairContract.setLiquidityToken(address(lpToken));

        pair = address(pairContract);
        _getPair[token0][token1] = pair;
        allPairs.push(pair);

        emit PairCreated(token0, token1, pair, allPairs.length);
    }

    function _pairName(address token0, address token1) internal view returns (string memory) {
        return string(abi.encodePacked("AMM LP ", _symbolOrAddr(token0), "-", _symbolOrAddr(token1)));
    }

    function _pairSymbol(address token0, address token1) internal view returns (string memory) {
        return string(abi.encodePacked("LP-", _symbolOrAddr(token0), _symbolOrAddr(token1)));
    }

    function _symbolOrAddr(address token) internal view returns (string memory) {
        (bool ok, bytes memory data) = token.staticcall(abi.encodeWithSignature("symbol()"));
        if (ok && data.length >= 32) {
            return _trimBytes(data);
        }
        return _toHex(token);
    }

    function _trimBytes(bytes memory b) internal pure returns (string memory) {
        uint256 len = b.length;
        if (len < 32) return "";
        uint256 strLen = 0;
        for (uint256 i = 32; i < len && strLen < 32; i++) {
            if (b[i] != 0) strLen = i - 31;
        }
        if (strLen == 0) strLen = 32;
        bytes memory s = new bytes(strLen);
        for (uint256 i = 0; i < strLen; i++) {
            s[i] = b[32 + i];
        }
        return string(s);
    }

    function _toHex(address a) internal pure returns (string memory) {
        bytes memory h = "0x0000000000000000000000000000000000000000";
        bytes20 x = bytes20(a);
        for (uint256 i = 0; i < 20; i++) {
            uint8 v = uint8(x[i]);
            uint8 lo = v & 15;
            uint8 hi = v >> 4;
            h[2 + i * 2] = _hexChar(hi);
            h[3 + i * 2] = _hexChar(lo);
        }
        return string(h);
    }

    function _hexChar(uint8 d) internal pure returns (bytes1) {
        if (d < 10) return bytes1(0x30 + d); // '0'..'9'
        return bytes1(0x61 + d - 10); // 'a'..'f'
    }

    event PairCreated(address indexed token0, address indexed token1, address pair, uint256 pairCount);
}
