;; Tiered Loyalty Rewards Platform
;; A blockchain-based customer loyalty program featuring multi-tier membership levels, points accumulation with tier-based multipliers, time-bound point expiration, merchant integration, reward redemption catalog, and peer-to-peer point transfers

(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INSUFFICIENT-POINTS-BALANCE (err u101))
(define-constant ERR-INVALID-AMOUNT-VALUE (err u102))
(define-constant ERR-MERCHANT-DOES-NOT-EXIST (err u103))
(define-constant ERR-REWARD-DOES-NOT-EXIST (err u104))
(define-constant ERR-INSUFFICIENT-POINTS-FOR-REDEMPTION (err u105))
(define-constant ERR-POINTS-BATCH-EXPIRED (err u106))
(define-constant ERR-TIER-REQUIREMENT-NOT-MET (err u107))
(define-constant ERR-ENTITY-ALREADY-EXISTS (err u108))
(define-constant ERR-INVALID-PERCENTAGE-VALUE (err u109))
(define-constant ERR-POINTS-ALREADY-EXPIRED (err u110))
(define-constant ERR-INVALID-INPUT-PARAMETERS (err u111))

(define-constant contract-owner tx-sender)
(define-constant points-precision-decimals u6)
(define-constant seconds-in-one-day u86400)
(define-constant days-in-one-year u365)

(define-constant bronze-tier-minimum-points u0)
(define-constant silver-tier-minimum-points u1000)
(define-constant gold-tier-minimum-points u5000)
(define-constant platinum-tier-minimum-points u15000)

(define-map customer-loyalty-accounts
  principal
  {
    total-accumulated-points: uint,
    currently-available-points: uint,
    lifetime-points-earned: uint,
    lifetime-points-redeemed: uint,
    membership-tier-level: (string-ascii 10),
    tier-advancement-progress: uint,
    last-transaction-timestamp: uint
  })

(define-map point-expiration-batches
  { customer-wallet: principal, expiration-batch-id: uint }
  {
    batch-point-amount: uint,
    expiration-block-height: uint,
    points-earned-at-block: uint
  })

(define-map registered-merchant-accounts
  principal
  {
    business-display-name: (string-ascii 50),
    points-earning-rate: uint,
    merchant-account-active: bool,
    total-points-distributed: uint
  })

(define-map reward-catalog-items
  uint
  {
    reward-display-name: (string-ascii 100),
    reward-full-description: (string-ascii 500),
    redemption-points-cost: uint,
    issuing-merchant-wallet: principal,
    reward-currently-active: bool,
    total-redemptions-count: uint,
    minimum-tier-required: (string-ascii 10)
  })

(define-map platform-transaction-ledger
  uint
  {
    customer-wallet-address: principal,
    transaction-type-label: (string-ascii 20),
    transaction-point-amount: uint,
    related-merchant-wallet: (optional principal),
    related-reward-catalog-id: (optional uint),
    transaction-unix-timestamp: uint,
    transaction-block-height: uint
  })

(define-data-var next-available-reward-id uint u1)
(define-data-var next-available-transaction-id uint u1)
(define-data-var next-available-batch-id uint u1)
(define-data-var point-expiration-period-days uint u365)
(define-data-var platform-operations-paused bool false)

(define-private (verify-contract-owner-authorization)
  (is-eq tx-sender contract-owner))

(define-private (retrieve-current-block-height)
  stacks-block-height)

(define-private (validate-merchant-name-format (business-name (string-ascii 50)))
  (and (> (len business-name) u0) (<= (len business-name) u50)))

(define-private (validate-reward-name-format (reward-name (string-ascii 100)))
  (and (> (len reward-name) u0) (<= (len reward-name) u100)))

(define-private (validate-description-format (description-text (string-ascii 500)))
  (<= (len description-text) u500))

(define-private (validate-tier-level-name (tier-name (string-ascii 10)))
  (or (is-eq tier-name "BRONZE")
      (is-eq tier-name "SILVER")
      (is-eq tier-name "GOLD")
      (is-eq tier-name "PLATINUM")))

