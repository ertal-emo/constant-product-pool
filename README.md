# constant-product-pool

Two internal token balances, one invariant. Swaps quote against `reserve0 * reserve1 = k`,
charge a fee in basis points, and revert with typed custom errors instead of string messages.

## Quick start

```sh
./scripts/compile.sh --src src/ConstantProductPool.sol --out build --optimize --runs 200
```

```text
$ ./scripts/compile.sh --out build
artifacts: build
```

## Flags

| Flag | Default | Meaning |
| --- | --- | --- |
| `--src` | `src/ConstantProductPool.sol` | single contract file to compile |
| `--out` | `build` | artifact directory, created if missing |
| `--optimize` | off | enable the solc optimizer |
| `--runs` | `200` | optimizer runs, ignored without `--optimize` |
| `--abi-only` | off | emit ABI only, skip bytecode |
| `--help` | - | print the flag summary |

| Environment | Meaning |
| --- | --- |
| `SOLC_BIN` | compiler binary, defaults to `solc` |

| Exit code | Meaning |
| --- | --- |
| `0` | compile finished |
| `2` | unknown or malformed flag |
| `3` | compiler binary not found |
| `4` | solc reported a diagnostic |

## Pool surface

| Function | Notes |
| --- | --- |
| `swap(amountIn, minOut)` | sell token0 for token1 |
| `swap(zeroForOne, amountIn, minOut)` | pick the direction explicitly |
| `getAmountOut(amountIn, zeroForOne)` | quote, no state change |
| `batchGetAmountOut(amounts, zeroForOne)` | quote a ladder of sizes |
| `addLiquidity(amount0, amount1)` | mint shares at the limiting ratio |
| `removeLiquidity(shares)` | burn shares, withdraw pro rata |

## Math

```text
amountOut = amountIn * (10000 - feeBps) * reserveOut
            / (reserveIn * 10000 + amountIn * (10000 - feeBps))
```

Every swap checks that `k` never decreases and reverts with `InvariantBroken` otherwise.

## Errors

`NotOwner`, `NotPendingOwner`, `PoolPaused`, `ZeroAmount`, `InsufficientLiquidity`,
`InsufficientOutput`, `FeeTooHigh`, `Reentrancy`, `ZeroAddress`, `InvariantBroken`.

## Checks

There is no test framework in the tree. Verify the contract with:

```sh
solc --bin --abi src/ConstantProductPool.sol
```

Math notes live in `docs/gas-notes.md`, deployment steps in `deploy/checklist.md`.

## License

MIT
