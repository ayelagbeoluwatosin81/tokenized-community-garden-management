;; Plot Shares Smart Contract
;; Handles plot ownership, sharing mechanisms, and access rights

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INSUFFICIENT-SHARES (err u201))
(define-constant ERR-PLOT-NOT-FOUND (err u202))
(define-constant ERR-INVALID-AMOUNT (err u203))
(define-constant ERR-SHARE-NOT-FOUND (err u204))
(define-constant ERR-ALREADY-STAKED (err u205))
(define-constant ERR-NOT-STAKED (err u206))
(define-constant ERR-INSUFFICIENT-STAKE (err u207))
(define-constant ERR-ALREADY-INITIALIZED (err u208))

;; Token name and symbol
(define-constant TOKEN-NAME "Garden Plot Shares")
(define-constant TOKEN-SYMBOL "GPS")

;; Contract owner and initialization
(define-data-var contract-owner principal tx-sender)
(define-data-var is-initialized bool false)
(define-data-var total-supply uint u0)
(define-data-var current-block uint u0)

;; Plot share balances
(define-map plot-share-balances
  { plot-id: uint, holder: principal }
  { balance: uint }
)

;; Total shares per plot
(define-map plot-total-shares
  { plot-id: uint }
  { total-shares: uint, shares-issued: uint }
)

;; Plot information
(define-map plot-registry
  { plot-id: uint }
  {
    creator: principal,
    plot-name: (string-ascii 50),
    total-size: uint,
    share-price: uint,
    active: bool,
    minimum-stake: uint
  }
)

;; Staking mechanism for plot maintenance
(define-map plot-stakes
  { plot-id: uint, staker: principal }
  {
    stake-amount: uint,
    stake-start: uint,
    maintenance-commitment: uint
  }
)

;; Transfer approvals
(define-map transfer-approvals
  { owner: principal, spender: principal, plot-id: uint }
  { approved-amount: uint }
)

;; Plot access permissions based on share ownership
(define-map access-permissions
  { plot-id: uint, holder: principal }
  {
    can-plant: bool,
    can-harvest: bool,
    can-maintain: bool,
    permission-level: uint
  }
)

;; Global counters
(define-data-var next-plot-id uint u1)

;; Minimum share thresholds for permissions
(define-map permission-thresholds
  { plot-id: uint, permission-type: (string-ascii 20) }
  { threshold: uint }
)

;; Share price history for valuation
(define-map share-price-history
  { plot-id: uint, block-height: uint }
  { price: uint, volume: uint }
)

;; Initialize the contract
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get is-initialized)) ERR-ALREADY-INITIALIZED)
    
    (var-set current-block block-height)
    (var-set is-initialized true)
    (ok true)
  )
)

;; Create a new plot with shares
(define-public (create-plot 
    (plot-name (string-ascii 50)) 
    (total-size uint) 
    (total-shares uint)
    (share-price uint)
    (minimum-stake uint)
  )
  (let ((plot-id (var-get next-plot-id)))
    (asserts! (> total-size u0) ERR-INVALID-AMOUNT)
    (asserts! (> total-shares u0) ERR-INVALID-AMOUNT)
    (asserts! (> share-price u0) ERR-INVALID-AMOUNT)
    
    ;; Register the plot
    (map-set plot-registry
      { plot-id: plot-id }
      {
        creator: tx-sender,
        plot-name: plot-name,
        total-size: total-size,
        share-price: share-price,
        active: true,
        minimum-stake: minimum-stake
      }
    )
    
    ;; Initialize plot shares
    (map-set plot-total-shares
      { plot-id: plot-id }
      { total-shares: total-shares, shares-issued: u0 }
    )
    
    ;; Set default permission thresholds
    (map-set permission-thresholds
      { plot-id: plot-id, permission-type: "plant" }
      { threshold: (/ total-shares u20) } ;; 5% ownership for planting rights
    )
    
    (map-set permission-thresholds
      { plot-id: plot-id, permission-type: "harvest" }
      { threshold: (/ total-shares u50) } ;; 2% ownership for harvesting rights
    )
    
    (map-set permission-thresholds
      { plot-id: plot-id, permission-type: "maintain" }
      { threshold: (/ total-shares u100) } ;; 1% ownership for maintenance rights
    )
    
    ;; Record initial share price
    (var-set current-block block-height)
    (map-set share-price-history
      { plot-id: plot-id, block-height: (var-get current-block) }
      { price: share-price, volume: u0 }
    )
    
    (var-set next-plot-id (+ plot-id u1))
    (ok plot-id)
  )
)

