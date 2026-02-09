# AMM DEX 前端

React + Vite + ethers.js，对接本仓库 Router 合约（兑换、添加/移除流动性）。

## 开发

```bash
cd frontend
npm install
cp .env.example .env
# 编辑 .env 填入合约地址（见下方）
npm run dev
```

## 配置合约地址

1. 启动本地节点：`anvil`（项目根目录）
2. 部署合约：`forge script script/Deploy.s.sol --broadcast --rpc-url http://127.0.0.1:8545`
3. 将终端输出的 Factory / Router / TokenA / TokenB / Pair 地址填入 `frontend/.env`：
   - `VITE_ROUTER_ADDRESS` = Router 地址
   - `VITE_TOKEN_A_ADDRESS` = TokenA 地址
   - `VITE_TOKEN_B_ADDRESS` = TokenB 地址
4. 在 MetaMask 中添加本地网络：RPC `http://127.0.0.1:8545`，链 ID `31337`，并导入 Anvil 默认账户私钥
5. 运行 `npm run dev`，打开页面后连接钱包即可兑换、加撤流动性

## 构建

```bash
npm run build
```

产出在 `frontend/dist/`。
