// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {Factory} from "../src/Factory.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {IPair} from "../src/interfaces/IPair.sol";
import {Pair} from "../src/Pair.sol";
import {IFactory} from "../src/interfaces/IFactory.sol";

/// @title Factory 单元测试：createPair、getPair、异常与事件
contract FactoryTest is Test {
    Factory factory;
    MockERC20 tokenA;
    MockERC20 tokenB;

    function setUp() public {
        factory = new Factory();
        tokenA = new MockERC20("Token A", "TKA", 18);
        tokenB = new MockERC20("Token B", "TKB", 18);
    }

    function test_CreatePair_Success() public {
        address pair = factory.createPair(address(tokenA), address(tokenB));

        assertTrue(pair != address(0));
        assertEq(factory.getPair(address(tokenA), address(tokenB)), pair);
        assertEq(factory.getPair(address(tokenB), address(tokenA)), pair);
        assertEq(factory.allPairsLength(), 1);
        assertEq(factory.allPairs(0), pair);

        assertEq(Pair(pair).factory(), address(factory));
        assertEq(Pair(pair).token0(), address(tokenA) < address(tokenB) ? address(tokenA) : address(tokenB));
        assertEq(Pair(pair).token1(), address(tokenA) < address(tokenB) ? address(tokenB) : address(tokenA));
        assertTrue(IPair(pair).liquidityToken() != address(0));
    }

    function test_CreatePair_EmitsPairCreated() public {
        vm.recordLogs();
        address pair = factory.createPair(address(tokenA), address(tokenB));
        Vm.Log[] memory entries = vm.getRecordedLogs();
        assertEq(entries.length, 1);
        address t0 = address(tokenA) < address(tokenB) ? address(tokenA) : address(tokenB);
        address t1 = address(tokenA) < address(tokenB) ? address(tokenB) : address(tokenA);
        assertEq(entries[0].topics[0], keccak256("PairCreated(address,address,address,uint256)"));
        assertEq(entries[0].topics[1], bytes32(uint256(uint160(t0))));
        assertEq(entries[0].topics[2], bytes32(uint256(uint160(t1))));
        (address emittedPair, uint256 pairCount) = abi.decode(entries[0].data, (address, uint256));
        assertEq(emittedPair, pair);
        assertEq(pairCount, 1);
    }

    function test_GetPair_ReverseOrder() public {
        address pair = factory.createPair(address(tokenA), address(tokenB));
        assertEq(factory.getPair(address(tokenB), address(tokenA)), pair);
    }

    function test_CreatePair_IdenticalTokensReverts() public {
        vm.expectRevert("Factory: identical tokens");
        factory.createPair(address(tokenA), address(tokenA));
    }

    function test_CreatePair_PairExistsReverts() public {
        factory.createPair(address(tokenA), address(tokenB));
        vm.expectRevert("Factory: pair exists");
        factory.createPair(address(tokenA), address(tokenB));
    }

    function test_CreatePair_ZeroAddressReverts() public {
        vm.expectRevert("Factory: zero address");
        factory.createPair(address(0), address(tokenB));
    }

    function test_AllPairsLength_MultiplePairs() public {
        assertEq(factory.allPairsLength(), 0);

        address pair1 = factory.createPair(address(tokenA), address(tokenB));
        assertEq(factory.allPairsLength(), 1);

        MockERC20 tokenC = new MockERC20("Token C", "TKC", 18);
        address pair2 = factory.createPair(address(tokenA), address(tokenC));
        assertEq(factory.allPairsLength(), 2);
        assertTrue(pair1 != pair2);
        assertEq(factory.allPairs(0), pair1);
        assertEq(factory.allPairs(1), pair2);
    }
}
