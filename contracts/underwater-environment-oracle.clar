;; Underwater Environment Oracle Contract
;; Monitors subsea environmental conditions for underwater data centers
;; Tracks pressure, temperature, corrosion, salinity, and water quality metrics

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-DATA (err u400))
(define-constant ERR-SENSOR-NOT-FOUND (err u404))
(define-constant ERR-READING-EXISTS (err u409))
(define-constant ERR-INVALID-THRESHOLD (err u422))

;; Pressure thresholds (in PSI)
(define-constant MIN-SAFE-PRESSURE u100)
(define-constant MAX-SAFE-PRESSURE u500)

;; Temperature thresholds (in Celsius * 10)
(define-constant MIN-SAFE-TEMP u20)
(define-constant MAX-SAFE-TEMP u350)

;; Corrosion level thresholds (0-100 scale)
(define-constant MAX-SAFE-CORROSION u30)

;; Salinity thresholds (PPT * 10)
(define-constant MIN-SALINITY u300)
(define-constant MAX-SALINITY u380)

;; Data Variables
(define-data-var total-sensors uint u0)
(define-data-var total-readings uint u0)
(define-data-var emergency-alerts uint u0)
(define-data-var contract-admin principal CONTRACT-OWNER)

;; Data Maps
(define-map sensors
    { sensor-id: uint }
    {
        location: (string-ascii 100),
        sensor-type: (string-ascii 50),
        installation-date: uint,
        last-calibration: uint,
        is-active: bool,
        owner: principal
    }
)

(define-map environmental-readings
    { sensor-id: uint, timestamp: uint }
    {
        pressure: uint,
        temperature: uint,
        corrosion-level: uint,
        salinity: uint,
        ph-level: uint,
        dissolved-oxygen: uint,
        turbidity: uint,
        is-critical: bool
    }
)

(define-map sensor-thresholds
    { sensor-id: uint }
    {
        pressure-min: uint,
        pressure-max: uint,
        temp-min: uint,
        temp-max: uint,
        max-corrosion: uint,
        min-salinity: uint,
        max-salinity: uint
    }
)

(define-map daily-summaries
    { date: uint }
    {
        total-readings: uint,
        critical-readings: uint,
        avg-pressure: uint,
        avg-temperature: uint,
        max-corrosion: uint,
        alerts-generated: uint
    }
)

(define-map authorized-operators
    { operator: principal }
    { authorized: bool, permissions: uint }
)

;; Private Functions

(define-private (is-authorized (operator principal))
    (or 
        (is-eq operator (var-get contract-admin))
        (default-to false (get authorized (map-get? authorized-operators { operator: operator })))
    )
)

(define-private (validate-environmental-data (pressure uint) (temperature uint) (corrosion uint) (salinity uint))
    (and
        (> pressure u0)
        (< pressure u1000)
        (> temperature u0)
        (< temperature u500)
        (<= corrosion u100)
        (> salinity u0)
        (< salinity u500)
    )
)

(define-private (is-reading-critical (pressure uint) (temperature uint) (corrosion uint) (salinity uint))
    (or
        (< pressure MIN-SAFE-PRESSURE)
        (> pressure MAX-SAFE-PRESSURE)
        (< temperature MIN-SAFE-TEMP)
        (> temperature MAX-SAFE-TEMP)
        (> corrosion MAX-SAFE-CORROSION)
        (< salinity MIN-SALINITY)
        (> salinity MAX-SALINITY)
    )
)

(define-private (update-daily-summary (date uint) (is-critical bool))
    (let (
        (current-summary (default-to 
            { total-readings: u0, critical-readings: u0, avg-pressure: u0, avg-temperature: u0, max-corrosion: u0, alerts-generated: u0 }
            (map-get? daily-summaries { date: date })
        ))
    )
        (map-set daily-summaries { date: date }
            (merge current-summary {
                total-readings: (+ (get total-readings current-summary) u1),
                critical-readings: (if is-critical (+ (get critical-readings current-summary) u1) (get critical-readings current-summary))
            })
        )
    )
)

;; Public Functions

(define-public (register-sensor (location (string-ascii 100)) (sensor-type (string-ascii 50)))
    (let (
        (new-sensor-id (+ (var-get total-sensors) u1))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (> (len location) u0) ERR-INVALID-DATA)
        (asserts! (> (len sensor-type) u0) ERR-INVALID-DATA)
        
        (map-set sensors { sensor-id: new-sensor-id }
            {
                location: location,
                sensor-type: sensor-type,
                installation-date: stacks-block-height,
                last-calibration: stacks-block-height,
                is-active: true,
                owner: tx-sender
            }
        )
        
        ;; Set default thresholds
        (map-set sensor-thresholds { sensor-id: new-sensor-id }
            {
                pressure-min: MIN-SAFE-PRESSURE,
                pressure-max: MAX-SAFE-PRESSURE,
                temp-min: MIN-SAFE-TEMP,
                temp-max: MAX-SAFE-TEMP,
                max-corrosion: MAX-SAFE-CORROSION,
                min-salinity: MIN-SALINITY,
                max-salinity: MAX-SALINITY
            }
        )
        
        (var-set total-sensors new-sensor-id)
        (ok new-sensor-id)
    )
)

