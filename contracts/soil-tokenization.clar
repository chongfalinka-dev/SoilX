;; title: SoilX - Soil Tokenization Smart Contract
;; version: 1.0.0
;; summary: Tokenizes arable land fertility value for fractional ownership and trading
;; description: A comprehensive smart contract for tokenizing soil fertility metrics,
;;              enabling farmers to unlock liquidity and investors to participate in agricultural productivity

;; ===== CONSTANTS =====

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_INSUFFICIENT_BALANCE (err u102))
(define-constant ERR_LAND_NOT_REGISTERED (err u103))
(define-constant ERR_LAND_ALREADY_REGISTERED (err u104))
(define-constant ERR_INVALID_FERTILITY_SCORE (err u105))
(define-constant ERR_INVALID_COORDINATES (err u106))
(define-constant ERR_STAKING_PERIOD_NOT_COMPLETE (err u107))
(define-constant ERR_NO_STAKE_FOUND (err u108))
(define-constant ERR_GOVERNANCE_PERIOD_ACTIVE (err u109))
(define-constant ERR_ALREADY_VOTED (err u110))

;; Token constants
(define-constant TOKEN_SYMBOL "SFT")
(define-constant TOKEN_NAME "Soil Fertility Token")
(define-constant TOKEN_DECIMALS u6)
(define-constant MAX_FERTILITY_SCORE u100)
(define-constant MIN_FERTILITY_SCORE u10)
(define-constant BASE_TOKENS_PER_HECTARE u1000000) ;; 1M tokens per hectare at fertility score 100
(define-constant BLOCKS_PER_QUARTER u144000) ;; Approximately 3 months in blocks
(define-constant MIN_STAKING_PERIOD u14400) ;; Approximately 2 weeks in blocks

;; ===== DATA VARIABLES =====

(define-data-var total-supply uint u0)
(define-data-var next-land-id uint u1)
(define-data-var governance-proposal-counter uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% fee (250 basis points)
(define-data-var min-fertility-threshold uint u30) ;; Minimum fertility score for token generation

;; ===== DATA MAPS =====

;; Token balances
(define-map token-balances principal uint)

;; Token allowances for transfers
(define-map token-allowances {owner: principal, spender: principal} uint)

;; Land parcel registry
(define-map land-parcels
  uint
  {
    owner: principal,
    latitude: int,
    longitude: int,
    area-hectares: uint,
    fertility-score: uint,
    last-updated: uint,
    registration-block: uint,
    verified: bool,
    tokens-minted: uint
  }
)

;; Soil fertility metrics for each land parcel
(define-map fertility-metrics
  uint
  {
    nitrogen-level: uint,  ;; ppm
    phosphorus-level: uint, ;; ppm
    potassium-level: uint,  ;; ppm
    ph-level: uint,         ;; pH * 10 (e.g., 65 = pH 6.5)
    organic-matter: uint,   ;; percentage * 10
    carbon-content: uint,   ;; percentage * 10
    water-retention: uint,  ;; percentage * 10
    test-date: uint
  }
)

;; Staking positions
(define-map stakes
  {staker: principal, land-id: uint}
  {
    amount: uint,
    start-block: uint,
    end-block: uint,
    reward-rate: uint,
    claimed: bool
  }
)

;; Marketplace listings
(define-map token-listings
  uint ;; listing-id
  {
    seller: principal,
    amount: uint,
    price-per-token: uint,
    active: bool,
    created-block: uint
  }
)

;; Governance proposals
(define-map governance-proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    new-parameter-value: uint,
    parameter-type: (string-ascii 50),
    votes-for: uint,
    votes-against: uint,
    end-block: uint,
    executed: bool
  }
)

;; Governance votes tracking
(define-map governance-votes {proposal-id: uint, voter: principal} bool)

;; ===== PRIVATE FUNCTIONS =====

;; Calculate tokens to mint based on area and fertility score
(define-private (calculate-token-amount (area-hectares uint) (fertility-score uint))
  (let
    (
      (base-amount (* area-hectares BASE_TOKENS_PER_HECTARE))
      (fertility-multiplier (/ fertility-score MAX_FERTILITY_SCORE))
    )
    (/ (* base-amount fertility-multiplier) u100)
  )
)

;; Validate coordinates (simple validation for demonstration)
(define-private (valid-coordinates (lat int) (lon int))
  (and
    (>= lat -90000000)  ;; -90 degrees * 1M for precision
    (<= lat 90000000)   ;; 90 degrees * 1M for precision
    (>= lon -180000000) ;; -180 degrees * 1M for precision
    (<= lon 180000000)  ;; 180 degrees * 1M for precision
  )
)

;; Calculate fertility score from metrics
(define-private (calculate-fertility-score (nitrogen uint) (phosphorus uint) (potassium uint) (ph uint) (organic-matter uint))
  (let
    (
      ;; Simple scoring algorithm (in reality, this would be more sophisticated)
      (npk-score (/ (+ nitrogen phosphorus potassium) u30)) ;; Normalize NPK levels
      (ph-score (if (and (>= ph u60) (<= ph u75)) u25 u10)) ;; Optimal pH range 6.0-7.5
      (om-score (if (> (/ organic-matter u2) u25) u25 (/ organic-matter u2))) ;; Organic matter contribution
      (total-score (+ npk-score ph-score om-score))
    )
    (if (> total-score MAX_FERTILITY_SCORE) MAX_FERTILITY_SCORE total-score)
  )
)

