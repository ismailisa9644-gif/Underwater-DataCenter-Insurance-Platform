;; DataCenter Failure Processor Contract
;; Automated processing and validation of underwater data center insurance claims
;; Handles equipment failure detection, damage assessment, and payout calculations

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-DATA (err u400))
(define-constant ERR-CLAIM-NOT-FOUND (err u404))
(define-constant ERR-CLAIM-EXISTS (err u409))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-CLAIM-EXPIRED (err u408))
(define-constant ERR-INVALID-POLICY (err u422))
(define-constant ERR-PROCESSING-ERROR (err u500))

;; Failure severity levels (1-10 scale)
(define-constant MINOR-FAILURE-THRESHOLD u3)
(define-constant MAJOR-FAILURE-THRESHOLD u7)
(define-constant CRITICAL-FAILURE-THRESHOLD u9)

;; Coverage percentages based on failure severity
(define-constant MINOR-COVERAGE-PERCENT u60)
(define-constant MAJOR-COVERAGE-PERCENT u80)
(define-constant CRITICAL-COVERAGE-PERCENT u100)

;; Policy limits and deductibles (in microSTX)
(define-constant MAX-CLAIM-AMOUNT u10000000000) ;; 10,000 STX
(define-constant STANDARD-DEDUCTIBLE u100000000) ;; 100 STX
(define-constant EMERGENCY-PROCESSING-FEE u10000000) ;; 10 STX

;; Time limits (in blocks)
(define-constant CLAIM-PROCESSING-DEADLINE u1008) ;; ~1 week
(define-constant APPEAL-DEADLINE u2016) ;; ~2 weeks
(define-constant POLICY-RENEWAL_PERIOD u144000) ;; ~100 days

;; Data Variables
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var insurance-fund uint u0)
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var processing-fee uint EMERGENCY-PROCESSING-FEE)

;; Data Maps
(define-map insurance-policies
    { policy-id: uint }
    {
        datacenter-id: (string-ascii 50),
        policyholder: principal,
        coverage-amount: uint,
        deductible: uint,
        premium-paid: uint,
        policy-start: uint,
        policy-end: uint,
        is-active: bool,
        risk-factors: uint
    }
)

(define-map failure-claims
    { claim-id: uint }
    {
        policy-id: uint,
        datacenter-id: (string-ascii 50),
        claimant: principal,
        failure-type: (string-ascii 50),
        severity-level: uint,
        environmental-correlation: bool,
        estimated-damage: uint,
        claim-amount: uint,
        submission-date: uint,
        processing-status: (string-ascii 20),
        approval-status: (string-ascii 20)
    }
)

(define-map claim-assessments
    { claim-id: uint }
    {
        assessor: principal,
        assessment-date: uint,
        damage-validation: bool,
        environmental-factor-score: uint,
        coverage-percentage: uint,
        approved-amount: uint,
        rejection-reason: (string-ascii 100),
        requires-manual-review: bool
    }
)

(define-map equipment-failures
    { datacenter-id: (string-ascii 50), failure-date: uint }
    {
        equipment-type: (string-ascii 50),
        failure-cause: (string-ascii 100),
        pressure-at-failure: uint,
        temperature-at-failure: uint,
        corrosion-level: uint,
        age-of-equipment: uint,
        maintenance-status: (string-ascii 20),
        predicted-vs-actual: int
    }
)

(define-map payout-records
    { payout-id: uint }
    {
        claim-id: uint,
        recipient: principal,
        amount: uint,
        payout-date: uint,
        transaction-status: (string-ascii 20),
        processing-fee-charged: uint
    }
)

(define-map authorized-assessors
    { assessor: principal }
    { 
        authorized: bool, 
        expertise-level: uint,
        assessments-completed: uint,
        accuracy-rating: uint
    }
)

(define-map risk-profiles
    { datacenter-id: (string-ascii 50) }
    {
        installation-depth: uint,
        equipment-age: uint,
        maintenance-frequency: uint,
        environmental-risk-score: uint,
        historical-failure-rate: uint,
        insurance-tier: uint
    }
)

;; Private Functions

(define-private (is-authorized (operator principal))
    (or 
        (is-eq operator (var-get contract-admin))
        (default-to false (get authorized (map-get? authorized-assessors { assessor: operator })))
    )
)

(define-private (calculate-coverage-percentage (severity uint) (environmental-corr bool) (risk-factors uint))
    (let (
        (base-coverage (if (<= severity MINOR-FAILURE-THRESHOLD)
                          MINOR-COVERAGE-PERCENT
                          (if (<= severity MAJOR-FAILURE-THRESHOLD)
                              MAJOR-COVERAGE-PERCENT
                              CRITICAL-COVERAGE-PERCENT)))
        (environmental-bonus (if environmental-corr u10 u0))
        (risk-penalty (if (> risk-factors u5) u10 u0))
    )
        (- (+ base-coverage environmental-bonus) risk-penalty)
    )
)

