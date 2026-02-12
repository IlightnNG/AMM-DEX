# AMM DeFi

基于恒定乘积 (x·y=k) 的 AMM 交易对与路由：Factory 创建交易对，Pair 提供添加/移除流动性及 swap，Router 面向用户的加流动性、撤流动性、精确输入 swap。

## 技术栈

- **合约**: Solidity 0.8.20，Foundry 测试与部署
- **前端**: React + Vite，连接 MetaMask

## 项目结构

```
src/
  Factory.sol    # 创建并管理交易对 (CREATE2)
  Pair.sol       # AMM 交易对：mint / burn / swap，0.3% 手续费
  PairERC20.sol  # LP 代币
  Router.sol     # addLiquidity / removeLiquidity / swapExactTokensForTokens
  MockERC20.sol  # 测试与演示用 ERC20
script/
  Deploy.s.sol   # 部署脚本（Factory → Router → 代币 → createPair）
test/
  Factory.t.sol  # Factory 单元测试
  Pair.t.sol     # Pair + Router 单元测试
frontend/        # 前端 DApp
```

## 快速开始

### 依赖

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Node.js（仅前端）

### 构建与测试

```bash
forge build
forge test
```

### 本地部署（Anvil）

```bash
anvil
# 新终端
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80  # Anvil 默认账户 1
export USE_ANVIL_FAUCET=1
forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

### 部署到 Sepolia

详见 [DEPLOYMENT.md](./DEPLOYMENT.md)。简要步骤：

```bash
export PRIVATE_KEY=0x...
export SEPOLIA_RPC_URL=https://ethereum-sepolia.publicnode.com  # 或其它 Sepolia RPC
forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast
```

将控制台输出的 Factory、Router、代币地址填入 `frontend/.env`（参考 `frontend/.env.example`），并设置 `VITE_CHAIN_ID=11155111`、`VITE_RPC_URL`。

### 前端

```bash
cd frontend
npm install
npm run dev
```

## 文档

- [DEPLOYMENT.md](./DEPLOYMENT.md) — 部署前检查、Sepolia 部署命令、前端配置、可选 WETH 说明

## License

MIT
