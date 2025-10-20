;; Decentralized Auction Settlement and Rewards Protocol
;; Manages auction finalization, asset ownership transfers, bidder incentives, and revenue distribution

;; Error Constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-AUCTION-DOES-NOT-EXIST (err u101))
(define-constant ERR-AUCTION-STILL-ACTIVE (err u102))
(define-constant ERR-SETTLEMENT-ALREADY-COMPLETED (err u103))
(define-constant ERR-NO-VALID-WINNER (err u104))
(define-constant ERR-ASSET-TRANSFER-FAILURE (err u105))
(define-constant ERR-BALANCE-TOO-LOW (err u106))
(define-constant ERR-SELF-REFERRAL-NOT-ALLOWED (err u107))
(define-constant ERR-RATE-EXCEEDS-MAXIMUM (err u108))
(define-constant ERR-FEE-LIMIT-EXCEEDED (err u109))
(define-constant ERR-BID-TOO-LOW (err u110))
(define-constant ERR-INVALID-INPUT (err u111))
(define-constant ERR-AUCTION-ALREADY-EXISTS (err u112))
(define-constant ERR-ASSET-ALREADY-EXISTS (err u113))
(define-constant ERR-INVALID-DURATION (err u114))

;; Contract Configuration
(define-constant contract-administrator tx-sender)
(define-constant points-per-stx-bid u10)
(define-constant referral-bonus-percentage u5)
(define-constant marketplace-fee-basis-points u250)
(define-constant loyalty-redemption-ratio u100)
(define-constant referred-user-point-multiplier u2)
(define-constant max-referral-rate u100)
(define-constant max-platform-fee u1000)
(define-constant max-loyalty-rate u1000)
(define-constant min-auction-duration u10)
(define-constant max-auction-duration u52560)

;; Dynamic Configuration Variables
(define-data-var loyalty-points-rate uint points-per-stx-bid)
(define-data-var referral-commission-rate uint referral-bonus-percentage)
(define-data-var platform-fee-percentage uint marketplace-fee-basis-points)

;; Auction State Storage
(define-map active-auctions
  { auction-identifier: uint }
  {
    auction-creator: principal,
    asset-identifier: uint,
    winning-bidder: (optional principal),
    winning-bid-amount: uint,
    auction-end-block: uint,
    settlement-complete: bool,
    ownership-transferred: bool
  }
)

;; Asset Registry
(define-map registered-assets
  { asset-identifier: uint }
  {
    current-owner: principal,
    metadata-location: (string-ascii 256),
    asset-category: (string-ascii 50)
  }
)

;; Loyalty Points Ledger
(define-map participant-loyalty-balances
  { participant-address: principal }
  { accumulated-points: uint }
)

;; Referral Tracking System
(define-map referrer-statistics
  { referrer-address: principal }
  { successful-referrals: uint, earned-commission: uint }
)

;; Historical Bid Records
(define-map auction-bid-records
  { auction-identifier: uint, bidder-address: principal }
  { submitted-bid-amount: uint, submission-block: uint }
)

;; Query Functions

(define-read-only (get-auction-details (auction-identifier uint))
  (map-get? active-auctions { auction-identifier: auction-identifier })
)

(define-read-only (get-asset-information (asset-identifier uint))
  (map-get? registered-assets { asset-identifier: asset-identifier })
)

(define-read-only (get-participant-points (participant-address principal))
  (default-to u0 (get accumulated-points (map-get? participant-loyalty-balances { participant-address: participant-address })))
)

(define-read-only (get-referrer-performance (referrer-address principal))
  (map-get? referrer-statistics { referrer-address: referrer-address })
)

(define-read-only (check-auction-completion (auction-identifier uint))
  (match (get-auction-details auction-identifier)
    auction-record (>= stacks-block-height (get auction-end-block auction-record))
    false
  )
)

(define-read-only (compute-marketplace-fee (transaction-amount uint))
  (/ (* transaction-amount (var-get platform-fee-percentage)) u10000)
)

(define-read-only (get-current-loyalty-rate)
  (var-get loyalty-points-rate)
)

(define-read-only (get-current-referral-rate)
  (var-get referral-commission-rate)
)

(define-read-only (get-current-platform-fee)
  (var-get platform-fee-percentage)
)

;; Internal Helper Functions

(define-private (credit-loyalty-points (participant-address principal) (bid-value uint))
  (let (
    (existing-balance (get-participant-points participant-address))
    (earned-points (* bid-value (var-get loyalty-points-rate)))
    (updated-balance (+ existing-balance earned-points))
  )
    (map-set participant-loyalty-balances
      { participant-address: participant-address }
      { accumulated-points: updated-balance }
    )
  )
)

