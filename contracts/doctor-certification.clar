(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_INVALID_AUTHORITY (err u301))
(define-constant ERR_CERT_NOT_FOUND (err u302))
(define-constant ERR_CERT_EXPIRED (err u303))
(define-constant ERR_AUTHORITY_EXISTS (err u304))
(define-constant ERR_INVALID_EXPIRY (err u305))

(define-data-var contract-admin principal tx-sender)

(define-map certification-authorities
    principal
    {
        name: (string-ascii 50),
        is-active: bool,
        created-at: uint
    }
)

(define-map doctor-certifications
    { doctor: principal, authority: principal }
    {
        cert-level: uint,
        cert-number: (string-ascii 30),
        issued-at: uint,
        expires-at: uint,
        is-active: bool
    }
)

(define-map authority-stats
    principal
    {
        total-certs-issued: uint,
        active-certs: uint
    }
)

(define-public (register-authority (authority principal) (name (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (is-none (map-get? certification-authorities authority)) ERR_AUTHORITY_EXISTS)
        (map-set certification-authorities authority {
            name: name,
            is-active: true,
            created-at: stacks-block-height
        })
        (map-set authority-stats authority { total-certs-issued: u0, active-certs: u0 })
        (ok true)
    )
)

(define-public (issue-certification (doctor principal) (cert-level uint) (cert-number (string-ascii 30)) (validity-period uint))
    (let (
        (authority-info (unwrap! (map-get? certification-authorities tx-sender) ERR_INVALID_AUTHORITY))
        (cert-key { doctor: doctor, authority: tx-sender })
        (expires-at (+ stacks-block-height validity-period))
        (current-stats (default-to { total-certs-issued: u0, active-certs: u0 } 
                       (map-get? authority-stats tx-sender)))
    )
        (asserts! (get is-active authority-info) ERR_NOT_AUTHORIZED)
        (asserts! (and (>= cert-level u1) (<= cert-level u5)) ERR_NOT_AUTHORIZED)
        (asserts! (> validity-period u0) ERR_INVALID_EXPIRY)
        (map-set doctor-certifications cert-key {
            cert-level: cert-level,
            cert-number: cert-number,
            issued-at: stacks-block-height,
            expires-at: expires-at,
            is-active: true
        })
        (map-set authority-stats tx-sender {
            total-certs-issued: (+ (get total-certs-issued current-stats) u1),
            active-certs: (+ (get active-certs current-stats) u1)
        })
        (ok true)
    )
)

(define-public (revoke-certification (doctor principal))
    (let (
        (cert-key { doctor: doctor, authority: tx-sender })
        (cert-info (unwrap! (map-get? doctor-certifications cert-key) ERR_CERT_NOT_FOUND))
        (current-stats (unwrap! (map-get? authority-stats tx-sender) ERR_INVALID_AUTHORITY))
    )
        (asserts! (is-some (map-get? certification-authorities tx-sender)) ERR_INVALID_AUTHORITY)
        (asserts! (get is-active cert-info) ERR_NOT_AUTHORIZED)
        (map-set doctor-certifications cert-key (merge cert-info { is-active: false }))
        (map-set authority-stats tx-sender (merge current-stats { active-certs: (- (get active-certs current-stats) u1) }))
        (ok true)
    )
)

(define-read-only (get-doctor-certification (doctor principal) (authority principal))
    (map-get? doctor-certifications { doctor: doctor, authority: authority })
)

(define-read-only (is-doctor-certified (doctor principal) (authority principal))
    (match (map-get? doctor-certifications { doctor: doctor, authority: authority })
        cert-info (and 
            (get is-active cert-info)
            (> (get expires-at cert-info) stacks-block-height))
        false
    )
)

(define-read-only (get-certification-authority (authority principal))
    (map-get? certification-authorities authority)
)

(define-read-only (get-authority-stats (authority principal))
    (map-get? authority-stats authority)
)
