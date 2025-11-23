;; title: TradeScore
;; version: 1.0.0
;; summary: Trading behavior reputation contract
;; description: Tracks transaction volume, win rates, and slippage patterns with time-decay scoring for active traders

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-invalid-percentage (err u103))
(define-constant err-trader-not-found (err u104))

;; Time decay constants (in blocks)
(define-constant decay-period u1008) ;; ~1 week in blocks (144 blocks/day * 7)
(define-constant max-decay-periods u52) ;; Maximum 52 weeks of history
(define-constant percentage-scale u10000) ;; 100.00% = 10000 (basis points)

;; Data Variables
(define-data-var total-traders uint u0)
(define-data-var decay-rate uint u50) ;; 0.50% decay per period (50/10000)

;; Data Maps

;; Trader profile storing core trading statistics
(define-map trader-profiles
  principal
  {
    total-volume: uint,
    total-trades: uint,
    winning-trades: uint,
    total-slippage: uint,
    last-trade-block: uint,
    registration-block: uint,
    reputation-score: uint
  }
)

;; Detailed trade records for historical analysis
(define-map trade-history
  { trader: principal, trade-id: uint }
  {
    volume: uint,
    is-winning: bool,
    slippage: uint,
    block-height: uint
  }
)

;; Counter for trade IDs per trader
(define-map trader-trade-count
  principal
  uint
)

;; Public Functions

;; Register a new trader
(define-public (register-trader)
  (let
    (
      (trader tx-sender)
    )
    (asserts! (is-none (map-get? trader-profiles trader)) (err u105))
    (map-set trader-profiles trader
      {
        total-volume: u0,
        total-trades: u0,
        winning-trades: u0,
        total-slippage: u0,
        last-trade-block: stacks-block-height,
        registration-block: stacks-block-height,
        reputation-score: u5000 ;; Start with neutral score (50.00%)
      }
    )
    (map-set trader-trade-count trader u0)
    (var-set total-traders (+ (var-get total-traders) u1))
    (ok true)
  )
)

;; Record a new trade
(define-public (record-trade (volume uint) (is-winning bool) (slippage uint))
  (let
    (
      (trader tx-sender)
      (profile (unwrap! (map-get? trader-profiles trader) err-trader-not-found))
      (trade-count (default-to u0 (map-get? trader-trade-count trader)))
    )
    ;; Validate inputs
    (asserts! (> volume u0) err-invalid-amount)
    (asserts! (<= slippage percentage-scale) err-invalid-percentage)

    ;; Store trade history
    (map-set trade-history
      { trader: trader, trade-id: trade-count }
      {
        volume: volume,
        is-winning: is-winning,
        slippage: slippage,
        block-height: stacks-block-height
      }
    )

    ;; Update trade count
    (map-set trader-trade-count trader (+ trade-count u1))

    ;; Update trader profile with time-decayed values
    (let
      (
        (decayed-profile (apply-time-decay profile stacks-block-height))
        (new-total-volume (+ (get total-volume decayed-profile) volume))
        (new-total-trades (+ (get total-trades decayed-profile) u1))
        (new-winning-trades (if is-winning
                                (+ (get winning-trades decayed-profile) u1)
                                (get winning-trades decayed-profile)))
        (new-total-slippage (+ (get total-slippage decayed-profile) slippage))
      )
      (let
        (
          (new-reputation (calculate-reputation-score
                            new-total-volume
                            new-total-trades
                            new-winning-trades
                            new-total-slippage))
        )
        (map-set trader-profiles trader
          {
            total-volume: new-total-volume,
            total-trades: new-total-trades,
            winning-trades: new-winning-trades,
            total-slippage: new-total-slippage,
            last-trade-block: stacks-block-height,
            registration-block: (get registration-block profile),
            reputation-score: new-reputation
          }
        )
        (ok new-reputation)
      )
    )
  )
)

;; Update decay rate (owner only)
(define-public (set-decay-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate percentage-scale) err-invalid-percentage)
    (var-set decay-rate new-rate)
    (ok true)
  )
)

;; Read-only Functions

;; Get trader profile
(define-read-only (get-trader-profile (trader principal))
  (ok (unwrap! (map-get? trader-profiles trader) err-trader-not-found))
)

;; Get current reputation score with time decay applied
(define-read-only (get-current-reputation (trader principal))
  (let
    (
      (profile (unwrap! (map-get? trader-profiles trader) err-trader-not-found))
      (decayed-profile (apply-time-decay profile stacks-block-height))
    )
    (ok (calculate-reputation-score
          (get total-volume decayed-profile)
          (get total-trades decayed-profile)
          (get winning-trades decayed-profile)
          (get total-slippage decayed-profile)))
  )
)

