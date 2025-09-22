;; Marine Life Impact Monitor Contract
;; Environmental compliance and ecosystem protection tracking for underwater data centers
;; Monitors marine biodiversity, migration patterns, and regulatory compliance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-DATA (err u400))
(define-constant ERR-SITE-NOT-FOUND (err u404))
(define-constant ERR-ASSESSMENT-EXISTS (err u409))
(define-constant ERR-INVALID-SCORE (err u422))
(define-constant ERR-REGULATORY-VIOLATION (err u403))

;; Impact score thresholds (0-100 scale)
(define-constant MINIMAL-IMPACT-THRESHOLD u20)
(define-constant MODERATE-IMPACT-THRESHOLD u50)
(define-constant HIGH-IMPACT-THRESHOLD u80)

;; Compliance score thresholds
(define-constant MIN-COMPLIANCE-SCORE u70)
(define-constant CRITICAL-COMPLIANCE-SCORE u50)

;; Species protection levels
(define-constant PROTECTED-SPECIES-IMPACT-LIMIT u10)
(define-constant ENDANGERED-SPECIES-IMPACT-LIMIT u5)

;; Data Variables
(define-data-var total-monitoring-sites uint u0)
(define-data-var total-assessments uint u0)
(define-data-var compliance-violations uint u0)
(define-data-var contract-admin principal CONTRACT-OWNER)
(define-data-var baseline-biodiversity-index uint u100)

;; Data Maps
(define-map monitoring-sites
    { site-id: uint }
    {
        location: (string-ascii 100),
        datacenter-id: (string-ascii 50),
        ecosystem-type: (string-ascii 50),
        installation-date: uint,
        monitoring-start: uint,
        is-active: bool,
        operator: principal
    }
)

(define-map biodiversity-assessments
    { site-id: uint, assessment-date: uint }
    {
        fish-population-count: uint,
        coral-coverage-percentage: uint,
        marine-mammal-sightings: uint,
        protected-species-count: uint,
        endangered-species-count: uint,
        migration-disruption-score: uint,
        ecosystem-health-score: uint,
        overall-impact-score: uint
    }
)

(define-map compliance-records
    { site-id: uint, regulation-type: (string-ascii 50), date: uint }
    {
        compliance-score: uint,
        violation-severity: uint,
        remediation-required: bool,
        deadline: uint,
        status: (string-ascii 20),
        inspector: principal
    }
)

(define-map species-tracking
    { site-id: uint, species-name: (string-ascii 100) }
    {
        baseline-population: uint,
        current-population: uint,
        population-trend: int,
        protection-level: uint,
        impact-assessment: uint,
        last-survey: uint
    }
)

(define-map environmental-incidents
    { incident-id: uint }
    {
        site-id: uint,
        incident-type: (string-ascii 50),
        severity-level: uint,
        affected-area: uint,
        species-affected: uint,
        reported-date: uint,
        resolved-date: uint,
        resolution-status: (string-ascii 20)
    }
)

(define-map authorized-inspectors
    { inspector: principal }
    { authorized: bool, certification-level: uint, jurisdiction: (string-ascii 50) }
)

(define-map site-compliance-history
    { site-id: uint }
    {
        total-assessments: uint,
        violations-count: uint,
        average-compliance-score: uint,
        last-inspection: uint,
        certification-status: (string-ascii 20)
    }
)

;; Private Functions

(define-private (is-authorized (operator principal))
    (or 
        (is-eq operator (var-get contract-admin))
        (default-to false (get authorized (map-get? authorized-inspectors { inspector: operator })))
    )
)

(define-private (validate-impact-scores (fish-pop uint) (coral-cov uint) (mammals uint) (migration-score uint) (health-score uint))
    (and
        (<= coral-cov u100)
        (<= migration-score u100)
        (<= health-score u100)
        (> fish-pop u0)
    )
)

(define-private (calculate-overall-impact-score (fish-pop uint) (coral-cov uint) (migration-score uint) (health-score uint) (protected-count uint))
    (let (
        (fish-impact (if (> fish-pop u50) u10 u30))
        (coral-impact (if (> coral-cov u70) u15 u35))
        (migration-impact migration-score)
        (health-impact (- u100 health-score))
        (protection-penalty (if (> protected-count u0) u20 u0))
    )
        (+ fish-impact coral-impact migration-impact health-impact protection-penalty)
    )
)

