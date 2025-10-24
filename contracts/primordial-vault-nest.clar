;; primordial-vault-nest
;; Distributed ledger mechanism for archival custody and governance protocols

;; ========================================
;; ERROR CODE DECLARATIONS
;; ========================================
(define-constant ERR_ENTITY_NONEXISTENT (err u301))
(define-constant ERR_ENTITY_COLLISION (err u302))
(define-constant ERR_DESCRIPTOR_MALFORMED (err u303))
(define-constant ERR_METRIC_VIOLATION (err u304))
(define-constant ERR_FORBIDDEN_ACTION (err u305))
(define-constant ERR_PROVENANCE_INVALID (err u306))
(define-constant ERR_OPERATION_BLOCKED (err u307))
(define-constant ERR_PERMISSION_LACKING (err u308))
(define-constant ERR_TOKEN_MISMATCH (err u309))
(define-constant ERR_IDENTITY_REJECTED (err u310))
(define-constant ERR_COLLECTION_DUPLICATE (err u311))
(define-constant ERR_COLLECTION_ABSENT (err u312))

;; ========================================
;; IMMUTABLE CONFIGURATION VALUES
;; ========================================
(define-constant PROTOCOL_ADMINISTRATOR tx-sender)

;; ========================================
;; MUTABLE STATE TRACKERS
;; ========================================
(define-data-var registry-sequence-number uint u0)

;; ========================================
;; COMPOSITE DATA ARCHITECTURE
;; ========================================

(define-map personal-interest-ledger
  { custodian-identity: principal, entity-identifier: uint }
  {
    timestamp-registered: uint,
    timestamp-last-modified: uint
  }
)

(define-map entity-metadata-repository
  { entity-identifier: uint }
  {
    nomenclature-field: (string-ascii 64),
    custodian-identity: principal,
    mass-value: uint,
    genesis-altitude: uint,
    origin-sector: (string-ascii 32),
    annotation-text: (string-ascii 128),
    classification-array: (list 10 (string-ascii 32))
  }
)

(define-map authorization-matrix
  { entity-identifier: uint, observer-identity: principal }
  { 
    access-flag: bool,
    grantor-identity: principal,
    grant-altitude: uint
  }
)

;; ========================================
;; CLASSIFICATION VERIFICATION LOGIC
;; ========================================

(define-private (single-descriptor-valid? (descriptor-string (string-ascii 32)))
  (and 
    (> (len descriptor-string) u0)
    (< (len descriptor-string) u33)
  )
)

(define-private (descriptor-collection-valid? (descriptor-collection (list 10 (string-ascii 32))))
  (and
    (> (len descriptor-collection) u0)
    (<= (len descriptor-collection) u10)
    (is-eq (len (filter single-descriptor-valid? descriptor-collection)) (len descriptor-collection))
  )
)


;; ========================================
;; UTILITY VALIDATION SUBROUTINES
;; ========================================

(define-private (possesses-observation-rights? (entity-identifier uint) (observer-identity principal))
  (match (map-get? authorization-matrix { entity-identifier: entity-identifier, observer-identity: observer-identity })
    authorization-entry (get access-flag authorization-entry)
    false
  )
)

(define-private (membership-in-interest-collection? (entity-identifier uint) (custodian-identity principal))
  (is-some (map-get? personal-interest-ledger { custodian-identity: custodian-identity, entity-identifier: entity-identifier }))
)

(define-private (entity-exists-in-registry? (entity-identifier uint))
  (is-some (map-get? entity-metadata-repository { entity-identifier: entity-identifier }))
)

(define-private (retrieve-mass-metric (entity-identifier uint))
  (default-to u0 
    (get mass-value 
      (map-get? entity-metadata-repository { entity-identifier: entity-identifier })
    )
  )
)

(define-private (verify-custodian-privileges? (entity-identifier uint) (requesting-identity principal))
  (match (map-get? entity-metadata-repository { entity-identifier: entity-identifier })
    entity-entry (is-eq (get custodian-identity entity-entry) requesting-identity)
    false
  )
)

(define-private (identity-passes-validation? (target-identity principal))
  (not (is-eq target-identity 'ST000000000000000000002AMW42H))
)

;; ========================================
;; PERMISSION ADMINISTRATION FUNCTIONS
;; ========================================

(define-public (confer-observation-rights (entity-identifier uint) (beneficiary-identity principal))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (verify-custodian-privileges? entity-identifier tx-sender) ERR_FORBIDDEN_ACTION)
    (asserts! (not (is-eq beneficiary-identity tx-sender)) ERR_TOKEN_MISMATCH)

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: beneficiary-identity }
      { 
        access-flag: true,
        grantor-identity: tx-sender,
        grant-altitude: block-height
      }
    )
    (ok true)
  )
)

