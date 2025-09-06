;; lending-pool
;; A comprehensive lending pool contract for STX tokens with supply, borrow,
;; repay functionality and integrated interest rate calculations

;; =============================================================================
;; CONSTANTS - Pool Configuration
;; =============================================================================

;; Minimum deposit amount to prevent dust
(define-constant MIN_DEPOSIT u1000000) ;; 1 STX in microSTX

;; Minimum borrow amount to prevent dust
(define-constant MIN_BORROW u1000000) ;; 1 STX in microSTX

;; Maximum loan-to-value ratio (80%)
(define-constant MAX_LTV u8000) ;; 80% in basis points

;; Liquidation threshold (85%)
(define-constant LIQUIDATION_THRESHOLD u8500) ;; 85% in basis points

;; Liquidation bonus for liquidators (5%)
(define-constant LIQUIDATION_BONUS u500) ;; 5% in basis points

;; Maximum utilization rate (95%)
(define-constant MAX_POOL_UTILIZATION u9500) ;; 95% in basis points

;; Base units for percentage calculations
(define-constant BASIS_POINTS u10000) ;; 100% = 10000 basis points

;; Precision factor for interest calculations
(define-constant PRECISION u1000000) ;; 1e6

;; Seconds per year for interest rate calculations
(define-constant SECONDS_PER_YEAR u31536000)

;; Pool admin
(define-constant POOL_ADMIN tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u2001))
(define-constant ERR_INSUFFICIENT_BALANCE (err u2002))
(define-constant ERR_INVALID_AMOUNT (err u2003))
(define-constant ERR_POOL_UTILIZATION_TOO_HIGH (err u2004))
(define-constant ERR_POSITION_UNHEALTHY (err u2005))
(define-constant ERR_POSITION_HEALTHY (err u2006))
(define-constant ERR_LIQUIDATION_FAILED (err u2007))
(define-constant ERR_CALCULATION_ERROR (err u2008))
(define-constant ERR_USER_NOT_FOUND (err u2009))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u2010))

;; =============================================================================
;; DATA VARIABLES - Pool State
;; =============================================================================

;; Total amount of STX supplied to the pool
(define-data-var total-supplied uint u0)

;; Total amount of STX borrowed from the pool
(define-data-var total-borrowed uint u0)

;; Protocol reserves accumulated from fees
(define-data-var protocol-reserves uint u0)

;; Pool paused state for emergency
(define-data-var pool-paused bool false)

;; Global interest rate index for supply
(define-data-var supply-index uint PRECISION)

;; Global interest rate index for borrow
(define-data-var borrow-index uint PRECISION)

;; Last update timestamp
(define-data-var last-update-time uint u0)

;; =============================================================================
;; DATA MAPS - User Positions and State
;; =============================================================================

;; User supply positions
(define-map user-supplies principal {
  amount: uint,              ;; Supplied amount in microSTX
  supply-index: uint,        ;; Supply index when user last interacted
  last-update: uint,         ;; Timestamp of last update
  accrued-interest: uint     ;; Accrued interest since last update
})

;; User borrow positions
(define-map user-borrows principal {
  amount: uint,              ;; Borrowed amount in microSTX
  collateral: uint,          ;; Collateral amount in microSTX
  borrow-index: uint,        ;; Borrow index when user last interacted
  last-update: uint,         ;; Timestamp of last update
  accrued-interest: uint     ;; Accrued interest debt since last update
})

;; User activity tracking
(define-map user-activity principal {
  first-supply: uint,        ;; First supply timestamp
  first-borrow: uint,        ;; First borrow timestamp
  total-supplied: uint,      ;; Total amount ever supplied
  total-borrowed: uint,      ;; Total amount ever borrowed
  total-repaid: uint         ;; Total amount ever repaid
})

;; Pool utilization history for analytics
(define-map pool-snapshots uint {
  timestamp: uint,
  total-supplied: uint,
  total-borrowed: uint,
  utilization-rate: uint,
  supply-rate: uint,
  borrow-rate: uint
})

;; Counter for pool snapshots
(define-data-var snapshot-counter uint u0)

;; =============================================================================
;; PRIVATE FUNCTIONS - Utility Functions
;; =============================================================================

;; Return minimum of two uints
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; =============================================================================
;; PRIVATE FUNCTIONS - Interest Rate Calculations
;; =============================================================================

