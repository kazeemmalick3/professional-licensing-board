;; Professional Licensing Smart Contract
;; Issue professional licenses, track renewals, and maintain disciplinary records

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-NOT-AUTHORIZED (err u104))
(define-constant ERR-EXPIRED-LICENSE (err u105))
(define-constant ERR-INSUFFICIENT-FEE (err u106))
(define-constant ERR-INVALID-PROFESSION (err u107))
(define-constant ERR-PENDING-RENEWAL (err u108))

;; License Status Constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-EXPIRED u2)
(define-constant STATUS-SUSPENDED u3)
(define-constant STATUS-REVOKED u4)
(define-constant STATUS-RENEWAL-PENDING u5)

;; Profession Type Constants
(define-constant PROFESSION-DOCTOR u1)
(define-constant PROFESSION-LAWYER u2)
(define-constant PROFESSION-ENGINEER u3)
(define-constant PROFESSION-ARCHITECT u4)
(define-constant PROFESSION-ACCOUNTANT u5)
(define-constant PROFESSION-PHARMACIST u6)

;; Disciplinary Action Types
(define-constant ACTION-WARNING u1)
(define-constant ACTION-FINE u2)
(define-constant ACTION-SUSPENSION u3)
(define-constant ACTION-REVOCATION u4)

;; Data Variables
(define-data-var license-counter uint u0)
(define-data-var disciplinary-counter uint u0)
(define-data-var renewal-fee uint u100) ;; in micro-STX
(define-data-var application-fee uint u50) ;; in micro-STX

;; Data Maps
(define-map licenses
    { license-id: uint }
    {
        license-holder: principal,
        profession-type: uint,
        license-number: (string-ascii 32),
        issue-date: uint,
        expiry-date: uint,
        status: uint,
        renewal-count: uint,
        education-verified: bool,
        continuing-education-credits: uint
    }
)

(define-map license-holders
    { holder: principal }
    {
        license-id: uint,
        full-name: (string-ascii 128),
        education-institution: (string-ascii 256),
        graduation-year: uint,
        specialization: (string-ascii 128),
        phone: (string-ascii 32),
        email: (string-ascii 128)
    }
)

(define-map disciplinary-records
    { record-id: uint }
    {
        license-id: uint,
        action-type: uint,
        description: (string-ascii 512),
        action-date: uint,
        fine-amount: uint,
        suspension-start: uint,
        suspension-end: uint,
        resolved: bool,
        issuing-authority: principal
    }
)

(define-map renewal-applications
    { license-id: uint }
    {
        application-date: uint,
        continuing-education-credits: uint,
        fee-paid: bool,
        documents-submitted: bool,
        status: uint,
        reviewer: (optional principal)
    }
)

(define-map authorized-reviewers principal bool)
(define-map authorized-disciplinary-officers principal bool)
(define-map profession-requirements
    { profession-type: uint }
    {
        min-education-years: uint,
        required-credits-per-period: uint,
        license-validity-years: uint,
        specialized-training-required: bool
    }
)

;; Initialize profession requirements
(map-set profession-requirements 
    { profession-type: PROFESSION-DOCTOR }
    { min-education-years: u8, required-credits-per-period: u50, license-validity-years: u3, specialized-training-required: true })

(map-set profession-requirements 
    { profession-type: PROFESSION-LAWYER }
    { min-education-years: u7, required-credits-per-period: u30, license-validity-years: u2, specialized-training-required: false })

(map-set profession-requirements 
    { profession-type: PROFESSION-ENGINEER }
    { min-education-years: u4, required-credits-per-period: u40, license-validity-years: u4, specialized-training-required: true })

