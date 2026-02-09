// Factory：getPair、allPairs、allPairsLength，用于枚举交易对
export const FACTORY_ABI = [
  {
    inputs: [
      { name: 'tokenA', type: 'address', internalType: 'address' },
      { name: 'tokenB', type: 'address', internalType: 'address' },
    ],
    name: 'getPair',
    outputs: [{ name: '', type: 'address', internalType: 'address' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [{ name: '', type: 'uint256', internalType: 'uint256' }],
    name: 'allPairs',
    outputs: [{ name: '', type: 'address', internalType: 'address' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [],
    name: 'allPairsLength',
    outputs: [{ name: '', type: 'uint256', internalType: 'uint256' }],
    stateMutability: 'view',
    type: 'function',
  },
  {
    inputs: [
      { name: 'tokenA', type: 'address', internalType: 'address' },
      { name: 'tokenB', type: 'address', internalType: 'address' },
    ],
    name: 'createPair',
    outputs: [{ name: 'pair', type: 'address', internalType: 'address' }],
    stateMutability: 'nonpayable',
    type: 'function',
  },
]
