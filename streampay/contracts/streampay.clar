;; title: streampay
;; version: 1.0.0
;; summary: Decentralized Bitcoin Payroll for DAOs and Web3 Companies
;; description: StreamPay automates recurring salary payments in STX/USDA directly to employee wallets

;; traits
;; SIP-010 trait will be imported when deploying to mainnet/testnet
;; (use-trait sip-010-trait 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard.sip-010-trait)

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_STREAM_NOT_FOUND (err u102))
(define-constant ERR_STREAM_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_STREAM_INACTIVE (err u105))
(define-constant ERR_INVALID_DURATION (err u106))
(define-constant ERR_PAYMENT_FAILED (err u107))

;; Payment frequencies
(define-constant FREQ_WEEKLY u1)
(define-constant FREQ_BIWEEKLY u2)
(define-constant FREQ_MONTHLY u3)

;; Stream status
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PAUSED u2)
(define-constant STATUS_CANCELLED u3)

;; data vars
(define-data-var next-stream-id uint u1)
(define-data-var contract-balance uint u0)

;; data maps
;; Stream data structure
(define-map payment-streams
    { stream-id: uint }
    {
        employer: principal,
        employee: principal,
        amount-per-payment: uint,
        frequency: uint,
        start-block: uint,
        total-payments: uint,
        payments-made: uint,
        status: uint,
        token-contract: (optional principal),
        created-at: uint,
    }
)

;; Employee streams mapping for quick lookup
(define-map employee-streams
    { employee: principal }
    { stream-ids: (list 50 uint) }
)

;; Employer streams mapping for quick lookup
(define-map employer-streams
    { employer: principal }
    { stream-ids: (list 100 uint) }
)

;; Payment history for auditing
(define-map payment-history
    {
        stream-id: uint,
        payment-number: uint,
    }
    {
        amount: uint,
        block-height: uint,
        timestamp: uint,
        status: bool,
    }
)

;; Authorized contracts for token payments
(define-map authorized-tokens
    { token-contract: principal }
    {
        authorized: bool,
        name: (string-ascii 32),
    }
)

;; public functions

;; Create a new payment stream
(define-public (create-stream
        (employee principal)
        (amount-per-payment uint)
        (frequency uint)
        (total-payments uint)
        (token-contract (optional principal))
    )
    (let (
            (stream-id (var-get next-stream-id))
            (current-block stacks-block-height)
            (employer tx-sender)
        )
        ;; Validate inputs
        (asserts! (> amount-per-payment u0) ERR_INVALID_AMOUNT)
        (asserts! (> total-payments u0) ERR_INVALID_DURATION)
        (asserts!
            (or
                (is-eq frequency FREQ_WEEKLY)
                (is-eq frequency FREQ_BIWEEKLY)
                (is-eq frequency FREQ_MONTHLY)
            )
            ERR_INVALID_DURATION
        )

        ;; Create the stream
        (map-set payment-streams { stream-id: stream-id } {
            employer: employer,
            employee: employee,
            amount-per-payment: amount-per-payment,
            frequency: frequency,
            start-block: current-block,
            total-payments: total-payments,
            payments-made: u0,
            status: STATUS_ACTIVE,
            token-contract: token-contract,
            created-at: current-block,
        })

        ;; Update employee streams list
        (unwrap! (add-stream-to-employee employee stream-id) (err u999))

        ;; Update employer streams list
        (unwrap! (add-stream-to-employer employer stream-id) (err u999))

        ;; Increment stream ID counter
        (var-set next-stream-id (+ stream-id u1))

        (ok stream-id)
    )
)

;; Process payment for a stream
(define-public (process-payment (stream-id uint))
    (let (
            (stream-data (unwrap! (map-get? payment-streams { stream-id: stream-id })
                ERR_STREAM_NOT_FOUND
            ))
            (employer (get employer stream-data))
            (employee (get employee stream-data))
            (amount (get amount-per-payment stream-data))
            (payments-made (get payments-made stream-data))
            (total-payments (get total-payments stream-data))
            (status (get status stream-data))
            (current-block stacks-block-height)
        )
        ;; Validate stream is active
        (asserts! (is-eq status STATUS_ACTIVE) ERR_STREAM_INACTIVE)

        ;; Check if payments are complete
        (asserts! (< payments-made total-payments) ERR_INVALID_DURATION)

        ;; Check if payment is due based on frequency and start block
        (asserts! (is-payment-due stream-data current-block) ERR_INVALID_DURATION)

        ;; Process STX payment
        (match (get token-contract stream-data)
            token-addr (process-token-payment stream-id token-addr amount employee)
            (process-stx-payment stream-id amount employer employee)
        )
    )
)

;; Pause a payment stream (employer only)
(define-public (pause-stream (stream-id uint))
    (let (
            (stream-data (unwrap! (map-get? payment-streams { stream-id: stream-id })
                ERR_STREAM_NOT_FOUND
            ))
            (employer (get employer stream-data))
        )
        ;; Only employer can pause
        (asserts! (is-eq tx-sender employer) ERR_UNAUTHORIZED)

        ;; Update stream status
        (map-set payment-streams { stream-id: stream-id }
            (merge stream-data { status: STATUS_PAUSED })
        )

        (ok true)
    )
)

