import React from 'react'
import { config } from '../config'

/**
 * 连接钱包：未连接显示「连接钱包」，已连接显示缩短地址；链错误时提示切换
 */
export function ConnectButton({ address, chainId, error, loading, connect, disconnect, isCorrectChain }) {
  const shortAddr = address ? `${address.slice(0, 6)}…${address.slice(-4)}` : ''

  return (
    <div className="connect-wrap">
      {!isCorrectChain && chainId != null && (
        <span className="chain-warn">请切换到链 ID {config.chainId}</span>
      )}
      {error && <span className="chain-warn">{error}</span>}
      {address ? (
        <button type="button" onClick={disconnect} className="btn-wallet" title={address}>
          {shortAddr}
        </button>
      ) : (
        <button
          type="button"
          onClick={connect}
          disabled={loading}
          className="btn-connect btn-primary"
        >
          {loading ? '连接中…' : '连接钱包'}
        </button>
      )}
    </div>
  )
}
