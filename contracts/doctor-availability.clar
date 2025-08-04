(define-constant ERR_NOT_DOCTOR (err u200))
(define-constant ERR_SLOT_ALREADY_EXISTS (err u201))
(define-constant ERR_SLOT_NOT_FOUND (err u202))
(define-constant ERR_INVALID_TIME_RANGE (err u203))
(define-constant ERR_SLOT_NOT_AVAILABLE (err u204))

(define-map doctor-availability
    { doctor: principal, date: uint, start-time: uint }
    {
        end-time: uint,
        is-available: bool,
        appointment-id: (optional uint)
    }
)

(define-map doctor-weekly-schedule
    principal
    {
        monday: (list 10 { start: uint, end: uint }),
        tuesday: (list 10 { start: uint, end: uint }),
        wednesday: (list 10 { start: uint, end: uint }),
        thursday: (list 10 { start: uint, end: uint }),
        friday: (list 10 { start: uint, end: uint }),
        saturday: (list 10 { start: uint, end: uint }),
        sunday: (list 10 { start: uint, end: uint })
    }
)

(define-public (set-availability-slot (date uint) (start-time uint) (end-time uint))
    (let ((slot-key { doctor: tx-sender, date: date, start-time: start-time }))
        (asserts! (is-some (contract-call? .Telemedicine-Payment-System get-doctor-info tx-sender)) ERR_NOT_DOCTOR)
        (asserts! (< start-time end-time) ERR_INVALID_TIME_RANGE)
        (asserts! (> date stacks-block-height) ERR_INVALID_TIME_RANGE)
        (asserts! (is-none (map-get? doctor-availability slot-key)) ERR_SLOT_ALREADY_EXISTS)
        (ok (map-set doctor-availability slot-key {
            end-time: end-time,
            is-available: true,
            appointment-id: none
        }))
    )
)

(define-public (update-slot-availability (date uint) (start-time uint) (available bool))
    (let ((slot-key { doctor: tx-sender, date: date, start-time: start-time })
          (slot-data (unwrap! (map-get? doctor-availability slot-key) ERR_SLOT_NOT_FOUND)))
        (ok (map-set doctor-availability slot-key 
            (merge slot-data { is-available: available })))
    )
)

(define-public (book-slot (doctor principal) (date uint) (start-time uint) (appointment-id uint))
    (let ((slot-key { doctor: doctor, date: date, start-time: start-time })
          (slot-data (unwrap! (map-get? doctor-availability slot-key) ERR_SLOT_NOT_FOUND)))
        (asserts! (get is-available slot-data) ERR_SLOT_NOT_AVAILABLE)
        (ok (map-set doctor-availability slot-key 
            (merge slot-data { 
                is-available: false, 
                appointment-id: (some appointment-id) 
            })))
    )
)

(define-public (release-slot (doctor principal) (date uint) (start-time uint))
    (let ((slot-key { doctor: doctor, date: date, start-time: start-time })
          (slot-data (unwrap! (map-get? doctor-availability slot-key) ERR_SLOT_NOT_FOUND)))
        (ok (map-set doctor-availability slot-key 
            (merge slot-data { 
                is-available: true, 
                appointment-id: none 
            })))
    )
)

(define-read-only (get-availability-slot (doctor principal) (date uint) (start-time uint))
    (map-get? doctor-availability { doctor: doctor, date: date, start-time: start-time })
)

(define-read-only (is-slot-available (doctor principal) (date uint) (start-time uint))
    (match (map-get? doctor-availability { doctor: doctor, date: date, start-time: start-time })
        slot-data (get is-available slot-data)
        false
    )
)

(define-read-only (get-doctor-schedule (doctor principal))
    (map-get? doctor-weekly-schedule doctor)
)