;; Calculate current utilization rate
(define-private (get-utilization-rate)
  (let (
    (supplied (var-get total-supplied))
    (borrowed (var-get total-borrowed))
  )
    (if (is-eq supplied u0)
      u0
      (/ (* borrowed BASIS_POINTS) supplied)
    )
  )
)

;; Simple interest rate calculation (internal, no cross-contract calls)
(define-private (calculate-interest-rates (utilization uint))
  (let (
    ;; Base rate: 2% + utilization-based rate
    (base-rate u200) ;; 2% in basis points
    (utilization-multiplier (/ (* utilization u1000) BASIS_POINTS))
    (borrow-rate (+ base-rate utilization-multiplier))
    ;; Supply rate: borrow rate * utilization * (1 - reserve factor)
    (reserve-factor u1000) ;; 10% reserve factor
    (supply-rate (/ (* (* borrow-rate utilization) (- BASIS_POINTS reserve-factor)) (* BASIS_POINTS BASIS_POINTS)))
  )
    { borrow-rate: borrow-rate, supply-rate: supply-rate }
  )
)

;; Calculate compound interest for a time period
(define-private (calculate-compound-interest (principal uint) (rate uint) (time-elapsed uint))
  (let (
    ;; Simple interest calculation: principal * rate * time / (BASIS_POINTS * SECONDS_PER_YEAR)
    (interest (/ (* (* principal rate) time-elapsed) (* BASIS_POINTS SECONDS_PER_YEAR)))
  )
    (+ principal interest)
  )
)

;; Update global interest indices
(define-private (update-interest-indices)
  (let (
    (current-time block-height)
    (last-time (var-get last-update-time))
    (time-elapsed (- current-time last-time))
    (utilization (get-utilization-rate))
    (rates (calculate-interest-rates utilization))
    (supply-rate (get supply-rate rates))
    (borrow-rate (get borrow-rate rates))
  )
    (if (> time-elapsed u0)
      (let (
        (new-supply-index (calculate-compound-interest (var-get supply-index) supply-rate time-elapsed))
        (new-borrow-index (calculate-compound-interest (var-get borrow-index) borrow-rate time-elapsed))
      )
        (var-set supply-index new-supply-index)
        (var-set borrow-index new-borrow-index)
        (var-set last-update-time current-time)
        true
      )
      true
    )
  )
)

;; Update user's accrued interest
(define-private (update-user-supply-interest (user principal))
  (match (map-get? user-supplies user)
    supply-info
      (let (
        (user-supply-index (get supply-index supply-info))
        (current-supply-index (var-get supply-index))
        (amount (get amount supply-info))
        (interest-multiplier (/ current-supply-index user-supply-index))
        (new-amount (/ (* amount interest-multiplier) PRECISION))
        (accrued-interest (- new-amount amount))
      )
        (map-set user-supplies user (merge supply-info {
          amount: new-amount,
          supply-index: current-supply-index,
          last-update: block-height,
          accrued-interest: (+ (get accrued-interest supply-info) accrued-interest)
        }))
        true
      )
    true ;; No supply position exists
  )
)

;; Update user's accrued borrow interest
(define-private (update-user-borrow-interest (user principal))
  (match (map-get? user-borrows user)
    borrow-info
      (let (
        (user-borrow-index (get borrow-index borrow-info))
        (current-borrow-index (var-get borrow-index))
        (amount (get amount borrow-info))
        (interest-multiplier (/ current-borrow-index user-borrow-index))
        (new-amount (/ (* amount interest-multiplier) PRECISION))
        (accrued-interest (- new-amount amount))
      )
        (map-set user-borrows user (merge borrow-info {
          amount: new-amount,
          borrow-index: current-borrow-index,
          last-update: block-height,
          accrued-interest: (+ (get accrued-interest borrow-info) accrued-interest)
        }))
        (var-set total-borrowed (+ (var-get total-borrowed) accrued-interest))
        true
      )
    true ;; No borrow position exists
  )
)

