import { useState, useEffect } from 'react'
import { Contract } from 'ethers'
import { config } from '../config'
import { ROUTER_ABI } from '../abis/router'
import { FACTORY_ABI } from '../abis/factory'
import { PAIR_ABI } from '../abis/pair'
import { ERC20_ABI } from '../abis/erc20'

/**
 * 从 Factory 拉取所有交易对及代币列表，供 Swap/Liquidity 选择
 * @param {import('ethers').Provider | import('ethers').Signer} providerOrSigner
 */
export function usePairs(providerOrSigner) {
  const [pairs, setPairs] = useState([])
  const [tokens, setTokens] = useState([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [refetchCount, setRefetchCount] = useState(0)

  const refetch = () => setRefetchCount((c) => c + 1)

  useEffect(() => {
    if (!providerOrSigner || !config.routerAddress) {
      setPairs([])
      setTokens([])
      setLoading(false)
      return
    }
    let cancelled = false
    setLoading(true)
    setError('')
    const run = async () => {
      try {
        const router = new Contract(config.routerAddress, ROUTER_ABI, providerOrSigner)
        const factoryAddr = await router.factory()
        const factory = new Contract(factoryAddr, FACTORY_ABI, providerOrSigner)
        const len = await factory.allPairsLength()
        const n = Number(len)
        const pairList = []
        const tokenSet = new Map() // address -> { address, symbol }

        for (let i = 0; i < n; i++) {
          const pairAddr = await factory.allPairs(i)
          const pair = new Contract(pairAddr, PAIR_ABI, providerOrSigner)
          const [t0, t1] = await Promise.all([pair.token0(), pair.token1()])
          const c0 = new Contract(t0, ERC20_ABI, providerOrSigner)
          const c1 = new Contract(t1, ERC20_ABI, providerOrSigner)
          let sym0 = t0.slice(0, 6) + '…'
          let sym1 = t1.slice(0, 6) + '…'
          try {
            sym0 = await c0.symbol()
            sym1 = await c1.symbol()
          } catch (_) {}
          tokenSet.set(t0, { address: t0, symbol: sym0 })
          tokenSet.set(t1, { address: t1, symbol: sym1 })
          pairList.push({
            pairAddress: pairAddr,
            token0: t0,
            token1: t1,
            symbol0: sym0,
            symbol1: sym1,
            label: `${sym0}/${sym1}`,
          })
        }
        if (cancelled) return
        setPairs(pairList)
        setTokens(Array.from(tokenSet.values()))
      } catch (e) {
        if (!cancelled) setError(e.message || '拉取交易对失败')
      } finally {
        if (!cancelled) setLoading(false)
      }
    }
    run()
    return () => { cancelled = true }
  }, [providerOrSigner, config.routerAddress, refetchCount])

  return { pairs, tokens, loading, error, refetch }
}

/**
 * 根据 from/to 代币和 factory.getPair 计算 path（直连或 2 跳）
 * @param {address} tokenFrom
 * @param {address} tokenTo
 * @param {import('ethers').Contract} factory - 已有 getPair 的 Factory 实例
 * @param {Array<{ address: string }>} tokens - 所有代币列表
 */
export async function getPath(tokenFrom, tokenTo, factory, tokens) {
  if (tokenFrom === tokenTo) return null
  const pairDirect = await factory.getPair(tokenFrom, tokenTo)
  if (pairDirect !== '0x0000000000000000000000000000000000000000') {
    return [tokenFrom, tokenTo]
  }
  for (const t of tokens) {
    if (t.address === tokenFrom || t.address === tokenTo) continue
    const p1 = await factory.getPair(tokenFrom, t.address)
    const p2 = await factory.getPair(t.address, tokenTo)
    if (p1 !== '0x0000000000000000000000000000000000000000' && p2 !== '0x0000000000000000000000000000000000000000') {
      return [tokenFrom, t.address, tokenTo]
    }
  }
  return null
}
