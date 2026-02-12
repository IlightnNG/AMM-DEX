// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "./PairERC20.sol";
import "./interfaces/IPair.sol";

/// @title AMM 交易对：恒定乘积 x*y=k，添加/移除流动性，swap
contract Pair is IPair, ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public immutable token0;
    address public immutable token1;
    address public immutable factory;

    uint112 private reserve0; // 储备量 0（用 112 位节省 gas，与 Uniswap V2 一致）
    uint112 private reserve1;
    uint32 private blockTimestampLast;

    uint256 public constant FEE_DENOM = 10000; // 手续费分母，30 表示 0.30%
    uint256 public constant FEE_NUM = 30;
    uint256 public constant MINIMUM_LIQUIDITY = 10 ** 3; // 首次铸造时锁仓，防操纵
    address private constant DEAD = 0x000000000000000000000000000000000000dEaD;

    address public liquidityToken; // LP ERC20 地址

    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(
        address indexed sender,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );
    event Sync(uint112 reserve0, uint112 reserve1);

    constructor(address _token0, address _token1, address _factory) {
        (token0, token1) = _token0 < _token1 ? (_token0, _token1) : (_token1, _token0);
        factory = _factory;
        // LP 代币名称/符号由 Factory 在 createPair 时通过 setLiquidityToken 设置
    }

    /// @dev 仅 Factory 在创建后调用一次，设置 LP 代币地址
    function setLiquidityToken(address _liquidityToken) external {
        require(msg.sender == factory && liquidityToken == address(0), "Pair: invalid set");
        liquidityToken = _liquidityToken;
    }

    function getReserves() external view returns (uint112, uint112, uint32) {
        return (reserve0, reserve1, blockTimestampLast);
    }

    /// @dev 内部：更新储备并触发 Sync 事件（swap/mint/burn 后调用）
    function _update(
        uint256 balance0,
        uint256 balance1,
        uint112,
        /* _reserve0 */
        uint112 /* _reserve1 */
    )
        private
    {
        require(balance0 <= type(uint112).max && balance1 <= type(uint112).max, "Pair: overflow");
        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = uint32(block.timestamp);
        emit Sync(reserve0, reserve1);
    }

    /// @notice 给定 amountIn 的 tokenIn，计算可得到的 tokenOut（扣 0.3% 手续费后）
    /// @param amountIn 输入数量
    /// @param tokenIn 输入代币地址（必须是 token0 或 token1）
    function getAmountOut(uint256 amountIn, address tokenIn) external view returns (uint256 amountOut) {
        require(tokenIn == token0 || tokenIn == token1, "Pair: invalid token");
        (uint112 _reserve0, uint112 _reserve1,) = (reserve0, reserve1, blockTimestampLast);
        (uint256 reserveIn, uint256 reserveOut) =
            tokenIn == token0 ? (uint256(_reserve0), uint256(_reserve1)) : (uint256(_reserve1), uint256(_reserve0));
        require(amountIn > 0 && reserveIn > 0 && reserveOut > 0, "Pair: invalid input");
        uint256 amountInWithFee = amountIn * (FEE_DENOM - FEE_NUM) / FEE_DENOM;
        // amountOut = reserveOut * amountInWithFee / (reserveIn + amountInWithFee)，向下取整
        amountOut = (reserveOut * amountInWithFee) / (reserveIn + amountInWithFee);
    }

    /// @notice 添加流动性：调用方需先将 token0/token1 转入本合约，再调 mint
    function mint(address to) external nonReentrant returns (uint256 liquidity) {
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 _reserve0 = reserve0;
        uint256 _reserve1 = reserve1;

        if (_reserve0 == 0 && _reserve1 == 0) {
            // 首次添加：按 sqrt(amount0*amount1) 铸造，并锁 MINIMUM_LIQUIDITY 到 0 地址
            liquidity = _sqrt(balance0 * balance1);
            require(liquidity > MINIMUM_LIQUIDITY, "Pair: insufficient liquidity");
            liquidity -= MINIMUM_LIQUIDITY;
            PairERC20(liquidityToken).mint(DEAD, MINIMUM_LIQUIDITY);
        } else {
            // 后续添加：按与储备的比例铸造，取 min 避免比例失衡被薅
            uint256 l0 = (balance0 * PairERC20(liquidityToken).totalSupply()) / _reserve0;
            uint256 l1 = (balance1 * PairERC20(liquidityToken).totalSupply()) / _reserve1;
            liquidity = l0 < l1 ? l0 : l1;
        }
        require(liquidity > 0, "Pair: insufficient liquidity minted");
        PairERC20(liquidityToken).mint(to, liquidity);
        _update(balance0, balance1, uint112(reserve0), uint112(reserve1));
        emit Mint(msg.sender, balance0 - _reserve0, balance1 - _reserve1);
    }

    /// @notice 移除流动性：销毁 LP，按比例转出 token0/token1 给 to
    function burn(address to) external nonReentrant returns (uint256 amount0, uint256 amount1) {
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 supply = PairERC20(liquidityToken).totalSupply();
        uint256 liquidity = PairERC20(liquidityToken).balanceOf(address(this));

        // 按份额比例计算可取回数量，向下取整对协议有利
        amount0 = (balance0 * liquidity) / supply;
        amount1 = (balance1 * liquidity) / supply;
        require(amount0 > 0 && amount1 > 0, "Pair: insufficient liquidity burned");

        PairERC20(liquidityToken).burn(address(this), liquidity);
        if (amount0 > 0) IERC20(token0).safeTransfer(to, amount0);
        if (amount1 > 0) IERC20(token1).safeTransfer(to, amount1);

        balance0 = IERC20(token0).balanceOf(address(this));
        balance1 = IERC20(token1).balanceOf(address(this));
        _update(balance0, balance1, reserve0, reserve1);
        emit Burn(msg.sender, amount0, amount1, to);
    }

    /// @notice 交换：amount0Out 与 amount1Out 有且仅有一个 > 0；调用方先转入 tokenIn
    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata) external nonReentrant {
        require(amount0Out > 0 || amount1Out > 0, "Pair: zero output");
        require(amount0Out == 0 || amount1Out == 0, "Pair: one output only");
        (uint112 _reserve0, uint112 _reserve1,) = (reserve0, reserve1, blockTimestampLast);
        require(amount0Out < _reserve0 && amount1Out < _reserve1, "Pair: insufficient reserve");

        if (amount0Out > 0) IERC20(token0).safeTransfer(to, amount0Out);
        if (amount1Out > 0) IERC20(token1).safeTransfer(to, amount1Out);

        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));

        uint256 amount0In = balance0 > _reserve0 - amount0Out ? balance0 - (_reserve0 - amount0Out) : 0;
        uint256 amount1In = balance1 > _reserve1 - amount1Out ? balance1 - (_reserve1 - amount1Out) : 0;
        require(amount0In > 0 || amount1In > 0, "Pair: zero input");

        // 校验 (reserve0 + amount0In - fee) * (reserve1 + amount1In - fee) >= reserve0 * reserve1（手续费进池）
        uint256 balance0Adjusted = balance0 * FEE_DENOM - (amount0In * FEE_NUM);
        uint256 balance1Adjusted = balance1 * FEE_DENOM - (amount1In * FEE_NUM);
        require(balance0Adjusted * balance1Adjusted >= uint256(_reserve0) * _reserve1 * (FEE_DENOM ** 2), "Pair: k");

        _update(balance0, balance1, reserve0, reserve1);
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }

    /// @notice 将合约内超出 reserve 的余额转给 to（Router 多路径时可能用到）
    function skim(address to) external {
        IERC20(token0).safeTransfer(to, IERC20(token0).balanceOf(address(this)) - reserve0);
        IERC20(token1).safeTransfer(to, IERC20(token1).balanceOf(address(this)) - reserve1);
    }

    /// @notice 将 reserve 同步为当前余额（Router 加流动性后可能调用）
    function sync() external {
        _update(IERC20(token0).balanceOf(address(this)), IERC20(token1).balanceOf(address(this)), reserve0, reserve1);
    }

    function _sqrt(uint256 y) private pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
