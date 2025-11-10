;; Windfield Reconstruction
;; Holland parametric model to create surface gust swaths
;; Calculates wind speeds at any location based on storm parameters

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-storm-data (err u201))
(define-constant err-invalid-location (err u202))
(define-constant err-calculation-error (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-radius (err u205))
(define-constant err-windfield-not-found (err u206))

;; Physical constants (scaled)
(define-constant earth-radius u6371000) ;; meters
(define-constant pi-scaled u3142) ;; pi * 1000
(define-constant deg-to-rad u1745) ;; (pi/180) * 100000
(define-constant air-density u1225) ;; kg/m^3 * 1000
(define-constant holland-b-default u1500) ;; B parameter * 1000

;; Coordinate precision
(define-constant coord-precision u1000)
(define-constant wind-precision u100)

;; Data Variables
(define-data-var calculation-count uint u0)
(define-data-var authorized-calculators (list 20 principal) (list contract-owner))

;; Data Maps
;; Windfield calculation results
(define-map windfield-results
  { calculation-id: uint }
  {
    storm-id: (string-ascii 20),
    timestamp: uint,
    center-lat: int,
    center-lon: int,
    target-lat: int,
    target-lon: int,
    max-wind: uint,
    central-pressure: uint,
    calculated-wind: uint,
    calculated-gust: uint,
    distance-from-center: uint,
    bearing: uint,
    calculated-by: principal,
    calculated-at: uint
  }
)

;; Wind swath grid storage
(define-map wind-swath-grid
  { storm-id: (string-ascii 20), grid-lat: int, grid-lon: int }
  {
    max-sustained-wind: uint,
    max-gust: uint,
    timestamp: uint,
    quadrant: (string-ascii 2)
  }
)

;; Holland model parameters per storm
(define-map holland-parameters
  { storm-id: (string-ascii 20), timestamp: uint }
  {
    b-parameter: uint,
    rmw: uint,
    environmental-pressure: uint,
    storm-speed: uint,
    surface-roughness: uint
  }
)

;; Calculator permissions
(define-map calculator-permissions
  { calculator: principal }
  { authorized: bool, added-at: uint }
)

;; Private Functions

(define-private (abs-int (value int))
  (if (< value 0) (* value -1) value)
)

(define-private (square-uint (value uint))
  (* value value)
)

(define-private (is-authorized-calculator (caller principal))
  (or 
    (is-eq caller contract-owner)
    (default-to false (get authorized (map-get? calculator-permissions { calculator: caller })))
  )
)

;; Calculate distance between two points (Haversine formula - simplified)
(define-private (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  (let (
    (dlat (abs-int (- lat2 lat1)))
    (dlon (abs-int (- lon2 lon1)))
    (avg-lat (/ (+ lat1 lat2) 2))
  )
    ;; Simplified distance calculation (meters)
    (ok (+ 
      (/ (* (to-uint dlat) u111000) coord-precision)
      (/ (* (to-uint dlon) u85000) coord-precision)
    ))
  )
)

;; Calculate bearing from center to target
(define-private (calculate-bearing (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  (let (
    (dlon (- lon2 lon1))
    (dlat (- lat2 lat1))
  )
    (if (is-eq dlat 0)
      (if (> dlon 0) u90 u270)
      (if (> dlat 0)
        (if (> dlon 0) u45 u315)
        (if (> dlon 0) u135 u225)
      )
    )
  )
)

;; Holland parametric wind model
(define-private (holland-wind-model 
  (max-wind uint)
  (central-pressure uint)
  (distance uint)
  (rmw uint)
  (b-param uint)
)
  (if (is-eq distance u0)
    (ok max-wind)
    (if (< distance rmw)
      ;; Inside RMW - linear increase
      (ok (/ (* max-wind distance) rmw))
      ;; Outside RMW - exponential decay
      (let (
        (ratio (/ (* rmw u1000) distance))
        (decay-factor (/ (* ratio ratio ratio) u1000000))
      )
        (ok (/ (* max-wind decay-factor) u1000))
      )
    )
  )
)

;; Apply gust factor
(define-private (calculate-gust-factor (sustained-wind uint))
  ;; Gust factor typically 1.2-1.3x sustained winds
  (/ (* sustained-wind u125) u100)
)

;; Determine quadrant (NE, SE, SW, NW)
(define-private (get-quadrant (bearing uint))
  (if (<= bearing u90)
    "NE"
    (if (<= bearing u180)
      "SE"
      (if (<= bearing u270)
        "SW"
        "NW"
      )
    )
  )
)

;; Public Functions

;; Add authorized calculator
(define-public (add-calculator (new-calculator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set calculator-permissions
      { calculator: new-calculator }
      { authorized: true, added-at: stacks-block-height }
    ))
  )
)

;; Set Holland parameters for a storm
(define-public (set-holland-parameters
  (storm-id (string-ascii 20))
  (timestamp uint)
  (b-parameter uint)
  (rmw uint)
  (env-pressure uint)
  (storm-speed uint)
  (roughness uint)
)
  (begin
    (asserts! (is-authorized-calculator tx-sender) err-unauthorized)
    (asserts! (> rmw u0) err-invalid-storm-data)
    (ok (map-set holland-parameters
      { storm-id: storm-id, timestamp: timestamp }
      {
        b-parameter: b-parameter,
        rmw: rmw,
        environmental-pressure: env-pressure,
        storm-speed: storm-speed,
        surface-roughness: roughness
      }
    ))
  )
)

;; Calculate wind at specific location
(define-public (calculate-wind-at-location
  (storm-id (string-ascii 20))
  (timestamp uint)
  (center-lat int)
  (center-lon int)
  (target-lat int)
  (target-lon int)
  (max-wind uint)
  (central-pressure uint)
  (rmw uint)
)
  (let (
    (calc-id (var-get calculation-count))
    (distance-result (unwrap! (calculate-distance center-lat center-lon target-lat target-lon) err-calculation-error))
    (bearing (calculate-bearing center-lat center-lon target-lat target-lon))
    (wind-speed (unwrap! (holland-wind-model max-wind central-pressure distance-result rmw holland-b-default) err-calculation-error))
    (gust-speed (calculate-gust-factor wind-speed))
  )
    (asserts! (is-authorized-calculator tx-sender) err-unauthorized)
    
    (map-set windfield-results
      { calculation-id: calc-id }
      {
        storm-id: storm-id,
        timestamp: timestamp,
        center-lat: center-lat,
        center-lon: center-lon,
        target-lat: target-lat,
        target-lon: target-lon,
        max-wind: max-wind,
        central-pressure: central-pressure,
        calculated-wind: wind-speed,
        calculated-gust: gust-speed,
        distance-from-center: distance-result,
        bearing: bearing,
        calculated-by: tx-sender,
        calculated-at: stacks-block-height
      }
    )
    
    (var-set calculation-count (+ calc-id u1))
    (ok { calculation-id: calc-id, wind-speed: wind-speed, gust-speed: gust-speed })
  )
)

;; Store wind swath grid point
(define-public (store-swath-point
  (storm-id (string-ascii 20))
  (grid-lat int)
  (grid-lon int)
  (sustained-wind uint)
  (gust-wind uint)
  (timestamp uint)
  (bearing uint)
)
  (begin
    (asserts! (is-authorized-calculator tx-sender) err-unauthorized)
    (ok (map-set wind-swath-grid
      { storm-id: storm-id, grid-lat: grid-lat, grid-lon: grid-lon }
      {
        max-sustained-wind: sustained-wind,
        max-gust: gust-wind,
        timestamp: timestamp,
        quadrant: (get-quadrant bearing)
      }
    ))
  )
)

;; Read-only Functions

(define-read-only (get-windfield-result (calculation-id uint))
  (map-get? windfield-results { calculation-id: calculation-id })
)

(define-read-only (get-swath-point (storm-id (string-ascii 20)) (grid-lat int) (grid-lon int))
  (map-get? wind-swath-grid { storm-id: storm-id, grid-lat: grid-lat, grid-lon: grid-lon })
)

(define-read-only (get-holland-parameters (storm-id (string-ascii 20)) (timestamp uint))
  (map-get? holland-parameters { storm-id: storm-id, timestamp: timestamp })
)

(define-read-only (get-total-calculations)
  (ok (var-get calculation-count))
)

(define-read-only (is-authorized (address principal))
  (is-authorized-calculator address)
)

(define-read-only (estimate-wind-at-distance (max-wind uint) (distance uint) (rmw uint))
  (holland-wind-model max-wind u100000 distance rmw holland-b-default)
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