;; Internal transfer function
(define-private (transfer-internal (sender principal) (recipient principal) (amount uint))
  (let
    (
      (sender-balance (default-to u0 (map-get? token-balances sender)))
      (recipient-balance (default-to u0 (map-get? token-balances recipient)))
    )
    (if (>= sender-balance amount)
      (begin
        (map-set token-balances sender (- sender-balance amount))
        (map-set token-balances recipient (+ recipient-balance amount))
        (ok true)
      )
      ERR_INSUFFICIENT_BALANCE
    )
  )
)

;; ===== READ-ONLY FUNCTIONS =====

;; Get token balance
(define-read-only (get-balance (account principal))
  (default-to u0 (map-get? token-balances account))
)

;; Get total supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Get token metadata
(define-read-only (get-token-info)
  {
    name: TOKEN_NAME,
    symbol: TOKEN_SYMBOL,
    decimals: TOKEN_DECIMALS,
    total-supply: (var-get total-supply)
  }
)

;; Get land parcel info
(define-read-only (get-land-info (land-id uint))
  (map-get? land-parcels land-id)
)

;; Get fertility metrics
(define-read-only (get-fertility-metrics (land-id uint))
  (map-get? fertility-metrics land-id)
)

;; Get stake info
(define-read-only (get-stake-info (staker principal) (land-id uint))
  (map-get? stakes {staker: staker, land-id: land-id})
)

;; Get allowance
(define-read-only (get-allowance (owner principal) (spender principal))
  (default-to u0 (map-get? token-allowances {owner: owner, spender: spender}))
)

;; Get governance proposal
(define-read-only (get-governance-proposal (proposal-id uint))
  (map-get? governance-proposals proposal-id)
)

;; ===== PUBLIC FUNCTIONS =====

;; Register a new land parcel
(define-public (register-land (latitude int) (longitude int) (area-hectares uint))
  (let
    (
      (land-id (var-get next-land-id))
    )
    (asserts! (valid-coordinates latitude longitude) ERR_INVALID_COORDINATES)
    (asserts! (> area-hectares u0) ERR_INVALID_AMOUNT)
    
    ;; Store land parcel information
    (map-set land-parcels
      land-id
      {
        owner: tx-sender,
        latitude: latitude,
        longitude: longitude,
        area-hectares: area-hectares,
        fertility-score: u0, ;; Will be set after soil testing
        last-updated: stacks-block-height,
        registration-block: stacks-block-height,
        verified: false,
        tokens-minted: u0
      }
    )
    
    (var-set next-land-id (+ land-id u1))
    (ok land-id)
  )
)

;; Update soil fertility metrics (only land owner or contract owner)
(define-public (update-fertility-metrics 
    (land-id uint) 
    (nitrogen uint) 
    (phosphorus uint) 
    (potassium uint) 
    (ph uint) 
    (organic-matter uint) 
    (carbon-content uint) 
    (water-retention uint))
  (let
    (
      (land-info (unwrap! (map-get? land-parcels land-id) ERR_LAND_NOT_REGISTERED))
      (fertility-score (calculate-fertility-score nitrogen phosphorus potassium ph organic-matter))
    )
    (asserts! (or (is-eq tx-sender (get owner land-info)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    (asserts! (>= fertility-score MIN_FERTILITY_SCORE) ERR_INVALID_FERTILITY_SCORE)
    
    ;; Update fertility metrics
    (map-set fertility-metrics
      land-id
      {
        nitrogen-level: nitrogen,
        phosphorus-level: phosphorus,
        potassium-level: potassium,
        ph-level: ph,
        organic-matter: organic-matter,
        carbon-content: carbon-content,
        water-retention: water-retention,
        test-date: stacks-block-height
      }
    )
    
    ;; Update land parcel with new fertility score
    (map-set land-parcels
      land-id
      (merge land-info {fertility-score: fertility-score, last-updated: stacks-block-height, verified: true})
    )
    
    (ok fertility-score)
  )
)

;; Mint tokens based on land fertility (only for verified land)
(define-public (mint-tokens (land-id uint))
  (let
    (
      (land-info (unwrap! (map-get? land-parcels land-id) ERR_LAND_NOT_REGISTERED))
      (token-amount (calculate-token-amount (get area-hectares land-info) (get fertility-score land-info)))
      (current-balance (get-balance (get owner land-info)))
    )
    (asserts! (is-eq tx-sender (get owner land-info)) ERR_UNAUTHORIZED)
    (asserts! (get verified land-info) ERR_INVALID_FERTILITY_SCORE)
    (asserts! (>= (get fertility-score land-info) (var-get min-fertility-threshold)) ERR_INVALID_FERTILITY_SCORE)
    
    ;; Mint tokens to land owner
    (map-set token-balances (get owner land-info) (+ current-balance token-amount))
    (var-set total-supply (+ (var-get total-supply) token-amount))
    
    ;; Update land parcel to track minted tokens
    (map-set land-parcels
      land-id
      (merge land-info {tokens-minted: (+ (get tokens-minted land-info) token-amount)})
    )
    
    (ok token-amount)
  )
)

;; Transfer tokens
(define-public (transfer (amount uint) (recipient principal))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (transfer-internal tx-sender recipient amount)
  )
)

;; Transfer from (with allowance)
(define-public (transfer-from (sender principal) (recipient principal) (amount uint))
  (let
    (
      (allowance (get-allowance sender tx-sender))
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= allowance amount) ERR_UNAUTHORIZED)
    
    ;; Update allowance
    (map-set token-allowances
      {owner: sender, spender: tx-sender}
      (- allowance amount)
    )
    
    (transfer-internal sender recipient amount)
  )
)

;; Approve token spending
(define-public (approve (spender principal) (amount uint))
  (begin
    (map-set token-allowances
      {owner: tx-sender, spender: spender}
      amount
    )
    (ok true)
  )
)

;; Stake tokens for soil improvement rewards
(define-public (stake-tokens (land-id uint) (amount uint) (staking-period uint))
  (let
    (
      (land-info (unwrap! (map-get? land-parcels land-id) ERR_LAND_NOT_REGISTERED))
      (user-balance (get-balance tx-sender))
      (reward-rate (/ staking-period MIN_STAKING_PERIOD)) ;; Higher rate for longer staking
    )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (>= staking-period MIN_STAKING_PERIOD) ERR_STAKING_PERIOD_NOT_COMPLETE)
    
    ;; Transfer tokens to contract (burn from user balance)
    (map-set token-balances tx-sender (- user-balance amount))
    
    ;; Create stake record
    (map-set stakes
      {staker: tx-sender, land-id: land-id}
      {
        amount: amount,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height staking-period),
        reward-rate: reward-rate,
        claimed: false
      }
    )
    
    (ok true)
  )
)

