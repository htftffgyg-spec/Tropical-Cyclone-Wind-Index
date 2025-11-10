;; Track Intensity Oracle
;; Manages JTWC/NHC best track data for tropical cyclones
;; Stores position, intensity, and wind radii information

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-storm-id (err u101))
(define-constant err-invalid-coordinates (err u102))
(define-constant err-invalid-wind-speed (err u103))
(define-constant err-storm-not-found (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-invalid-timestamp (err u106))
(define-constant err-duplicate-entry (err u107))

;; Coordinate bounds (multiplied by 1000 for precision)
(define-constant min-latitude -90000)
(define-constant max-latitude 90000)
(define-constant min-longitude -180000)
(define-constant max-longitude 180000)

;; Data Variables
(define-data-var oracle-admins (list 10 principal) (list contract-owner))
(define-data-var next-track-id uint u1)
(define-data-var total-storms uint u0)

;; Data Maps
;; Storm metadata
(define-map storm-metadata
  { storm-id: (string-ascii 20) }
  {
    name: (string-ascii 50),
    basin: (string-ascii 10),
    season: uint,
    created-at: uint,
    last-updated: uint,
    total-observations: uint,
    max-intensity: uint,
    active: bool
  }
)

;; Track point data
(define-map track-points
  { storm-id: (string-ascii 20), timestamp: uint }
  {
    track-id: uint,
    latitude: int,
    longitude: int,
    max-sustained-wind: uint,
    central-pressure: uint,
    gale-force-radius-ne: uint,
    gale-force-radius-se: uint,
    gale-force-radius-sw: uint,
    gale-force-radius-nw: uint,
    hurricane-force-radius-ne: uint,
    hurricane-force-radius-se: uint,
    hurricane-force-radius-sw: uint,
    hurricane-force-radius-nw: uint,
    movement-speed: uint,
    movement-direction: uint,
    recorded-by: principal
  }
)

;; Storm index for lookups
(define-map storm-index
  { index: uint }
  { storm-id: (string-ascii 20) }
)

;; Oracle admin permissions
(define-map admin-permissions
  { admin: principal }
  { authorized: bool, added-at: uint }
)

;; Private Functions

(define-private (is-valid-latitude (lat int))
  (and (>= lat min-latitude) (<= lat max-latitude))
)

(define-private (is-valid-longitude (lon int))
  (and (>= lon min-longitude) (<= lon max-longitude))
)

(define-private (is-valid-wind-speed (speed uint))
  (<= speed u300)
)

(define-private (is-oracle-admin (caller principal))
  (default-to false (get authorized (map-get? admin-permissions { admin: caller })))
)

(define-private (storm-exists (storm-id (string-ascii 20)))
  (is-some (map-get? storm-metadata { storm-id: storm-id }))
)

;; Public Functions

;; Add oracle admin
(define-public (add-oracle-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set admin-permissions
      { admin: new-admin }
      { authorized: true, added-at: stacks-block-height }
    ))
  )
)

;; Remove oracle admin
(define-public (remove-oracle-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set admin-permissions
      { admin: admin }
      { authorized: false, added-at: stacks-block-height }
    ))
  )
)

;; Create new storm
(define-public (create-storm 
  (storm-id (string-ascii 20))
  (name (string-ascii 50))
  (basin (string-ascii 10))
  (season uint)
)
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) (is-oracle-admin tx-sender)) err-unauthorized)
    (asserts! (not (storm-exists storm-id)) err-duplicate-entry)
    
    (let ((current-index (var-get total-storms)))
      (map-set storm-metadata
        { storm-id: storm-id }
        {
          name: name,
          basin: basin,
          season: season,
          created-at: stacks-block-height,
          last-updated: stacks-block-height,
          total-observations: u0,
          max-intensity: u0,
          active: true
        }
      )
      (map-set storm-index
        { index: current-index }
        { storm-id: storm-id }
      )
      (var-set total-storms (+ current-index u1))
      (ok true)
    )
  )
)

;; Submit track point
(define-public (submit-track-point
  (storm-id (string-ascii 20))
  (timestamp uint)
  (latitude int)
  (longitude int)
  (max-sustained-wind uint)
  (central-pressure uint)
  (gale-ne uint) (gale-se uint) (gale-sw uint) (gale-nw uint)
  (hurricane-ne uint) (hurricane-se uint) (hurricane-sw uint) (hurricane-nw uint)
  (movement-speed uint)
  (movement-direction uint)
)
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) (is-oracle-admin tx-sender)) err-unauthorized)
    (asserts! (storm-exists storm-id) err-storm-not-found)
    (asserts! (is-valid-latitude latitude) err-invalid-coordinates)
    (asserts! (is-valid-longitude longitude) err-invalid-coordinates)
    (asserts! (is-valid-wind-speed max-sustained-wind) err-invalid-wind-speed)
    (asserts! (> timestamp u0) err-invalid-timestamp)
    
    (let (
      (current-track-id (var-get next-track-id))
      (storm-meta (unwrap! (map-get? storm-metadata { storm-id: storm-id }) err-storm-not-found))
    )
      (map-set track-points
        { storm-id: storm-id, timestamp: timestamp }
        {
          track-id: current-track-id,
          latitude: latitude,
          longitude: longitude,
          max-sustained-wind: max-sustained-wind,
          central-pressure: central-pressure,
          gale-force-radius-ne: gale-ne,
          gale-force-radius-se: gale-se,
          gale-force-radius-sw: gale-sw,
          gale-force-radius-nw: gale-nw,
          hurricane-force-radius-ne: hurricane-ne,
          hurricane-force-radius-se: hurricane-se,
          hurricane-force-radius-sw: hurricane-sw,
          hurricane-force-radius-nw: hurricane-nw,
          movement-speed: movement-speed,
          movement-direction: movement-direction,
          recorded-by: tx-sender
        }
      )
      
      (map-set storm-metadata
        { storm-id: storm-id }
        (merge storm-meta {
          last-updated: stacks-block-height,
          total-observations: (+ (get total-observations storm-meta) u1),
          max-intensity: (if (> max-sustained-wind (get max-intensity storm-meta))
            max-sustained-wind
            (get max-intensity storm-meta)
          )
        })
      )
      
      (var-set next-track-id (+ current-track-id u1))
      (ok current-track-id)
    )
  )
)

;; Deactivate storm
(define-public (deactivate-storm (storm-id (string-ascii 20)))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) (is-oracle-admin tx-sender)) err-unauthorized)
    (asserts! (storm-exists storm-id) err-storm-not-found)
    
    (let ((storm-meta (unwrap! (map-get? storm-metadata { storm-id: storm-id }) err-storm-not-found)))
      (ok (map-set storm-metadata
        { storm-id: storm-id }
        (merge storm-meta { active: false, last-updated: stacks-block-height })
      ))
    )
  )
)

;; Read-only Functions

(define-read-only (get-storm-metadata (storm-id (string-ascii 20)))
  (map-get? storm-metadata { storm-id: storm-id })
)

(define-read-only (get-track-point (storm-id (string-ascii 20)) (timestamp uint))
  (map-get? track-points { storm-id: storm-id, timestamp: timestamp })
)

(define-read-only (get-total-storms)
  (ok (var-get total-storms))
)

(define-read-only (get-storm-by-index (index uint))
  (map-get? storm-index { index: index })
)

(define-read-only (is-admin (address principal))
  (or (is-eq address contract-owner) (is-oracle-admin address))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