;; Mint shares for a plot
(define-public (mint-shares (plot-id uint) (recipient principal) (amount uint))
  (let (
    (plot-info (unwrap! (map-get? plot-registry { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    (plot-shares (unwrap! (map-get? plot-total-shares { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    (current-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: recipient }))))
  )
    (asserts! (or (is-eq tx-sender (get creator plot-info))
                  (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= (+ (get shares-issued plot-shares) amount) (get total-shares plot-shares)) ERR-INVALID-AMOUNT)
    
    ;; Update recipient's balance
    (map-set plot-share-balances
      { plot-id: plot-id, holder: recipient }
      { balance: (+ current-balance amount) }
    )
    
    ;; Update total issued shares
    (map-set plot-total-shares
      { plot-id: plot-id }
      (merge plot-shares { shares-issued: (+ (get shares-issued plot-shares) amount) })
    )
    
    ;; Update access permissions based on new balance
    (update-access-permissions plot-id recipient (+ current-balance amount))
    
    ;; Update total supply
    (var-set total-supply (+ (var-get total-supply) amount))
    
    (ok true)
  )
)

;; Transfer shares between holders
(define-public (transfer-shares (plot-id uint) (recipient principal) (amount uint))
  (let (
    (sender-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: tx-sender }))))
    (recipient-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: recipient }))))
    (plot-info (unwrap! (map-get? plot-registry { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
  )
    (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-SHARES)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (get active plot-info) ERR-PLOT-NOT-FOUND)
    
    ;; Update sender's balance
    (map-set plot-share-balances
      { plot-id: plot-id, holder: tx-sender }
      { balance: (- sender-balance amount) }
    )
    
    ;; Update recipient's balance
    (map-set plot-share-balances
      { plot-id: plot-id, holder: recipient }
      { balance: (+ recipient-balance amount) }
    )
    
    ;; Update access permissions for both parties
    (update-access-permissions plot-id tx-sender (- sender-balance amount))
    (update-access-permissions plot-id recipient (+ recipient-balance amount))
    
    ;; Record price history if this affects market price
    (record-transfer-price plot-id amount)
    
    (ok true)
  )
)

;; Stake shares for plot maintenance commitments
(define-public (stake-for-maintenance (plot-id uint) (stake-amount uint) (maintenance-commitment uint))
  (let (
    (user-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: tx-sender }))))
    (plot-info (unwrap! (map-get? plot-registry { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    (existing-stake (map-get? plot-stakes { plot-id: plot-id, staker: tx-sender }))
  )
    (asserts! (>= user-balance stake-amount) ERR-INSUFFICIENT-SHARES)
    (asserts! (>= stake-amount (get minimum-stake plot-info)) ERR-INSUFFICIENT-STAKE)
    (asserts! (is-none existing-stake) ERR-ALREADY-STAKED)
    (asserts! (> maintenance-commitment u0) ERR-INVALID-AMOUNT)
    
    ;; Record the stake
    (var-set current-block block-height)
    (map-set plot-stakes
      { plot-id: plot-id, staker: tx-sender }
      {
        stake-amount: stake-amount,
        stake-start: (var-get current-block),
        maintenance-commitment: maintenance-commitment
      }
    )
    
    ;; Enhanced permissions for stakers
    (grant-enhanced-permissions plot-id tx-sender stake-amount)
    
    (ok true)
  )
)

;; Unstake shares (after maintenance commitment period)
(define-public (unstake-shares (plot-id uint))
  (let (
    (stake-info (unwrap! (map-get? plot-stakes { plot-id: plot-id, staker: tx-sender }) ERR-NOT-STAKED))
    (commitment-end (+ (get stake-start stake-info) (get maintenance-commitment stake-info)))
  )
    (var-set current-block block-height)
    (asserts! (>= (var-get current-block) commitment-end) ERR-NOT-AUTHORIZED)
    
    ;; Remove stake record
    (map-delete plot-stakes { plot-id: plot-id, staker: tx-sender })
    
    ;; Revert to normal permissions
    (let ((current-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: tx-sender })))))
      (update-access-permissions plot-id tx-sender current-balance)
    )
    
    (ok true)
  )
)

