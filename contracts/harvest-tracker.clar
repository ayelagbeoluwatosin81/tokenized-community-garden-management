;; Harvest Tracker Smart Contract
;; Manages and records harvest activities, yield tracking, and distribution

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PLOT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-HARVEST (err u102))
(define-constant ERR-HARVEST-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-DISTRIBUTED (err u104))
(define-constant ERR-INVALID-QUANTITY (err u105))
(define-constant ERR-ALREADY-INITIALIZED (err u106))

;; Contract owner
(define-data-var contract-owner principal tx-sender)
(define-data-var is-initialized bool false)

;; Plot data structure
(define-map plots
  { plot-id: uint }
  {
    owner: principal,
    size-sqft: uint,
    location: (string-ascii 100),
    active: bool,
    total-harvests: uint,
    total-yield: uint
  }
)

;; Harvest record structure
(define-map harvest-records
  { harvest-id: uint }
  {
    plot-id: uint,
    harvester: principal,
    harvest-date: uint,
    crop-type: (string-ascii 50),
    quantity: uint,
    quality-grade: (string-ascii 10),
    distributed: bool,
    notes: (string-ascii 200)
  }
)

;; Harvest distribution tracking
(define-map harvest-distributions
  { harvest-id: uint, recipient: principal }
  {
    quantity-distributed: uint,
    distribution-date: uint
  }
)

;; Seasonal tracking
(define-map seasonal-data
  { plot-id: uint, season: (string-ascii 20), year: uint }
  {
    total-harvests: uint,
    total-yield: uint,
    crop-variety: (string-ascii 100)
  }
)

;; Global counters
(define-data-var next-plot-id uint u1)
(define-data-var next-harvest-id uint u1)

;; Plot access control
(define-map plot-permissions
  { plot-id: uint, user: principal }
  { can-harvest: bool, can-record: bool }
)

;; Quality grades mapping for scoring
(define-map quality-scores
  { grade: (string-ascii 10) }
  { score: uint }
)

;; Initialize the contract
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get is-initialized)) ERR-ALREADY-INITIALIZED)
    
    ;; Set up quality grades
    (map-set quality-scores { grade: "A+" } { score: u100 })
    (map-set quality-scores { grade: "A" } { score: u90 })
    (map-set quality-scores { grade: "B+" } { score: u80 })
    (map-set quality-scores { grade: "B" } { score: u70 })
    (map-set quality-scores { grade: "C" } { score: u60 })
    
    (var-set is-initialized true)
    (ok true)
  )
)

;; Register a new plot
(define-public (register-plot (owner principal) (size-sqft uint) (location (string-ascii 100)))
  (let ((plot-id (var-get next-plot-id)))
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (> size-sqft u0) ERR-INVALID-QUANTITY)
    
    (map-set plots
      { plot-id: plot-id }
      {
        owner: owner,
        size-sqft: size-sqft,
        location: location,
        active: true,
        total-harvests: u0,
        total-yield: u0
      }
    )
    
    ;; Grant permissions to the plot owner
    (map-set plot-permissions
      { plot-id: plot-id, user: owner }
      { can-harvest: true, can-record: true }
    )
    
    (var-set next-plot-id (+ plot-id u1))
    (ok plot-id)
  )
)

