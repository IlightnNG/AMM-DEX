import { useState, useEffect, useCallback } from 'react'
import { BrowserProvider } from 'ethers'
import { config } from '../config'

/**
 * 钱包连接：ethers v6 BrowserProvider + 账户/链切换
 */
export function useWallet() {
  const [provider, setProvider] = useState(null)
  const [signer, setSigner] = useState(null)
  const [address, setAddress] = useState('')
  const [chainId, setChainId] = useState(null)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)

  const connect = useCallback(async () => {
    setError('')
    setLoading(true)
    try {
      if (!window.ethereum) {
        throw new Error('请安装 MetaMask 或其它支持 EIP-1193 的钱包')
      }
      const prov = new BrowserProvider(window.ethereum)
      const accounts = await prov.send('eth_requestAccounts', [])
      if (!accounts?.length) throw new Error('未授权账户')
      const sig = await prov.getSigner()
      const network = await prov.getNetwork()
      setProvider(prov)
      setSigner(sig)
      setAddress(accounts[0])
      setChainId(Number(network.chainId))
    } catch (e) {
      setError(e.message || '连接失败')
    } finally {
      setLoading(false)
    }
  }, [])

  const disconnect = useCallback(() => {
    setProvider(null)
    setSigner(null)
    setAddress('')
    setChainId(null)
    setError('')
  }, [])

  // 监听账户与链变化
  useEffect(() => {
    if (!window.ethereum) return
    const onAccounts = (accounts) => {
      if (!accounts?.length) disconnect()
      else setAddress(accounts[0])
    }
    const onChain = (id) => setChainId(parseInt(id, 16))
    window.ethereum.on('accountsChanged', onAccounts)
    window.ethereum.on('chainChanged', onChain)
    return () => {
      window.ethereum.removeListener('accountsChanged', onAccounts)
      window.ethereum.removeListener('chainChanged', onChain)
    }
  }, [disconnect])

  // 已连接时同步一次
  useEffect(() => {
    if (!window.ethereum?.request) return
    window.ethereum
      .request({ method: 'eth_accounts' })
      .then((accounts) => {
        if (accounts?.length) connect()
      })
      .catch(() => {})
  }, [])

  const isCorrectChain = chainId !== null && chainId === config.chainId

  return {
    provider,
    signer,
    address,
    chainId,
    error,
    loading,
    connect,
    disconnect,
    isConnected: !!address,
    isCorrectChain,
  }
}