;; Claim staking rewards
(define-public (claim-stake-rewards (land-id uint))
  (let
    (
      (stake-info (unwrap! (map-get? stakes {staker: tx-sender, land-id: land-id}) ERR_NO_STAKE_FOUND))
      (land-info (unwrap! (map-get? land-parcels land-id) ERR_LAND_NOT_REGISTERED))
      (reward-amount (/ (* (get amount stake-info) (get reward-rate stake-info)) u100))
      (total-return (+ (get amount stake-info) reward-amount))
      (current-balance (get-balance tx-sender))
    )
    (asserts! (>= stacks-block-height (get end-block stake-info)) ERR_STAKING_PERIOD_NOT_COMPLETE)
    (asserts! (not (get claimed stake-info)) ERR_UNAUTHORIZED)
    
    ;; Return staked tokens plus rewards
    (map-set token-balances tx-sender (+ current-balance total-return))
    (var-set total-supply (+ (var-get total-supply) reward-amount))
    
    ;; Mark stake as claimed
    (map-set stakes
      {staker: tx-sender, land-id: land-id}
      (merge stake-info {claimed: true})
    )
    
    (ok reward-amount)
  )
)

;; Create governance proposal
(define-public (create-governance-proposal 
    (title (string-ascii 100)) 
    (description (string-ascii 500)) 
    (parameter-type (string-ascii 50)) 
    (new-value uint))
  (let
    (
      (proposal-id (+ (var-get governance-proposal-counter) u1))
      (min-balance (/ (var-get total-supply) u100)) ;; 1% of total supply required
    )
    (asserts! (>= (get-balance tx-sender) min-balance) ERR_UNAUTHORIZED)
    
    (map-set governance-proposals
      proposal-id
      {
        proposer: tx-sender,
        title: title,
        description: description,
        new-parameter-value: new-value,
        parameter-type: parameter-type,
        votes-for: u0,
        votes-against: u0,
        end-block: (+ stacks-block-height BLOCKS_PER_QUARTER),
        executed: false
      }
    )
    
    (var-set governance-proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Vote on governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR_GOVERNANCE_PERIOD_ACTIVE))
      (voting-power (get-balance tx-sender))
      (has-voted (default-to false (map-get? governance-votes {proposal-id: proposal-id, voter: tx-sender})))
    )
    (asserts! (< stacks-block-height (get end-block proposal)) ERR_GOVERNANCE_PERIOD_ACTIVE)
    (asserts! (not has-voted) ERR_ALREADY_VOTED)
    (asserts! (> voting-power u0) ERR_UNAUTHORIZED)
    
    ;; Record vote
    (map-set governance-votes {proposal-id: proposal-id, voter: tx-sender} true)
    
    ;; Update proposal vote counts
    (if vote-for
      (map-set governance-proposals
        proposal-id
        (merge proposal {votes-for: (+ (get votes-for proposal) voting-power)})
      )
      (map-set governance-proposals
        proposal-id
        (merge proposal {votes-against: (+ (get votes-against proposal) voting-power)})
      )
    )
    
    (ok true)
  )
)

;; Contract initialization
(begin
  (var-set total-supply u0)
)