(define-private (distribute-referral-commission (referrer-address principal) (bid-value uint))
  (let (
    (commission-amount (/ (* bid-value (var-get referral-commission-rate)) u100))
    (referrer-stats (default-to 
      { successful-referrals: u0, earned-commission: u0 }
      (get-referrer-performance referrer-address)
    ))
    (updated-referral-count (+ (get successful-referrals referrer-stats) u1))
    (updated-commission-total (+ (get earned-commission referrer-stats) commission-amount))
  )
    (map-set referrer-statistics
      { referrer-address: referrer-address }
      {
        successful-referrals: updated-referral-count,
        earned-commission: updated-commission-total
      }
    )
    (stx-transfer? commission-amount tx-sender referrer-address)
  )
)

;; Core Transaction Functions

(define-public (transfer-asset-to-winner (auction-identifier uint))
  (let (
    (auction-record (unwrap! (get-auction-details auction-identifier) ERR-AUCTION-DOES-NOT-EXIST))
  )
    (asserts! (check-auction-completion auction-identifier) ERR-AUCTION-STILL-ACTIVE)
    (asserts! (not (get ownership-transferred auction-record)) ERR-SETTLEMENT-ALREADY-COMPLETED)
    
    (match (get winning-bidder auction-record)
      winner-address 
        (let (
          (asset-record (unwrap! (get-asset-information (get asset-identifier auction-record)) ERR-AUCTION-DOES-NOT-EXIST))
        )
          (map-set registered-assets
            { asset-identifier: (get asset-identifier auction-record) }
            (merge asset-record { current-owner: winner-address })
          )
          (map-set active-auctions
            { auction-identifier: auction-identifier }
            (merge auction-record { ownership-transferred: true })
          )
          (ok true)
        )
      ERR-NO-VALID-WINNER
    )
  )
)

(define-public (complete-auction-settlement (auction-identifier uint))
  (let (
    (auction-record (unwrap! (get-auction-details auction-identifier) ERR-AUCTION-DOES-NOT-EXIST))
  )
    (asserts! (check-auction-completion auction-identifier) ERR-AUCTION-STILL-ACTIVE)
    (asserts! (not (get settlement-complete auction-record)) ERR-SETTLEMENT-ALREADY-COMPLETED)
    
    (match (get winning-bidder auction-record)
      winner-address 
        (let (
          (final-bid-amount (get winning-bid-amount auction-record))
          (marketplace-fee (compute-marketplace-fee final-bid-amount))
          (creator-payment (- final-bid-amount marketplace-fee))
        )
          (try! (stx-transfer? creator-payment tx-sender (get auction-creator auction-record)))
          (try! (stx-transfer? marketplace-fee tx-sender contract-administrator))
          (try! (transfer-asset-to-winner auction-identifier))
          (map-set active-auctions
            { auction-identifier: auction-identifier }
            (merge auction-record { settlement-complete: true })
          )
          (ok true)
        )
      (begin
        (map-set active-auctions
          { auction-identifier: auction-identifier }
          (merge auction-record { settlement-complete: true })
        )
        (ok true)
      )
    )
  )
)

(define-public (record-bid-and-reward (auction-identifier uint) (bidder-address principal) (bid-value uint))
  (begin
    ;; Validate inputs
    (asserts! (> bid-value u0) ERR-INVALID-INPUT)
    (asserts! (is-some (get-auction-details auction-identifier)) ERR-AUCTION-DOES-NOT-EXIST)
    ;; Ensure caller is authorized to record bids for the given address
    (asserts! 
      (or 
        (is-eq tx-sender bidder-address)
        (is-eq tx-sender contract-administrator)
      )
      ERR-UNAUTHORIZED-ACCESS
    )
    
    (map-set auction-bid-records
      { auction-identifier: auction-identifier, bidder-address: bidder-address }
      { submitted-bid-amount: bid-value, submission-block: stacks-block-height }
    )
    (credit-loyalty-points bidder-address bid-value)
    (ok true)
  )
)

(define-public (award-bonus-loyalty (participant-address principal) (bonus-amount uint))
  (begin
    ;; Validate inputs
    (asserts! (> bonus-amount u0) ERR-INVALID-INPUT)
    (asserts! 
      (or (is-eq tx-sender contract-administrator) (is-eq tx-sender participant-address)) 
      ERR-UNAUTHORIZED-ACCESS
    )
    (let (
      (current-balance (get-participant-points participant-address))
      (new-balance (+ current-balance bonus-amount))
    )
      (map-set participant-loyalty-balances
        { participant-address: participant-address }
        { accumulated-points: new-balance }
      )
    )
    (ok true)
  )
)

