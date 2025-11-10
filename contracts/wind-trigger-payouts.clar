;; Wind Trigger Payouts
;; Payout tiers for 1-min sustained and gust thresholds
;; Automatically calculates and triggers payments based on wind speeds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-policy-not-found (err u301))
(define-constant err-insufficient-funds (err u302))
(define-constant err-already-paid (err u303))
(define-constant err-unauthorized (err u304))
(define-constant err-invalid-policy (err u305))
(define-constant err-policy-expired (err u306))
(define-constant err-below-threshold (err u307))
(define-constant err-transfer-failed (err u308))

;; Wind thresholds (knots)
(define-constant tier1-threshold u34)  ;; Tropical storm
(define-constant tier2-threshold u64)  ;; Hurricane Cat 1-2
(define-constant tier3-threshold u96)  ;; Major hurricane Cat 3+
(define-constant tier4-threshold u130) ;; Extreme Cat 5

;; Payout multipliers (scaled by 100)
(define-constant tier1-multiplier u100) ;; 1.0x
(define-constant tier2-multiplier u200) ;; 2.0x
(define-constant tier3-multiplier u400) ;; 4.0x
(define-constant tier4-multiplier u800) ;; 8.0x
(define-constant gust-bonus-multiplier u130) ;; 1.3x for gusts

;; Data Variables
(define-data-var next-policy-id uint u1)
(define-data-var total-policies uint u0)
(define-data-var total-payouts-made uint u0)
(define-data-var total-payout-amount uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps
;; Policy information
(define-map policies
  { policy-id: uint }
  {
    beneficiary: principal,
    coverage-amount: uint,
    location-lat: int,
    location-lon: int,
    storm-id: (string-ascii 20),
    start-date: uint,
    end-date: uint,
    premium-paid: uint,
    active: bool,
    created-by: principal,
    created-at: uint
  }
)

;; Payout records
(define-map payout-records
  { policy-id: uint, payout-id: uint }
  {
    wind-speed: uint,
    gust-speed: uint,
    tier-reached: uint,
    payout-amount: uint,
    triggered-at: uint,
    paid-at: uint,
    paid: bool
  }
)

;; Policy payout counter
(define-map policy-payout-count
  { policy-id: uint }
  { count: uint }
)

;; Beneficiary policy list
(define-map beneficiary-policies
  { beneficiary: principal, index: uint }
  { policy-id: uint }
)

;; Evaluator permissions
(define-map evaluator-permissions
  { evaluator: principal }
  { authorized: bool, added-at: uint }
)

;; Private Functions

(define-private (is-authorized-evaluator (caller principal))
  (or
    (is-eq caller contract-owner)
    (default-to false (get authorized (map-get? evaluator-permissions { evaluator: caller })))
  )
)

(define-private (policy-exists (policy-id uint))
  (is-some (map-get? policies { policy-id: policy-id }))
)

(define-private (is-policy-active (policy-data {beneficiary: principal, coverage-amount: uint, location-lat: int, location-lon: int, storm-id: (string-ascii 20), start-date: uint, end-date: uint, premium-paid: uint, active: bool, created-by: principal, created-at: uint}))
  (and
    (get active policy-data)
    (>= stacks-block-height (get start-date policy-data))
    (<= stacks-block-height (get end-date policy-data))
  )
)

;; Calculate payout tier based on wind speed
(define-private (calculate-tier (wind-speed uint))
  (if (>= wind-speed tier4-threshold)
    u4
    (if (>= wind-speed tier3-threshold)
      u3
      (if (>= wind-speed tier2-threshold)
        u2
        (if (>= wind-speed tier1-threshold)
          u1
          u0
        )
      )
    )
  )
)

;; Get multiplier for tier
(define-private (get-tier-multiplier (tier uint))
  (if (is-eq tier u4)
    tier4-multiplier
    (if (is-eq tier u3)
      tier3-multiplier
      (if (is-eq tier u2)
        tier2-multiplier
        (if (is-eq tier u1)
          tier1-multiplier
          u0
        )
      )
    )
  )
)

;; Calculate final payout amount
(define-private (calculate-payout-amount (coverage uint) (tier uint) (has-gust bool))
  (let (
    (base-payout (/ (* coverage (get-tier-multiplier tier)) u100))
  )
    (if has-gust
      (/ (* base-payout gust-bonus-multiplier) u100)
      base-payout
    )
  )
)

;; Public Functions

;; Add evaluator
(define-public (add-evaluator (new-evaluator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set evaluator-permissions
      { evaluator: new-evaluator }
      { authorized: true, added-at: stacks-block-height }
    ))
  )
)

