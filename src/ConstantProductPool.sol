// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title ConstantProductPool
/// @notice Two-asset constant product pool that tracks both sides as internal balances.
/// @dev Single self-contained contract. No imports, no external dependencies.
contract ConstantProductPool {
    /// @notice Denominator used for fee basis points.
    uint256 public constant FEE_DENOMINATOR = 10_000;

    /// @notice Upper bound for the swap fee, in basis points.
    uint256 public constant MAX_FEE_BPS = 100;

    /// @notice Current administrator.
    address public owner;

    /// @notice Address that may accept ownership.
    address public pendingOwner;

    /// @notice True while swaps and liquidity changes are blocked.
    bool public paused;

    /// @notice Swap fee in basis points, applied to the input amount.
    uint256 public feeBps;

    /// @notice Total liquidity shares outstanding.
    uint256 public totalShares;

    uint256 private reserve0;
    uint256 private reserve1;
    uint256 private unlocked = 1;

    mapping(address => uint256) public sharesOf;

    /// @notice Emitted after a successful swap.
    event Swap(address indexed sender, bool zeroForOne, uint256 amountIn, uint256 amountOut);

    /// @notice Emitted when liquidity is deposited.
    event LiquidityAdded(address indexed provider, uint256 amount0, uint256 amount1, uint256 shares);

    /// @notice Emitted when liquidity is withdrawn.
    event LiquidityRemoved(address indexed provider, uint256 amount0, uint256 amount1, uint256 shares);

    /// @notice Emitted when the fee changes.
    event FeeUpdated(uint256 previousFeeBps, uint256 newFeeBps);

    /// @notice Emitted when the pause flag flips.
    event PausedSet(bool paused);

    /// @notice Emitted when a transfer of ownership is started.
    event OwnershipTransferStarted(address indexed from, address indexed to);

    /// @notice Emitted when a transfer of ownership is accepted.
    event OwnershipTransferred(address indexed from, address indexed to);

    /// @notice Caller is not the current owner.
    error NotOwner();

    /// @notice Caller is not the pending owner.
    error NotPendingOwner();

    /// @notice Pool is paused.
    error PoolPaused();

    /// @notice Amount argument was zero.
    error ZeroAmount();

    /// @notice Pool cannot serve the requested size.
    error InsufficientLiquidity();

    /// @notice Computed output is below the caller's floor.
    error InsufficientOutput(uint256 amountOut, uint256 minOut);

    /// @notice Requested fee exceeds the ceiling.
    error FeeTooHigh(uint256 requested, uint256 maximum);

    /// @notice Reentrant call detected.
    error Reentrancy();

    /// @notice Zero address supplied where an account is required.
    error ZeroAddress();

    /// @notice Product invariant decreased during the call.
    error InvariantBroken(uint256 kBefore, uint256 kAfter);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier nonReentrant() {
        if (unlocked != 1) revert Reentrancy();
        unlocked = 2;
        _;
        unlocked = 1;
    }

    modifier whenNotPaused() {
        if (paused) revert PoolPaused();
        _;
    }

    /// @param initialFeeBps Fee applied to swaps, in basis points.
    constructor(uint256 initialFeeBps) {
        if (initialFeeBps > MAX_FEE_BPS) revert FeeTooHigh(initialFeeBps, MAX_FEE_BPS);
        owner = msg.sender;
        feeBps = initialFeeBps;
        emit OwnershipTransferStarted(address(0), msg.sender);
        emit FeeUpdated(0, initialFeeBps);
    }

    /// @notice Current internal balances.
    /// @return balance0 Reserve of token0.
    /// @return balance1 Reserve of token1.
    function getReserves() external view returns (uint256 balance0, uint256 balance1) {
        return (reserve0, reserve1);
    }

    /// @notice Product of the two reserves.
    /// @return invariant Reserve product.
    function k() external view returns (uint256 invariant) {
        return reserve0 * reserve1;
    }

    /// @notice Marginal price of token0 quoted in token1, scaled by 1e18.
    /// @return price Spot price, zero when the pool is empty.
    function spotPrice() external view returns (uint256 price) {
        if (reserve0 == 0) return 0;
        return (reserve1 * 1e18) / reserve0;
    }

    /// @notice Quote an output amount for a given input.
    /// @param amountIn Input amount, fee inclusive.
    /// @param zeroForOne Direction flag: true sells token0 for token1.
    /// @return amountOut Output amount after fees.
    function getAmountOut(uint256 amountIn, bool zeroForOne) public view returns (uint256 amountOut) {
        if (amountIn == 0) return 0;
        (uint256 reserveIn, uint256 reserveOut) = zeroForOne ? (reserve0, reserve1) : (reserve1, reserve0);
        if (reserveIn == 0 || reserveOut == 0) return 0;
        uint256 amountInWithFee = amountIn * (FEE_DENOMINATOR - feeBps);
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = reserveIn * FEE_DENOMINATOR + amountInWithFee;
        amountOut = numerator / denominator;
    }

    /// @notice Quote several input sizes in one call.
    /// @param amounts Input ladder, fee inclusive.
    /// @param zeroForOne Direction flag shared by every entry.
    /// @return quotes Output amount per entry.
    function batchGetAmountOut(uint256[] calldata amounts, bool zeroForOne)
        external
        view
        returns (uint256[] memory quotes)
    {
        quotes = new uint256[](amounts.length);
        for (uint256 i = 0; i < amounts.length; i++) {
            quotes[i] = getAmountOut(amounts[i], zeroForOne);
        }
    }

    /// @notice Sell token0 for token1 with a minimum output guard.
    /// @param amountIn Input amount, fee inclusive.
    /// @param minOut Floor for the output amount.
    /// @return amountOut Output amount after fees.
    function swap(uint256 amountIn, uint256 minOut) external returns (uint256 amountOut) {
        return _swap(true, amountIn, minOut);
    }

    /// @notice Sell either side, direction chosen by the caller.
    /// @param zeroForOne True sells token0 for token1.
    /// @param amountIn Input amount, fee inclusive.
    /// @param minOut Floor for the output amount.
    /// @return amountOut Output amount after fees.
    function swap(bool zeroForOne, uint256 amountIn, uint256 minOut) external returns (uint256 amountOut) {
        return _swap(zeroForOne, amountIn, minOut);
    }

    function _swap(bool zeroForOne, uint256 amountIn, uint256 minOut)
        private
        whenNotPaused
        nonReentrant
        returns (uint256 amountOut)
    {
        if (amountIn == 0) revert ZeroAmount();
        uint256 kBefore = reserve0 * reserve1;
        amountOut = getAmountOut(amountIn, zeroForOne);
        if (amountOut == 0) revert InsufficientLiquidity();
        if (amountOut < minOut) revert InsufficientOutput(amountOut, minOut);
        if (zeroForOne) {
            reserve0 += amountIn;
            reserve1 -= amountOut;
        } else {
            reserve1 += amountIn;
            reserve0 -= amountOut;
        }
        uint256 kAfter = reserve0 * reserve1;
        if (kAfter < kBefore) revert InvariantBroken(kBefore, kAfter);
        emit Swap(msg.sender, zeroForOne, amountIn, amountOut);
    }

    /// @notice Deposit both sides and mint shares.
    /// @param amount0 Token0 amount offered.
    /// @param amount1 Token1 amount offered.
    /// @return shares Shares minted to the caller.
    function addLiquidity(uint256 amount0, uint256 amount1)
        external
        whenNotPaused
        nonReentrant
        returns (uint256 shares)
    {
        if (amount0 == 0 || amount1 == 0) revert ZeroAmount();
        if (totalShares == 0) {
            shares = amount0 + amount1;
        } else {
            uint256 shares0 = (amount0 * totalShares) / reserve0;
            uint256 shares1 = (amount1 * totalShares) / reserve1;
            shares = shares0 < shares1 ? shares0 : shares1;
        }
        if (shares == 0) revert InsufficientLiquidity();
        reserve0 += amount0;
        reserve1 += amount1;
        totalShares += shares;
        sharesOf[msg.sender] += shares;
        emit LiquidityAdded(msg.sender, amount0, amount1, shares);
    }

    /// @notice Burn shares and withdraw both sides pro rata.
    /// @param shares Shares to burn.
    /// @return amount0 Token0 returned to the caller.
    /// @return amount1 Token1 returned to the caller.
    function removeLiquidity(uint256 shares)
        external
        whenNotPaused
        nonReentrant
        returns (uint256 amount0, uint256 amount1)
    {
        if (shares == 0) revert ZeroAmount();
        if (shares > sharesOf[msg.sender]) revert InsufficientLiquidity();
        amount0 = (shares * reserve0) / totalShares;
        amount1 = (shares * reserve1) / totalShares;
        sharesOf[msg.sender] -= shares;
        totalShares -= shares;
        reserve0 -= amount0;
        reserve1 -= amount1;
        emit LiquidityRemoved(msg.sender, amount0, amount1, shares);
    }

    /// @notice Update the swap fee.
    /// @param newFeeBps Fee in basis points, at most MAX_FEE_BPS.
    function setFee(uint256 newFeeBps) external onlyOwner {
        if (newFeeBps > MAX_FEE_BPS) revert FeeTooHigh(newFeeBps, MAX_FEE_BPS);
        uint256 previous = feeBps;
        feeBps = newFeeBps;
        emit FeeUpdated(previous, newFeeBps);
    }

    /// @notice Flip the pause flag.
    /// @param value True blocks swaps and liquidity changes.
    function setPaused(bool value) external onlyOwner {
        paused = value;
        emit PausedSet(value);
    }

    /// @notice Start a two-step ownership transfer.
    /// @param next Address that may accept ownership.
    function transferOwnership(address next) external onlyOwner {
        if (next == address(0)) revert ZeroAddress();
        pendingOwner = next;
        emit OwnershipTransferStarted(msg.sender, next);
    }

    /// @notice Finish the ownership transfer.
    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner();
        address previous = owner;
        owner = pendingOwner;
        pendingOwner = address(0);
        emit OwnershipTransferred(previous, msg.sender);
    }
}