(define-private (validate-claim-data (policy-id uint) (severity uint) (damage-estimate uint))
    (let (
        (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) false))
    )
        (and
            (get is-active policy)
            (> (get policy-end policy) stacks-block-height)
            (<= severity u10)
            (> damage-estimate u0)
            (<= damage-estimate (get coverage-amount policy))
        )
    )
)

(define-private (calculate-payout-amount (claim-amount uint) (coverage-percentage uint) (deductible uint))
    (let (
        (covered-amount (/ (* claim-amount coverage-percentage) u100))
        (payout-after-deductible (if (> covered-amount deductible) (- covered-amount deductible) u0))
    )
        (if (> payout-after-deductible MAX-CLAIM-AMOUNT)
            MAX-CLAIM-AMOUNT
            payout-after-deductible
        )
    )
)

(define-private (update-risk-profile (datacenter-id (string-ascii 50)) (failure-severity uint))
    (let (
        (current-profile (default-to 
            { installation-depth: u0, equipment-age: u0, maintenance-frequency: u0, environmental-risk-score: u0, historical-failure-rate: u0, insurance-tier: u1 }
            (map-get? risk-profiles { datacenter-id: datacenter-id })
        ))
        (new-failure-rate (+ (get historical-failure-rate current-profile) failure-severity))
        (new-risk-score (+ (get environmental-risk-score current-profile) (if (> failure-severity u7) u5 u1)))
    )
        (map-set risk-profiles { datacenter-id: datacenter-id }
            (merge current-profile {
                historical-failure-rate: new-failure-rate,
                environmental-risk-score: new-risk-score,
                insurance-tier: (if (> new-risk-score u50) u3 (if (> new-risk-score u25) u2 u1))
            })
        )
    )
)

;; Public Functions

(define-public (create-insurance-policy
    (datacenter-id (string-ascii 50))
    (coverage-amount uint)
    (deductible uint)
    (premium-amount uint)
    (policy-duration uint)
)
    (let (
        (new-policy-id (+ (var-get total-claims) u1))
        (policy-end (+ stacks-block-height policy-duration))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> coverage-amount u0) ERR-INVALID-DATA)
        (asserts! (<= coverage-amount MAX-CLAIM-AMOUNT) ERR-INVALID-DATA)
        (asserts! (> premium-amount u0) ERR-INVALID-DATA)
        (asserts! (> policy-duration u0) ERR-INVALID-DATA)
        
        (map-set insurance-policies { policy-id: new-policy-id }
            {
                datacenter-id: datacenter-id,
                policyholder: tx-sender,
                coverage-amount: coverage-amount,
                deductible: deductible,
                premium-paid: premium-amount,
                policy-start: stacks-block-height,
                policy-end: policy-end,
                is-active: true,
                risk-factors: u3
            }
        )
        
        ;; Initialize risk profile if not exists
        (if (is-none (map-get? risk-profiles { datacenter-id: datacenter-id }))
            (map-set risk-profiles { datacenter-id: datacenter-id }
                {
                    installation-depth: u0,
                    equipment-age: u0,
                    maintenance-frequency: u12,
                    environmental-risk-score: u10,
                    historical-failure-rate: u0,
                    insurance-tier: u1
                }
            )
            true
        )
        
        ;; Add premium to insurance fund
        (var-set insurance-fund (+ (var-get insurance-fund) premium-amount))
        
        (ok new-policy-id)
    )
)

(define-public (submit-failure-claim
    (policy-id uint)
    (datacenter-id (string-ascii 50))
    (failure-type (string-ascii 50))
    (severity-level uint)
    (environmental-correlation bool)
    (estimated-damage uint)
    (claim-amount uint)
)
    (let (
        (new-claim-id (+ (var-get total-claims) u1))
    )
        (asserts! (validate-claim-data policy-id severity-level estimated-damage) ERR-INVALID-POLICY)
        (asserts! (> (len failure-type) u0) ERR-INVALID-DATA)
        (asserts! (> claim-amount u0) ERR-INVALID-DATA)
        
        (map-set failure-claims { claim-id: new-claim-id }
            {
                policy-id: policy-id,
                datacenter-id: datacenter-id,
                claimant: tx-sender,
                failure-type: failure-type,
                severity-level: severity-level,
                environmental-correlation: environmental-correlation,
                estimated-damage: estimated-damage,
                claim-amount: claim-amount,
                submission-date: stacks-block-height,
                processing-status: "submitted",
                approval-status: "pending"
            }
        )
        
        (var-set total-claims new-claim-id)
        
        ;; Update risk profile
        (update-risk-profile datacenter-id severity-level)
        
        (ok new-claim-id)
    )
)