(define-private (update-compliance-history (site-id uint) (compliance-score uint) (has-violation bool))
    (let (
        (current-history (default-to 
            { total-assessments: u0, violations-count: u0, average-compliance-score: u0, last-inspection: u0, certification-status: "pending" }
            (map-get? site-compliance-history { site-id: site-id })
        ))
        (new-total (+ (get total-assessments current-history) u1))
        (new-violations (if has-violation (+ (get violations-count current-history) u1) (get violations-count current-history)))
        (new-avg-score (/ (+ (* (get average-compliance-score current-history) (get total-assessments current-history)) compliance-score) new-total))
    )
        (map-set site-compliance-history { site-id: site-id }
            {
                total-assessments: new-total,
                violations-count: new-violations,
                average-compliance-score: new-avg-score,
                last-inspection: stacks-block-height,
                certification-status: (if (> new-avg-score MIN-COMPLIANCE-SCORE) "certified" "non-compliant")
            }
        )
    )
)

;; Public Functions

(define-public (register-monitoring-site (location (string-ascii 100)) (datacenter-id (string-ascii 50)) (ecosystem-type (string-ascii 50)))
    (let (
        (new-site-id (+ (var-get total-monitoring-sites) u1))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> (len location) u0) ERR-INVALID-DATA)
        (asserts! (> (len datacenter-id) u0) ERR-INVALID-DATA)
        
        (map-set monitoring-sites { site-id: new-site-id }
            {
                location: location,
                datacenter-id: datacenter-id,
                ecosystem-type: ecosystem-type,
                installation-date: stacks-block-height,
                monitoring-start: stacks-block-height,
                is-active: true,
                operator: tx-sender
            }
        )
        
        ;; Initialize compliance history
        (map-set site-compliance-history { site-id: new-site-id }
            {
                total-assessments: u0,
                violations-count: u0,
                average-compliance-score: u100,
                last-inspection: stacks-block-height,
                certification-status: "pending"
            }
        )
        
        (var-set total-monitoring-sites new-site-id)
        (ok new-site-id)
    )
)

(define-public (record-biodiversity-assessment
    (site-id uint)
    (fish-population-count uint)
    (coral-coverage-percentage uint)
    (marine-mammal-sightings uint)
    (protected-species-count uint)
    (endangered-species-count uint)
    (migration-disruption-score uint)
    (ecosystem-health-score uint)
)
    (let (
        (assessment-date stacks-block-height)
        (overall-impact (calculate-overall-impact-score fish-population-count coral-coverage-percentage migration-disruption-score ecosystem-health-score protected-species-count))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? monitoring-sites { site-id: site-id })) ERR-SITE-NOT-FOUND)
        (asserts! (validate-impact-scores fish-population-count coral-coverage-percentage marine-mammal-sightings migration-disruption-score ecosystem-health-score) ERR-INVALID-DATA)
        (asserts! (is-none (map-get? biodiversity-assessments { site-id: site-id, assessment-date: assessment-date })) ERR-ASSESSMENT-EXISTS)
        
        (map-set biodiversity-assessments { site-id: site-id, assessment-date: assessment-date }
            {
                fish-population-count: fish-population-count,
                coral-coverage-percentage: coral-coverage-percentage,
                marine-mammal-sightings: marine-mammal-sightings,
                protected-species-count: protected-species-count,
                endangered-species-count: endangered-species-count,
                migration-disruption-score: migration-disruption-score,
                ecosystem-health-score: ecosystem-health-score,
                overall-impact-score: overall-impact
            }
        )
        
        (var-set total-assessments (+ (var-get total-assessments) u1))
        
        ;; Check for critical impact on endangered species
        (if (and (> endangered-species-count u0) (> overall-impact ENDANGERED-SPECIES-IMPACT-LIMIT))
            (var-set compliance-violations (+ (var-get compliance-violations) u1))
            true
        )
        
        (ok { assessment-id: (var-get total-assessments), overall-impact-score: overall-impact })
    )
)

