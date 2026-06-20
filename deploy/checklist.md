# Deployment checklist

## Before compiling

- [ ] Confirm the solc version is at least 0.8.20.
- [ ] Run `./scripts/compile.sh --optimize --runs 200` and keep the artifacts.
- [ ] Diff the emitted ABI against the previous release.

## Constructor inputs

- [ ] Pick `initialFeeBps` at or below 100.
- [ ] Record the deployer address; it becomes `owner` on construction.

## After deployment

- [ ] Seed liquidity with `addLiquidity` before announcing the pool.
- [ ] Confirm `getReserves` matches the seeded amounts.
- [ ] Confirm `k()` equals the product of both reserves.
- [ ] Quote a small swap with `getAmountOut` and compare against a manual calculation.
- [ ] Start the two-step ownership transfer to the operations account.
- [ ] Have the operations account call `acceptOwnership`.

## Operational rules

- [ ] Raise `feeBps` only through `setFee`, which enforces the 100 bps ceiling.
- [ ] Use `setPaused` for incidents; swaps and liquidity changes both revert while paused.
- [ ] Keep the pending owner slot empty between transfers.

## Rollback

Pause the pool, publish the incident note, then migrate liquidity through
`removeLiquidity` once the pause is lifted.