;; Resume a paused payment stream (employer only)
(define-public (resume-stream (stream-id uint))
    (let (
            (stream-data (unwrap! (map-get? payment-streams { stream-id: stream-id })
                ERR_STREAM_NOT_FOUND
            ))
            (employer (get employer stream-data))
        )
        ;; Only employer can resume
        (asserts! (is-eq tx-sender employer) ERR_UNAUTHORIZED)

        ;; Can only resume paused streams
        (asserts! (is-eq (get status stream-data) STATUS_PAUSED)
            ERR_STREAM_INACTIVE
        )

        ;; Update stream status
        (map-set payment-streams { stream-id: stream-id }
            (merge stream-data { status: STATUS_ACTIVE })
        )

        (ok true)
    )
)

;; Cancel a payment stream (employer only)
(define-public (cancel-stream (stream-id uint))
    (let (
            (stream-data (unwrap! (map-get? payment-streams { stream-id: stream-id })
                ERR_STREAM_NOT_FOUND
            ))
            (employer (get employer stream-data))
        )
        ;; Only employer can cancel
        (asserts! (is-eq tx-sender employer) ERR_UNAUTHORIZED)

        ;; Update stream status
        (map-set payment-streams { stream-id: stream-id }
            (merge stream-data { status: STATUS_CANCELLED })
        )

        (ok true)
    )
)

;; read only functions
;;

;; private functions

;; Add stream to employee's list
(define-private (add-stream-to-employee
        (employee principal)
        (stream-id uint)
    )
    (let (
            (current-streams (default-to { stream-ids: (list) }
                (map-get? employee-streams { employee: employee })
            ))
            (stream-list (get stream-ids current-streams))
        )
        (map-set employee-streams { employee: employee } { stream-ids: (unwrap! (as-max-len? (append stream-list stream-id) u50) (err u999)) })
        (ok true)
    )
)

;; Add stream to employer's list
(define-private (add-stream-to-employer
        (employer principal)
        (stream-id uint)
    )
    (let (
            (current-streams (default-to { stream-ids: (list) }
                (map-get? employer-streams { employer: employer })
            ))
            (stream-list (get stream-ids current-streams))
        )
        (map-set employer-streams { employer: employer } { stream-ids: (unwrap! (as-max-len? (append stream-list stream-id) u100) (err u999)) })
        (ok true)
    )
)

;; Check if payment is due based on frequency
(define-private (is-payment-due
        (stream-data {
            employer: principal,
            employee: principal,
            amount-per-payment: uint,
            frequency: uint,
            start-block: uint,
            total-payments: uint,
            payments-made: uint,
            status: uint,
            token-contract: (optional principal),
            created-at: uint,
        })
        (current-block uint)
    )
    (let (
            (start-block (get start-block stream-data))
            (frequency (get frequency stream-data))
            (payments-made (get payments-made stream-data))
            (blocks-per-payment (get-blocks-per-frequency frequency))
            (expected-block (+ start-block (* payments-made blocks-per-payment)))
        )
        (>= current-block expected-block)
    )
)

;; Get blocks per payment frequency
(define-private (get-blocks-per-frequency (frequency uint))
    (if (is-eq frequency FREQ_WEEKLY)
        u1008 ;; ~1 week (assuming 10 min blocks)
        (if (is-eq frequency FREQ_BIWEEKLY)
            u2016 ;; ~2 weeks
            u4320 ;; ~1 month (30 days)
        )
    )
)

;; Process STX payment
(define-private (process-stx-payment
        (stream-id uint)
        (amount uint)
        (employer principal)
        (employee principal)
    )
    (let ((payment-result (stx-transfer? amount employer employee)))
        (match payment-result
            success (begin
                (record-payment stream-id amount true)
                (update-stream-payments stream-id)
                (ok true)
            )
            error
            ERR_PAYMENT_FAILED
        )
    )
)

;; Process token payment (placeholder for future SIP-010 implementation)
(define-private (process-token-payment
        (stream-id uint)
        (token-contract principal)
        (amount uint)
        (employee principal)
    )
    ;; For now, return error - will be implemented with SIP-010 trait
    ERR_PAYMENT_FAILED
)

;; Record payment in history
(define-private (record-payment
        (stream-id uint)
        (amount uint)
        (success bool)
    )
    (let (
            (stream-data (unwrap-panic (map-get? payment-streams { stream-id: stream-id })))
            (payment-number (+ (get payments-made stream-data) u1))
        )
        (map-set payment-history {
            stream-id: stream-id,
            payment-number: payment-number,
        } {
            amount: amount,
            block-height: stacks-block-height,
            timestamp: stacks-block-height, ;; Using stacks-block-height as timestamp for now
            status: success,
        })
    )
)

;; Update stream payment count
(define-private (update-stream-payments (stream-id uint))
    (let (
            (stream-data (unwrap-panic (map-get? payment-streams { stream-id: stream-id })))
            (new-payments-made (+ (get payments-made stream-data) u1))
        )
        (map-set payment-streams { stream-id: stream-id }
            (merge stream-data { payments-made: new-payments-made })
        )
    )
)
;;
