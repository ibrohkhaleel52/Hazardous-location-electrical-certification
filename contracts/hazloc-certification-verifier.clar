;; HazLoc Certification Verifier Contract
;; Manages electrical equipment certifications, site inspections, installations, and compliance for hazardous locations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-date (err u103))
(define-constant err-certification-expired (err u104))
(define-constant err-not-inspector (err u105))
(define-constant err-already-exists (err u106))
(define-constant err-invalid-classification (err u107))
(define-constant err-inspection-incomplete (err u108))
(define-constant err-not-approved (err u109))
(define-constant err-invalid-status (err u110))

;; Data Variables
(define-data-var certification-id-nonce uint u0)
(define-data-var inspection-id-nonce uint u0)
(define-data-var installation-id-nonce uint u0)
(define-data-var location-id-nonce uint u0)

;; Status Constants
(define-constant cert-status-active u1)
(define-constant cert-status-expired u2)
(define-constant cert-status-revoked u3)
(define-constant cert-status-pending u4)

(define-constant inspection-status-scheduled u1)
(define-constant inspection-status-completed u2)
(define-constant inspection-status-failed u3)
(define-constant inspection-status-passed u4)

(define-constant installation-status-pending u1)
(define-constant installation-status-approved u2)
(define-constant installation-status-rejected u3)
(define-constant installation-status-verified u4)

;; Hazardous Location Classes
(define-constant class-i u1)  ;; Flammable gases/vapors
(define-constant class-ii u2) ;; Combustible dust
(define-constant class-iii u3) ;; Ignitable fibers

;; Division/Zone
(define-constant division-1 u1)
(define-constant division-2 u2)
(define-constant zone-0 u10)
(define-constant zone-1 u11)
(define-constant zone-2 u12)

;; Data Maps

;; Equipment Certifications
(define-map certifications
    { cert-id: uint }
    {
        equipment-type: (string-ascii 128),
        manufacturer: (string-ascii 128),
        model-number: (string-ascii 64),
        classification: uint,
        division-zone: uint,
        certifying-body: (string-ascii 64),
        standard: (string-ascii 64),
        issue-date: uint,
        expiration-date: uint,
        status: uint,
        registered-by: principal,
        registered-at: uint
    }
)

;; Site Inspections
(define-map inspections
    { inspection-id: uint }
    {
        location-id: uint,
        inspector: principal,
        scheduled-date: uint,
        completed-date: (optional uint),
        findings: (string-ascii 512),
        deficiencies: (string-ascii 512),
        status: uint,
        compliance-passed: bool,
        created-at: uint
    }
)

;; Installations
(define-map installations
    { installation-id: uint }
    {
        cert-id: uint,
        location-id: uint,
        installed-by: principal,
        installation-date: uint,
        verified-by: (optional principal),
        approved-by: (optional principal),
        status: uint,
        notes: (string-ascii 256)
    }
)

;; Authorized Inspectors
(define-map inspectors
    { inspector: principal }
    {
        name: (string-ascii 128),
        credentials: (string-ascii 256),
        authorization-level: uint,
        active: bool,
        registered-at: uint
    }
)

;; Hazardous Locations
(define-map hazardous-locations
    { location-id: uint }
    {
        site-name: (string-ascii 128),
        area-description: (string-ascii 256),
        classification: uint,
        division-zone: uint,
        hazard-type: (string-ascii 128),
        risk-level: uint,
        documented-by: principal,
        documented-at: uint
    }
)

;; Maintenance Records
(define-map maintenance-schedules
    { installation-id: uint, schedule-id: uint }
    {
        maintenance-type: (string-ascii 64),
        scheduled-date: uint,
        completed: bool,
        performed-by: (optional principal)
    }
)

;; Read-only Functions

(define-read-only (get-certification (cert-id uint))
    (map-get? certifications { cert-id: cert-id })
)

(define-read-only (get-inspection (inspection-id uint))
    (map-get? inspections { inspection-id: inspection-id })
)