;; Get trade details
(define-read-only (get-trade (trader principal) (trade-id uint))
  (ok (unwrap! (map-get? trade-history { trader: trader, trade-id: trade-id }) err-not-found))
)

;; Get total number of trades for a trader
(define-read-only (get-trade-count (trader principal))
  (ok (default-to u0 (map-get? trader-trade-count trader)))
)

;; Get win rate (as percentage in basis points)
(define-read-only (get-win-rate (trader principal))
  (let
    (
      (profile (unwrap! (map-get? trader-profiles trader) err-trader-not-found))
      (decayed-profile (apply-time-decay profile stacks-block-height))
      (total (get total-trades decayed-profile))
      (wins (get winning-trades decayed-profile))
    )
    (if (is-eq total u0)
        (ok u0)
        (ok (/ (* wins percentage-scale) total))
    )
  )
)

;; Get average slippage (as percentage in basis points)
(define-read-only (get-avg-slippage (trader principal))
  (let
    (
      (profile (unwrap! (map-get? trader-profiles trader) err-trader-not-found))
      (decayed-profile (apply-time-decay profile stacks-block-height))
      (total (get total-trades decayed-profile))
      (total-slip (get total-slippage decayed-profile))
    )
    (if (is-eq total u0)
        (ok u0)
        (ok (/ total-slip total))
    )
  )
)

;; Get total traders registered
(define-read-only (get-total-traders)
  (ok (var-get total-traders))
)

;; Get current decay rate
(define-read-only (get-decay-rate)
  (ok (var-get decay-rate))
)

;; Private Functions

;; Apply time decay to trader statistics
(define-private (apply-time-decay (profile (tuple
                                              (total-volume uint)
                                              (total-trades uint)
                                              (winning-trades uint)
                                              (total-slippage uint)
                                              (last-trade-block uint)
                                              (registration-block uint)
                                              (reputation-score uint)))
                                   (current-block uint))
  (let
    (
      (blocks-elapsed (- current-block (get last-trade-block profile)))
      (periods-elapsed (/ blocks-elapsed decay-period))
      (capped-periods (if (> periods-elapsed max-decay-periods)
                          max-decay-periods
                          periods-elapsed))
    )
    (if (is-eq capped-periods u0)
        profile
        (let
          (
            (decay-factor (calculate-decay-factor capped-periods))
            (decayed-volume (/ (* (get total-volume profile) decay-factor) percentage-scale))
            (decayed-trades (/ (* (get total-trades profile) decay-factor) percentage-scale))
            (decayed-wins (/ (* (get winning-trades profile) decay-factor) percentage-scale))
            (decayed-slippage (/ (* (get total-slippage profile) decay-factor) percentage-scale))
          )
          {
            total-volume: decayed-volume,
            total-trades: decayed-trades,
            winning-trades: decayed-wins,
            total-slippage: decayed-slippage,
            last-trade-block: (get last-trade-block profile),
            registration-block: (get registration-block profile),
            reputation-score: (get reputation-score profile)
          }
        )
    )
  )
)

;; Calculate decay factor based on periods elapsed
(define-private (calculate-decay-factor (periods uint))
  (let
    (
      (rate (var-get decay-rate))
      (total-decay (* periods rate))
    )
    (if (>= total-decay percentage-scale)
        u0
        (- percentage-scale total-decay)
    )
  )
)

;; Calculate reputation score based on trading metrics
;; Score components:
;; - Volume weight: 20%
;; - Win rate weight: 50%
;; - Slippage weight: 30% (inverse - lower is better)
(define-private (calculate-reputation-score (volume uint) (total-trades uint) (winning-trades uint) (total-slippage uint))
  (if (is-eq total-trades u0)
      u5000 ;; Neutral score for new traders
      (let
        (
          ;; Calculate win rate (0-10000)
          (win-rate (/ (* winning-trades percentage-scale) total-trades))

          ;; Calculate average slippage
          (avg-slippage (/ total-slippage total-trades))

          ;; Volume score (logarithmic scaling, capped at 10000)
          (volume-score (if (> volume u1000000)
                            percentage-scale
                            (/ (* volume u10) u1000)))

          ;; Slippage score (inverse - 100% slippage = 0 score)
          (slippage-score (if (>= avg-slippage percentage-scale)
                              u0
                              (- percentage-scale avg-slippage)))

          ;; Weighted components
          (volume-component (/ (* volume-score u2000) percentage-scale))      ;; 20%
          (win-rate-component (/ (* win-rate u5000) percentage-scale))        ;; 50%
          (slippage-component (/ (* slippage-score u3000) percentage-scale))  ;; 30%
        )
        (+ volume-component (+ win-rate-component slippage-component))
      )
  )
)
