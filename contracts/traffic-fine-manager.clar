;; Traffic Fine Payments System
;; A comprehensive smart contract for managing traffic violations, fines, and payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-violation-not-found (err u102))
(define-constant err-already-paid (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-dispute-window-closed (err u106))
(define-constant err-already-disputed (err u107))
(define-constant err-invalid-violation-type (err u108))
(define-constant err-payment-required (err u109))
(define-constant err-vehicle-not-registered (err u110))

;; Violation status constants
(define-constant status-pending u1)
(define-constant status-paid u2)
(define-constant status-disputed u3)
(define-constant status-dismissed u4)
(define-constant status-overdue u5)

;; Violation type constants
(define-constant type-speeding u1)
(define-constant type-red-light u2)
(define-constant type-parking u3)
(define-constant type-no-insurance u4)
(define-constant type-reckless-driving u5)
(define-constant type-illegal-turn u6)
(define-constant type-stop-sign u7)
(define-constant type-expired-registration u8)

;; Data Variables
(define-data-var violation-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var grace-period-days uint u30)
(define-data-var late-fee-percentage uint u10)
(define-data-var early-payment-discount uint u5)
(define-data-var dispute-deadline-days uint u14)
(define-data-var total-fines-collected uint u0)
(define-data-var total-violations-issued uint u0)

;; Data Maps
(define-map authorities principal bool)
(define-map violation-penalties uint uint)

(define-map violations
  uint
  {
    vehicle-id: (string-ascii 20),
    driver-id: principal,
    violation-type: uint,
    severity: uint,
    location-lat: int,
    location-lon: int,
    timestamp: uint,
    evidence-hash: (string-ascii 64),
    fine-amount: uint,
    amount-paid: uint,
    status: uint,
    issued-by: principal,
    due-date: uint,
    late-fees: uint,
    payment-date: (optional uint)
  }
)

(define-map vehicle-violation-count (string-ascii 20) uint)
(define-map driver-violation-count principal uint)

(define-map payment-records
  { violation-id: uint, payment-index: uint }
  {
    payer: principal,
    amount: uint,
    timestamp: uint,
    transaction-hash: (string-ascii 64)
  }
)

(define-map payment-count uint uint)

(define-map disputes
  uint
  {
    violation-id: uint,
    filed-by: principal,
    reason: (string-ascii 256),
    evidence-hash: (string-ascii 64),
    filed-at: uint,
    status: uint,
    reviewed-by: (optional principal),
    resolution-notes: (optional (string-ascii 256)),
    resolved-at: (optional uint)
  }
)

(define-map violation-disputes uint uint)

(define-map vehicle-registry (string-ascii 20) principal)

;; Private Functions
(define-private (is-authority (user principal))
  (default-to false (map-get? authorities user))
)

(define-private (calculate-late-fee (base-amount uint) (days-overdue uint))
  (let
    (
      (daily-rate (/ (* base-amount (var-get late-fee-percentage)) u36500))
      (total-late-fee (* daily-rate days-overdue))
    )
    total-late-fee
  )
)

(define-private (calculate-early-discount (base-amount uint))
  (/ (* base-amount (var-get early-payment-discount)) u100)
)

(define-private (get-violation-count-multiplier (count uint))
  (if (>= count u5)
    u200
    (if (>= count u3)
      u150
      (if (>= count u2)
        u120
        u100
      )
    )
  )
)

;; Public Functions - Administrative
(define-public (add-authority (authority principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorities authority true))
  )
)

(define-public (remove-authority (authority principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorities authority))
  )
)

(define-public (set-violation-penalty (violation-type uint) (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set violation-penalties violation-type amount))
  )
)

(define-public (set-grace-period (days uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set grace-period-days days))
  )
)

(define-public (set-late-fee-percentage (percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set late-fee-percentage percentage))
  )
)

(define-public (set-early-payment-discount (discount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set early-payment-discount discount))
  )
)

(define-public (register-vehicle (vehicle-id (string-ascii 20)) (owner principal))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) (is-authority tx-sender)) err-not-authorized)
    (ok (map-set vehicle-registry vehicle-id owner))
  )
)

