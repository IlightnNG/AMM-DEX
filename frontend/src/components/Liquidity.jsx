import React, { useState, useEffect, useMemo } from 'react'
import { Contract, formatUnits, parseUnits, MaxUint256 } from 'ethers'
import { config, hasContracts } from '../config'
import { ROUTER_ABI } from '../abis/router'
import { FACTORY_ABI } from '../abis/factory'
import { PAIR_ABI } from '../abis/pair'
import { ERC20_ABI } from '../abis/erc20'
import { usePairs } from '../hooks/usePairs'
import { CustomSelect } from './CustomSelect'

const DEADLINE_MIN = 20

/**
 * 流动性：选择交易对后添加/移除流动性；支持创建新交易对
 */
export function Liquidity({ signer, address }) {
  const { pairs, tokens, loading: pairsLoading, error: pairsError, refetch } = usePairs(signer)
  const [selectedPair, setSelectedPair] = useState(null)
  const [tab, setTab] = useState('add')
  const [amountA, setAmountA] = useState('')
  const [amountB, setAmountB] = useState('')
  const [lpAmount, setLpAmount] = useState('')
  const [balanceA, setBalanceA] = useState('')
  const [balanceB, setBalanceB] = useState('')
  const [lpBalance, setLpBalance] = useState('')
  const [lpTokenAddress, setLpTokenAddress] = useState('')
  const [reserveA, setReserveA] = useState('')
  const [reserveB, setReserveB] = useState('')
  const [txStatus, setTxStatus] = useState('')
  const [txError, setTxError] = useState('')
  // 创建新交易对
  const [newTokenA, setNewTokenA] = useState('')
  const [newTokenB, setNewTokenB] = useState('')
  const [createStatus, setCreateStatus] = useState('')
  const [createError, setCreateError] = useState('')

  const router = useMemo(
    () => (signer && config.routerAddress ? new Contract(config.routerAddress, ROUTER_ABI, signer) : null),
    [signer]
  )
  const tokenA = selectedPair?.token0 ?? ''
  const tokenB = selectedPair?.token1 ?? ''

  const balanceANum = parseFloat(balanceA || '0') || 0
  const balanceBNum = parseFloat(balanceB || '0') || 0
  const lpBalanceNum = parseFloat(lpBalance || '0') || 0
  const amountANum = parseFloat(amountA || '0') || 0
  const amountBNum = parseFloat(amountB || '0') || 0
  const lpAmountNum = parseFloat(lpAmount || '0') || 0
  const insufficientAddA = amountANum > 0 && amountANum > balanceANum
  const insufficientAddB = amountBNum > 0 && amountBNum > balanceBNum
  const insufficientLp = lpAmountNum > 0 && lpAmountNum > lpBalanceNum

  useEffect(() => {
    if (pairs.length > 0 && !selectedPair) setSelectedPair(pairs[0])
  }, [pairs])

  const refreshBalances = async () => {
    if (!signer || !tokenA || !tokenB || !router) return
    const cA = new Contract(tokenA, ERC20_ABI, signer)
    const cB = new Contract(tokenB, ERC20_ABI, signer)
    try {
      const [bA, dA] = await Promise.all([cA.balanceOf(address), cA.decimals()])
      setBalanceA(formatUnits(bA, dA))
    } catch (e) {
      setBalanceA('0')
    }
    try {
      const [bB, dB] = await Promise.all([cB.balanceOf(address), cB.decimals()])
      setBalanceB(formatUnits(bB, dB))
    } catch (e) {
      setBalanceB('0')
    }
    try {
      const pair = new Contract(selectedPair.pairAddress, PAIR_ABI, signer)
      const [lpAddr, res] = await Promise.all([pair.liquidityToken(), pair.getReserves()])
      setLpTokenAddress(lpAddr)
      const r0 = res?.reserve0 ?? res?.[0] ?? 0n
      const r1 = res?.reserve1 ?? res?.[1] ?? 0n
      const [dA, dB] = await Promise.all([cA.decimals(), cB.decimals()])
      setReserveA(formatUnits(r0, dA))
      setReserveB(formatUnits(r1, dB))
      const cLp = new Contract(lpAddr, ERC20_ABI, signer)
      const [bLp, dLp] = await Promise.all([cLp.balanceOf(address), cLp.decimals()])
      setLpBalance(formatUnits(bLp, dLp))
    } catch (e) {
      setLpBalance('0')
      setLpTokenAddress('')
      setReserveA('')
      setReserveB('')
    }
  }

  useEffect(() => {
    refreshBalances()
  }, [signer, address, selectedPair])

  const handleAddLiquidity = async () => {
    if (!router || !amountA || !amountB || !tokenA || !tokenB) return
    if (insufficientAddA || insufficientAddB) return
    setTxStatus('pending')
    setTxError('')
    try {
      const cA = new Contract(tokenA, ERC20_ABI, signer)
      const cB = new Contract(tokenB, ERC20_ABI, signer)
      const [dA, dB] = await Promise.all([cA.decimals(), cB.decimals()])
      const amountAWei = parseUnits(amountA, dA)
      const amountBWei = parseUnits(amountB, dB)
      const deadline = Math.floor(Date.now() / 1000) + DEADLINE_MIN * 60
      await Promise.all([
        cA.approve(config.routerAddress, amountAWei),
        cB.approve(config.routerAddress, amountBWei),
      ])
      await router.addLiquidity(tokenA, tokenB, amountAWei, amountBWei, 0, 0, address, deadline)
      setTxStatus('success')
      setAmountA('')
      setAmountB('')
      refreshBalances()
    } catch (e) {
      setTxStatus('error')
      const code = e?.code ?? e?.error?.code
      const msg = e?.message ?? e?.shortMessage ?? ''
      const dataStr = typeof e?.data === 'string' ? e.data : ''
      const isAllowanceOrBalance = code === 'CALL_EXCEPTION' && (String(dataStr).slice(0, 10) === '0xe450d38c' || /insufficient allowance|insufficient balance|ERC20InsufficientAllowance|ERC20InsufficientBalance/i.test(msg))
      const isAborted = /aborted|rejected|denied|signal|32603|ACTION_REJECTED/i.test(msg)
      setTxError(isAllowanceOrBalance ? '代币余额不足或未授权，请检查余额后重试。' : isAborted ? '请求被中止或拒绝，请重试并在 MetaMask 中点击确认。' : msg || '添加流动性失败')
    }
  }

  const handleCreatePair = async () => {
    const a = newTokenA.trim()
    const b = newTokenB.trim()
    if (!signer || !router || !a || !b) return
    if (a === b) {
      setCreateError('两个代币不能相同')
      return
    }
    setCreateError('')
    setCreateStatus('pending')
    try {
      const factoryAddr = await router.factory()
      const factory = new Contract(factoryAddr, FACTORY_ABI, signer)
      const existing = await factory.getPair(a, b)
      if (existing !== '0x0000000000000000000000000000000000000000') {
        setCreateStatus('')
        setCreateError('该交易对已存在，请在上方下拉框选择')
        return
      }
      await factory.createPair(a, b)
      refetch()
      setCreateStatus('success')
      setNewTokenA('')
      setNewTokenB('')
    } catch (e) {
      setCreateStatus('error')
      const code = e?.code ?? e?.info?.error?.code ?? e?.error?.code
      const msg = e?.message ?? e?.shortMessage ?? e?.info?.error?.message ?? e?.error?.message ?? '创建失败'
      const isAborted = code === -32603 || code === 'ACTION_REJECTED' || /signal is aborted|aborted|rejected|denied|user rejected/i.test(String(msg))
      setCreateError(isAborted ? '交易已取消或未确认。请重试并在钱包弹窗中点击「确认」。' : msg)
    }
  }

  const handleRemoveLiquidity = async () => {
    if (!router || !lpAmount || !lpTokenAddress || !tokenA || !tokenB) return
    if (insufficientLp) return
    setTxStatus('pending')
    setTxError('')
    try {
      const cLp = new Contract(lpTokenAddress, ERC20_ABI, signer)
      const dLp = await cLp.decimals()
      const liquidityWei = parseUnits(lpAmount, dLp)
      const deadline = Math.floor(Date.now() / 1000) + DEADLINE_MIN * 60
      // 使用最大授权，避免 ERC20InsufficientAllowance；需先确认授权交易成功
      const approveTx = await cLp.approve(config.routerAddress, MaxUint256)
      await approveTx.wait()
      await router.removeLiquidity(tokenA, tokenB, liquidityWei, 0, 0, address, deadline)
      setTxStatus('success')
      setLpAmount('')
      refreshBalances()
    } catch (e) {
      setTxStatus('error')
      const code = e?.code ?? e?.error?.code
      const msg = e?.message ?? e?.shortMessage ?? ''
      const data = e?.data ?? e?.error?.data
      const dataStr = typeof data === 'string' ? data : (data && typeof data === 'object' && 'toString' in data ? data.toString() : '')
      const isAllowance = code === 'CALL_EXCEPTION' && (String(dataStr).slice(0, 10) === '0xe450d38c' || /insufficient allowance|ERC20InsufficientAllowance/i.test(msg))
      const isAborted = /aborted|rejected|denied|signal|32603|ACTION_REJECTED/i.test(msg)
      setTxError(
        isAllowance ? 'LP 余额不足或未授权。请检查 LP 余额，或先确认「授权」交易成功后再移除。' : isAborted ? '请求被中止或拒绝，请重试并在 MetaMask 中点击确认。' : msg || '移除流动性失败'
      )
    }
  }

  if (!hasContracts()) {
    return (
      <div className="card">
        <div className="card-empty">
          <p>请先配置 <code>VITE_ROUTER_ADDRESS</code>，并部署至少一个交易对。</p>
        </div>
      </div>
    )
  }

  return (
    <div className="card">
      <h2>流动性</h2>
      {pairsError && <p className="error">{pairsError}</p>}

      <details className="create-pair-section">
        <summary>创建新交易对</summary>
        <p className="hint">输入两个 ERC20 合约地址；若该对已存在会提示在上方选择。</p>
        <div className="field">
          <label>代币 A 地址</label>
          <div className="field-row">
            <input
              type="text"
              placeholder="0x..."
              value={newTokenA}
              onChange={(e) => setNewTokenA(e.target.value)}
            />
            <CustomSelect
              value=""
              onChange={(e) => setNewTokenA(e.target.value || '')}
              options={[{ value: '', label: '选择已有' }, ...tokens.map((t) => ({ value: t.address, label: t.symbol }))]}
              placeholder="选择已有"
              className="field-row-select"
              aria-label="从已有代币填充代币 A"
            />
          </div>
        </div>
        <div className="field">
          <label>代币 B 地址</label>
          <div className="field-row">
            <input
              type="text"
              placeholder="0x..."
              value={newTokenB}
              onChange={(e) => setNewTokenB(e.target.value)}
            />
            <CustomSelect
              value=""
              onChange={(e) => setNewTokenB(e.target.value || '')}
              options={[{ value: '', label: '选择已有' }, ...tokens.map((t) => ({ value: t.address, label: t.symbol }))]}
              placeholder="选择已有"
              className="field-row-select"
              aria-label="从已有代币填充代币 B"
            />
          </div>
        </div>
        <button
          type="button"
          className="btn btn-primary"
          disabled={!signer || !newTokenA.trim() || !newTokenB.trim() || createStatus === 'pending'}
          onClick={handleCreatePair}
        >
          {createStatus === 'pending' ? '创建中…' : '检查并创建'}
        </button>
        {createStatus === 'success' && <p className="success">已创建，请在上方选择新交易对。</p>}
        {createError && <p className="error">{createError}</p>}
      </details>

      <div className="field field-with-refresh">
        <label>交易对</label>
        <div className="field-refresh-row">
          <CustomSelect
            value={selectedPair ? selectedPair.pairAddress : ''}
            onChange={(e) => {
              const p = pairs.find((x) => x.pairAddress === e.target.value)
              setSelectedPair(p || null)
            }}
            options={pairs.length === 0 ? [{ value: '', label: pairsLoading ? '加载中…' : '暂无交易对' }] : pairs.map((p) => ({ value: p.pairAddress, label: p.label }))}
            disabled={pairsLoading}
            placeholder={pairsLoading ? '加载中…' : '暂无交易对'}
            aria-label="选择交易对"
          />
          <button type="button" className="btn btn-outline btn-refresh" onClick={() => refetch()} disabled={pairsLoading} title="重新拉取交易对列表">
            刷新列表
          </button>
        </div>
      </div>
      <div className="tabs" role="tablist">
        <button type="button" role="tab" aria-selected={tab === 'add'} className={tab === 'add' ? 'active' : ''} onClick={() => setTab('add')}>添加</button>
        <button type="button" role="tab" aria-selected={tab === 'remove'} className={tab === 'remove' ? 'active' : ''} onClick={() => setTab('remove')}>移除</button>
      </div>

      {tab === 'add' && selectedPair && (
        <>
          <div className="field">
            <label>{selectedPair.symbol0} 数量</label>
            <input type="text" placeholder="0.0" value={amountA} onChange={(e) => setAmountA(e.target.value)} inputMode="decimal" />
            <span className="balance">余额: {balanceA || '0'}</span>
            {reserveA !== '' && <span className="hint hint-reserve">本池储备: {reserveA}</span>}
            {insufficientAddA && <p className="hint hint-warn" role="alert">{selectedPair.symbol0} 余额不足</p>}
          </div>
          <div className="field">
            <label>{selectedPair.symbol1} 数量</label>
            <input type="text" placeholder="0.0" value={amountB} onChange={(e) => setAmountB(e.target.value)} inputMode="decimal" />
            <span className="balance">余额: {balanceB || '0'}</span>
            {reserveB !== '' && <span className="hint hint-reserve">本池储备: {reserveB}</span>}
            {insufficientAddB && <p className="hint hint-warn" role="alert">{selectedPair.symbol1} 余额不足</p>}
          </div>
          <button
            type="button"
            className="btn btn-primary"
            disabled={!signer || !amountA || !amountB || txStatus === 'pending' || insufficientAddA || insufficientAddB}
            onClick={handleAddLiquidity}
          >
            {txStatus === 'pending' ? '提交中…' : insufficientAddA || insufficientAddB ? '余额不足' : '添加流动性'}
          </button>
        </>
      )}

      {tab === 'remove' && selectedPair && (
        <>
          <div className="field">
            <label>移除 LP 数量</label>
            <input type="text" placeholder="0.0" value={lpAmount} onChange={(e) => setLpAmount(e.target.value)} inputMode="decimal" />
            <span className="balance">LP 余额: {lpBalance || '0'}</span>
            {insufficientLp && <p className="hint hint-warn" role="alert">LP 余额不足</p>}
          </div>
          <button
            type="button"
            className="btn btn-primary"
            disabled={!signer || !lpAmount || txStatus === 'pending' || insufficientLp}
            onClick={handleRemoveLiquidity}
          >
            {txStatus === 'pending' ? '提交中…' : insufficientLp ? 'LP 余额不足' : '移除流动性'}
          </button>
        </>
      )}

      {txStatus === 'success' && <p className="success">操作成功</p>}
      {txStatus === 'error' && <p className="error">{txError}</p>}
    </div>
  )
}