(define-public (record-compliance-assessment
    (site-id uint)
    (regulation-type (string-ascii 50))
    (compliance-score uint)
    (violation-severity uint)
    (remediation-required bool)
    (deadline uint)
)
    (let (
        (assessment-date stacks-block-height)
        (has-violation (< compliance-score MIN-COMPLIANCE-SCORE))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? monitoring-sites { site-id: site-id })) ERR-SITE-NOT-FOUND)
        (asserts! (<= compliance-score u100) ERR-INVALID-SCORE)
        (asserts! (<= violation-severity u10) ERR-INVALID-SCORE)
        
        (map-set compliance-records { site-id: site-id, regulation-type: regulation-type, date: assessment-date }
            {
                compliance-score: compliance-score,
                violation-severity: violation-severity,
                remediation-required: remediation-required,
                deadline: deadline,
                status: (if has-violation "violation" "compliant"),
                inspector: tx-sender
            }
        )
        
        ;; Update compliance history
        (update-compliance-history site-id compliance-score has-violation)
        
        ;; Increment violations if applicable
        (if has-violation
            (var-set compliance-violations (+ (var-get compliance-violations) u1))
            true
        )
        
        (ok { compliance-status: (if has-violation "violation" "compliant"), score: compliance-score })
    )
)

(define-public (track-species-population
    (site-id uint)
    (species-name (string-ascii 100))
    (current-population uint)
    (protection-level uint)
    (baseline-population uint)
)
    (let (
        (population-trend (- (to-int current-population) (to-int baseline-population)))
        (impact-level (if (< current-population (/ baseline-population u2)) u80 u20))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? monitoring-sites { site-id: site-id })) ERR-SITE-NOT-FOUND)
        (asserts! (> (len species-name) u0) ERR-INVALID-DATA)
        (asserts! (<= protection-level u5) ERR-INVALID-DATA)
        
        (map-set species-tracking { site-id: site-id, species-name: species-name }
            {
                baseline-population: baseline-population,
                current-population: current-population,
                population-trend: population-trend,
                protection-level: protection-level,
                impact-assessment: impact-level,
                last-survey: stacks-block-height
            }
        )
        
        (ok { population-trend: population-trend, impact-level: impact-level })
    )
)

(define-public (report-environmental-incident
    (site-id uint)
    (incident-type (string-ascii 50))
    (severity-level uint)
    (affected-area uint)
    (species-affected uint)
)
    (let (
        (incident-id (+ (var-get total-assessments) u1))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? monitoring-sites { site-id: site-id })) ERR-SITE-NOT-FOUND)
        (asserts! (<= severity-level u10) ERR-INVALID-DATA)
        (asserts! (> (len incident-type) u0) ERR-INVALID-DATA)
        
        (map-set environmental-incidents { incident-id: incident-id }
            {
                site-id: site-id,
                incident-type: incident-type,
                severity-level: severity-level,
                affected-area: affected-area,
                species-affected: species-affected,
                reported-date: stacks-block-height,
                resolved-date: u0,
                resolution-status: "reported"
            }
        )
        
        ;; Increment violations for high-severity incidents
        (if (> severity-level u7)
            (var-set compliance-violations (+ (var-get compliance-violations) u1))
            true
        )
        
        (ok incident-id)
    )
)

(define-public (authorize-inspector (inspector principal) (certification-level uint) (jurisdiction (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
        (map-set authorized-inspectors { inspector: inspector }
            { authorized: true, certification-level: certification-level, jurisdiction: jurisdiction }
        )
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-site-info (site-id uint))
    (map-get? monitoring-sites { site-id: site-id })
)

(define-read-only (get-biodiversity-assessment (site-id uint) (assessment-date uint))
    (map-get? biodiversity-assessments { site-id: site-id, assessment-date: assessment-date })
)

(define-read-only (get-compliance-record (site-id uint) (regulation-type (string-ascii 50)) (date uint))
    (map-get? compliance-records { site-id: site-id, regulation-type: regulation-type, date: date })
)

(define-read-only (get-species-tracking (site-id uint) (species-name (string-ascii 100)))
    (map-get? species-tracking { site-id: site-id, species-name: species-name })
)

(define-read-only (get-environmental-incident (incident-id uint))
    (map-get? environmental-incidents { incident-id: incident-id })
)

(define-read-only (get-site-compliance-history (site-id uint))
    (map-get? site-compliance-history { site-id: site-id })
)

(define-read-only (get-total-monitoring-sites)
    (var-get total-monitoring-sites)
)

(define-read-only (get-total-assessments)
    (var-get total-assessments)
)

(define-read-only (get-compliance-violations-count)
    (var-get compliance-violations)
)

(define-read-only (is-inspector-authorized (inspector principal))
    (is-authorized inspector)
)

