(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_APPOINTMENT_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATUS (err u102))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u103))
(define-constant ERR_APPOINTMENT_EXPIRED (err u104))
(define-constant ERR_ALREADY_COMPLETED (err u105))
(define-constant ERR_NOT_DOCTOR (err u106))
(define-constant ERR_NOT_PATIENT (err u107))
(define-constant ERR_DOCTOR_ALREADY_REGISTERED (err u108))
(define-constant ERR_INVALID_FEE (err u109))
(define-constant ERR_REVIEW_ALREADY_EXISTS (err u110))
(define-constant ERR_INVALID_RATING (err u111))
(define-constant ERR_CANNOT_REVIEW_INCOMPLETE (err u112))

(define-data-var appointment-counter uint u0)
(define-data-var platform-fee-percentage uint u5)

(define-map doctors
    principal
    {
        name: (string-ascii 50),
        specialty: (string-ascii 50),
        consultation-fee: uint,
        is-active: bool
    }
)

(define-map appointments
    uint
    {
        patient: principal,
        doctor: principal,
        scheduled-time: uint,
        consultation-fee: uint,
        status: (string-ascii 20),
        created-at: uint,
        completed-at: (optional uint)
    }
)

(define-map appointment-payments
    uint
    {
        amount-paid: uint,
        platform-fee: uint,
        doctor-fee: uint,
        refunded: bool
    }
)

(define-public (register-doctor (name (string-ascii 50)) (specialty (string-ascii 50)) (consultation-fee uint))
    (begin
        (asserts! (> consultation-fee u0) ERR_INVALID_FEE)
        (asserts! (is-none (map-get? doctors tx-sender)) ERR_DOCTOR_ALREADY_REGISTERED)
        (ok (map-set doctors tx-sender {
            name: name,
            specialty: specialty,
            consultation-fee: consultation-fee,
            is-active: true
        }))
    )
)

(define-public (update-consultation-fee (new-fee uint))
    (let ((doctor-info (unwrap! (map-get? doctors tx-sender) ERR_NOT_DOCTOR)))
        (asserts! (> new-fee u0) ERR_INVALID_FEE)
        (ok (map-set doctors tx-sender (merge doctor-info { consultation-fee: new-fee })))
    )
)

(define-public (deactivate-doctor)
    (let ((doctor-info (unwrap! (map-get? doctors tx-sender) ERR_NOT_DOCTOR)))
        (ok (map-set doctors tx-sender (merge doctor-info { is-active: false })))
    )
)

