;; interest-rate-calculator
;; A sophisticated interest rate calculator that determines borrow and supply rates
;; based on utilization rates following a dual-slope interest rate model

;; =============================================================================
;; CONSTANTS - Interest Rate Model Parameters
;; =============================================================================

;; Base interest rate (annual) - 2% in basis points (100 basis points = 1%)
(define-constant BASE_RATE u200)

;; Slope of the interest rate curve before optimal utilization - 5% in basis points
(define-constant SLOPE_1 u500)

;; Slope of the interest rate curve after optimal utilization - 100% in basis points
(define-constant SLOPE_2 u10000)

;; Optimal utilization rate - 80% in basis points (8000 = 80%)
(define-constant OPTIMAL_UTILIZATION u8000)

;; Maximum utilization rate - 100% in basis points
(define-constant MAX_UTILIZATION u10000)

;; Reserve factor for protocol revenue - 10% in basis points
(define-constant RESERVE_FACTOR u1000)

;; Minimum interest rate to prevent zero rates
(define-constant MIN_RATE u10)

;; Maximum interest rate cap to prevent excessive rates
(define-constant MAX_RATE u50000)

;; Precision factor for calculations (1e6)
(define-constant PRECISION u1000000)

;; Seconds in a year for APR calculations
(define-constant SECONDS_PER_YEAR u31536000)

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u1001))
(define-constant ERR_INVALID_UTILIZATION (err u1002))
(define-constant ERR_INVALID_RATE (err u1003))
(define-constant ERR_CALCULATION_OVERFLOW (err u1004))
(define-constant ERR_INVALID_PARAMETER (err u1005))

;; =============================================================================
;; DATA MAPS AND VARIABLES
;; =============================================================================

;; Track rate model parameters (for potential future updates)
(define-data-var base-rate uint BASE_RATE)
(define-data-var slope-1 uint SLOPE_1)
(define-data-var slope-2 uint SLOPE_2)
(define-data-var optimal-utilization uint OPTIMAL_UTILIZATION)
(define-data-var reserve-factor uint RESERVE_FACTOR)

;; Track historical rate calculations for analytics
(define-map rate-history uint {
  timestamp: uint,
  utilization: uint,
  borrow-rate: uint,
  supply-rate: uint,
  block-height: uint
})

;; Counter for rate history entries
(define-data-var rate-history-counter uint u0)

;; =============================================================================
;; PRIVATE FUNCTIONS - Core Rate Calculation Logic
;; =============================================================================

;; Calculate utilization rate from total supplied and borrowed amounts
(define-private (calculate-utilization-rate (total-supplied uint) (total-borrowed uint))
  (if (is-eq total-supplied u0)
    (ok u0)
    (begin
      (asserts! (<= total-borrowed total-supplied) ERR_INVALID_UTILIZATION)
      (ok (/ (* total-borrowed MAX_UTILIZATION) total-supplied))
    )
  )
)

;; Calculate borrow rate using dual-slope model
(define-private (calculate-borrow-rate-internal (utilization uint))
  (let (
    (base (var-get base-rate))
    (slope1 (var-get slope-1))
    (slope2 (var-get slope-2))
    (optimal (var-get optimal-utilization))
  )
    (if (<= utilization optimal)
      ;; Below optimal: base + (utilization * slope1 / optimal)
      (let ((rate-increase (/ (* utilization slope1) optimal)))
        (+ base rate-increase)
      )
      ;; Above optimal: base + slope1 + ((utilization - optimal) * slope2 / (max - optimal))
      (let (
        (excess-utilization (- utilization optimal))
        (max-excess (- MAX_UTILIZATION optimal))
        (excess-rate (/ (* excess-utilization slope2) max-excess))
      )
        (+ (+ base slope1) excess-rate)
      )
    )
  )
)

;; Calculate supply rate from borrow rate
(define-private (calculate-supply-rate-internal (borrow-rate uint) (utilization uint))
  (let (
    (reserve (var-get reserve-factor))
    (net-rate (- borrow-rate (/ (* borrow-rate reserve) MAX_UTILIZATION)))
  )
    (/ (* net-rate utilization) MAX_UTILIZATION)
  )
)

