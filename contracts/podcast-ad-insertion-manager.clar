;; Podcast Ad Insertion Manager Smart Contract
;; Manages sponsor relationships, ad insertion coordination, engagement tracking, and revenue optimization

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-campaign-inactive (err u106))

;; Data Variables
(define-data-var sponsor-nonce uint u0)
(define-data-var campaign-nonce uint u0)
(define-data-var insertion-nonce uint u0)
(define-data-var engagement-nonce uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; Data Maps

;; Sponsors: sponsor-id -> sponsor details
(define-map sponsors
  uint
  {
    company-name: (string-ascii 100),
    contact-email: (string-ascii 100),
    wallet-address: principal,
    total-budget: uint,
    remaining-budget: uint,
    active: bool,
    registered-at: uint
  }
)

;; Campaigns: campaign-id -> campaign details
(define-map campaigns
  uint
  {
    sponsor-id: uint,
    campaign-name: (string-ascii 100),
    budget: uint,
    remaining-budget: uint,
    cpm-rate: uint, ;; Cost per thousand impressions (in micro-STX)
    target-impressions: uint,
    actual-impressions: uint,
    start-block: uint,
    end-block: uint,
    active: bool
  }
)

;; Ad Insertions: insertion-id -> insertion details
(define-map insertions
  uint
  {
    campaign-id: uint,
    episode-id: (string-ascii 50),
    placement-type: (string-ascii 20), ;; "pre-roll", "mid-roll", "post-roll"
    insertion-timestamp: uint,
    ad-duration: uint, ;; in seconds
    insertion-point: uint, ;; seconds into episode
    scheduled-at: uint
  }
)

;; Engagement Metrics: engagement-id -> engagement details
(define-map engagement-metrics
  uint
  {
    insertion-id: uint,
    listener-id: (string-ascii 64), ;; anonymized hash
    timestamp: uint,
    completion-percentage: uint, ;; 0-100
    skipped: bool,
    listener-location: (string-ascii 50) ;; geographic region
  }
)

;; Revenue Tracking: campaign-id -> total revenue
(define-map campaign-revenue uint uint)

;; Sponsor wallet mapping
(define-map sponsor-wallets principal uint)

;; Read-only functions

(define-read-only (get-sponsor (sponsor-id uint))
  (map-get? sponsors sponsor-id)
)

(define-read-only (get-campaign (campaign-id uint))
  (map-get? campaigns campaign-id)
)

(define-read-only (get-insertion (insertion-id uint))
  (map-get? insertions insertion-id)
)

(define-read-only (get-engagement (engagement-id uint))
  (map-get? engagement-metrics engagement-id)
)

(define-read-only (get-campaign-revenue (campaign-id uint))
  (default-to u0 (map-get? campaign-revenue campaign-id))
)

(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

(define-read-only (get-sponsor-by-wallet (wallet principal))
  (map-get? sponsor-wallets wallet)
)

;; Public functions

;; Register a new sponsor
(define-public (register-sponsor (company-name (string-ascii 100)) (contact-email (string-ascii 100)) (initial-budget uint))
  (let
    (
      (sponsor-id (+ (var-get sponsor-nonce) u1))
    )
    (asserts! (> (len company-name) u0) err-invalid-input)
    (asserts! (> initial-budget u0) err-invalid-input)
    (asserts! (is-none (map-get? sponsor-wallets tx-sender)) err-already-exists)
    
    (map-set sponsors sponsor-id
      {
        company-name: company-name,
        contact-email: contact-email,
        wallet-address: tx-sender,
        total-budget: initial-budget,
        remaining-budget: initial-budget,
        active: true,
        registered-at: block-height
      }
    )
    (map-set sponsor-wallets tx-sender sponsor-id)
    (var-set sponsor-nonce sponsor-id)
    (ok sponsor-id)
  )
)

;; Create an advertising campaign
(define-public (create-campaign 
    (sponsor-id uint) 
    (campaign-name (string-ascii 100)) 
    (budget uint) 
    (cpm-rate uint) 
    (target-impressions uint)
    (duration-blocks uint))
  (let
    (
      (campaign-id (+ (var-get campaign-nonce) u1))
      (sponsor-data (unwrap! (map-get? sponsors sponsor-id) err-not-found))
    )
    (asserts! (is-eq (get wallet-address sponsor-data) tx-sender) err-unauthorized)
    (asserts! (get active sponsor-data) err-campaign-inactive)
    (asserts! (>= (get remaining-budget sponsor-data) budget) err-insufficient-funds)
    (asserts! (> budget u0) err-invalid-input)
    (asserts! (> target-impressions u0) err-invalid-input)
    
    ;; Deduct budget from sponsor
    (map-set sponsors sponsor-id
      (merge sponsor-data { remaining-budget: (- (get remaining-budget sponsor-data) budget) })
    )
    
    ;; Create campaign
    (map-set campaigns campaign-id
      {
        sponsor-id: sponsor-id,
        campaign-name: campaign-name,
        budget: budget,
        remaining-budget: budget,
        cpm-rate: cpm-rate,
        target-impressions: target-impressions,
        actual-impressions: u0,
        start-block: block-height,
        end-block: (+ block-height duration-blocks),
        active: true
      }
    )
    (map-set campaign-revenue campaign-id u0)
    (var-set campaign-nonce campaign-id)
    (ok campaign-id)
  )
)

;; Schedule an ad insertion
(define-public (schedule-insertion 
    (campaign-id uint) 
    (episode-id (string-ascii 50)) 
    (placement-type (string-ascii 20))
    (ad-duration uint)
    (insertion-point uint))
  (let
    (
      (insertion-id (+ (var-get insertion-nonce) u1))
      (campaign-data (unwrap! (map-get? campaigns campaign-id) err-not-found))
      (sponsor-data (unwrap! (map-get? sponsors (get sponsor-id campaign-data)) err-not-found))
    )
    (asserts! (is-eq (get wallet-address sponsor-data) tx-sender) err-unauthorized)
    (asserts! (get active campaign-data) err-campaign-inactive)
    (asserts! (> ad-duration u0) err-invalid-input)
    
    (map-set insertions insertion-id
      {
        campaign-id: campaign-id,
        episode-id: episode-id,
        placement-type: placement-type,
        insertion-timestamp: u0,
        ad-duration: ad-duration,
        insertion-point: insertion-point,
        scheduled-at: block-height
      }
    )
    (var-set insertion-nonce insertion-id)
    (ok insertion-id)
  )
)

;; Record listener engagement
(define-public (record-engagement 
    (insertion-id uint) 
    (listener-id (string-ascii 64)) 
    (completion-percentage uint)
    (skipped bool)
    (listener-location (string-ascii 50)))
  (let
    (
      (engagement-id (+ (var-get engagement-nonce) u1))
      (insertion-data (unwrap! (map-get? insertions insertion-id) err-not-found))
      (campaign-data (unwrap! (map-get? campaigns (get campaign-id insertion-data)) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only) ;; Only platform can record
    (asserts! (<= completion-percentage u100) err-invalid-input)
    
    ;; Record engagement
    (map-set engagement-metrics engagement-id
      {
        insertion-id: insertion-id,
        listener-id: listener-id,
        timestamp: block-height,
        completion-percentage: completion-percentage,
        skipped: skipped,
        listener-location: listener-location
      }
    )
    
    ;; Update campaign impressions
    (map-set campaigns (get campaign-id insertion-data)
      (merge campaign-data { actual-impressions: (+ (get actual-impressions campaign-data) u1) })
    )
    
    (var-set engagement-nonce engagement-id)
    (ok engagement-id)
  )
)

;; Calculate and process revenue for a campaign
(define-public (calculate-campaign-revenue (campaign-id uint))
  (let
    (
      (campaign-data (unwrap! (map-get? campaigns campaign-id) err-not-found))
      (impressions (get actual-impressions campaign-data))
      (cpm-rate (get cpm-rate campaign-data))
      (revenue (/ (* impressions cpm-rate) u1000))
      (platform-fee (/ (* revenue (var-get platform-fee-percentage)) u100))
      (creator-revenue (- revenue platform-fee))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Update campaign revenue
    (map-set campaign-revenue campaign-id revenue)
    
    (ok { total-revenue: revenue, platform-fee: platform-fee, creator-revenue: creator-revenue })
  )
)

;; Update sponsor budget (add funds)
(define-public (add-sponsor-budget (sponsor-id uint) (amount uint))
  (let
    (
      (sponsor-data (unwrap! (map-get? sponsors sponsor-id) err-not-found))
    )
    (asserts! (is-eq (get wallet-address sponsor-data) tx-sender) err-unauthorized)
    (asserts! (> amount u0) err-invalid-input)
    
    (map-set sponsors sponsor-id
      (merge sponsor-data 
        { 
          total-budget: (+ (get total-budget sponsor-data) amount),
          remaining-budget: (+ (get remaining-budget sponsor-data) amount)
        }
      )
    )
    (ok true)
  )
)

;; Deactivate a campaign
(define-public (deactivate-campaign (campaign-id uint))
  (let
    (
      (campaign-data (unwrap! (map-get? campaigns campaign-id) err-not-found))
      (sponsor-data (unwrap! (map-get? sponsors (get sponsor-id campaign-data)) err-not-found))
    )
    (asserts! (is-eq (get wallet-address sponsor-data) tx-sender) err-unauthorized)
    
    (map-set campaigns campaign-id (merge campaign-data { active: false }))
    (ok true)
  )
)

;; Update platform fee (owner only)
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u20) err-invalid-input) ;; Max 20%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Get campaign performance summary
(define-read-only (get-campaign-performance (campaign-id uint))
  (let
    (
      (campaign-data (unwrap! (map-get? campaigns campaign-id) err-not-found))
      (revenue (get-campaign-revenue campaign-id))
    )
    (ok {
      campaign-id: campaign-id,
      impressions: (get actual-impressions campaign-data),
      target-impressions: (get target-impressions campaign-data),
      budget-spent: (- (get budget campaign-data) (get remaining-budget campaign-data)),
      total-revenue: revenue,
      active: (get active campaign-data)
    })
  )
)


;; title: podcast-ad-insertion-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