;; Private helper functions

;; Update access permissions based on share balance
(define-private (update-access-permissions (plot-id uint) (holder principal) (balance uint))
  (let (
    (plant-threshold (default-to u0 (get threshold (map-get? permission-thresholds { plot-id: plot-id, permission-type: "plant" }))))
    (harvest-threshold (default-to u0 (get threshold (map-get? permission-thresholds { plot-id: plot-id, permission-type: "harvest" }))))
    (maintain-threshold (default-to u0 (get threshold (map-get? permission-thresholds { plot-id: plot-id, permission-type: "maintain" }))))
  )
    (map-set access-permissions
      { plot-id: plot-id, holder: holder }
      {
        can-plant: (>= balance plant-threshold),
        can-harvest: (>= balance harvest-threshold),
        can-maintain: (>= balance maintain-threshold),
        permission-level: (calculate-permission-level balance plant-threshold harvest-threshold maintain-threshold)
      }
    )
  )
)

;; Calculate permission level based on thresholds
(define-private (calculate-permission-level (balance uint) (plant-threshold uint) (harvest-threshold uint) (maintain-threshold uint))
  (if (>= balance plant-threshold)
      u3  ;; Full permissions
      (if (>= balance harvest-threshold)
          u2  ;; Harvest and maintain
          (if (>= balance maintain-threshold)
              u1  ;; Maintain only
              u0  ;; No special permissions
          )
      )
  )
)

;; Grant enhanced permissions for stakers
(define-private (grant-enhanced-permissions (plot-id uint) (staker principal) (stake-amount uint))
  (map-set access-permissions
    { plot-id: plot-id, holder: staker }
    {
      can-plant: true,
      can-harvest: true,
      can-maintain: true,
      permission-level: u4  ;; Enhanced staker permissions
    }
  )
)

;; Record transfer price for market analysis
(define-private (record-transfer-price (plot-id uint) (amount uint))
  (let (
    (plot-info (unwrap-panic (map-get? plot-registry { plot-id: plot-id })))
    (current-price (get share-price plot-info))
  )
    (var-set current-block block-height)
    (map-set share-price-history
      { plot-id: plot-id, block-height: (var-get current-block) }
      { price: current-price, volume: amount }
    )
  )
)