(define-public (process-referral-rewards (referrer-address principal) (referred-bidder principal) (bid-value uint))
  (begin
    ;; Validate inputs
    (asserts! (> bid-value u0) ERR-INVALID-INPUT)
    (asserts! (not (is-eq referrer-address referred-bidder)) ERR-SELF-REFERRAL-NOT-ALLOWED)
    
    (try! (distribute-referral-commission referrer-address bid-value))
    (credit-loyalty-points referred-bidder (* bid-value referred-user-point-multiplier))
    (ok true)
  )
)

(define-public (exchange-points-for-stx (points-to-convert uint))
  (let (
    (available-points (get-participant-points tx-sender))
    (stx-equivalent (/ points-to-convert loyalty-redemption-ratio))
  )
    (asserts! (>= available-points points-to-convert) ERR-BALANCE-TOO-LOW)
    (map-set participant-loyalty-balances
      { participant-address: tx-sender }
      { accumulated-points: (- available-points points-to-convert) }
    )
    (stx-transfer? stx-equivalent contract-administrator tx-sender)
  )
)

;; Administrative Configuration Functions

(define-public (update-loyalty-rate (new-rate-value uint))
  (begin
    ;; Validate inputs
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-rate-value max-loyalty-rate) ERR-RATE-EXCEEDS-MAXIMUM)
    
    (var-set loyalty-points-rate new-rate-value)
    (ok true)
  )
)

(define-public (update-referral-commission (new-commission-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-commission-rate max-referral-rate) ERR-RATE-EXCEEDS-MAXIMUM)
    (var-set referral-commission-rate new-commission-rate)
    (ok true)
  )
)

(define-public (update-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-fee-percentage max-platform-fee) ERR-FEE-LIMIT-EXCEEDED)
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

;; Asset and Auction Management Functions

(define-public (register-new-asset (asset-identifier uint) (metadata-location (string-ascii 256)) (asset-category (string-ascii 50)))
  (begin
    ;; Validate inputs
    (asserts! (> asset-identifier u0) ERR-INVALID-INPUT)
    (asserts! (is-none (get-asset-information asset-identifier)) ERR-ASSET-ALREADY-EXISTS)
    (asserts! (> (len metadata-location) u0) ERR-INVALID-INPUT)
    (asserts! (> (len asset-category) u0) ERR-INVALID-INPUT)
    
    (map-set registered-assets
      { asset-identifier: asset-identifier }
      {
        current-owner: tx-sender,
        metadata-location: metadata-location,
        asset-category: asset-category
      }
    )
    (ok true)
  )
)

(define-public (initialize-auction (auction-identifier uint) (asset-identifier uint) (duration-blocks uint))
  (let (
    (asset-record (unwrap! (get-asset-information asset-identifier) ERR-AUCTION-DOES-NOT-EXIST))
  )
    ;; Validate inputs
    (asserts! (> auction-identifier u0) ERR-INVALID-INPUT)
    (asserts! (is-none (get-auction-details auction-identifier)) ERR-AUCTION-ALREADY-EXISTS)
    (asserts! (>= duration-blocks min-auction-duration) ERR-INVALID-DURATION)
    (asserts! (<= duration-blocks max-auction-duration) ERR-INVALID-DURATION)
    (asserts! (is-eq (get current-owner asset-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    
    (map-set active-auctions
      { auction-identifier: auction-identifier }
      {
        auction-creator: tx-sender,
        asset-identifier: asset-identifier,
        winning-bidder: none,
        winning-bid-amount: u0,
        auction-end-block: (+ stacks-block-height duration-blocks),
        settlement-complete: false,
        ownership-transferred: false
      }
    )
    (ok true)
  )
)

(define-public (submit-bid (auction-identifier uint) (bid-value uint))
  (let (
    (auction-record (unwrap! (get-auction-details auction-identifier) ERR-AUCTION-DOES-NOT-EXIST))
  )
    (asserts! (not (check-auction-completion auction-identifier)) ERR-AUCTION-STILL-ACTIVE)
    (asserts! (> bid-value (get winning-bid-amount auction-record)) ERR-BID-TOO-LOW)
    
    (match (get winning-bidder auction-record)
      previous-winner 
        (try! (stx-transfer? (get winning-bid-amount auction-record) tx-sender previous-winner))
      true
    )
    
    (try! (stx-transfer? bid-value tx-sender (as-contract tx-sender)))
    
    (map-set active-auctions
      { auction-identifier: auction-identifier }
      (merge auction-record {
        winning-bidder: (some tx-sender),
        winning-bid-amount: bid-value
      })
    )
    
    (try! (record-bid-and-reward auction-identifier tx-sender bid-value))
    
    (ok true)
  )
)