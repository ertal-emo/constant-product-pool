# Worked swap examples

## Fee factor

With `feeBps = 30` the input is scaled by `9970/10000`. With `feeBps = 100` the
scale is `9900/10000`, the smallest factor the pool allows.

## Example one

Reserves `1_000e18` and `2_000e18`, fee 30 bps, sell `10e18` of token0.

```text
amountInWithFee = 10e18 * 9970          = 99_700e18
numerator       = 99_700e18 * 2_000e18  = 199_400_000e36
denominator     = 1_000e18 * 10_000 + 99_700e18 = 10_099_700e18
amountOut       = 19_743_127e12 (truncated)
```

## Example two

Same reserves, fee raised to the 100 bps ceiling, sell `10e18` of token0.

```text
amountInWithFee = 10e18 * 9900          = 99_000e18
denominator     = 1_000e18 * 10_000 + 99_000e18 = 10_099_000e18
amountOut       = 19_605_911e12 (truncated)
```

The difference between the two examples is the fee taken on the input side.

## Rounding rule

Every division truncates toward zero, so the pool never pays out more than the
formula allows. The `minOut` guard is the caller's defence against that truncation.
