// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title LP 代币：仅 Pair 可铸造/销毁，代表流动性份额
contract PairERC20 is ERC20 {
    address public immutable pair;

    constructor(string memory name_, string memory symbol_, address pair_) ERC20(name_, symbol_) {
        pair = pair_;
    }

    /// @notice 仅 Pair 可铸造，用于 addLiquidity
    function mint(address to, uint256 amount) external {
        require(msg.sender == pair, "PairERC20: only pair");
        _mint(to, amount);
    }

    /// @notice 仅 Pair 可销毁，用于 removeLiquidity
    function burn(address from, uint256 amount) external {
        require(msg.sender == pair, "PairERC20: only pair");
        _burn(from, amount);
    }
}
