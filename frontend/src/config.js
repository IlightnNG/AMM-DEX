/**
 * 合约与链配置
 * 部署后将 script/Deploy.s.sol 输出的地址填入 .env，格式见 .env.example
 */
const CHAIN_ID = parseInt(import.meta.env.VITE_CHAIN_ID || '31337', 10)
const RPC_URL = import.meta.env.VITE_RPC_URL || 'http://127.0.0.1:8545'

export const config = {
  chainId: CHAIN_ID,
  rpcUrl: RPC_URL,
  // 未配置时前端会提示「请先配置合约地址」
  routerAddress: import.meta.env.VITE_ROUTER_ADDRESS || '',
  tokenAAddress: import.meta.env.VITE_TOKEN_A_ADDRESS || '',
  tokenBAddress: import.meta.env.VITE_TOKEN_B_ADDRESS || '',
}

// 仅需 Router；交易对与代币从 Factory 链上拉取
export const hasContracts = () => !!config.routerAddress
