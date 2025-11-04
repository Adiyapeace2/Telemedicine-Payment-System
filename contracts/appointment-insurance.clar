(define-constant ERR_NOT_AUTHORIZED (err u500))
(define-constant ERR_POLICY_NOT_FOUND (err u501))
(define-constant ERR_CLAIM_EXISTS (err u502))
(define-constant ERR_INVALID_CLAIM (err u503))
(define-constant ERR_CLAIM_EXPIRED (err u504))
(define-constant ERR_INSUFFICIENT_POOL (err u505))
(define-constant ERR_INVALID_PREMIUM (err u506))

(define-data-var contract-admin principal tx-sender)
(define-data-var insurance-pool uint u0)
(define-data-var premium-rate uint u8)
(define-data-var total-policies uint u0)
(define-data-var total-claims-paid uint u0)

(define-map insurance-policies
    uint
    {
        appointment-id: uint,
        policyholder: principal,
        coverage-amount: uint,
        premium-paid: uint,
        purchased-at: uint,
        is-active: bool
    }
)

(define-map emergency-claims
    uint
    {
        policy-id: uint,
        claimant: principal,
        reason: (string-ascii 100),
        evidence-hash: (string-ascii 64),
        filed-at: uint,
        status: (string-ascii 20),
        approved-at: (optional uint),
        payout-amount: (optional uint)
    }
)

(define-map claim-counter-map bool uint)

(define-public (purchase-insurance (appointment-id uint) (coverage-amount uint))
    (let (
        (appointment (unwrap! (contract-call? .Telemedicine-Payment-System get-appointment appointment-id) ERR_INVALID_CLAIM))
        (premium (/ (* coverage-amount (var-get premium-rate)) u100))
        (policy-id (+ (var-get total-policies) u1))
    )
        (asserts! (is-eq tx-sender (get patient appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (> premium u0) ERR_INVALID_PREMIUM)
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        (var-set insurance-pool (+ (var-get insurance-pool) premium))
        (map-set insurance-policies policy-id {
            appointment-id: appointment-id,
            policyholder: tx-sender,
            coverage-amount: coverage-amount,
            premium-paid: premium,
            purchased-at: stacks-block-height,
            is-active: true
        })
        (var-set total-policies policy-id)
        (ok policy-id)
    )
)

(define-public (file-emergency-claim (policy-id uint) (reason (string-ascii 100)) (evidence-hash (string-ascii 64)))
    (let (
        (policy (unwrap! (map-get? insurance-policies policy-id) ERR_POLICY_NOT_FOUND))
        (claim-id (+ (default-to u0 (map-get? claim-counter-map true)) u1))
    )
        (asserts! (is-eq tx-sender (get policyholder policy)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active policy) ERR_INVALID_CLAIM)
        (map-set emergency-claims claim-id {
            policy-id: policy-id,
            claimant: tx-sender,
            reason: reason,
            evidence-hash: evidence-hash,
            filed-at: stacks-block-height,
            status: "pending",
            approved-at: none,
            payout-amount: none
        })
        (map-set claim-counter-map true claim-id)
        (ok claim-id)
    )
)

(define-public (approve-claim (claim-id uint))
    (let (
        (claim (unwrap! (map-get? emergency-claims claim-id) ERR_CLAIM_EXISTS))
        (policy (unwrap! (map-get? insurance-policies (get policy-id claim)) ERR_POLICY_NOT_FOUND))
        (payout (get coverage-amount policy))
    )
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status claim) "pending") ERR_INVALID_CLAIM)
        (asserts! (>= (var-get insurance-pool) payout) ERR_INSUFFICIENT_POOL)
        (try! (as-contract (stx-transfer? payout tx-sender (get claimant claim))))
        (var-set insurance-pool (- (var-get insurance-pool) payout))
        (var-set total-claims-paid (+ (var-get total-claims-paid) u1))
        (map-set emergency-claims claim-id (merge claim {
            status: "approved",
            approved-at: (some stacks-block-height),
            payout-amount: (some payout)
        }))
        (map-set insurance-policies (get policy-id claim) (merge policy { is-active: false }))
        (ok true)
    )
)

(define-public (reject-claim (claim-id uint))
    (let ((claim (unwrap! (map-get? emergency-claims claim-id) ERR_CLAIM_EXISTS)))
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status claim) "pending") ERR_INVALID_CLAIM)
        (ok (map-set emergency-claims claim-id (merge claim { status: "rejected" })))
    )
)

(define-public (update-premium-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (<= new-rate u15) ERR_INVALID_PREMIUM)
        (ok (var-set premium-rate new-rate))
    )
)

(define-read-only (get-policy (policy-id uint))
    (map-get? insurance-policies policy-id)
)

(define-read-only (get-claim (claim-id uint))
    (map-get? emergency-claims claim-id)
)

(define-read-only (get-pool-balance)
    (var-get insurance-pool)
)

(define-read-only (calculate-premium (coverage-amount uint))
    (/ (* coverage-amount (var-get premium-rate)) u100)
)