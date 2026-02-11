;; NFT-Based Historical Archive Preservation Platform
;; Enables museums to tokenize digitized artifacts and manage access rights

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-museum (err u101))
(define-constant err-museum-exists (err u102))
(define-constant err-not-token-owner (err u103))
(define-constant err-token-not-found (err u104))
(define-constant err-museum-not-active (err u105))
(define-constant err-invalid-access-level (err u106))
(define-constant err-transfer-restricted (err u107))
(define-constant err-access-expired (err u108))
(define-constant err-invalid-artifact-type (err u109))
(define-constant err-preservation-not-found (err u110))
(define-constant err-already-registered (err u111))
(define-constant err-invalid-recipient (err u112))

;; Access level constants
(define-constant access-basic u1)
(define-constant access-standard u2)
(define-constant access-premium u3)
(define-constant access-research u4)
(define-constant access-institutional u5)

;; Artifact type constants
(define-constant type-document u1)
(define-constant type-painting u2)
(define-constant type-sculpture u3)
(define-constant type-manuscript u4)
(define-constant type-photograph u5)
(define-constant type-textile u6)
(define-constant type-archaeological u7)
(define-constant type-multimedia u8)

;; Data Variables
(define-data-var total-artifacts uint u0)
(define-data-var total-museums uint u0)
(define-data-var platform-fee-percentage uint u5)
(define-data-var total-preservation-records uint u0)

;; Data Maps

;; Museum registration and management
(define-map museums
  principal
  {
    name: (string-ascii 100),
    registration-block: uint,
    is-active: bool,
    total-artifacts-minted: uint,
    curator-address: principal,
    verification-status: (string-ascii 20)
  }
)

;; Artifact NFT data
(define-map artifacts
  uint
  {
    museum: principal,
    owner: principal,
    artifact-type: uint,
    name: (string-ascii 100),
    description: (string-utf8 500),
    digitization-date: uint,
    creation-period: (string-ascii 50),
    origin-location: (string-ascii 100),
    metadata-uri: (string-ascii 256),
    access-level: uint,
    is-transferable: bool,
    minted-at: uint
  }
)

;; Preservation records tracking
(define-map preservation-records
  uint
  {
    artifact-id: uint,
    condition-status: (string-ascii 50),
    conservation-date: uint,
    conservation-method: (string-utf8 200),
    conservator: principal,
    notes: (string-utf8 500),
    updated-at: uint
  }
)

;; Temporary access grants
(define-map temporary-access
  { holder: principal, artifact-id: uint }
  {
    access-level: uint,
    granted-at: uint,
    expires-at: uint,
    granted-by: principal
  }
)

;; Artifact ownership tracking
(define-map artifact-ownership
  uint
  principal
)

;; Museum artifact count
(define-map museum-artifact-count
  principal
  uint
)

;; Access history log
(define-map access-history
  { artifact-id: uint, accessor: principal }
  {
    access-count: uint,
    last-access: uint
  }
)

;; Read-only functions

(define-read-only (get-museum-info (museum principal))
  (map-get? museums museum)
)

(define-read-only (get-artifact-details (artifact-id uint))
  (map-get? artifacts artifact-id)
)

(define-read-only (get-artifact-owner (artifact-id uint))
  (map-get? artifact-ownership artifact-id)
)

(define-read-only (get-preservation-record (record-id uint))
  (map-get? preservation-records record-id)
)

(define-read-only (get-temporary-access (holder principal) (artifact-id uint))
  (map-get? temporary-access { holder: holder, artifact-id: artifact-id })
)

(define-read-only (get-total-artifacts)
  (var-get total-artifacts)
)

(define-read-only (get-total-museums)
  (var-get total-museums)
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

(define-read-only (is-museum-registered (museum principal))
  (is-some (map-get? museums museum))
)

(define-read-only (is-museum-active (museum principal))
  (match (map-get? museums museum)
    museum-data (get is-active museum-data)
    false
  )
)

(define-read-only (get-access-history (artifact-id uint) (accessor principal))
  (map-get? access-history { artifact-id: artifact-id, accessor: accessor })
)

(define-read-only (check-access-valid (holder principal) (artifact-id uint) (current-block uint))
  (match (map-get? temporary-access { holder: holder, artifact-id: artifact-id })
    access-data 
      (if (>= current-block (get expires-at access-data))
        (ok false)
        (ok true)
      )
    (ok false)
  )
)

;; Public functions

;; Museum registration
(define-public (register-museum 
  (name (string-ascii 100))
  (curator principal)
  (verification (string-ascii 20))
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? museums curator)) err-museum-exists)
    
    (map-set museums curator {
      name: name,
      registration-block: stacks-block-height,
      is-active: true,
      total-artifacts-minted: u0,
      curator-address: curator,
      verification-status: verification
    })
    
    (var-set total-museums (+ (var-get total-museums) u1))
    (ok true)
  )
)

;; Update museum status
(define-public (update-museum-status (museum principal) (active bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? museums museum)) err-not-museum)
    
    (match (map-get? museums museum)
      museum-data
        (begin
          (map-set museums museum (merge museum-data { is-active: active }))
          (ok true)
        )
      err-not-museum
    )
  )
)