(define-public (assess-claim
    (claim-id uint)
    (damage-validation bool)
    (environmental-factor-score uint)
    (requires-manual-review bool)
)
    (let (
        (claim (unwrap! (map-get? failure-claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
        (policy (unwrap! (map-get? insurance-policies { policy-id: (get policy-id claim) }) ERR-INVALID-POLICY))
        (coverage-pct (calculate-coverage-percentage 
                        (get severity-level claim) 
                        (get environmental-correlation claim)
                        (get risk-factors policy)))
        (approved-amount (if damage-validation
                           (calculate-payout-amount 
                             (get claim-amount claim) 
                             coverage-pct 
                             (get deductible policy))
                           u0))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (<= environmental-factor-score u100) ERR-INVALID-DATA)
        
        (map-set claim-assessments { claim-id: claim-id }
            {
                assessor: tx-sender,
                assessment-date: stacks-block-height,
                damage-validation: damage-validation,
                environmental-factor-score: environmental-factor-score,
                coverage-percentage: coverage-pct,
                approved-amount: approved-amount,
                rejection-reason: (if damage-validation "" "Damage validation failed"),
                requires-manual-review: requires-manual-review
            }
        )
        
        ;; Update claim status
        (map-set failure-claims { claim-id: claim-id }
            (merge claim {
                processing-status: "assessed",
                approval-status: (if damage-validation 
                                   (if requires-manual-review "manual-review" "approved")
                                   "rejected")
            })
        )
        
        (ok { approved-amount: approved-amount, coverage-percentage: coverage-pct })
    )
)

(define-public (process-payout (claim-id uint))
    (let (
        (claim (unwrap! (map-get? failure-claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
        (assessment (unwrap! (map-get? claim-assessments { claim-id: claim-id }) ERR-PROCESSING-ERROR))
        (payout-amount (get approved-amount assessment))
        (fee (var-get processing-fee))
        (total-required (+ payout-amount fee))
        (new-payout-id (+ (var-get total-payouts) u1))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get approval-status claim) "approved") ERR-PROCESSING-ERROR)
        (asserts! (> payout-amount u0) ERR-PROCESSING-ERROR)
        (asserts! (>= (var-get insurance-fund) total-required) ERR-INSUFFICIENT-FUNDS)
        
        (map-set payout-records { payout-id: new-payout-id }
            {
                claim-id: claim-id,
                recipient: (get claimant claim),
                amount: payout-amount,
                payout-date: stacks-block-height,
                transaction-status: "completed",
                processing-fee-charged: fee
            }
        )
        
        ;; Update claim status
        (map-set failure-claims { claim-id: claim-id }
            (merge claim { processing-status: "paid" })
        )
        
        ;; Deduct from insurance fund
        (var-set insurance-fund (- (var-get insurance-fund) total-required))
        (var-set total-payouts (+ (var-get total-payouts) payout-amount))
        
        (ok { payout-id: new-payout-id, amount: payout-amount, fee: fee })
    )
)

(define-public (record-equipment-failure
    (datacenter-id (string-ascii 50))
    (equipment-type (string-ascii 50))
    (failure-cause (string-ascii 100))
    (pressure-at-failure uint)
    (temperature-at-failure uint)
    (corrosion-level uint)
    (age-of-equipment uint)
    (maintenance-status (string-ascii 20))
)
    (begin
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> (len equipment-type) u0) ERR-INVALID-DATA)
        (asserts! (> (len failure-cause) u0) ERR-INVALID-DATA)
        
        (map-set equipment-failures { datacenter-id: datacenter-id, failure-date: stacks-block-height }
            {
                equipment-type: equipment-type,
                failure-cause: failure-cause,
                pressure-at-failure: pressure-at-failure,
                temperature-at-failure: temperature-at-failure,
                corrosion-level: corrosion-level,
                age-of-equipment: age-of-equipment,
                maintenance-status: maintenance-status,
                predicted-vs-actual: 0
            }
        )
        
        (ok true)
    )
)

(define-public (authorize-assessor (assessor principal) (expertise-level uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
        (map-set authorized-assessors { assessor: assessor }
            { 
                authorized: true, 
                expertise-level: expertise-level,
                assessments-completed: u0,
                accuracy-rating: u100
            }
        )
        (ok true)
    )
)

(define-public (fund-insurance-pool (amount uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
        (asserts! (> amount u0) ERR-INVALID-DATA)
        (var-set insurance-fund (+ (var-get insurance-fund) amount))
        (ok (var-get insurance-fund))
    )
)

;; Read-only Functions

(define-read-only (get-policy-info (policy-id uint))
    (map-get? insurance-policies { policy-id: policy-id })
)

(define-read-only (get-claim-info (claim-id uint))
    (map-get? failure-claims { claim-id: claim-id })
)

(define-read-only (get-claim-assessment (claim-id uint))
    (map-get? claim-assessments { claim-id: claim-id })
)

(define-read-only (get-equipment-failure (datacenter-id (string-ascii 50)) (failure-date uint))
    (map-get? equipment-failures { datacenter-id: datacenter-id, failure-date: failure-date })
)

(define-read-only (get-payout-record (payout-id uint))
    (map-get? payout-records { payout-id: payout-id })
)

(define-read-only (get-risk-profile (datacenter-id (string-ascii 50)))
    (map-get? risk-profiles { datacenter-id: datacenter-id })
)

(define-read-only (get-total-claims)
    (var-get total-claims)
)

(define-read-only (get-total-payouts)
    (var-get total-payouts)
)

(define-read-only (get-insurance-fund-balance)
    (var-get insurance-fund)
)

(define-read-only (is-assessor-authorized (assessor principal))
    (is-authorized assessor)
)

