(define-constant ERR_NOT_AUTHORIZED (err u400))
(define-constant ERR_DISPUTE_NOT_FOUND (err u401))
(define-constant ERR_DISPUTE_EXISTS (err u402))
(define-constant ERR_INVALID_DISPUTE (err u403))
(define-constant ERR_ALREADY_RESOLVED (err u404))
(define-constant ERR_NO_EVIDENCE (err u405))
(define-constant ERR_INVALID_MEDIATOR (err u406))

(define-data-var contract-admin principal tx-sender)
(define-data-var dispute-counter uint u0)
(define-data-var resolution-fee uint u50000)

(define-map disputes
    uint
    {
        appointment-id: uint,
        patient: principal,
        doctor: principal,
        dispute-type: (string-ascii 30),
        filed-at: uint,
        status: (string-ascii 20),
        resolved-at: (optional uint),
        resolution: (optional (string-ascii 20))
    }
)

(define-map dispute-evidence
    { dispute-id: uint, party: principal }
    {
        evidence-text: (string-ascii 300),
        submitted-at: uint
    }
)

(define-map mediators
    principal
    {
        name: (string-ascii 50),
        is-active: bool,
        total-resolved: uint
    }
)

(define-map dispute-assignments
    uint
    {
        mediator: principal,
        assigned-at: uint
    }
)

(define-public (register-mediator (mediator principal) (name (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (ok (map-set mediators mediator {
            name: name,
            is-active: true,
            total-resolved: u0
        }))
    )
)

(define-public (file-dispute (appointment-id uint) (dispute-type (string-ascii 30)))
    (let (
        (dispute-id (+ (var-get dispute-counter) u1))
        (appointment (unwrap! (contract-call? .Telemedicine-Payment-System get-appointment appointment-id) ERR_INVALID_DISPUTE))
    )
        (asserts! (or (is-eq tx-sender (get patient appointment)) (is-eq tx-sender (get doctor appointment))) ERR_NOT_AUTHORIZED)
        (try! (stx-transfer? (var-get resolution-fee) tx-sender (as-contract tx-sender)))
        (map-set disputes dispute-id {
            appointment-id: appointment-id,
            patient: (get patient appointment),
            doctor: (get doctor appointment),
            dispute-type: dispute-type,
            filed-at: stacks-block-height,
            status: "pending",
            resolved-at: none,
            resolution: none
        })
        (var-set dispute-counter dispute-id)
        (ok dispute-id)
    )
)

(define-public (submit-evidence (dispute-id uint) (evidence-text (string-ascii 300)))
    (let ((dispute (unwrap! (map-get? disputes dispute-id) ERR_DISPUTE_NOT_FOUND)))
        (asserts! (or (is-eq tx-sender (get patient dispute)) (is-eq tx-sender (get doctor dispute))) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status dispute) "pending") ERR_ALREADY_RESOLVED)
        (ok (map-set dispute-evidence { dispute-id: dispute-id, party: tx-sender } {
            evidence-text: evidence-text,
            submitted-at: stacks-block-height
        }))
    )
)

(define-public (assign-mediator (dispute-id uint) (mediator principal))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR_DISPUTE_NOT_FOUND))
        (mediator-info (unwrap! (map-get? mediators mediator) ERR_INVALID_MEDIATOR))
    )
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active mediator-info) ERR_INVALID_MEDIATOR)
        (asserts! (is-eq (get status dispute) "pending") ERR_ALREADY_RESOLVED)
        (ok (map-set dispute-assignments dispute-id {
            mediator: mediator,
            assigned-at: stacks-block-height
        }))
    )
)

(define-public (resolve-dispute (dispute-id uint) (resolution (string-ascii 20)))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR_DISPUTE_NOT_FOUND))
        (assignment (unwrap! (map-get? dispute-assignments dispute-id) ERR_NOT_AUTHORIZED))
        (mediator-info (unwrap! (map-get? mediators tx-sender) ERR_INVALID_MEDIATOR))
    )
        (asserts! (is-eq tx-sender (get mediator assignment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status dispute) "pending") ERR_ALREADY_RESOLVED)
        (map-set disputes dispute-id (merge dispute {
            status: "resolved",
            resolved-at: (some stacks-block-height),
            resolution: (some resolution)
        }))
        (map-set mediators tx-sender (merge mediator-info { 
            total-resolved: (+ (get total-resolved mediator-info) u1) 
        }))
        (ok true)
    )
)

(define-public (update-resolution-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (ok (var-set resolution-fee new-fee))
    )
)

(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id)
)

(define-read-only (get-dispute-evidence (dispute-id uint) (party principal))
    (map-get? dispute-evidence { dispute-id: dispute-id, party: party })
)

(define-read-only (get-mediator (mediator principal))
    (map-get? mediators mediator)
)

(define-read-only (get-dispute-assignment (dispute-id uint))
    (map-get? dispute-assignments dispute-id)
)