;; Public Functions - Violation Management
(define-public (issue-violation
  (vehicle-id (string-ascii 20))
  (driver-id principal)
  (violation-type uint)
  (severity uint)
  (location-lat int)
  (location-lon int)
  (evidence-hash (string-ascii 64))
)
  (let
    (
      (violation-id (+ (var-get violation-nonce) u1))
      (base-penalty (default-to u0 (map-get? violation-penalties violation-type)))
      (vehicle-count (default-to u0 (map-get? vehicle-violation-count vehicle-id)))
      (driver-count (default-to u0 (map-get? driver-violation-count driver-id)))
      (repeat-multiplier (get-violation-count-multiplier (+ vehicle-count driver-count)))
      (severity-multiplier (+ u100 (* severity u25)))
      (final-amount (/ (* (* base-penalty repeat-multiplier) severity-multiplier) u10000))
      (grace-period-blocks (* (var-get grace-period-days) u144))
      (current-block stacks-block-height)
      (due-date (+ current-block grace-period-blocks))
    )
    (asserts! (is-authority tx-sender) err-not-authorized)
    (asserts! (> base-penalty u0) err-invalid-violation-type)
    
    (map-set violations violation-id
      {
        vehicle-id: vehicle-id,
        driver-id: driver-id,
        violation-type: violation-type,
        severity: severity,
        location-lat: location-lat,
        location-lon: location-lon,
        timestamp: current-block,
        evidence-hash: evidence-hash,
        fine-amount: final-amount,
        amount-paid: u0,
        status: status-pending,
        issued-by: tx-sender,
        due-date: due-date,
        late-fees: u0,
        payment-date: none
      }
    )
    
    (map-set vehicle-violation-count vehicle-id (+ vehicle-count u1))
    (map-set driver-violation-count driver-id (+ driver-count u1))
    (map-set payment-count violation-id u0)
    
    (var-set violation-nonce violation-id)
    (var-set total-violations-issued (+ (var-get total-violations-issued) u1))
    
    (ok violation-id)
  )
)

(define-public (update-violation-status (violation-id uint) (new-status uint))
  (let
    (
      (violation (unwrap! (map-get? violations violation-id) err-violation-not-found))
    )
    (asserts! (is-authority tx-sender) err-not-authorized)
    (asserts! (<= new-status u5) err-invalid-status)
    
    (ok (map-set violations violation-id
      (merge violation { status: new-status })
    ))
  )
)

(define-public (apply-late-fees (violation-id uint))
  (let
    (
      (violation (unwrap! (map-get? violations violation-id) err-violation-not-found))
      (current-status (get status violation))
      (due-date (get due-date violation))
      (fine-amount (get fine-amount violation))
      (current-late-fees (get late-fees violation))
      (current-block stacks-block-height)
    )
    (asserts! (is-authority tx-sender) err-not-authorized)
    (asserts! (is-eq current-status status-pending) err-invalid-status)
    (asserts! (> current-block due-date) err-invalid-status)
    
    (let
      (
        (days-overdue (/ (- current-block due-date) u144))
        (new-late-fees (calculate-late-fee fine-amount days-overdue))
      )
      (ok (map-set violations violation-id
        (merge violation {
          late-fees: new-late-fees,
          status: status-overdue
        })
      ))
    )
  )
)

;; Public Functions - Payment Processing
(define-public (pay-fine (violation-id uint) (amount uint))
  (let
    (
      (violation (unwrap! (map-get? violations violation-id) err-violation-not-found))
      (fine-amount (get fine-amount violation))
      (late-fees (get late-fees violation))
      (amount-paid (get amount-paid violation))
      (current-status (get status violation))
      (total-due (+ fine-amount late-fees))
      (remaining-balance (- total-due amount-paid))
      (current-payment-count (default-to u0 (map-get? payment-count violation-id)))
      (current-block stacks-block-height)
    )
    (asserts! (not (is-eq current-status status-paid)) err-already-paid)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount remaining-balance) err-invalid-amount)
    
    ;; Record payment
    (map-set payment-records
      { violation-id: violation-id, payment-index: current-payment-count }
      {
        payer: tx-sender,
        amount: amount,
        timestamp: current-block,
        transaction-hash: ""
      }
    )
    
    (map-set payment-count violation-id (+ current-payment-count u1))
    
    (let
      (
        (new-amount-paid (+ amount-paid amount))
        (is-fully-paid (>= new-amount-paid total-due))
      )
      (map-set violations violation-id
        (merge violation {
          amount-paid: new-amount-paid,
          status: (if is-fully-paid status-paid current-status),
          payment-date: (if is-fully-paid (some current-block) none)
        })
      )
      
      (if is-fully-paid
        (var-set total-fines-collected (+ (var-get total-fines-collected) total-due))
        true
      )
      
      (ok is-fully-paid)
    )
  )
)