;; Validate rate parameters
(define-private (validate-rate (rate uint))
  (and (>= rate MIN_RATE) (<= rate MAX_RATE))
)

;; Store rate calculation in history
(define-private (store-rate-history (utilization uint) (borrow-rate uint) (supply-rate uint))
  (let ((counter (var-get rate-history-counter)))
    (map-set rate-history counter {
      timestamp: block-height,
      utilization: utilization,
      borrow-rate: borrow-rate,
      supply-rate: supply-rate,
      block-height: block-height
    })
    (var-set rate-history-counter (+ counter u1))
    true
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS - Public Interface
;; =============================================================================

;; Get current utilization rate
(define-read-only (get-utilization-rate (total-supplied uint) (total-borrowed uint))
  (calculate-utilization-rate total-supplied total-borrowed)
)

;; Get borrow rate for given utilization
(define-read-only (get-borrow-rate (utilization uint))
  (begin
    (asserts! (<= utilization MAX_UTILIZATION) ERR_INVALID_UTILIZATION)
    (let ((rate (calculate-borrow-rate-internal utilization)))
      (asserts! (validate-rate rate) ERR_INVALID_RATE)
      (ok rate)
    )
  )
)

;; Get supply rate for given utilization
(define-read-only (get-supply-rate (utilization uint))
  (begin
    (asserts! (<= utilization MAX_UTILIZATION) ERR_INVALID_UTILIZATION)
    (let (
      (borrow-rate (calculate-borrow-rate-internal utilization))
      (supply-rate (calculate-supply-rate-internal borrow-rate utilization))
    )
      (asserts! (validate-rate supply-rate) ERR_INVALID_RATE)
      (ok supply-rate)
    )
  )
)

;; Get both borrow and supply rates in one call
(define-read-only (get-interest-rates (total-supplied uint) (total-borrowed uint))
  (match (calculate-utilization-rate total-supplied total-borrowed)
    utilization-rate
      (let (
        (borrow-rate (calculate-borrow-rate-internal utilization-rate))
        (supply-rate (calculate-supply-rate-internal borrow-rate utilization-rate))
      )
        (ok {
          utilization: utilization-rate,
          borrow-rate: borrow-rate,
          supply-rate: supply-rate
        })
      )
    error-value (err error-value)
  )
)

;; Get current rate model parameters
(define-read-only (get-rate-model)
  {
    base-rate: (var-get base-rate),
    slope-1: (var-get slope-1),
    slope-2: (var-get slope-2),
    optimal-utilization: (var-get optimal-utilization),
    reserve-factor: (var-get reserve-factor)
  }
)

;; Get rate history entry
(define-read-only (get-rate-history (index uint))
  (map-get? rate-history index)
)

;; Get current rate history counter
(define-read-only (get-rate-history-counter)
  (var-get rate-history-counter)
)

;; =============================================================================
;; PUBLIC FUNCTIONS - Administrative
;; =============================================================================

;; Update rate model parameters (admin only)
(define-public (set-rate-parameters (new-base uint) (new-slope1 uint) (new-slope2 uint) (new-optimal uint) (new-reserve uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> new-optimal u0) ERR_INVALID_PARAMETER)
    (asserts! (<= new-optimal MAX_UTILIZATION) ERR_INVALID_PARAMETER)
    (asserts! (< new-reserve MAX_UTILIZATION) ERR_INVALID_PARAMETER)
    (var-set base-rate new-base)
    (var-set slope-1 new-slope1)
    (var-set slope-2 new-slope2)
    (var-set optimal-utilization new-optimal)
    (var-set reserve-factor new-reserve)
    (ok true)
  )
)

;; Record rate calculation with storage
(define-public (record-rate-calculation (total-supplied uint) (total-borrowed uint))
  (match (get-interest-rates total-supplied total-borrowed)
    rates
      (begin
        (store-rate-history 
          (get utilization rates)
          (get borrow-rate rates)
          (get supply-rate rates)
        )
        (ok rates)
      )
    error-value (err error-value)
  )
)