;; Record a harvest
(define-public (record-harvest 
    (plot-id uint) 
    (crop-type (string-ascii 50)) 
    (quantity uint) 
    (quality-grade (string-ascii 10))
    (notes (string-ascii 200))
  )
  (let (
    (harvest-id (var-get next-harvest-id))
    (plot-info (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    (permissions (default-to { can-harvest: false, can-record: false } 
                             (map-get? plot-permissions { plot-id: plot-id, user: tx-sender })))
  )
    (asserts! (or (get can-harvest permissions) 
                  (is-eq tx-sender (get owner plot-info))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (get active plot-info) ERR-PLOT-NOT-FOUND)
    (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
    
    ;; Record the harvest
    (map-set harvest-records
      { harvest-id: harvest-id }
      {
        plot-id: plot-id,
        harvester: tx-sender,
        harvest-date: block-height,
        crop-type: crop-type,
        quantity: quantity,
        quality-grade: quality-grade,
        distributed: false,
        notes: notes
      }
    )
    
    ;; Update plot statistics
    (map-set plots
      { plot-id: plot-id }
      (merge plot-info {
        total-harvests: (+ (get total-harvests plot-info) u1),
        total-yield: (+ (get total-yield plot-info) quantity)
      })
    )
    
    ;; Update seasonal data
    (update-seasonal-data plot-id crop-type quantity)
    
    (var-set next-harvest-id (+ harvest-id u1))
    (ok harvest-id)
  )
)

;; Update seasonal data helper function
(define-private (update-seasonal-data (plot-id uint) (crop-type (string-ascii 50)) (quantity uint))
  (let (
    (current-year u2024) ;; In practice, this would be calculated from block-height
    (season "spring") ;; In practice, this would be determined from block-height
    (existing-data (default-to 
      { total-harvests: u0, total-yield: u0, crop-variety: "" }
      (map-get? seasonal-data { plot-id: plot-id, season: season, year: current-year })
    ))
  )
    (map-set seasonal-data
      { plot-id: plot-id, season: season, year: current-year }
      {
        total-harvests: (+ (get total-harvests existing-data) u1),
        total-yield: (+ (get total-yield existing-data) quantity),
        crop-variety: crop-type
      }
    )
  )
)

;; Distribute harvest to recipients
(define-public (distribute-harvest (harvest-id uint) (recipient principal) (quantity uint))
  (let (
    (harvest-info (unwrap! (map-get? harvest-records { harvest-id: harvest-id }) ERR-HARVEST-NOT-FOUND))
    (plot-info (unwrap! (map-get? plots { plot-id: (get plot-id harvest-info) }) ERR-PLOT-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get harvester harvest-info))
                  (is-eq tx-sender (get owner plot-info))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (<= quantity (get quantity harvest-info)) ERR-INVALID-QUANTITY)
    
    ;; Record the distribution
    (map-set harvest-distributions
      { harvest-id: harvest-id, recipient: recipient }
      {
        quantity-distributed: quantity,
        distribution-date: block-height
      }
    )
    
    (ok true)
  )
)

;; Mark harvest as fully distributed
(define-public (mark-harvest-distributed (harvest-id uint))
  (let (
    (harvest-info (unwrap! (map-get? harvest-records { harvest-id: harvest-id }) ERR-HARVEST-NOT-FOUND))
    (plot-info (unwrap! (map-get? plots { plot-id: (get plot-id harvest-info) }) ERR-PLOT-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get harvester harvest-info))
                  (is-eq tx-sender (get owner plot-info))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (not (get distributed harvest-info)) ERR-ALREADY-DISTRIBUTED)
    
    (map-set harvest-records
      { harvest-id: harvest-id }
      (merge harvest-info { distributed: true })
    )
    
    (ok true)
  )
)

;; Grant harvest permissions to a user for a plot
(define-public (grant-plot-permissions (plot-id uint) (user principal) (can-harvest bool) (can-record bool))
  (let ((plot-info (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND)))
    (asserts! (or (is-eq tx-sender (get owner plot-info))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    
    (map-set plot-permissions
      { plot-id: plot-id, user: user }
      { can-harvest: can-harvest, can-record: can-record }
    )
    
    (ok true)
  )
)

;; Transfer plot ownership
(define-public (transfer-plot (plot-id uint) (new-owner principal))
  (let ((plot-info (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner plot-info)) ERR-NOT-AUTHORIZED)
    
    (map-set plots
      { plot-id: plot-id }
      (merge plot-info { owner: new-owner })
    )
    
    ;; Grant permissions to new owner
    (map-set plot-permissions
      { plot-id: plot-id, user: new-owner }
      { can-harvest: true, can-record: true }
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get plot information
(define-read-only (get-plot-info (plot-id uint))
  (map-get? plots { plot-id: plot-id })
)

;; Get harvest record
(define-read-only (get-harvest-record (harvest-id uint))
  (map-get? harvest-records { harvest-id: harvest-id })
)

;; Get plot permissions for a user
(define-read-only (get-plot-permissions (plot-id uint) (user principal))
  (map-get? plot-permissions { plot-id: plot-id, user: user })
)

;; Get seasonal data for a plot
(define-read-only (get-seasonal-data (plot-id uint) (season (string-ascii 20)) (year uint))
  (map-get? seasonal-data { plot-id: plot-id, season: season, year: year })
)

;; Get distribution record
(define-read-only (get-distribution-record (harvest-id uint) (recipient principal))
  (map-get? harvest-distributions { harvest-id: harvest-id, recipient: recipient })
)

;; Get quality score for a grade
(define-read-only (get-quality-score (grade (string-ascii 10)))
  (map-get? quality-scores { grade: grade })
)

;; Calculate plot productivity (yield per square foot)
(define-read-only (calculate-plot-productivity (plot-id uint))
  (match (map-get? plots { plot-id: plot-id })
    plot-info (if (> (get size-sqft plot-info) u0)
                  (ok (/ (get total-yield plot-info) (get size-sqft plot-info)))
                  (ok u0))
    ERR-PLOT-NOT-FOUND
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Get next available plot ID
(define-read-only (get-next-plot-id)
  (var-get next-plot-id)
)

;; Get next available harvest ID
(define-read-only (get-next-harvest-id)
  (var-get next-harvest-id)
)

;; Check if contract is initialized
(define-read-only (is-contract-initialized)
  (var-get is-initialized)
)