(define-read-only (get-installation (installation-id uint))
    (map-get? installations { installation-id: installation-id })
)

(define-read-only (get-inspector (inspector principal))
    (map-get? inspectors { inspector: inspector })
)

(define-read-only (get-hazardous-location (location-id uint))
    (map-get? hazardous-locations { location-id: location-id })
)

(define-read-only (is-inspector-authorized (inspector principal))
    (match (get-inspector inspector)
        inspector-data (get active inspector-data)
        false
    )
)

(define-read-only (is-certification-valid (cert-id uint))
    (match (get-certification cert-id)
        cert-data
            (and
                (is-eq (get status cert-data) cert-status-active)
                (> (get expiration-date cert-data) block-height)
            )
        false
    )
)

(define-read-only (get-certification-nonce)
    (ok (var-get certification-id-nonce))
)

(define-read-only (get-inspection-nonce)
    (ok (var-get inspection-id-nonce))
)

;; Public Functions

;; Register Inspector
(define-public (register-inspector
    (inspector principal)
    (name (string-ascii 128))
    (credentials (string-ascii 256))
    (authorization-level uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (get-inspector inspector)) err-already-exists)
        
        (map-set inspectors
            { inspector: inspector }
            {
                name: name,
                credentials: credentials,
                authorization-level: authorization-level,
                active: true,
                registered-at: block-height
            }
        )
        (ok true)
    )
)

