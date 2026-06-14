# Gas and storage notes

## Slot layout

| Slot | Contents |
| --- | --- |
| 0 | `owner` (20 bytes) + `paused` (1 byte) + `feeBps` (2 bytes) |
| 1 | `pendingOwner` |
| 2 | `totalShares` |
| 3 | `reserve0` |
| 4 | `reserve1` |
| 5 | `unlocked` |

The owner, pause flag and fee share one slot on purpose: `setPaused` and `setFee`
touch a single warm slot after the first write.

## Swap costs

- One cold `SLOAD` pair for the reserves, then one `SSTORE` per side.
- `getAmountOut` is pure arithmetic: one multiply, one divide, no memory allocation.
- The invariant check reuses the cached product, so it adds no extra storage read.
- `batchGetAmountOut` allocates one array and loops in memory; cost is linear in length.

## Liquidity costs

- First deposit writes `totalShares` and one `sharesOf` entry.
- Later deposits read the reserves once and reuse them for both ratio computations.
- Withdrawals are proportional: no price calculation and no rounding beyond the divide.

## Bounds worth watching

- `feeBps` is capped at 100, so the fee factor never drops below 9900/10000.
- Reserves are `uint256`; the product overflows only past 2^128 on each side.
- `spotPrice` scales by 1e18 and truncates, so it is a hint, never an accounting value.
