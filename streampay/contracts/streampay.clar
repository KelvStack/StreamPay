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
;;

;; read only functions
;;

;; private functions
;;