(define-public (rescind-observation-rights (entity-identifier uint) (target-identity principal))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
      (authorization-entry (unwrap! (map-get? authorization-matrix { entity-identifier: entity-identifier, observer-identity: target-identity }) ERR_FORBIDDEN_ACTION))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (verify-custodian-privileges? entity-identifier tx-sender) ERR_FORBIDDEN_ACTION)
    (asserts! (not (is-eq target-identity tx-sender)) ERR_TOKEN_MISMATCH)

    (map-delete authorization-matrix { entity-identifier: entity-identifier, observer-identity: target-identity })
    (if (membership-in-interest-collection? entity-identifier target-identity)
      (map-delete personal-interest-ledger { custodian-identity: target-identity, entity-identifier: entity-identifier })
      true
    )
    (ok true)
  )
)


;; ========================================
;; STATE MODIFICATION OPERATIONS
;; ========================================

(define-public (inscribe-entity-record (nomenclature (string-ascii 64)) (mass uint) (sector (string-ascii 32)) 
                                       (annotation (string-ascii 128)) (descriptors (list 10 (string-ascii 32))))
  (let
    (
      (assigned-identifier (+ (var-get registry-sequence-number) u1))
    )
    (asserts! (> (len nomenclature) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len nomenclature) u65) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (> mass u0) ERR_METRIC_VIOLATION)
    (asserts! (< mass u1000000000) ERR_METRIC_VIOLATION)
    (asserts! (> (len sector) u0) ERR_PROVENANCE_INVALID)
    (asserts! (< (len sector) u33) ERR_PROVENANCE_INVALID)
    (asserts! (> (len annotation) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len annotation) u129) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (descriptor-collection-valid? descriptors) ERR_DESCRIPTOR_MALFORMED)

    (map-insert entity-metadata-repository
      { entity-identifier: assigned-identifier }
      {
        nomenclature-field: nomenclature,
        custodian-identity: tx-sender,
        mass-value: mass,
        genesis-altitude: block-height,
        origin-sector: sector,
        annotation-text: annotation,
        classification-array: descriptors
      }
    )

    (map-insert authorization-matrix
      { entity-identifier: assigned-identifier, observer-identity: tx-sender }
      { 
        access-flag: true,
        grantor-identity: tx-sender,
        grant-altitude: block-height
      }
    )
    (var-set registry-sequence-number assigned-identifier)
    (ok assigned-identifier)
  )
)

(define-public (append-to-interest-collection (entity-identifier uint))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (possesses-observation-rights? entity-identifier tx-sender) ERR_PERMISSION_LACKING)
    (asserts! (not (membership-in-interest-collection? entity-identifier tx-sender)) ERR_COLLECTION_DUPLICATE)

    (map-insert personal-interest-ledger
      { custodian-identity: tx-sender, entity-identifier: entity-identifier }
      {
        timestamp-registered: block-height,
        timestamp-last-modified: block-height
      }
    )
    (ok true)
  )
)

(define-public (remove-from-interest-collection (entity-identifier uint))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (membership-in-interest-collection? entity-identifier tx-sender) ERR_COLLECTION_ABSENT)

    (map-delete personal-interest-ledger { custodian-identity: tx-sender, entity-identifier: entity-identifier })
    (ok true)
  )
)

;; ========================================
;; CUSTODIANSHIP TRANSFER MECHANISMS
;; ========================================

(define-public (reassign-custodian-role (entity-identifier uint) (successor-identity principal))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (verify-custodian-privileges? entity-identifier tx-sender) ERR_FORBIDDEN_ACTION)
    (asserts! (not (is-eq successor-identity tx-sender)) ERR_TOKEN_MISMATCH)
    (asserts! (identity-passes-validation? successor-identity) ERR_IDENTITY_REJECTED)

    (map-set entity-metadata-repository
      { entity-identifier: entity-identifier }
      (merge entity-entry { custodian-identity: successor-identity })
    )

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: successor-identity }
      {
        access-flag: true,
        grantor-identity: tx-sender,
        grant-altitude: block-height
      }
    )
    (ok true)
  )
)

(define-public (amend-entity-attributes (entity-identifier uint) (revised-nomenclature (string-ascii 64)) (revised-mass uint) 
                                        (revised-sector (string-ascii 32)) (revised-annotation (string-ascii 128)) 
                                        (revised-descriptors (list 10 (string-ascii 32))))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (is-eq (get custodian-identity entity-entry) tx-sender) ERR_FORBIDDEN_ACTION)
    (asserts! (> (len revised-nomenclature) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len revised-nomenclature) u65) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (> revised-mass u0) ERR_METRIC_VIOLATION)
    (asserts! (< revised-mass u1000000000) ERR_METRIC_VIOLATION)
    (asserts! (> (len revised-sector) u0) ERR_PROVENANCE_INVALID)
    (asserts! (< (len revised-sector) u33) ERR_PROVENANCE_INVALID)
    (asserts! (> (len revised-annotation) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len revised-annotation) u129) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (descriptor-collection-valid? revised-descriptors) ERR_DESCRIPTOR_MALFORMED)

    (map-set entity-metadata-repository
      { entity-identifier: entity-identifier }
      (merge entity-entry { 
        nomenclature-field: revised-nomenclature, 
        mass-value: revised-mass, 
        origin-sector: revised-sector, 
        annotation-text: revised-annotation, 
        classification-array: revised-descriptors 
      })
    )
    (ok true)
  )
)