;; Public Functions - Dispute Management
(define-public (file-dispute
  (violation-id uint)
  (reason (string-ascii 256))
  (evidence-hash (string-ascii 64))
)
  (let
    (
      (violation (unwrap! (map-get? violations violation-id) err-violation-not-found))
      (violation-timestamp (get timestamp violation))
      (dispute-deadline-blocks (* (var-get dispute-deadline-days) u144))
      (dispute-id (+ (var-get dispute-nonce) u1))
      (existing-dispute (map-get? violation-disputes violation-id))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get driver-id violation)) err-not-authorized)
    (asserts! (<= current-block (+ violation-timestamp dispute-deadline-blocks)) err-dispute-window-closed)
    (asserts! (is-none existing-dispute) err-already-disputed)
    
    (map-set disputes dispute-id
      {
        violation-id: violation-id,
        filed-by: tx-sender,
        reason: reason,
        evidence-hash: evidence-hash,
        filed-at: current-block,
        status: status-disputed,
        reviewed-by: none,
        resolution-notes: none,
        resolved-at: none
      }
    )
    
    (map-set violation-disputes violation-id dispute-id)
    
    (map-set violations violation-id
      (merge violation { status: status-disputed })
    )
    
    (var-set dispute-nonce dispute-id)
    
    (ok dispute-id)
  )
)

(define-public (review-dispute
  (dispute-id uint)
  (approved bool)
  (resolution-notes (string-ascii 256))
)
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-violation-not-found))
      (violation-id (get violation-id dispute))
      (violation (unwrap! (map-get? violations violation-id) err-violation-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-authority tx-sender) err-not-authorized)
    
    (map-set disputes dispute-id
      (merge dispute {
        status: (if approved status-dismissed status-pending),
        reviewed-by: (some tx-sender),
        resolution-notes: (some resolution-notes),
        resolved-at: (some current-block)
      })
    )
    
    (map-set violations violation-id
      (merge violation {
        status: (if approved status-dismissed status-pending)
      })
    )
    
    (ok approved)
  )
)

;; Read-only Functions
(define-read-only (get-violation-details (violation-id uint))
  (map-get? violations violation-id)
)

(define-read-only (get-dispute-details (dispute-id uint))
  (map-get? disputes dispute-id)
)

(define-read-only (get-payment-record (violation-id uint) (payment-index uint))
  (map-get? payment-records { violation-id: violation-id, payment-index: payment-index })
)

(define-read-only (get-vehicle-violation-count (vehicle-id (string-ascii 20)))
  (default-to u0 (map-get? vehicle-violation-count vehicle-id))
)

(define-read-only (get-driver-violation-count (driver principal))
  (default-to u0 (map-get? driver-violation-count driver))
)

(define-read-only (get-violation-penalty (violation-type uint))
  (map-get? violation-penalties violation-type)
)

(define-read-only (is-registered-authority (user principal))
  (is-authority user)
)

(define-read-only (get-system-config)
  {
    grace-period-days: (var-get grace-period-days),
    late-fee-percentage: (var-get late-fee-percentage),
    early-payment-discount: (var-get early-payment-discount),
    dispute-deadline-days: (var-get dispute-deadline-days)
  }
)

(define-read-only (get-system-stats)
  {
    total-violations-issued: (var-get total-violations-issued),
    total-fines-collected: (var-get total-fines-collected),
    violation-nonce: (var-get violation-nonce),
    dispute-nonce: (var-get dispute-nonce)
  }
)

(define-read-only (get-payment-count (violation-id uint))
  (default-to u0 (map-get? payment-count violation-id))
)

(define-read-only (get-vehicle-owner (vehicle-id (string-ascii 20)))
  (map-get? vehicle-registry vehicle-id)
)

(define-read-only (check-payment-status (violation-id uint))
  (match (map-get? violations violation-id)
    violation
      (let
        (
          (fine-amount (get fine-amount violation))
          (late-fees (get late-fees violation))
          (amount-paid (get amount-paid violation))
          (total-due (+ fine-amount late-fees))
          (remaining-balance (- total-due amount-paid))
        )
        (ok {
          total-due: total-due,
          amount-paid: amount-paid,
          remaining-balance: remaining-balance,
          status: (get status violation),
          is-paid: (is-eq (get status violation) status-paid)
        })
      )
    err-violation-not-found
  )
)

;; Initialize default penalties
(map-set violation-penalties type-speeding u50000000)
(map-set violation-penalties type-red-light u75000000)
(map-set violation-penalties type-parking u25000000)
(map-set violation-penalties type-no-insurance u200000000)
(map-set violation-penalties type-reckless-driving u150000000)
(map-set violation-penalties type-illegal-turn u40000000)
(map-set violation-penalties type-stop-sign u60000000)
(map-set violation-penalties type-expired-registration u80000000)

;; title: traffic-fine-manager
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

