# TradeScore Smart Contract

## Overview
TradeScore is a Clarity smart contract for the Stacks blockchain that tracks trading behavior and calculates reputation scores for traders based on their transaction volume, win rates, and slippage patterns. The contract implements a time-decay mechanism to prioritize recent trading activity.

## Key Features

### 1. Trader Registration
- Traders can register themselves on the platform
- Each trader starts with a neutral reputation score of 50.00% (5000 basis points)
- Registration tracks the block height for time-based calculations

### 2. Trade Recording
- Traders can record individual trades with:
  - **Volume**: Transaction amount (must be > 0)
  - **Win/Loss Status**: Boolean flag indicating trade success
  - **Slippage**: Percentage in basis points (0-10000, where 10000 = 100%)
- Each trade is stored with a unique ID for historical analysis

### 3. Reputation Scoring
The reputation score (0-10000 basis points) is calculated using weighted components:
- **Volume (20%)**: Logarithmically scaled, rewards higher trading volumes
- **Win Rate (50%)**: Percentage of successful trades
- **Slippage (30%)**: Inverse scoring - lower slippage is better

### 4. Time Decay Mechanism
- **Decay Period**: ~1 week (1008 blocks at 144 blocks/day)
- **Decay Rate**: Configurable, default 0.50% per period
- **Maximum History**: 52 periods (~1 year)
- Statistics automatically decay based on time since last trade
- Rewards active traders while gradually reducing impact of old activity

## Public Functions

### `register-trader()`
Register the calling principal as a new trader.
- **Returns**: `(ok true)` on success
- **Errors**: `(err u105)` if already registered

### `record-trade(volume, is-winning, slippage)`
Record a new trade for the calling trader.
- **Parameters**:
  - `volume` (uint): Trade volume
  - `is-winning` (bool): Trade success status
  - `slippage` (uint): Slippage in basis points
- **Returns**: `(ok reputation-score)` with updated score
- **Errors**: 
  - `(err u104)` if trader not registered
  - `(err u102)` if invalid volume
  - `(err u103)` if invalid slippage percentage

### `set-decay-rate(new-rate)`
Update the decay rate (owner only).
- **Parameters**: `new-rate` (uint): New rate in basis points
- **Returns**: `(ok true)` on success
- **Errors**: `(err u100)` if not owner

## Read-Only Functions

### `get-trader-profile(trader)`
Retrieve complete trader profile including all statistics.

### `get-current-reputation(trader)`
Get reputation score with current time decay applied.

### `get-trade(trader, trade-id)`
Retrieve details of a specific trade.

### `get-trade-count(trader)`
Get total number of trades recorded by a trader.

### `get-win-rate(trader)`
Calculate win rate percentage (with time decay) in basis points.

### `get-avg-slippage(trader)`
Calculate average slippage (with time decay) in basis points.

### `get-total-traders()`
Get total number of registered traders.

### `get-decay-rate()`
Get current decay rate setting.

## Data Storage

### Maps
1. **trader-profiles**: Core statistics per trader
2. **trade-history**: Individual trade records
3. **trader-trade-count**: Trade counter per trader

### Variables
- **total-traders**: Global count of registered traders
- **decay-rate**: Current time decay rate

## Constants
- **percentage-scale**: 10000 (100.00% in basis points)
- **decay-period**: 1008 blocks (~1 week)
- **max-decay-periods**: 52 (~1 year)

## Usage Example

```clarity
;; Register as a trader
(contract-call? .TradeScore register-trader)

;; Record a winning trade with 1000 volume and 0.5% slippage
(contract-call? .TradeScore record-trade u1000 true u50)

;; Record a losing trade with 500 volume and 1.2% slippage
(contract-call? .TradeScore record-trade u500 false u120)

;; Check current reputation
(contract-call? .TradeScore get-current-reputation tx-sender)

;; Get win rate
(contract-call? .TradeScore get-win-rate tx-sender)
```

## Technical Details

- **Clarity Version**: 3
- **Blockchain**: Stacks
- **Time Reference**: Uses `stacks-block-height` for time calculations
- **Precision**: All percentages use basis points (1 bp = 0.01%)

## Security Features
- Owner-only functions for critical parameters
- Input validation on all public functions
- Error handling for missing data
- Protection against invalid percentages and amounts