(define-public (expunge-entity-record (entity-identifier uint))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (is-eq (get custodian-identity entity-entry) tx-sender) ERR_FORBIDDEN_ACTION)

    (map-delete entity-metadata-repository { entity-identifier: entity-identifier })
    (ok true)
  )
)

;; ========================================
;; CRYPTOGRAPHIC VERIFICATION PROTOCOLS
;; ========================================

(define-public (conduct-multilayer-authentication (entity-identifier uint) (cryptographic-token uint) (operation-descriptor (string-ascii 32)))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
      (authorization-entry (unwrap! (map-get? authorization-matrix { entity-identifier: entity-identifier, observer-identity: tx-sender }) ERR_PERMISSION_LACKING))
      (hash-computation (+ entity-identifier block-height (get mass-value entity-entry)))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (possesses-observation-rights? entity-identifier tx-sender) ERR_PERMISSION_LACKING)
    (asserts! (> (len operation-descriptor) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len operation-descriptor) u33) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (> cryptographic-token u0) ERR_TOKEN_MISMATCH)

    (asserts! (is-eq (mod hash-computation u1000) (mod cryptographic-token u1000)) ERR_TOKEN_MISMATCH)

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: tx-sender }
      (merge authorization-entry { grant-altitude: block-height })
    )

    (ok hash-computation)
  )
)

(define-public (generate-audit-chronicle (entity-identifier uint) (activity-classification (string-ascii 32)) (chronicle-payload (string-ascii 96)))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (possesses-observation-rights? entity-identifier tx-sender) ERR_PERMISSION_LACKING)
    (asserts! (> (len activity-classification) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len activity-classification) u33) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (> (len chronicle-payload) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len chronicle-payload) u97) ERR_DESCRIPTOR_MALFORMED)

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: tx-sender }
      { 
        access-flag: true,
        grantor-identity: tx-sender,
        grant-altitude: block-height
      }
    )

    (ok block-height)
  )
)

(define-public (execute-integrity-verification (entity-identifier uint))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
      (custodian-authorization (map-get? authorization-matrix { entity-identifier: entity-identifier, observer-identity: (get custodian-identity entity-entry) }))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (verify-custodian-privileges? entity-identifier tx-sender) ERR_FORBIDDEN_ACTION)

    (asserts! (is-some custodian-authorization) ERR_PERMISSION_LACKING)
    (asserts! (and (> (len (get nomenclature-field entity-entry)) u0) (< (len (get nomenclature-field entity-entry)) u65)) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (and (> (get mass-value entity-entry) u0) (< (get mass-value entity-entry) u1000000000)) ERR_METRIC_VIOLATION)
    (asserts! (and (> (len (get origin-sector entity-entry)) u0) (< (len (get origin-sector entity-entry)) u33)) ERR_PROVENANCE_INVALID)
    (asserts! (and (> (len (get annotation-text entity-entry)) u0) (< (len (get annotation-text entity-entry)) u129)) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (descriptor-collection-valid? (get classification-array entity-entry)) ERR_DESCRIPTOR_MALFORMED)

    (ok true)
  )
)

;; ========================================
;; EMERGENCY OVERRIDE PROCEDURES
;; ========================================

(define-public (invoke-administrator-override (entity-identifier uint) (replacement-custodian principal) (justification-text (string-ascii 64)))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (is-eq tx-sender PROTOCOL_ADMINISTRATOR) ERR_FORBIDDEN_ACTION)
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (identity-passes-validation? replacement-custodian) ERR_IDENTITY_REJECTED)
    (asserts! (> (len justification-text) u0) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (< (len justification-text) u65) ERR_DESCRIPTOR_MALFORMED)
    (asserts! (not (is-eq replacement-custodian (get custodian-identity entity-entry))) ERR_TOKEN_MISMATCH)

    (map-set entity-metadata-repository
      { entity-identifier: entity-identifier }
      (merge entity-entry { custodian-identity: replacement-custodian })
    )

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: replacement-custodian }
      {
        access-flag: true,
        grantor-identity: PROTOCOL_ADMINISTRATOR,
        grant-altitude: block-height
      }
    )
    (ok true)
  )
)

(define-public (eradicate-all-observer-permissions (entity-identifier uint))
  (let
    (
      (entity-entry (unwrap! (map-get? entity-metadata-repository { entity-identifier: entity-identifier }) ERR_ENTITY_NONEXISTENT))
    )
    (asserts! (entity-exists-in-registry? entity-identifier) ERR_ENTITY_NONEXISTENT)
    (asserts! (verify-custodian-privileges? entity-identifier tx-sender) ERR_FORBIDDEN_ACTION)

    (map-set authorization-matrix
      { entity-identifier: entity-identifier, observer-identity: tx-sender }
      { 
        access-flag: true,
        grantor-identity: tx-sender,
        grant-altitude: block-height
      }
    )
    (ok true)
  )
)