;; Mint artifact NFT
(define-public (mint-artifact-nft
  (recipient principal)
  (artifact-type uint)
  (name (string-ascii 100))
  (description (string-utf8 500))
  (creation-period (string-ascii 50))
  (origin-location (string-ascii 100))
  (metadata-uri (string-ascii 256))
  (access-level uint)
  (is-transferable bool)
)
  (let
    (
      (artifact-id (+ (var-get total-artifacts) u1))
      (museum-data (unwrap! (map-get? museums tx-sender) err-not-museum))
    )
    
    (asserts! (get is-active museum-data) err-museum-not-active)
    (asserts! (<= artifact-type type-multimedia) err-invalid-artifact-type)
    (asserts! (<= access-level access-institutional) err-invalid-access-level)
    
    (map-set artifacts artifact-id {
      museum: tx-sender,
      owner: recipient,
      artifact-type: artifact-type,
      name: name,
      description: description,
      digitization-date: stacks-block-height,
      creation-period: creation-period,
      origin-location: origin-location,
      metadata-uri: metadata-uri,
      access-level: access-level,
      is-transferable: is-transferable,
      minted-at: stacks-block-height
    })
    
    (map-set artifact-ownership artifact-id recipient)
    (var-set total-artifacts artifact-id)
    
    (map-set museums tx-sender 
      (merge museum-data { 
        total-artifacts-minted: (+ (get total-artifacts-minted museum-data) u1)
      })
    )
    
    (ok artifact-id)
  )
)

;; Transfer artifact NFT
(define-public (transfer-artifact (artifact-id uint) (recipient principal))
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
      (current-owner (unwrap! (map-get? artifact-ownership artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender current-owner) err-not-token-owner)
    (asserts! (get is-transferable artifact-data) err-transfer-restricted)
    (asserts! (not (is-eq recipient tx-sender)) err-invalid-recipient)
    
    (map-set artifacts artifact-id (merge artifact-data { owner: recipient }))
    (map-set artifact-ownership artifact-id recipient)
    
    (ok true)
  )
)

;; Create preservation record
(define-public (create-preservation-record
  (artifact-id uint)
  (condition-status (string-ascii 50))
  (conservation-method (string-utf8 200))
  (notes (string-utf8 500))
)
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
      (record-id (+ (var-get total-preservation-records) u1))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    
    (map-set preservation-records record-id {
      artifact-id: artifact-id,
      condition-status: condition-status,
      conservation-date: stacks-block-height,
      conservation-method: conservation-method,
      conservator: tx-sender,
      notes: notes,
      updated-at: stacks-block-height
    })
    
    (var-set total-preservation-records record-id)
    (ok record-id)
  )
)

;; Grant temporary access
(define-public (grant-temporary-access
  (holder principal)
  (artifact-id uint)
  (access-level-grant uint)
  (duration uint)
)
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    (asserts! (<= access-level-grant access-institutional) err-invalid-access-level)
    
    (map-set temporary-access 
      { holder: holder, artifact-id: artifact-id }
      {
        access-level: access-level-grant,
        granted-at: stacks-block-height,
        expires-at: (+ stacks-block-height duration),
        granted-by: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Record access attempt
(define-public (record-access (artifact-id uint))
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
      (current-owner (unwrap! (map-get? artifact-ownership artifact-id) err-token-not-found))
    )
    
    (match (map-get? access-history { artifact-id: artifact-id, accessor: tx-sender })
      history-data
        (map-set access-history 
          { artifact-id: artifact-id, accessor: tx-sender }
          {
            access-count: (+ (get access-count history-data) u1),
            last-access: stacks-block-height
          }
        )
      (map-set access-history 
        { artifact-id: artifact-id, accessor: tx-sender }
        {
          access-count: u1,
          last-access: stacks-block-height
        }
      )
    )
    
    (ok true)
  )
)

;; Update artifact metadata
(define-public (update-artifact-metadata
  (artifact-id uint)
  (new-metadata-uri (string-ascii 256))
  (new-description (string-utf8 500))
)
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    
    (map-set artifacts artifact-id 
      (merge artifact-data {
        metadata-uri: new-metadata-uri,
        description: new-description
      })
    )
    
    (ok true)
  )
)

;; Set artifact access level
(define-public (set-artifact-access-level (artifact-id uint) (new-access-level uint))
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    (asserts! (<= new-access-level access-institutional) err-invalid-access-level)
    
    (map-set artifacts artifact-id (merge artifact-data { access-level: new-access-level }))
    
    (ok true)
  )
)

;; Toggle artifact transferability
(define-public (toggle-transferability (artifact-id uint))
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    
    (map-set artifacts artifact-id 
      (merge artifact-data { is-transferable: (not (get is-transferable artifact-data)) })
    )
    
    (ok true)
  )
)

;; Update platform fee
(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Revoke temporary access
(define-public (revoke-temporary-access (holder principal) (artifact-id uint))
  (let
    (
      (artifact-data (unwrap! (map-get? artifacts artifact-id) err-token-not-found))
    )
    
    (asserts! (is-eq tx-sender (get museum artifact-data)) err-not-museum)
    
    (map-delete temporary-access { holder: holder, artifact-id: artifact-id })
    
    (ok true)
  )
)

;; title: archive-preservation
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

