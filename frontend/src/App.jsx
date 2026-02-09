import React, { useState } from 'react'
import { useWallet } from './hooks/useWallet'
import { ConnectButton } from './components/ConnectButton'
import { Swap } from './components/Swap'
import { Liquidity } from './components/Liquidity'
import './App.css'

export default function App() {
  const [page, setPage] = useState('swap')
  const wallet = useWallet()

  return (
    <div className="app">
      <header className="header">
        <h1>AMM DEX</h1>
        <nav className="nav-wrap" role="tablist" aria-label="主功能">
          <button
            type="button"
            role="tab"
            aria-selected={page === 'swap'}
            className={page === 'swap' ? 'nav-active' : ''}
            onClick={() => setPage('swap')}
          >
            兑换
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={page === 'liquidity'}
            className={page === 'liquidity' ? 'nav-active' : ''}
            onClick={() => setPage('liquidity')}
          >
            流动性
          </button>
        </nav>
        <div className="header-right">
          <ConnectButton {...wallet} />
        </div>
      </header>
      <main className="main">
        <div className="page" key={page}>
          {page === 'swap' && <Swap signer={wallet.signer} address={wallet.address} />}
          {page === 'liquidity' && <Liquidity signer={wallet.signer} address={wallet.address} />}
        </div>
      </main>
    </div>
  )
}