(define-private (validate-wallet-address (wallet-address principal))
  (not (is-eq wallet-address 'SP000000000000000000002Q6VF78)))

(define-private (validate-batch-identifier (batch-identifier uint))
  (> batch-identifier u0))

(define-private (determine-membership-tier (total-lifetime-points uint))
  (if (>= total-lifetime-points platinum-tier-minimum-points)
    "PLATINUM"
    (if (>= total-lifetime-points gold-tier-minimum-points)
      "GOLD"
      (if (>= total-lifetime-points silver-tier-minimum-points)
        "SILVER"
        "BRONZE"))))

(define-private (compute-tier-progress-percentage (total-lifetime-points uint))
  (let ((current-membership-tier (determine-membership-tier total-lifetime-points)))
    (if (is-eq current-membership-tier "PLATINUM")
      u100
      (if (is-eq current-membership-tier "GOLD")
        (/ (* (- total-lifetime-points gold-tier-minimum-points) u100) (- platinum-tier-minimum-points gold-tier-minimum-points))
        (if (is-eq current-membership-tier "SILVER")
          (/ (* (- total-lifetime-points silver-tier-minimum-points) u100) (- gold-tier-minimum-points silver-tier-minimum-points))
          (/ (* total-lifetime-points u100) silver-tier-minimum-points))))))

(define-private (retrieve-tier-earning-multiplier (membership-tier (string-ascii 10)))
  (if (is-eq membership-tier "PLATINUM")
    u150
    (if (is-eq membership-tier "GOLD")
      u125
      (if (is-eq membership-tier "SILVER")
        u110
        u100))))

(define-private (check-points-expiration-status (expiration-block uint))
  (> (retrieve-current-block-height) expiration-block))

(define-private (log-transaction-to-ledger
  (customer-wallet principal)
  (transaction-type (string-ascii 20))
  (point-amount uint)
  (merchant-wallet (optional principal))
  (reward-catalog-id (optional uint)))
  (let ((transaction-identifier (var-get next-available-transaction-id)))
    (begin
      (map-set platform-transaction-ledger transaction-identifier
        {
          customer-wallet-address: customer-wallet,
          transaction-type-label: transaction-type,
          transaction-point-amount: point-amount,
          related-merchant-wallet: merchant-wallet,
          related-reward-catalog-id: reward-catalog-id,
          transaction-unix-timestamp: stacks-block-height,
          transaction-block-height: (retrieve-current-block-height)
        })
      (var-set next-available-transaction-id (+ transaction-identifier u1))
      true)))

(define-private (modify-customer-loyalty-account
  (customer-wallet principal)
  (total-points-adjustment int)
  (available-points-adjustment int)
  (lifetime-earned-adjustment uint)
  (lifetime-redeemed-adjustment uint))
  (let ((existing-account-data (map-get? customer-loyalty-accounts customer-wallet)))
    (match existing-account-data
      account-data
      (let ((new-total-points (if (< total-points-adjustment 0)
                               (if (>= (get total-accumulated-points account-data) (to-uint (- 0 total-points-adjustment)))
                                 (- (get total-accumulated-points account-data) (to-uint (- 0 total-points-adjustment)))
                                 u0)
                               (+ (get total-accumulated-points account-data) (to-uint total-points-adjustment))))
            (new-available-points (if (< available-points-adjustment 0)
                                  (if (>= (get currently-available-points account-data) (to-uint (- 0 available-points-adjustment)))
                                    (- (get currently-available-points account-data) (to-uint (- 0 available-points-adjustment)))
                                    u0)
                                  (+ (get currently-available-points account-data) (to-uint available-points-adjustment))))
            (new-lifetime-earned (+ (get lifetime-points-earned account-data) lifetime-earned-adjustment))
            (new-lifetime-redeemed (+ (get lifetime-points-redeemed account-data) lifetime-redeemed-adjustment))
            (new-membership-tier (determine-membership-tier new-lifetime-earned))
            (new-tier-progress (compute-tier-progress-percentage new-lifetime-earned)))
        (begin
          (map-set customer-loyalty-accounts customer-wallet
            {
              total-accumulated-points: new-total-points,
              currently-available-points: new-available-points,
              lifetime-points-earned: new-lifetime-earned,
              lifetime-points-redeemed: new-lifetime-redeemed,
              membership-tier-level: new-membership-tier,
              tier-advancement-progress: new-tier-progress,
              last-transaction-timestamp: (retrieve-current-block-height)
            })
          true))
      (let ((initial-lifetime-earned lifetime-earned-adjustment)
            (initial-membership-tier (determine-membership-tier initial-lifetime-earned))
            (initial-tier-progress (compute-tier-progress-percentage initial-lifetime-earned)))
        (begin
          (map-set customer-loyalty-accounts customer-wallet
            {
              total-accumulated-points: (to-uint total-points-adjustment),
              currently-available-points: (to-uint available-points-adjustment),
              lifetime-points-earned: initial-lifetime-earned,
              lifetime-points-redeemed: lifetime-redeemed-adjustment,
              membership-tier-level: initial-membership-tier,
              tier-advancement-progress: initial-tier-progress,
              last-transaction-timestamp: (retrieve-current-block-height)
            })
          true)))))

(define-public (register-new-merchant (business-name (string-ascii 50)) (points-rate uint))
  (begin
    (asserts! (is-none (map-get? registered-merchant-accounts tx-sender)) ERR-ENTITY-ALREADY-EXISTS)
    (asserts! (validate-merchant-name-format business-name) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (> points-rate u0) ERR-INVALID-AMOUNT-VALUE)
    (ok (map-set registered-merchant-accounts tx-sender
      {
        business-display-name: business-name,
        points-earning-rate: points-rate,
        merchant-account-active: true,
        total-points-distributed: u0
      }))))

(define-public (modify-merchant-active-status (merchant-wallet principal) (active-status bool))
  (let ((merchant-data (unwrap! (map-get? registered-merchant-accounts merchant-wallet) ERR-MERCHANT-DOES-NOT-EXIST)))
    (begin
      (asserts! (verify-contract-owner-authorization) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (validate-wallet-address merchant-wallet) ERR-INVALID-INPUT-PARAMETERS)
      (ok (map-set registered-merchant-accounts merchant-wallet
        (merge merchant-data { merchant-account-active: active-status }))))))

(define-public (update-merchant-points-rate (merchant-wallet principal) (new-points-rate uint))
  (let ((merchant-data (unwrap! (map-get? registered-merchant-accounts merchant-wallet) ERR-MERCHANT-DOES-NOT-EXIST)))
    (begin
      (asserts! (verify-contract-owner-authorization) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (validate-wallet-address merchant-wallet) ERR-INVALID-INPUT-PARAMETERS)
      (asserts! (> new-points-rate u0) ERR-INVALID-AMOUNT-VALUE)
      (ok (map-set registered-merchant-accounts merchant-wallet
        (merge merchant-data { points-earning-rate: new-points-rate }))))))

(define-public (add-reward-to-catalog 
  (reward-name (string-ascii 100))
  (reward-description (string-ascii 500))
  (points-cost uint)
  (minimum-tier (string-ascii 10)))
  (let ((reward-identifier (var-get next-available-reward-id)))
    (begin
      (asserts! (is-some (map-get? registered-merchant-accounts tx-sender)) ERR-MERCHANT-DOES-NOT-EXIST)
      (asserts! (validate-reward-name-format reward-name) ERR-INVALID-INPUT-PARAMETERS)
      (asserts! (validate-description-format reward-description) ERR-INVALID-INPUT-PARAMETERS)
      (asserts! (> points-cost u0) ERR-INVALID-AMOUNT-VALUE)
      (asserts! (validate-tier-level-name minimum-tier) ERR-INVALID-INPUT-PARAMETERS)
      (map-set reward-catalog-items reward-identifier
        {
          reward-display-name: reward-name,
          reward-full-description: reward-description,
          redemption-points-cost: points-cost,
          issuing-merchant-wallet: tx-sender,
          reward-currently-active: true,
          total-redemptions-count: u0,
          minimum-tier-required: minimum-tier
        })
      (begin
        (var-set next-available-reward-id (+ reward-identifier u1))
        (ok reward-identifier)))))

(define-public (modify-reward-active-status (reward-catalog-id uint) (active-status bool))
  (let ((reward-data (unwrap! (map-get? reward-catalog-items reward-catalog-id) ERR-REWARD-DOES-NOT-EXIST)))
    (begin
      (asserts! (is-eq (get issuing-merchant-wallet reward-data) tx-sender) ERR-UNAUTHORIZED-ACCESS)
      (ok (map-set reward-catalog-items reward-catalog-id
        (merge reward-data { reward-currently-active: active-status }))))))

(define-public (adjust-points-expiration-period (new-expiration-days uint))
  (begin
    (asserts! (verify-contract-owner-authorization) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (and (>= new-expiration-days u30) (<= new-expiration-days (* days-in-one-year u5))) ERR-INVALID-AMOUNT-VALUE)
    (ok (var-set point-expiration-period-days new-expiration-days))))

(define-public (toggle-platform-operations-pause)
  (begin
    (asserts! (verify-contract-owner-authorization) ERR-UNAUTHORIZED-ACCESS)
    (ok (var-set platform-operations-paused (not (var-get platform-operations-paused))))))

(define-public (process-customer-purchase (customer-wallet principal) (purchase-amount-stx uint))
  (let ((merchant-data (unwrap! (map-get? registered-merchant-accounts tx-sender) ERR-MERCHANT-DOES-NOT-EXIST)))
    (begin
      (asserts! (not (var-get platform-operations-paused)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (get merchant-account-active merchant-data) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (> purchase-amount-stx u0) ERR-INVALID-AMOUNT-VALUE)
      (asserts! (validate-wallet-address customer-wallet) ERR-INVALID-INPUT-PARAMETERS)
      (let ((base-points-earned (/ (* purchase-amount-stx (get points-earning-rate merchant-data)) (pow u10 points-precision-decimals)))
            (customer-account-info (map-get? customer-loyalty-accounts customer-wallet))
            (customer-current-tier (if (is-some customer-account-info)
                            (get membership-tier-level (unwrap-panic customer-account-info))
                            "BRONZE"))
            (tier-bonus-multiplier (retrieve-tier-earning-multiplier customer-current-tier))
            (final-points-awarded (/ (* base-points-earned tier-bonus-multiplier) u100))
            (batch-identifier (var-get next-available-batch-id))
            (expiration-block (+ (retrieve-current-block-height) (* (var-get point-expiration-period-days) seconds-in-one-day))))
        (modify-customer-loyalty-account customer-wallet (to-int final-points-awarded) (to-int final-points-awarded) final-points-awarded u0)
        (map-set point-expiration-batches
          { customer-wallet: customer-wallet, expiration-batch-id: batch-identifier }
          {
            batch-point-amount: final-points-awarded,
            expiration-block-height: expiration-block,
            points-earned-at-block: (retrieve-current-block-height)
          })
        (map-set registered-merchant-accounts tx-sender
          (merge merchant-data
                 { total-points-distributed: (+ (get total-points-distributed merchant-data) final-points-awarded) }))
        (begin
          (log-transaction-to-ledger customer-wallet "earn" final-points-awarded (some tx-sender) none)
          (var-set next-available-batch-id (+ batch-identifier u1))
          (ok final-points-awarded))))))

(define-public (redeem-catalog-reward (reward-catalog-id uint))
  (let ((reward-data (unwrap! (map-get? reward-catalog-items reward-catalog-id) ERR-REWARD-DOES-NOT-EXIST))
        (customer-account-info (unwrap! (map-get? customer-loyalty-accounts tx-sender) ERR-INSUFFICIENT-POINTS-BALANCE)))
    (begin
      (asserts! (not (var-get platform-operations-paused)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (get reward-currently-active reward-data) ERR-REWARD-DOES-NOT-EXIST)
      (asserts! (>= (get currently-available-points customer-account-info) (get redemption-points-cost reward-data)) ERR-INSUFFICIENT-POINTS-FOR-REDEMPTION)
      (let ((required-membership-tier (get minimum-tier-required reward-data))
            (customer-membership-tier (get membership-tier-level customer-account-info))
            (points-to-deduct (get redemption-points-cost reward-data)))
        (asserts! (or (is-eq required-membership-tier "BRONZE")
                      (and (is-eq required-membership-tier "SILVER") 
                           (or (is-eq customer-membership-tier "SILVER") (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                      (and (is-eq required-membership-tier "GOLD")
                           (or (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                      (and (is-eq required-membership-tier "PLATINUM")
                           (is-eq customer-membership-tier "PLATINUM"))) ERR-TIER-REQUIREMENT-NOT-MET)
        (modify-customer-loyalty-account tx-sender 
                                  (- 0 (to-int points-to-deduct))
                                  (- 0 (to-int points-to-deduct))
                                  u0 
                                  points-to-deduct)
        (map-set reward-catalog-items reward-catalog-id
          (merge reward-data
                 { total-redemptions-count: (+ (get total-redemptions-count reward-data) u1) }))
        (begin
          (log-transaction-to-ledger tx-sender "redeem" points-to-deduct (some (get issuing-merchant-wallet reward-data)) (some reward-catalog-id))
          (ok true))))))

(define-public (transfer-points-to-user (recipient-wallet principal) (transfer-amount uint))
  (let ((sender-account-info (unwrap! (map-get? customer-loyalty-accounts tx-sender) ERR-INSUFFICIENT-POINTS-BALANCE)))
    (begin
      (asserts! (not (var-get platform-operations-paused)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (> transfer-amount u0) ERR-INVALID-AMOUNT-VALUE)
      (asserts! (>= (get currently-available-points sender-account-info) transfer-amount) ERR-INSUFFICIENT-POINTS-FOR-REDEMPTION)
      (asserts! (not (is-eq tx-sender recipient-wallet)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (validate-wallet-address recipient-wallet) ERR-INVALID-INPUT-PARAMETERS)
      (modify-customer-loyalty-account tx-sender (- 0 (to-int transfer-amount)) (- 0 (to-int transfer-amount)) u0 u0)
      (modify-customer-loyalty-account recipient-wallet (to-int transfer-amount) (to-int transfer-amount) u0 u0)
      (begin
        (log-transaction-to-ledger tx-sender "transfer-out" transfer-amount none none)
        (log-transaction-to-ledger recipient-wallet "transfer-in" transfer-amount none none)
        (ok true)))))

(define-public (remove-expired-point-batch (customer-wallet principal) (batch-identifier uint))
  (begin
    (asserts! (validate-wallet-address customer-wallet) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (validate-batch-identifier batch-identifier) ERR-INVALID-INPUT-PARAMETERS)
    (let ((expiration-batch-data (unwrap! (map-get? point-expiration-batches { customer-wallet: customer-wallet, expiration-batch-id: batch-identifier }) ERR-POINTS-ALREADY-EXPIRED)))
      (begin
        (asserts! (check-points-expiration-status (get expiration-block-height expiration-batch-data)) ERR-POINTS-ALREADY-EXPIRED)
        (let ((expired-point-amount (get batch-point-amount expiration-batch-data)))
          (modify-customer-loyalty-account customer-wallet 
                                    (- 0 (to-int expired-point-amount))
                                    (- 0 (to-int expired-point-amount))
                                    u0 
                                    u0)
          (map-delete point-expiration-batches { customer-wallet: customer-wallet, expiration-batch-id: batch-identifier })
          (begin
            (log-transaction-to-ledger customer-wallet "expire" expired-point-amount none none)
            (ok expired-point-amount)))))))

(define-read-only (get-customer-account-details (customer-wallet principal))
  (map-get? customer-loyalty-accounts customer-wallet))

(define-read-only (get-merchant-account-details (merchant-wallet principal))
  (map-get? registered-merchant-accounts merchant-wallet))

(define-read-only (get-reward-catalog-item-details (reward-catalog-id uint))
  (map-get? reward-catalog-items reward-catalog-id))

(define-read-only (get-transaction-ledger-entry (transaction-id uint))
  (map-get? platform-transaction-ledger transaction-id))

(define-read-only (get-point-batch-expiration-details (customer-wallet principal) (batch-identifier uint))
  (map-get? point-expiration-batches { customer-wallet: customer-wallet, expiration-batch-id: batch-identifier }))

(define-read-only (get-platform-configuration-settings)
  {
    points-expiration-days: (var-get point-expiration-period-days),
    contract-paused: (var-get platform-operations-paused),
    next-reward-id: (var-get next-available-reward-id),
    next-transaction-id: (var-get next-available-transaction-id),
    contract-owner: contract-owner
  })

(define-read-only (verify-customer-can-redeem-reward (customer-wallet principal) (reward-catalog-id uint))
  (match (map-get? customer-loyalty-accounts customer-wallet)
    customer-account-info
    (match (map-get? reward-catalog-items reward-catalog-id)
      reward-data
      (let ((customer-membership-tier (get membership-tier-level customer-account-info))
            (required-membership-tier (get minimum-tier-required reward-data))
            (sufficient-points (>= (get currently-available-points customer-account-info) (get redemption-points-cost reward-data))))
        {
          has-sufficient-points: sufficient-points,
          meets-tier-requirement: (or (is-eq required-membership-tier "BRONZE")
                                     (and (is-eq required-membership-tier "SILVER") 
                                          (or (is-eq customer-membership-tier "SILVER") (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                                     (and (is-eq required-membership-tier "GOLD")
                                          (or (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                                     (and (is-eq required-membership-tier "PLATINUM")
                                          (is-eq customer-membership-tier "PLATINUM"))),
          can-redeem: (and sufficient-points
                          (or (is-eq required-membership-tier "BRONZE")
                              (and (is-eq required-membership-tier "SILVER") 
                                   (or (is-eq customer-membership-tier "SILVER") (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                              (and (is-eq required-membership-tier "GOLD")
                                   (or (is-eq customer-membership-tier "GOLD") (is-eq customer-membership-tier "PLATINUM")))
                              (and (is-eq required-membership-tier "PLATINUM")
                                   (is-eq customer-membership-tier "PLATINUM"))))
        })
      { has-sufficient-points: false, meets-tier-requirement: false, can-redeem: false })
    { has-sufficient-points: false, meets-tier-requirement: false, can-redeem: false }))

(define-read-only (get-membership-tier-thresholds)
  {
    bronze-threshold: bronze-tier-minimum-points,
    silver-threshold: silver-tier-minimum-points,
    gold-threshold: gold-tier-minimum-points,
    platinum-threshold: platinum-tier-minimum-points
  })