;; Approve transfers (for third-party transfers)
(define-public (approve-transfer (spender principal) (plot-id uint) (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (map-set transfer-approvals
      { owner: tx-sender, spender: spender, plot-id: plot-id }
      { approved-amount: amount }
    )
    
    (ok true)
  )
)

;; Transfer shares on behalf of another user (requires approval)
(define-public (transfer-from (owner principal) (recipient principal) (plot-id uint) (amount uint))
  (let (
    (approval (unwrap! (map-get? transfer-approvals { owner: owner, spender: tx-sender, plot-id: plot-id }) ERR-NOT-AUTHORIZED))
    (owner-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: owner }))))
    (recipient-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: recipient }))))
  )
    (asserts! (>= (get approved-amount approval) amount) ERR-NOT-AUTHORIZED)
    (asserts! (>= owner-balance amount) ERR-INSUFFICIENT-SHARES)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Update balances
    (map-set plot-share-balances
      { plot-id: plot-id, holder: owner }
      { balance: (- owner-balance amount) }
    )
    
    (map-set plot-share-balances
      { plot-id: plot-id, holder: recipient }
      { balance: (+ recipient-balance amount) }
    )
    
    ;; Update approval
    (map-set transfer-approvals
      { owner: owner, spender: tx-sender, plot-id: plot-id }
      { approved-amount: (- (get approved-amount approval) amount) }
    )
    
    ;; Update permissions
    (update-access-permissions plot-id owner (- owner-balance amount))
    (update-access-permissions plot-id recipient (+ recipient-balance amount))
    
    (ok true)
  )
)

;; Read-only functions

;; Get share balance for a holder on a specific plot
(define-read-only (get-share-balance (plot-id uint) (holder principal))
  (map-get? plot-share-balances { plot-id: plot-id, holder: holder })
)

;; Get plot information
(define-read-only (get-plot-info (plot-id uint))
  (map-get? plot-registry { plot-id: plot-id })
)

;; Get total shares for a plot
(define-read-only (get-plot-shares-info (plot-id uint))
  (map-get? plot-total-shares { plot-id: plot-id })
)

;; Get access permissions for a holder
(define-read-only (get-access-permissions (plot-id uint) (holder principal))
  (map-get? access-permissions { plot-id: plot-id, holder: holder })
)

;; Get stake information
(define-read-only (get-stake-info (plot-id uint) (staker principal))
  (map-get? plot-stakes { plot-id: plot-id, staker: staker })
)

;; Get permission threshold for a plot and permission type
(define-read-only (get-permission-threshold (plot-id uint) (permission-type (string-ascii 20)))
  (map-get? permission-thresholds { plot-id: plot-id, permission-type: permission-type })
)

;; Get transfer approval amount
(define-read-only (get-approval (owner principal) (spender principal) (plot-id uint))
  (map-get? transfer-approvals { owner: owner, spender: spender, plot-id: plot-id })
)

;; Get historical price data
(define-read-only (get-price-history (plot-id uint) (target-block uint))
  (map-get? share-price-history { plot-id: plot-id, block-height: target-block })
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Get total token supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Get next available plot ID
(define-read-only (get-next-plot-id)
  (var-get next-plot-id)
)

;; Check if contract is initialized
(define-read-only (is-contract-initialized)
  (var-get is-initialized)
)

;; Get token info (for SIP-010 compliance)
(define-read-only (get-token-info)
  {
    name: TOKEN-NAME,
    symbol: TOKEN-SYMBOL,
    total-supply: (var-get total-supply)
  }
)

;; Calculate share percentage ownership
(define-read-only (calculate-ownership-percentage (plot-id uint) (holder principal))
  (match (map-get? plot-share-balances { plot-id: plot-id, holder: holder })
    balance-info (match (map-get? plot-total-shares { plot-id: plot-id })
                   shares-info (if (> (get total-shares shares-info) u0)
                                   (ok (/ (* (get balance balance-info) u100) (get total-shares shares-info)))
                                   (ok u0))
                   ERR-PLOT-NOT-FOUND)
    ERR-SHARE-NOT-FOUND
  )
)

;; Check if user has sufficient shares for specific permission
(define-read-only (has-permission (plot-id uint) (holder principal) (permission-type (string-ascii 20)))
  (let (
    (user-balance (default-to u0 (get balance (map-get? plot-share-balances { plot-id: plot-id, holder: holder }))))
    (threshold (default-to u0 (get threshold (map-get? permission-thresholds { plot-id: plot-id, permission-type: permission-type }))))
  )
    (>= user-balance threshold)
  )
)