(define-public (book-appointment (doctor principal) (scheduled-time uint))
    (let (
        (doctor-info (unwrap! (map-get? doctors doctor) ERR_NOT_DOCTOR))
        (appointment-id (+ (var-get appointment-counter) u1))
        (consultation-fee (get consultation-fee doctor-info))
        (platform-fee (/ (* consultation-fee (var-get platform-fee-percentage)) u100))
        (total-amount (+ consultation-fee platform-fee))
    )
        (asserts! (get is-active doctor-info) ERR_NOT_AUTHORIZED)
        (asserts! (> scheduled-time stacks-block-height) ERR_INVALID_STATUS)
        (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
        (map-set appointments appointment-id {
            patient: tx-sender,
            doctor: doctor,
            scheduled-time: scheduled-time,
            consultation-fee: consultation-fee,
            status: "scheduled",
            created-at: stacks-block-height,
            completed-at: none
        })
        (map-set appointment-payments appointment-id {
            amount-paid: total-amount,
            platform-fee: platform-fee,
            doctor-fee: consultation-fee,
            refunded: false
        })
        (var-set appointment-counter appointment-id)
        (ok appointment-id)
    )
)

(define-public (complete-appointment (appointment-id uint))
    (let (
        (appointment (unwrap! (map-get? appointments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (payment-info (unwrap! (map-get? appointment-payments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get doctor appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status appointment) "scheduled") ERR_INVALID_STATUS)
        (asserts! (<= (get scheduled-time appointment) stacks-block-height) ERR_INVALID_STATUS)
        (try! (as-contract (stx-transfer? (get doctor-fee payment-info) tx-sender (get doctor appointment))))
        (map-set appointments appointment-id (merge appointment {
            status: "completed",
            completed-at: (some stacks-block-height)
        }))
        (ok true)
    )
)

(define-public (mark-no-show (appointment-id uint))
    (let (
        (appointment (unwrap! (map-get? appointments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (payment-info (unwrap! (map-get? appointment-payments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (refund-deadline (+ (get scheduled-time appointment) u144))
    )
        (asserts! (is-eq tx-sender (get doctor appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status appointment) "scheduled") ERR_INVALID_STATUS)
        (asserts! (> stacks-block-height refund-deadline) ERR_INVALID_STATUS)
        (try! (as-contract (stx-transfer? (get doctor-fee payment-info) tx-sender (get doctor appointment))))
        (map-set appointments appointment-id (merge appointment {
            status: "no-show",
            completed-at: (some stacks-block-height)
        }))
        (ok true)
    )
)

(define-public (cancel-appointment (appointment-id uint))
    (let (
        (appointment (unwrap! (map-get? appointments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (payment-info (unwrap! (map-get? appointment-payments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (cancellation-deadline (- (get scheduled-time appointment) u24))
    )
        (asserts! (is-eq tx-sender (get patient appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status appointment) "scheduled") ERR_INVALID_STATUS)
        (asserts! (< stacks-block-height cancellation-deadline) ERR_INVALID_STATUS)
        (asserts! (not (get refunded payment-info)) ERR_INVALID_STATUS)
        (try! (as-contract (stx-transfer? (get amount-paid payment-info) tx-sender (get patient appointment))))
        (map-set appointments appointment-id (merge appointment {
            status: "cancelled",
            completed-at: (some stacks-block-height)
        }))
        (map-set appointment-payments appointment-id (merge payment-info { refunded: true }))
        (ok true)
    )
)

(define-public (request-refund (appointment-id uint))
    (let (
        (appointment (unwrap! (map-get? appointments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (payment-info (unwrap! (map-get? appointment-payments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (refund-window (+ (get scheduled-time appointment) u6))
    )
        (asserts! (is-eq tx-sender (get patient appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status appointment) "scheduled") ERR_INVALID_STATUS)
        (asserts! (> stacks-block-height (get scheduled-time appointment)) ERR_INVALID_STATUS)
        (asserts! (< stacks-block-height refund-window) ERR_APPOINTMENT_EXPIRED)
        (asserts! (not (get refunded payment-info)) ERR_INVALID_STATUS)
        (try! (as-contract (stx-transfer? (get amount-paid payment-info) tx-sender (get patient appointment))))
        (map-set appointments appointment-id (merge appointment {
            status: "refunded",
            completed-at: (some stacks-block-height)
        }))
        (map-set appointment-payments appointment-id (merge payment-info { refunded: true }))
        (ok true)
    )
)

(define-public (withdraw-platform-fees)
    (let ((contract-balance (stx-get-balance (as-contract tx-sender))))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (> contract-balance u0) ERR_INSUFFICIENT_PAYMENT)
        (try! (as-contract (stx-transfer? contract-balance tx-sender CONTRACT_OWNER)))
        (ok contract-balance)
    )
)

(define-public (update-platform-fee (new-fee-percentage uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (<= new-fee-percentage u20) ERR_INVALID_FEE)
        (ok (var-set platform-fee-percentage new-fee-percentage))
    )
)

(define-read-only (get-doctor-info (doctor principal))
    (map-get? doctors doctor)
)

(define-read-only (get-appointment (appointment-id uint))
    (map-get? appointments appointment-id)
)

(define-read-only (get-appointment-payment (appointment-id uint))
    (map-get? appointment-payments appointment-id)
)

(define-read-only (get-platform-fee-percentage)
    (var-get platform-fee-percentage)
)

(define-read-only (get-appointment-counter)
    (var-get appointment-counter)
)

(define-read-only (calculate-total-cost (doctor principal))
    (match (map-get? doctors doctor)
        doctor-info 
        (let ((consultation-fee (get consultation-fee doctor-info))
              (platform-fee (/ (* consultation-fee (var-get platform-fee-percentage)) u100)))
            (some (+ consultation-fee platform-fee)))
        none
    )
)


;; Review data structure
(define-map doctor-reviews
    { doctor: principal, patient: principal, appointment-id: uint }
    {
        rating: uint,
        review-text: (string-ascii 200),
        created-at: uint
    }
)

;; Doctor statistics for aggregated ratings
(define-map doctor-stats
    principal
    {
        total-reviews: uint,
        total-rating-points: uint,
        average-rating: uint
    }
)

;; Submit review after completed appointment
(define-public (submit-review (appointment-id uint) (rating uint) (review-text (string-ascii 200)))
    (let (
        (appointment (unwrap! (map-get? appointments appointment-id) ERR_APPOINTMENT_NOT_FOUND))
        (doctor-principal (get doctor appointment))
        (review-key { doctor: doctor-principal, patient: tx-sender, appointment-id: appointment-id })
        (existing-stats (default-to { total-reviews: u0, total-rating-points: u0, average-rating: u0 }
                        (map-get? doctor-stats doctor-principal)))
        (new-total-reviews (+ (get total-reviews existing-stats) u1))
        (new-total-points (+ (get total-rating-points existing-stats) rating))
        (new-average (/ new-total-points new-total-reviews))
    )
        (asserts! (is-eq tx-sender (get patient appointment)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status appointment) "completed") ERR_CANNOT_REVIEW_INCOMPLETE)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_RATING)
        (asserts! (is-none (map-get? doctor-reviews review-key)) ERR_REVIEW_ALREADY_EXISTS)
        (map-set doctor-reviews review-key {
            rating: rating,
            review-text: review-text,
            created-at: stacks-block-height
        })
        (map-set doctor-stats doctor-principal {
            total-reviews: new-total-reviews,
            total-rating-points: new-total-points,
            average-rating: new-average
        })
        (ok true)
    )
)

;; Get specific review
(define-read-only (get-review (doctor principal) (patient principal) (appointment-id uint))
    (map-get? doctor-reviews { doctor: doctor, patient: patient, appointment-id: appointment-id })
)

;; Get doctor's aggregated rating statistics
(define-read-only (get-doctor-stats (doctor principal))
    (map-get? doctor-stats doctor)
)

;; Check if patient can review appointment
(define-read-only (can-review-appointment (appointment-id uint))
    (match (map-get? appointments appointment-id)
        appointment
        (let ((review-key { doctor: (get doctor appointment), patient: tx-sender, appointment-id: appointment-id }))
            (and 
                (is-eq tx-sender (get patient appointment))
                (is-eq (get status appointment) "completed")
                (is-none (map-get? doctor-reviews review-key))
            )
        )
        false
    )
)