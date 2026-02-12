# 部署前检查与 Sepolia 部署说明

## 一、项目与合约完整性检查

### 1. 合约结构（完整）

| 合约/文件        | 说明 |
|------------------|------|
| `Factory.sol`    | 创建并管理交易对，CREATE2 确定性地址，校验相同代币/零地址/已存在 |
| `Pair.sol`       | AMM 交易对：恒定乘积、mint/burn/swap、0.3% 手续费、ReentrancyGuard、getAmountOut 已校验 tokenIn |
| `PairERC20.sol`  | LP 代币，仅 Pair 可 mint/burn |
| `Router.sol`     | 用户入口：addLiquidity、removeLiquidity、swapExactTokensForTokens、getAmountsOut，带 deadline 与滑点 |
| `MockERC20.sol`  | 测试/演示用 ERC20，可任意 mint |
| `interfaces/`    | IFactory、IPair、IWETH（当前 Router 未使用 WETH 原生 ETH 入口） |

### 2. 测试与脚本

- **测试**：`forge test` 全部通过（Factory 7 + Pair/Router 18）。
- **部署脚本**：`script/Deploy.s.sol` 部署 Factory → Router → 4 个 MockERC20 → 3 个 createPair；支持通过 `USE_ANVIL_FAUCET=1` 仅在本地区块链向 Anvil 默认账户铸币。

### 3. 已知限制与可选增强

- **Router 无原生 ETH 入口**：无 `addLiquidityETH`、`swapExactETHForTokens` 等。用户需先自行将 ETH 换成 WETH（或其它 ERC20），再通过当前 Router 做 ERC20/ERC20 交易。若需“用 ETH 直接参与”，需后续在 Router 中接入 IWETH 的 deposit/withdraw。
- **仅精确输入 swap**：当前仅有 `swapExactTokensForTokens` 和 `getAmountsOut`，无 `swapTokensForExactTokens` / `getAmountsIn`，对 Sepolia 基础部署无硬性影响。
- **手续费与参数**：Pair 固定 0.3% 手续费、MINIMUM_LIQUIDITY 锁仓，无治理或可调参数，部署即定型。

---

## 二、部署到 Sepolia 前自检

- [ ] 环境变量：`PRIVATE_KEY`（部署者私钥，勿提交）、RPC URL（见下）。
- [ ] 部署账户在 Sepolia 上有足够 ETH 作为 gas。
- [ ] 不在 Sepolia 上设置 `USE_ANVIL_FAUCET`，避免向 Anvil 默认地址铸币。
- [ ] 部署完成后将输出的 Factory、Router、Token 等地址写入前端 `.env`（如 `frontend/.env`），并设置 `VITE_CHAIN_ID=11155111`、`VITE_RPC_URL=<Sepolia RPC>`。

---

## 三、Sepolia 部署命令

1. **配置环境变量**（项目根目录或 `frontend/` 按需）：

   ```bash
   export PRIVATE_KEY=0x...   # 部署者私钥
   export SEPOLIA_RPC_URL=https://rpc.sepolia.org
   ```

   **若出现 HTTP 522 / 连接超时**，可换用其它 Sepolia RPC（任选其一）：

   ```bash
   # 备选公共 RPC（无需注册）
   export SEPOLIA_RPC_URL=https://ethereum-sepolia.publicnode.com
   # 或
   export SEPOLIA_RPC_URL=https://sepolia.drpc.org
   # 或
   export SEPOLIA_RPC_URL=https://1rpc.io/sepolia
   ```

   有 API Key 时可用 Alchemy / Infura：`https://eth-sepolia.g.alchemy.com/v2/YOUR_KEY`、`https://sepolia.infura.io/v3/YOUR_KEY`

2. **仅部署合约（推荐先 dry-run）**：

   ```bash
   forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast --verify
   ```

   若使用 Etherscan API 验证合约，可加上（需 ETHERSCAN_API_KEY）：

   ```bash
   forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL --broadcast --verify --verifier-url https://api-sepolia.etherscan.io/api
   ```

3. **记录控制台输出**中的 Factory、Router、TokenA、TokenB、WETH、USDC 地址，用于前端与文档。

---

## 四、前端对接 Sepolia

在 `frontend/.env` 中配置（与 `frontend/.env.example` 一致字段）：

```env
VITE_CHAIN_ID=11155111
VITE_RPC_URL=https://rpc.sepolia.org
VITE_ROUTER_ADDRESS=<部署得到的 Router 地址>
VITE_TOKEN_A_ADDRESS=<TokenA 地址>
VITE_TOKEN_B_ADDRESS=<TokenB 地址>
```

前端通过 Router 与 Factory 拉取交易对列表即可，无需写死 WETH/USDC 地址（若前端有“默认交易对”可再配）。

---

## 五、使用 Sepolia 已有 WETH（可选）

若希望与 Sepolia 上已有 WETH 组成交易对而非部署 Mock WETH，可自行修改部署脚本：例如接受环境变量 `SEPOLIA_WETH=0x...`，当存在时用该地址创建 WETH/XXX 对，并不再部署 MockERC20 作为 WETH。常见 Sepolia WETH 地址（仅供参考，请以官方或你使用的列表为准）：

- WETH9: `0x2038aF2Fc8B1614C9f25b9576e6713A2Ec9746F0`
- Uniswap 常用: `0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14`

当前脚本默认部署并铸造 Mock WETH/USDC，便于在测试网直接演示，无需依赖外部代币。

---

## 六、小结

- **项目与合约**：结构完整，测试通过，已做 getAmountOut tokenIn 校验与部署脚本链区分，可直接部署到 Sepolia。
- **部署要点**：配置 `PRIVATE_KEY` 与 Sepolia RPC，不设 `USE_ANVIL_FAUCET`，部署后更新前端 `VITE_*` 与链 ID/ RPC。
- **可选后续**：Router 增加 WETH 原生 ETH 入口、getAmountsIn/swapTokensForExactTokens；部署脚本支持传入 Sepolia 已有 WETH 地址。