;; Deactivate Inspector
(define-public (deactivate-inspector (inspector principal))
    (let
        (
            (inspector-data (unwrap! (get-inspector inspector) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set inspectors
            { inspector: inspector }
            (merge inspector-data { active: false })
        )
        (ok true)
    )
)

;; Classify Hazardous Location
(define-public (classify-hazardous-location
    (site-name (string-ascii 128))
    (area-description (string-ascii 256))
    (classification uint)
    (division-zone uint)
    (hazard-type (string-ascii 128))
    (risk-level uint))
    (let
        (
            (location-id (var-get location-id-nonce))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts!
            (or
                (is-eq classification class-i)
                (is-eq classification class-ii)
                (is-eq classification class-iii)
            )
            err-invalid-classification
        )
        
        (map-set hazardous-locations
            { location-id: location-id }
            {
                site-name: site-name,
                area-description: area-description,
                classification: classification,
                division-zone: division-zone,
                hazard-type: hazard-type,
                risk-level: risk-level,
                documented-by: tx-sender,
                documented-at: block-height
            }
        )
        
        (var-set location-id-nonce (+ location-id u1))
        (ok location-id)
    )
)

;; Register Equipment Certification
(define-public (register-equipment-certification
    (equipment-type (string-ascii 128))
    (manufacturer (string-ascii 128))
    (model-number (string-ascii 64))
    (classification uint)
    (division-zone uint)
    (certifying-body (string-ascii 64))
    (standard (string-ascii 64))
    (issue-date uint)
    (expiration-date uint))
    (let
        (
            (cert-id (var-get certification-id-nonce))
        )
        (asserts! (> expiration-date issue-date) err-invalid-date)
        (asserts! (> expiration-date block-height) err-invalid-date)
        
        (map-set certifications
            { cert-id: cert-id }
            {
                equipment-type: equipment-type,
                manufacturer: manufacturer,
                model-number: model-number,
                classification: classification,
                division-zone: division-zone,
                certifying-body: certifying-body,
                standard: standard,
                issue-date: issue-date,
                expiration-date: expiration-date,
                status: cert-status-active,
                registered-by: tx-sender,
                registered-at: block-height
            }
        )
        
        (var-set certification-id-nonce (+ cert-id u1))
        (ok cert-id)
    )
)

;; Update Certification Status
(define-public (update-certification-status (cert-id uint) (new-status uint))
    (let
        (
            (cert-data (unwrap! (get-certification cert-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set certifications
            { cert-id: cert-id }
            (merge cert-data { status: new-status })
        )
        (ok true)
    )
)

;; Schedule Site Inspection
(define-public (schedule-site-inspection
    (location-id uint)
    (inspector principal)
    (scheduled-date uint))
    (let
        (
            (inspection-id (var-get inspection-id-nonce))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (get-hazardous-location location-id)) err-not-found)
        (asserts! (is-inspector-authorized inspector) err-not-inspector)
        (asserts! (> scheduled-date block-height) err-invalid-date)
        
        (map-set inspections
            { inspection-id: inspection-id }
            {
                location-id: location-id,
                inspector: inspector,
                scheduled-date: scheduled-date,
                completed-date: none,
                findings: "",
                deficiencies: "",
                status: inspection-status-scheduled,
                compliance-passed: false,
                created-at: block-height
            }
        )
        
        (var-set inspection-id-nonce (+ inspection-id u1))
        (ok inspection-id)
    )
)

;; Submit Inspection Report
(define-public (submit-inspection-report
    (inspection-id uint)
    (findings (string-ascii 512))
    (deficiencies (string-ascii 512))
    (compliance-passed bool))
    (let
        (
            (inspection-data (unwrap! (get-inspection inspection-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get inspector inspection-data)) err-unauthorized)
        (asserts! (is-inspector-authorized tx-sender) err-not-inspector)
        (asserts! (is-eq (get status inspection-data) inspection-status-scheduled) err-invalid-status)
        
        (map-set inspections
            { inspection-id: inspection-id }
            (merge inspection-data {
                completed-date: (some block-height),
                findings: findings,
                deficiencies: deficiencies,
                status: (if compliance-passed inspection-status-passed inspection-status-failed),
                compliance-passed: compliance-passed
            })
        )
        (ok true)
    )
)

;; Verify Installation
(define-public (verify-installation
    (cert-id uint)
    (location-id uint)
    (installation-date uint)
    (notes (string-ascii 256)))
    (let
        (
            (installation-id (var-get installation-id-nonce))
            (cert-data (unwrap! (get-certification cert-id) err-not-found))
            (location-data (unwrap! (get-hazardous-location location-id) err-not-found))
        )
        (asserts! (is-certification-valid cert-id) err-certification-expired)
        (asserts!
            (is-eq (get classification cert-data) (get classification location-data))
            err-invalid-classification
        )
        
        (map-set installations
            { installation-id: installation-id }
            {
                cert-id: cert-id,
                location-id: location-id,
                installed-by: tx-sender,
                installation-date: installation-date,
                verified-by: none,
                approved-by: none,
                status: installation-status-pending,
                notes: notes
            }
        )
        
        (var-set installation-id-nonce (+ installation-id u1))
        (ok installation-id)
    )
)

;; Approve Installation (by inspector)
(define-public (approve-installation (installation-id uint))
    (let
        (
            (installation-data (unwrap! (get-installation installation-id) err-not-found))
        )
        (asserts! (is-inspector-authorized tx-sender) err-not-inspector)
        (asserts! (is-eq (get status installation-data) installation-status-pending) err-invalid-status)
        
        (map-set installations
            { installation-id: installation-id }
            (merge installation-data {
                verified-by: (some tx-sender),
                status: installation-status-verified
            })
        )
        (ok true)
    )
)

;; Final Approval (by owner/safety officer)
(define-public (final-approve-installation (installation-id uint))
    (let
        (
            (installation-data (unwrap! (get-installation installation-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (get status installation-data) installation-status-verified) err-invalid-status)
        
        (map-set installations
            { installation-id: installation-id }
            (merge installation-data {
                approved-by: (some tx-sender),
                status: installation-status-approved
            })
        )
        (ok true)
    )
)

;; Reject Installation
(define-public (reject-installation (installation-id uint))
    (let
        (
            (installation-data (unwrap! (get-installation installation-id) err-not-found))
        )
        (asserts!
            (or
                (is-eq tx-sender contract-owner)
                (is-inspector-authorized tx-sender)
            )
            err-unauthorized
        )
        
        (map-set installations
            { installation-id: installation-id }
            (merge installation-data { status: installation-status-rejected })
        )
        (ok true)
    )
)