;; Create new policy
(define-public (create-policy
  (beneficiary principal)
  (coverage-amount uint)
  (location-lat int)
  (location-lon int)
  (storm-id (string-ascii 20))
  (duration uint)
  (premium uint)
)
  (let (
    (policy-id (var-get next-policy-id))
    (policy-count (var-get total-policies))
  )
    (asserts! (> coverage-amount u0) err-invalid-policy)
    (asserts! (> duration u0) err-invalid-policy)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set policies
      { policy-id: policy-id }
      {
        beneficiary: beneficiary,
        coverage-amount: coverage-amount,
        location-lat: location-lat,
        location-lon: location-lon,
        storm-id: storm-id,
        start-date: stacks-block-height,
        end-date: (+ stacks-block-height duration),
        premium-paid: premium,
        active: true,
        created-by: tx-sender,
        created-at: stacks-block-height
      }
    )
    
    (map-set beneficiary-policies
      { beneficiary: beneficiary, index: policy-count }
      { policy-id: policy-id }
    )
    
    (map-set policy-payout-count
      { policy-id: policy-id }
      { count: u0 }
    )
    
    (var-set next-policy-id (+ policy-id u1))
    (var-set total-policies (+ policy-count u1))
    (var-set contract-balance (+ (var-get contract-balance) premium))
    
    (ok policy-id)
  )
)

;; Evaluate policy and trigger payout
(define-public (evaluate-policy
  (policy-id uint)
  (wind-speed uint)
  (gust-speed uint)
)
  (let (
    (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    (payout-count-data (unwrap! (map-get? policy-payout-count { policy-id: policy-id }) err-policy-not-found))
    (current-payout-id (get count payout-count-data))
    (tier (calculate-tier wind-speed))
    (has-significant-gust (>= gust-speed (+ wind-speed u10)))
    (payout-amount (calculate-payout-amount (get coverage-amount policy-data) tier has-significant-gust))
  )
    (asserts! (is-authorized-evaluator tx-sender) err-unauthorized)
    (asserts! (is-policy-active policy-data) err-policy-expired)
    (asserts! (> tier u0) err-below-threshold)
    (asserts! (>= (var-get contract-balance) payout-amount) err-insufficient-funds)
    
    (map-set payout-records
      { policy-id: policy-id, payout-id: current-payout-id }
      {
        wind-speed: wind-speed,
        gust-speed: gust-speed,
        tier-reached: tier,
        payout-amount: payout-amount,
        triggered-at: stacks-block-height,
        paid-at: u0,
        paid: false
      }
    )
    
    (map-set policy-payout-count
      { policy-id: policy-id }
      { count: (+ current-payout-id u1) }
    )
    
    (ok { payout-id: current-payout-id, tier: tier, amount: payout-amount })
  )
)

;; Execute payout
(define-public (execute-payout (policy-id uint) (payout-id uint))
  (let (
    (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    (payout-data (unwrap! (map-get? payout-records { policy-id: policy-id, payout-id: payout-id }) err-policy-not-found))
    (payout-amount (get payout-amount payout-data))
  )
    (asserts! (is-authorized-evaluator tx-sender) err-unauthorized)
    (asserts! (not (get paid payout-data)) err-already-paid)
    (asserts! (>= (var-get contract-balance) payout-amount) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get beneficiary policy-data))))
    
    (map-set payout-records
      { policy-id: policy-id, payout-id: payout-id }
      (merge payout-data { paid: true, paid-at: stacks-block-height })
    )
    
    (var-set total-payouts-made (+ (var-get total-payouts-made) u1))
    (var-set total-payout-amount (+ (var-get total-payout-amount) payout-amount))
    (var-set contract-balance (- (var-get contract-balance) payout-amount))
    
    (ok payout-amount)
  )
)

;; Deactivate policy
(define-public (deactivate-policy (policy-id uint))
  (let (
    (policy-data (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
  )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get beneficiary policy-data))) err-unauthorized)
    (ok (map-set policies
      { policy-id: policy-id }
      (merge policy-data { active: false })
    ))
  )
)

;; Deposit funds to contract
(define-public (deposit-funds (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-payout-record (policy-id uint) (payout-id uint))
  (map-get? payout-records { policy-id: policy-id, payout-id: payout-id })
)

(define-read-only (get-policy-payout-count (policy-id uint))
  (map-get? policy-payout-count { policy-id: policy-id })
)

(define-read-only (get-beneficiary-policy (beneficiary principal) (index uint))
  (map-get? beneficiary-policies { beneficiary: beneficiary, index: index })
)

(define-read-only (get-contract-stats)
  (ok {
    total-policies: (var-get total-policies),
    total-payouts: (var-get total-payouts-made),
    total-payout-amount: (var-get total-payout-amount),
    contract-balance: (var-get contract-balance)
  })
)

(define-read-only (estimate-payout (coverage uint) (wind-speed uint) (gust-speed uint))
  (let (
    (tier (calculate-tier wind-speed))
    (has-gust (>= gust-speed (+ wind-speed u10)))
  )
    (ok {
      tier: tier,
      payout: (calculate-payout-amount coverage tier has-gust)
    })
  )
)

(define-read-only (check-threshold (wind-speed uint))
  (ok (calculate-tier wind-speed))
)

(define-read-only (is-evaluator (address principal))
  (is-authorized-evaluator address)
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

