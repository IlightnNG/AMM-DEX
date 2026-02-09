import React, { useState, useEffect, useMemo } from 'react'
import { Contract, formatUnits, parseUnits } from 'ethers'
import { config, hasContracts } from '../config'
import { ROUTER_ABI } from '../abis/router'
import { FACTORY_ABI } from '../abis/factory'
import { PAIR_ABI } from '../abis/pair'
import { ERC20_ABI } from '../abis/erc20'
import { usePairs, getPath } from '../hooks/usePairs'
import { CustomSelect } from './CustomSelect'

const SLIPPAGE_BP = 50 // 0.5%
const DEADLINE_MIN = 20

/**
 * Swap：选择「支付 / 获得」代币，支持直连与 2 跳路径
 */
export function Swap({ signer, address }) {
  const { tokens, loading: pairsLoading, error: pairsError } = usePairs(signer)
  const [tokenFrom, setTokenFrom] = useState('')
  const [tokenTo, setTokenTo] = useState('')
  const [path, setPath] = useState(null)
  const [amountIn, setAmountIn] = useState('')
  const [amountOut, setAmountOut] = useState('')
  const [amountOutError, setAmountOutError] = useState('')
  const [balanceFrom, setBalanceFrom] = useState('')
  const [balanceTo, setBalanceTo] = useState('')
  const [poolReserve0, setPoolReserve0] = useState('')
  const [poolReserve1, setPoolReserve1] = useState('')
  const [txStatus, setTxStatus] = useState('')
  const [txError, setTxError] = useState('')

  const router = useMemo(
    () => (signer && config.routerAddress ? new Contract(config.routerAddress, ROUTER_ABI, signer) : null),
    [signer]
  )

  // 支付金额是否超过余额（避免重复请求与链上 revert）
  const balanceFromNum = parseFloat(balanceFrom || '0') || 0
  const amountInNum = parseFloat(amountIn || '0') || 0
  const insufficientBalance = amountInNum > 0 && amountInNum > balanceFromNum

  // 有代币列表后默认选前两个
  useEffect(() => {
    if (tokens.length >= 2 && !tokenFrom && !tokenTo) {
      setTokenFrom(tokens[0].address)
      setTokenTo(tokens[1].address)
    }
  }, [tokens])

  // 根据 from/to 计算 path（直连或 2 跳）；依赖仅用 signer/token 等，避免 router 引用变化导致循环请求
  useEffect(() => {
    if (!router || !tokenFrom || !tokenTo || tokens.length === 0) {
      setPath(null)
      return
    }
    let cancelled = false
    const run = async () => {
      try {
        const factoryAddr = await router.factory()
        const factory = new Contract(factoryAddr, FACTORY_ABI, signer)
        const p = await getPath(tokenFrom, tokenTo, factory, tokens)
        if (!cancelled) setPath(p)
      } catch (e) {
        if (!cancelled) setPath(null)
      }
    }
    run()
    return () => { cancelled = true }
  }, [router, signer, tokenFrom, tokenTo, tokens])

  const refreshBalances = async () => {
    if (!signer || !tokenFrom || !tokenTo) return
    const cf = new Contract(tokenFrom, ERC20_ABI, signer)
    const ct = new Contract(tokenTo, ERC20_ABI, signer)
    try {
      const [bf, df] = await Promise.all([cf.balanceOf(address), cf.decimals()])
      setBalanceFrom(formatUnits(bf, df))
    } catch (e) {
      setBalanceFrom('0')
    }
    try {
      const [bt, dt] = await Promise.all([ct.balanceOf(address), ct.decimals()])
      setBalanceTo(formatUnits(bt, dt))
    } catch (e) {
      setBalanceTo('0')
    }
  }

  useEffect(() => {
    refreshBalances()
  }, [signer, address, tokenFrom, tokenTo])

  // 当前路径首段池子储备（本 DEX 中该段流动性）
  useEffect(() => {
    if (!router || !path || path.length < 2 || !signer) {
      setPoolReserve0('')
      setPoolReserve1('')
      return
    }
    let cancelled = false
    const run = async () => {
      try {
        const factoryAddr = await router.factory()
        const factory = new Contract(factoryAddr, FACTORY_ABI, signer)
        const pairAddr = await factory.getPair(path[0], path[1])
        if (pairAddr === '0x0000000000000000000000000000000000000000' || cancelled) {
          setPoolReserve0('')
          setPoolReserve1('')
          return
        }
        const pair = new Contract(pairAddr, PAIR_ABI, signer)
        const res = await pair.getReserves()
        const r0 = res?.reserve0 ?? res?.[0] ?? 0n
        const r1 = res?.reserve1 ?? res?.[1] ?? 0n
        if (cancelled) return
        const c0 = new Contract(path[0], ERC20_ABI, signer)
        const c1 = new Contract(path[1], ERC20_ABI, signer)
        const [d0, d1] = await Promise.all([c0.decimals(), c1.decimals()])
        const isPath0Token0 = path[0].toLowerCase() < path[1].toLowerCase()
        setPoolReserve0(formatUnits(isPath0Token0 ? r0 : r1, d0))
        setPoolReserve1(formatUnits(isPath0Token0 ? r1 : r0, d1))
      } catch (e) {
        if (!cancelled) {
          setPoolReserve0('')
          setPoolReserve1('')
        }
      }
    }
    run()
    return () => { cancelled = true }
  }, [router, signer, path])

  // 输入变化时 getAmountsOut(path)；新 pair 无流动性时会 revert，友好提示
  useEffect(() => {
    if (!router || !path || path.length < 2 || !amountIn || amountIn === '0') {
      setAmountOut('')
      setAmountOutError('')
      return
    }
    setAmountOutError('')
    let cancelled = false
    const run = async () => {
      try {
        const c0 = new Contract(path[0], ERC20_ABI, signer)
        const decimals = await c0.decimals()
        const amountInWei = parseUnits(amountIn, decimals)
        const amounts = await router.getAmountsOut(amountInWei, path)
        if (cancelled) return
        const cLast = new Contract(path[path.length - 1], ERC20_ABI, signer)
        const dLast = await cLast.decimals()
        setAmountOut(formatUnits(amounts[amounts.length - 1], dLast))
        setAmountOutError('')
      } catch (e) {
        if (cancelled) return
        setAmountOut('')
        const code = e?.code ?? e?.info?.error?.code ?? e?.data?.code
        const msg = (e?.message ?? e?.shortMessage ?? e?.reason ?? '').toLowerCase()
        const isRpcOrRevert = code === -32603 || code === 'CALL_EXCEPTION' || /insufficient liquidity|invalid amount|execution reverted/i.test(msg) || (e?.data && typeof e.data === 'string')
        setAmountOutError(isRpcOrRevert ? '该交易对暂无流动性，无法预估。请先在「流动性」页添加流动性后再兑换。' : (e?.message || '无法计算预估'))
      }
    }
    run()
    return () => { cancelled = true }
  }, [router, signer, path, amountIn])

  const handleSwap = async () => {
    if (!router || !path || path.length < 2 || !amountIn || !amountOut) return
    setTxStatus('pending')
    setTxError('')
    try {
      const c0 = new Contract(path[0], ERC20_ABI, signer)
      const cLast = new Contract(path[path.length - 1], ERC20_ABI, signer)
      const [d0, dLast] = await Promise.all([c0.decimals(), cLast.decimals()])
      const amountInWei = parseUnits(amountIn, d0)
      const amountOutWei = parseUnits(amountOut, dLast)
      const amountOutMin = (amountOutWei * BigInt(10000 - SLIPPAGE_BP)) / 10000n
      const deadline = Math.floor(Date.now() / 1000) + DEADLINE_MIN * 60

      await c0.approve(config.routerAddress, amountInWei)
      const tx = await router.swapExactTokensForTokens(
        amountInWei,
        amountOutMin,
        path,
        address,
        deadline
      )
      await tx.wait()
      setTxStatus('success')
      setAmountIn('')
      setAmountOut('')
      refreshBalances()
    } catch (e) {
      setTxStatus('error')
      const code = e?.code ?? e?.error?.code
      const msg = e?.message ?? e?.shortMessage ?? ''
      const dataStr = typeof e?.data === 'string' ? e.data : ''
      const isAllowance = code === 'CALL_EXCEPTION' && (String(dataStr).slice(0, 10) === '0xe450d38c' || /insufficient allowance|ERC20InsufficientAllowance/i.test(msg))
      const isAborted = /aborted|rejected|denied|user rejected|signal|32603|ACTION_REJECTED/i.test(msg)
      setTxError(
        isAllowance ? '支付代币余额不足或未授权，请检查余额后重试。' : isAborted ? '请求被中止或拒绝，请重试并在 MetaMask 中点击确认。' : msg || '交易失败'
      )
    }
  }

  const swapDirection = () => {
    setTokenFrom(tokenTo)
    setTokenTo(tokenFrom)
  }

  const isLoadingOut = !!amountIn && amountIn !== '0' && path && !amountOut && router

  if (!hasContracts()) {
    return (
      <div className="card">
        <div className="card-empty">
          <p>请先在 <code>.env</code> 中配置 <code>VITE_ROUTER_ADDRESS</code>，并部署至少一个交易对。</p>
        </div>
      </div>
    )
  }

  return (
    <div className="card">
      <h2>兑换</h2>
      {pairsError && <p className="error">{pairsError}</p>}
      <div className="field">
        <label>支付</label>
        <div className="field-row">
          <input
            type="text"
            className="input-amount"
            placeholder="0.0"
            value={amountIn}
            onChange={(e) => setAmountIn(e.target.value)}
            inputMode="decimal"
            autoComplete="off"
            aria-label="支付金额"
          />
          <CustomSelect
            value={tokenFrom}
            onChange={(e) => setTokenFrom(e.target.value)}
            options={tokens.length === 0 ? [{ value: '', label: pairsLoading ? '加载中…' : '暂无代币' }] : tokens.map((t) => ({ value: t.address, label: t.symbol }))}
            disabled={pairsLoading}
            placeholder={pairsLoading ? '加载中…' : '暂无代币'}
            className="field-row-select"
            aria-label="选择支付代币"
          />
        </div>
        <span className="balance">余额: {balanceFrom || '0'}</span>
        {poolReserve0 && <span className="hint hint-reserve">本池储备: {poolReserve0}</span>}
        {insufficientBalance && <p className="hint hint-warn" role="alert">支付代币余额不足</p>}
      </div>
      <div className="swap-direction-wrap">
        <button
          type="button"
          className="btn-swap-direction"
          onClick={swapDirection}
          aria-label="交换支付与获得"
        >
          ⇅
        </button>
      </div>
      <div className="field">
        <label>获得（预估）</label>
        <div className="field-row">
          <input
            type="text"
            className="input-amount input-readonly"
            placeholder={isLoadingOut ? '…' : '0.0'}
            value={amountOut}
            readOnly
            tabIndex={-1}
            aria-busy={isLoadingOut}
            aria-label="获得金额（预估）"
          />
          <CustomSelect
            value={tokenTo}
            onChange={(e) => setTokenTo(e.target.value)}
            options={tokens.length === 0 ? [{ value: '', label: pairsLoading ? '加载中…' : '暂无代币' }] : tokens.map((t) => ({ value: t.address, label: t.symbol }))}
            disabled={pairsLoading}
            placeholder={pairsLoading ? '加载中…' : '暂无代币'}
            className="field-row-select"
            aria-label="选择获得代币"
          />
        </div>
        <span className="balance">余额: {balanceTo || '0'}</span>
        {poolReserve1 && <span className="hint hint-reserve">本池储备: {poolReserve1}</span>}
        {amountOutError && <p className="hint hint-warn" role="alert">{amountOutError}</p>}
      </div>
      {path === null && tokenFrom && tokenTo && !pairsLoading && (
        <p className="error">无可用路径（需存在直连或 2 跳交易对）</p>
      )}
      {path && path.length > 2 && (
        <p className="hint">
          路径: {path.map((addr) => tokens.find((t) => t.address === addr)?.symbol ?? `${addr.slice(0, 6)}…`).join(' → ')}（2 跳）。
        </p>
      )}
      <button
        type="button"
        className="btn btn-primary"
        disabled={!signer || !path || !amountIn || !amountOut || txStatus === 'pending' || insufficientBalance}
        onClick={handleSwap}
      >
        {txStatus === 'pending' ? '交易中…' : insufficientBalance ? '余额不足' : '兑换'}
      </button>
      {txStatus === 'success' && <p className="success">兑换成功</p>}
      {txStatus === 'error' && <p className="error">{txError}</p>}
    </div>
  )
}