(define-public (record-environmental-reading 
    (sensor-id uint) 
    (pressure uint) 
    (temperature uint) 
    (corrosion-level uint) 
    (salinity uint)
    (ph-level uint)
    (dissolved-oxygen uint)
    (turbidity uint)
)
    (let (
        (timestamp stacks-block-height)
        (is-critical (is-reading-critical pressure temperature corrosion-level salinity))
        (date (/ stacks-block-height u144)) ;; Approximate daily blocks
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? sensors { sensor-id: sensor-id })) ERR-SENSOR-NOT-FOUND)
        (asserts! (validate-environmental-data pressure temperature corrosion-level salinity) ERR-INVALID-DATA)
        (asserts! (is-none (map-get? environmental-readings { sensor-id: sensor-id, timestamp: timestamp })) ERR-READING-EXISTS)
        
        (map-set environmental-readings { sensor-id: sensor-id, timestamp: timestamp }
            {
                pressure: pressure,
                temperature: temperature,
                corrosion-level: corrosion-level,
                salinity: salinity,
                ph-level: ph-level,
                dissolved-oxygen: dissolved-oxygen,
                turbidity: turbidity,
                is-critical: is-critical
            }
        )
        
        (var-set total-readings (+ (var-get total-readings) u1))
        
        ;; Update daily summary
        (update-daily-summary date is-critical)
        
        ;; Increment emergency alerts if critical
        (if is-critical
            (var-set emergency-alerts (+ (var-get emergency-alerts) u1))
            true
        )
        
        (ok { reading-id: (var-get total-readings), is-critical: is-critical })
    )
)

(define-public (update-sensor-thresholds 
    (sensor-id uint)
    (pressure-min uint)
    (pressure-max uint)
    (temp-min uint)
    (temp-max uint)
    (max-corrosion uint)
    (min-salinity uint)
    (max-salinity uint)
)
    (begin
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? sensors { sensor-id: sensor-id })) ERR-SENSOR-NOT-FOUND)
        (asserts! (< pressure-min pressure-max) ERR-INVALID-THRESHOLD)
        (asserts! (< temp-min temp-max) ERR-INVALID-THRESHOLD)
        (asserts! (<= max-corrosion u100) ERR-INVALID-THRESHOLD)
        (asserts! (< min-salinity max-salinity) ERR-INVALID-THRESHOLD)
        
        (map-set sensor-thresholds { sensor-id: sensor-id }
            {
                pressure-min: pressure-min,
                pressure-max: pressure-max,
                temp-min: temp-min,
                temp-max: temp-max,
                max-corrosion: max-corrosion,
                min-salinity: min-salinity,
                max-salinity: max-salinity
            }
        )
        
        (ok true)
    )
)

(define-public (authorize-operator (operator principal) (permissions uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED)
        (map-set authorized-operators { operator: operator }
            { authorized: true, permissions: permissions }
        )
        (ok true)
    )
)

(define-public (deactivate-sensor (sensor-id uint))
    (let (
        (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) ERR-SENSOR-NOT-FOUND))
    )
        (asserts! (is-authorized tx-sender) ERR-UNAUTHORIZED)
        
        (map-set sensors { sensor-id: sensor-id }
            (merge sensor { is-active: false })
        )
        
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-sensor-info (sensor-id uint))
    (map-get? sensors { sensor-id: sensor-id })
)

(define-read-only (get-environmental-reading (sensor-id uint) (timestamp uint))
    (map-get? environmental-readings { sensor-id: sensor-id, timestamp: timestamp })
)

(define-read-only (get-sensor-thresholds (sensor-id uint))
    (map-get? sensor-thresholds { sensor-id: sensor-id })
)

(define-read-only (get-daily-summary (date uint))
    (map-get? daily-summaries { date: date })
)

(define-read-only (get-total-sensors)
    (var-get total-sensors)
)

(define-read-only (get-total-readings)
    (var-get total-readings)
)

(define-read-only (get-emergency-alerts-count)
    (var-get emergency-alerts)
)

(define-read-only (is-operator-authorized (operator principal))
    (is-authorized operator)
)