;; Authorization functions
(define-public (add-reviewer (reviewer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (ok (map-set authorized-reviewers reviewer true))
    )
)

(define-public (add-disciplinary-officer (officer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (ok (map-set authorized-disciplinary-officers officer true))
    )
)

(define-public (set-renewal-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (ok (var-set renewal-fee new-fee))
    )
)

;; Helper functions
(define-read-only (is-authorized-reviewer (reviewer principal))
    (default-to false (map-get? authorized-reviewers reviewer))
)

(define-read-only (is-authorized-disciplinary-officer (officer principal))
    (default-to false (map-get? authorized-disciplinary-officers officer))
)

(define-private (increment-license-counter)
    (let ((current (var-get license-counter)))
        (var-set license-counter (+ current u1))
        (+ current u1)
    )
)

(define-private (increment-disciplinary-counter)
    (let ((current (var-get disciplinary-counter)))
        (var-set disciplinary-counter (+ current u1))
        (+ current u1)
    )
)

(define-private (generate-license-number (profession-type uint) (license-id uint))
    ;; Simplified license number generation - in practice would be more sophisticated
    (if (is-eq profession-type PROFESSION-DOCTOR)
        "MD-001"
        (if (is-eq profession-type PROFESSION-LAWYER)
            "LAW-001"
            "ENG-001"
        )
    )
)

;; License Application
(define-public (apply-for-license
    (profession-type uint)
    (full-name (string-ascii 128))
    (education-institution (string-ascii 256))
    (graduation-year uint)
    (specialization (string-ascii 128))
    (phone (string-ascii 32))
    (email (string-ascii 128)))
    (let ((license-id (increment-license-counter)))
        (asserts! (<= profession-type PROFESSION-PHARMACIST) ERR-INVALID-PROFESSION)
        (asserts! (is-none (map-get? license-holders { holder: tx-sender })) ERR-ALREADY-EXISTS)
        
        ;; Check if application fee is paid (simplified - in practice would verify payment)
        (asserts! (>= (stx-get-balance tx-sender) (var-get application-fee)) ERR-INSUFFICIENT-FEE)
        
        (let ((license-number (generate-license-number profession-type license-id))
              (validity-years (get license-validity-years (unwrap! (map-get? profession-requirements { profession-type: profession-type }) ERR-INVALID-PROFESSION)))
              (expiry-date (+ stacks-block-height (* validity-years u52560))))
            
            (map-set licenses
                { license-id: license-id }
                {
                    license-holder: tx-sender,
                    profession-type: profession-type,
                    license-number: license-number,
                    issue-date: stacks-block-height,
                    expiry-date: expiry-date,
                    status: STATUS-PENDING,
                    renewal-count: u0,
                    education-verified: false,
                    continuing-education-credits: u0
                }
            )
            
            (map-set license-holders
                { holder: tx-sender }
                {
                    license-id: license-id,
                    full-name: full-name,
                    education-institution: education-institution,
                    graduation-year: graduation-year,
                    specialization: specialization,
                    phone: phone,
                    email: email
                }
            )
            (ok license-id)
        )
    )
)

;; License Approval
(define-public (approve-license (license-id uint))
    (let ((license (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND)))
        (asserts! (is-authorized-reviewer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status license) STATUS-PENDING) ERR-INVALID-STATUS)
        
        (map-set licenses
            { license-id: license-id }
            (merge license { 
                status: STATUS-ACTIVE,
                education-verified: true
            })
        )
        (ok true)
    )
)

;; License Renewal Application
(define-public (apply-for-renewal (license-id uint) (continuing-credits uint))
    (let ((license (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
          (holder-info (unwrap! (map-get? license-holders { holder: (get license-holder license) }) ERR-NOT-FOUND)))
        (asserts! (is-eq (get license-holder license) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status license) STATUS-ACTIVE) ERR-INVALID-STATUS)
        
        ;; Check if renewal fee is paid
        (asserts! (>= (stx-get-balance tx-sender) (var-get renewal-fee)) ERR-INSUFFICIENT-FEE)
        
        (map-set renewal-applications
            { license-id: license-id }
            {
                application-date: stacks-block-height,
                continuing-education-credits: continuing-credits,
                fee-paid: true,
                documents-submitted: true,
                status: STATUS-PENDING,
                reviewer: none
            }
        )
        
        (map-set licenses
            { license-id: license-id }
            (merge license { status: STATUS-RENEWAL-PENDING })
        )
        (ok true)
    )
)

;; Process Renewal
(define-public (process-renewal (license-id uint) (approved bool))
    (let ((license (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
          (renewal-app (unwrap! (map-get? renewal-applications { license-id: license-id }) ERR-NOT-FOUND))
          (requirements (unwrap! (map-get? profession-requirements { profession-type: (get profession-type license) }) ERR-INVALID-PROFESSION)))
        
        (asserts! (is-authorized-reviewer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status license) STATUS-RENEWAL-PENDING) ERR-INVALID-STATUS)
        
        (if approved
            (let ((new-expiry (+ stacks-block-height (* (get license-validity-years requirements) u52560))))
                (map-set licenses
                    { license-id: license-id }
                    (merge license {
                        status: STATUS-ACTIVE,
                        expiry-date: new-expiry,
                        renewal-count: (+ (get renewal-count license) u1),
                        continuing-education-credits: (get continuing-education-credits renewal-app)
                    })
                )
            )
            (map-set licenses
                { license-id: license-id }
                (merge license { status: STATUS-EXPIRED })
            )
        )
        
        (map-set renewal-applications
            { license-id: license-id }
            (merge renewal-app {
                status: (if approved STATUS-ACTIVE STATUS-EXPIRED),
                reviewer: (some tx-sender)
            })
        )
        (ok approved)
    )
)

;; Disciplinary Actions
(define-public (issue-disciplinary-action
    (license-id uint)
    (action-type uint)
    (description (string-ascii 512))
    (fine-amount uint)
    (suspension-days uint))
    (let ((license (unwrap! (map-get? licenses { license-id: license-id }) ERR-NOT-FOUND))
          (record-id (increment-disciplinary-counter)))
        
        (asserts! (is-authorized-disciplinary-officer tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (<= action-type ACTION-REVOCATION) ERR-INVALID-STATUS)
        
        (let ((suspension-start (if (> suspension-days u0) stacks-block-height u0))
              (suspension-end (if (> suspension-days u0) (+ stacks-block-height suspension-days) u0)))
            
            (map-set disciplinary-records
                { record-id: record-id }
                {
                    license-id: license-id,
                    action-type: action-type,
                    description: description,
                    action-date: stacks-block-height,
                    fine-amount: fine-amount,
                    suspension-start: suspension-start,
                    suspension-end: suspension-end,
                    resolved: false,
                    issuing-authority: tx-sender
                }
            )
            
            ;; Update license status based on action type
            (if (is-eq action-type ACTION-SUSPENSION)
                (map-set licenses
                    { license-id: license-id }
                    (merge license { status: STATUS-SUSPENDED })
                )
                (if (is-eq action-type ACTION-REVOCATION)
                    (map-set licenses
                        { license-id: license-id }
                        (merge license { status: STATUS-REVOKED })
                    )
                    true
                )
            )
            (ok record-id)
        )
    )
)

;; License Verification
(define-read-only (verify-license (license-id uint))
    (match (map-get? licenses { license-id: license-id })
        license (let ((current-status (get status license)))
            (and
                (is-eq current-status STATUS-ACTIVE)
                (> (get expiry-date license) stacks-block-height)
            )
        )
        false
    )
)

;; Read-only functions
(define-read-only (get-license (license-id uint))
    (map-get? licenses { license-id: license-id })
)

(define-read-only (get-license-holder (holder principal))
    (map-get? license-holders { holder: holder })
)

(define-read-only (get-disciplinary-record (record-id uint))
    (map-get? disciplinary-records { record-id: record-id })
)

(define-read-only (get-renewal-application (license-id uint))
    (map-get? renewal-applications { license-id: license-id })
)

(define-read-only (get-profession-requirements (profession-type uint))
    (map-get? profession-requirements { profession-type: profession-type })
)

(define-read-only (get-license-count)
    (var-get license-counter)
)

(define-read-only (get-current-fees)
    { renewal-fee: (var-get renewal-fee), application-fee: (var-get application-fee) }
)

;; title: professional-licensing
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