;; Calculate health factor for a position
(define-private (calculate-health-factor (user principal))
  (match (map-get? user-borrows user)
    borrow-info
      (let (
        (collateral (get collateral borrow-info))
        (debt (get amount borrow-info))
      )
        (if (is-eq debt u0)
          u999999 ;; Very high health factor if no debt
          (/ (* collateral LIQUIDATION_THRESHOLD) (* debt BASIS_POINTS))
        )
      )
    u999999 ;; No borrow position
  )
)

;; Store pool snapshot for analytics
(define-private (store-pool-snapshot)
  (let (
    (counter (var-get snapshot-counter))
    (utilization (get-utilization-rate))
    (rates (calculate-interest-rates utilization))
  )
    (map-set pool-snapshots counter {
      timestamp: block-height,
      total-supplied: (var-get total-supplied),
      total-borrowed: (var-get total-borrowed),
      utilization-rate: utilization,
      supply-rate: (get supply-rate rates),
      borrow-rate: (get borrow-rate rates)
    })
    (var-set snapshot-counter (+ counter u1))
    true
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - Core Lending Operations
;; =============================================================================

;; Supply STX to the lending pool
(define-public (supply (amount uint))
  (begin
    (asserts! (not (var-get pool-paused)) ERR_UNAUTHORIZED)
    (asserts! (>= amount MIN_DEPOSIT) ERR_INVALID_AMOUNT)
    
    ;; Update interest indices
    (update-interest-indices)
    
    ;; Update user's existing supply interest
    (update-user-supply-interest tx-sender)
    
    ;; Transfer STX from user to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update user supply position
    (match (map-get? user-supplies tx-sender)
      existing-supply
        (map-set user-supplies tx-sender {
          amount: (+ (get amount existing-supply) amount),
          supply-index: (var-get supply-index),
          last-update: block-height,
          accrued-interest: (get accrued-interest existing-supply)
        })
      ;; Create new supply position
      (map-set user-supplies tx-sender {
        amount: amount,
        supply-index: (var-get supply-index),
        last-update: block-height,
        accrued-interest: u0
      })
    )
    
    ;; Update user activity
    (match (map-get? user-activity tx-sender)
      existing-activity
        (map-set user-activity tx-sender (merge existing-activity {
          total-supplied: (+ (get total-supplied existing-activity) amount)
        }))
      (map-set user-activity tx-sender {
        first-supply: block-height,
        first-borrow: u0,
        total-supplied: amount,
        total-borrowed: u0,
        total-repaid: u0
      })
    )
    
    ;; Update pool totals
    (var-set total-supplied (+ (var-get total-supplied) amount))
    
    ;; Store snapshot
    (store-pool-snapshot)
    
    (ok amount)
  )
)

;; Withdraw STX from the lending pool
(define-public (withdraw (amount uint))
  (begin
    (asserts! (not (var-get pool-paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update interest indices
    (update-interest-indices)
    
    ;; Update user's supply interest
    (update-user-supply-interest tx-sender)
    
    ;; Check user has sufficient supply
    (match (map-get? user-supplies tx-sender)
      supply-info
        (let ((user-balance (get amount supply-info)))
          (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
          
          ;; Check pool has enough liquidity
          (let ((available-liquidity (- (var-get total-supplied) (var-get total-borrowed))))
            (asserts! (>= available-liquidity amount) ERR_INSUFFICIENT_BALANCE)
            
            ;; Update user supply position
            (map-set user-supplies tx-sender (merge supply-info {
              amount: (- user-balance amount),
              last-update: block-height
            }))
            
            ;; Transfer STX to user
            (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
            
            ;; Update pool totals
            (var-set total-supplied (- (var-get total-supplied) amount))
            
            ;; Store snapshot
            (store-pool-snapshot)
            
            (ok amount)
          )
        )
      ERR_USER_NOT_FOUND
    )
  )
)

;; Borrow STX against collateral
(define-public (borrow (amount uint) (collateral-amount uint))
  (begin
    (asserts! (not (var-get pool-paused)) ERR_UNAUTHORIZED)
    (asserts! (>= amount MIN_BORROW) ERR_INVALID_AMOUNT)
    (asserts! (> collateral-amount u0) ERR_INVALID_AMOUNT)
    
    ;; Check pool utilization won't exceed maximum
    (let (
      (new-total-borrowed (+ (var-get total-borrowed) amount))
      (pool-total-supplied (var-get total-supplied))
      (new-utilization (if (is-eq pool-total-supplied u0) u0 (/ (* new-total-borrowed BASIS_POINTS) pool-total-supplied)))
    )
      (asserts! (<= new-utilization MAX_POOL_UTILIZATION) ERR_POOL_UTILIZATION_TOO_HIGH)
      
      ;; Update interest indices
      (update-interest-indices)
      
      ;; Update existing borrow interest if any
      (update-user-borrow-interest tx-sender)
      
      ;; Check loan-to-value ratio
      (let ((ltv (/ (* amount BASIS_POINTS) collateral-amount)))
        (asserts! (<= ltv MAX_LTV) ERR_INSUFFICIENT_COLLATERAL)
        
        ;; Transfer collateral from user to contract
        (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
        
        ;; Update or create user borrow position
        (match (map-get? user-borrows tx-sender)
          existing-borrow
            (map-set user-borrows tx-sender {
              amount: (+ (get amount existing-borrow) amount),
              collateral: (+ (get collateral existing-borrow) collateral-amount),
              borrow-index: (var-get borrow-index),
              last-update: block-height,
              accrued-interest: (get accrued-interest existing-borrow)
            })
          (map-set user-borrows tx-sender {
            amount: amount,
            collateral: collateral-amount,
            borrow-index: (var-get borrow-index),
            last-update: block-height,
            accrued-interest: u0
          })
        )
        
        ;; Update user activity
        (match (map-get? user-activity tx-sender)
          existing-activity
            (map-set user-activity tx-sender (merge existing-activity {
              total-borrowed: (+ (get total-borrowed existing-activity) amount)
            }))
          (map-set user-activity tx-sender {
            first-supply: u0,
            first-borrow: block-height,
            total-supplied: u0,
            total-borrowed: amount,
            total-repaid: u0
          })
        )
        
        ;; Transfer borrowed STX to user
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        
        ;; Update pool totals
        (var-set total-borrowed new-total-borrowed)
        
        ;; Store snapshot
        (store-pool-snapshot)
        
        (ok amount)
      )
    )
  )
)

;; Repay borrowed STX
(define-public (repay (amount uint))
  (begin
    (asserts! (not (var-get pool-paused)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update interest indices
    (update-interest-indices)
    
    ;; Update user's borrow interest
    (update-user-borrow-interest tx-sender)
    
    ;; Check user has borrow position
    (match (map-get? user-borrows tx-sender)
      borrow-info
        (let (
          (debt (get amount borrow-info))
          (collateral (get collateral borrow-info))
          (repay-amount (min amount debt))
        )
          (asserts! (> debt u0) ERR_USER_NOT_FOUND)
          
          ;; Transfer repayment from user to contract
          (try! (stx-transfer? repay-amount tx-sender (as-contract tx-sender)))
          
          ;; Calculate remaining debt and collateral to release
          (let (
            (remaining-debt (- debt repay-amount))
            (collateral-to-release 
              (if (is-eq remaining-debt u0)
                collateral ;; Release all collateral if fully repaid
                (/ (* collateral repay-amount) debt) ;; Proportional release
              )
            )
            (remaining-collateral (- collateral collateral-to-release))
          )
            
            ;; Update user borrow position
            (if (is-eq remaining-debt u0)
              (map-delete user-borrows tx-sender) ;; Delete if fully repaid
              (map-set user-borrows tx-sender (merge borrow-info {
                amount: remaining-debt,
                collateral: remaining-collateral,
                last-update: block-height
              }))
            )
            
            ;; Release collateral to user
            (begin
              (if (> collateral-to-release u0)
                (try! (as-contract (stx-transfer? collateral-to-release tx-sender tx-sender)))
                true
              )
            )
            
            ;; Update user activity
            (match (map-get? user-activity tx-sender)
              existing-activity
                (map-set user-activity tx-sender (merge existing-activity {
                  total-repaid: (+ (get total-repaid existing-activity) repay-amount)
                }))
              ;; Should not happen if user has borrow position, but handle gracefully
              (map-set user-activity tx-sender {
                first-supply: u0,
                first-borrow: u0,
                total-supplied: u0,
                total-borrowed: u0,
                total-repaid: repay-amount
              })
            )
            
            ;; Update pool totals
            (var-set total-borrowed (- (var-get total-borrowed) repay-amount))
            
            ;; Store snapshot
            (store-pool-snapshot)
            
            (ok repay-amount)
          )
        )
      ERR_USER_NOT_FOUND
    )
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS - Pool Information and User Data
;; =============================================================================

;; Get pool statistics
(define-read-only (get-pool-info)
  (let (
    (utilization (get-utilization-rate))
    (rates (calculate-interest-rates utilization))
  )
    {
      total-supplied: (var-get total-supplied),
      total-borrowed: (var-get total-borrowed),
      utilization-rate: utilization,
      supply-rate: (get supply-rate rates),
      borrow-rate: (get borrow-rate rates),
      protocol-reserves: (var-get protocol-reserves),
      available-liquidity: (- (var-get total-supplied) (var-get total-borrowed)),
      pool-paused: (var-get pool-paused)
    }
  )
)

;; Get user supply position
(define-read-only (get-user-supply (user principal))
  (map-get? user-supplies user)
)

;; Get user borrow position
(define-read-only (get-user-borrow (user principal))
  (map-get? user-borrows user)
)

;; Get user activity summary
(define-read-only (get-user-activity (user principal))
  (map-get? user-activity user)
)

;; Get user's complete position (supply + borrow)
(define-read-only (get-user-position (user principal))
  {
    supply: (map-get? user-supplies user),
    borrow: (map-get? user-borrows user),
    activity: (map-get? user-activity user),
    health-factor: (calculate-health-factor user)
  }
)

;; Calculate user's net worth in the protocol
(define-read-only (get-user-net-worth (user principal))
  (let (
    (supply-balance (match (map-get? user-supplies user)
      supply-info (get amount supply-info)
      u0
    ))
    (borrow-balance (match (map-get? user-borrows user)
      borrow-info (+ (get amount borrow-info) (get collateral borrow-info))
      u0
    ))
  )
    (if (>= supply-balance borrow-balance)
      (- supply-balance borrow-balance)
      u0 ;; Net worth can't be negative in this context
    )
  )
)

;; Get pool snapshot by index
(define-read-only (get-pool-snapshot (index uint))
  (map-get? pool-snapshots index)
)

;; Get current snapshot counter
(define-read-only (get-snapshot-counter)
  (var-get snapshot-counter)
)

;; Get current interest indices
(define-read-only (get-interest-indices)
  {
    supply-index: (var-get supply-index),
    borrow-index: (var-get borrow-index),
    last-update-time: (var-get last-update-time)
  }
)

;; Calculate what a user would receive for withdrawing specific amount
(define-read-only (calculate-withdraw-amount (user principal) (amount uint))
  (match (map-get? user-supplies user)
    supply-info
      (let (
        (user-balance (get amount supply-info))
        (available-liquidity (- (var-get total-supplied) (var-get total-borrowed)))
      )
        {
          user-balance: user-balance,
          requested-amount: amount,
          available-amount: (min amount (min user-balance available-liquidity)),
          can-withdraw: (and (>= user-balance amount) (>= available-liquidity amount))
        }
      )
    {
      user-balance: u0,
      requested-amount: amount,
      available-amount: u0,
      can-withdraw: false
    }
  )
)

;; Calculate borrowing capacity for a user given collateral
(define-read-only (calculate-borrow-capacity (collateral-amount uint))
  {
    max-borrow: (/ (* collateral-amount MAX_LTV) BASIS_POINTS),
    ltv-ratio: MAX_LTV,
    collateral-required: collateral-amount
  }
)

;; Check if a position is healthy (above liquidation threshold)
(define-read-only (is-position-healthy (user principal))
  (>= (calculate-health-factor user) BASIS_POINTS)
)

;; =============================================================================
;; ADMINISTRATIVE FUNCTIONS
;; =============================================================================

;; Pause/unpause the pool (admin only)
(define-public (set-pool-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender POOL_ADMIN) ERR_UNAUTHORIZED)
    (var-set pool-paused paused)
    (ok paused)
  )
)

;; Emergency withdraw for admin (only when paused)
(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-eq tx-sender POOL_ADMIN) ERR_UNAUTHORIZED)
    (asserts! (var-get pool-paused) ERR_UNAUTHORIZED)
    (try! (as-contract (stx-transfer? amount tx-sender POOL_ADMIN)))
    (ok amount)
  )
)

