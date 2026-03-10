;; SunPay - Solar Microcredit Pay-as-you-go Energy System
;; This contract manages a solar microcredit system where users can purchase 
;; solar panels through installment payments and manage energy credits.

;; =============================================================================
;; CONSTANTS
;; =============================================================================

(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-STATUS (err u105))
(define-constant ERR-PAYMENT-OVERDUE (err u106))
(define-constant ERR-PANEL-NOT-AVAILABLE (err u107))
(define-constant ERR-INVALID-TERM (err u108))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant BLOCKS-PER-DAY u144) ;; Approximate blocks per day
(define-constant MAX-CREDIT-SCORE u850)
(define-constant MIN-CREDIT-SCORE u300)
(define-constant BASE-INTEREST-RATE u500) ;; 5% in basis points

;; =============================================================================
;; DATA STRUCTURES
;; =============================================================================

;; User profile data structure
(define-map users principal 
  {
    name: (string-ascii 64),
    email: (string-ascii 128),
    phone: (string-ascii 20),
    verified: bool,
    credit-score: uint,
    registration-block: uint,
    energy-balance: uint, ;; Energy credits in kWh * 1000
    total-panels: uint,
    total-payments: uint,
    late-payments: uint
  })

;; Solar panel models and inventory
(define-map panel-models (string-ascii 32)
  {
    price: uint, ;; Price in microSTX
    capacity: uint, ;; Watts
    warranty-blocks: uint,
    available-count: uint,
    description: (string-ascii 256)
  })

;; User's solar panel ownership
(define-map user-panels {owner: principal, panel-id: uint}
  {
    model: (string-ascii 32),
    purchase-block: uint,
    installation-block: uint,
    total-generated: uint,
    status: (string-ascii 16) ;; "active", "maintenance", "disabled"
  })

;; Payment plans for panel purchases
(define-map payment-plans {user: principal, plan-id: uint}
  {
    total-amount: uint,
    down-payment: uint,
    monthly-payment: uint,
    interest-rate: uint, ;; In basis points (100 = 1%)
    term-months: uint,
    payments-made: uint,
    balance-remaining: uint,
    next-payment-due: uint,
    status: (string-ascii 16) ;; "active", "completed", "defaulted"
  })

;; Energy transactions for trading
(define-map energy-transactions uint
  {
    seller: principal,
    buyer: principal,
    amount: uint, ;; kWh * 1000
    price-per-kwh: uint, ;; microSTX per kWh
    timestamp: uint,
    status: (string-ascii 16) ;; "pending", "completed", "cancelled"
  })

;; System configuration
(define-map system-config (string-ascii 32)
  {
    value: uint
  })

;; Admin principals
(define-map admins principal bool)

;; =============================================================================
;; DATA VARS
;; =============================================================================

(define-data-var next-panel-id uint u1)
(define-data-var next-plan-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var total-users uint u0)
(define-data-var total-energy-generated uint u0)
(define-data-var total-energy-consumed uint u0)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (is-admin (user principal))
  (default-to false (map-get? admins user)))

(define-private (calculate-credit-score (user principal))
  (match (map-get? users user)
    user-data 
    (let ((total-payments (get total-payments user-data))
          (late-payments (get late-payments user-data)))
      (if (is-eq total-payments u0)
        u600 ;; Default score for new users
        (let ((payment-ratio (/ (* late-payments u100) total-payments)))
          (if (<= payment-ratio u5)
            MAX-CREDIT-SCORE
            (if (<= payment-ratio u15)
              u750
              (if (<= payment-ratio u25)
                u650
                (if (<= payment-ratio u40)
                  u550
                  MIN-CREDIT-SCORE)))))))
    u600))

(define-private (calculate-interest-rate (credit-score uint))
  (if (>= credit-score u750)
    BASE-INTEREST-RATE
    (if (>= credit-score u650)
      (+ BASE-INTEREST-RATE u100)
      (if (>= credit-score u550)
        (+ BASE-INTEREST-RATE u200)
        (+ BASE-INTEREST-RATE u300)))))

(define-private (update-user-credit-score (user principal))
  (let ((new-score (calculate-credit-score user)))
    (match (map-get? users user)
      user-data
      (begin
        (map-set users user (merge user-data {credit-score: new-score}))
        (ok new-score))
      ERR-NOT-FOUND)))

;; =============================================================================
;; PUBLIC FUNCTIONS - USER MANAGEMENT
;; =============================================================================

(define-public (register-user (name (string-ascii 64)) 
                             (email (string-ascii 128)) 
                             (phone (string-ascii 20)))
  (let ((caller tx-sender))
    (if (is-some (map-get? users caller))
      ERR-ALREADY-EXISTS
      (begin
        (map-set users caller {
          name: name,
          email: email,
          phone: phone,
          verified: false,
          credit-score: u600,
          registration-block: stacks-block-height,
          energy-balance: u0,
          total-panels: u0,
          total-payments: u0,
          late-payments: u0
        })
        (var-set total-users (+ (var-get total-users) u1))
        (ok "User registered successfully")))))

(define-public (update-verification (user principal) (verified bool))
  (if (is-admin tx-sender)
    (match (map-get? users user)
      user-data
      (begin
        (map-set users user (merge user-data {verified: verified}))
        (ok "Verification status updated"))
      ERR-NOT-FOUND)
    ERR-UNAUTHORIZED))

;; =============================================================================
;; PUBLIC FUNCTIONS - SOLAR PANEL MANAGEMENT
;; =============================================================================

(define-public (add-panel-model (model (string-ascii 32))
                               (price uint)
                               (capacity uint)
                               (warranty-blocks uint)
                               (available-count uint)
                               (description (string-ascii 256)))
  (if (is-admin tx-sender)
    (begin
      (map-set panel-models model {
        price: price,
        capacity: capacity,
        warranty-blocks: warranty-blocks,
        available-count: available-count,
        description: description
      })
      (ok "Panel model added successfully"))
    ERR-UNAUTHORIZED))

(define-public (purchase-panel (model (string-ascii 32))
                              (down-payment uint)
                              (term-months uint))
  (let ((caller tx-sender)
        (panel-id (var-get next-panel-id))
        (plan-id (var-get next-plan-id)))
    (match (map-get? panel-models model)
      panel-data
      (match (map-get? users caller)
        user-data
        (let ((panel-price (get price panel-data))
              (available (get available-count panel-data))
              (credit-score (get credit-score user-data))
              (interest-rate (calculate-interest-rate credit-score))
              (loan-amount (- panel-price down-payment))
              (monthly-payment (/ (+ loan-amount (/ (* loan-amount interest-rate) u10000)) term-months)))
          (if (and (> available u0) 
                   (>= down-payment (/ panel-price u10))
                   (<= term-months u48)
                   (>= term-months u6))
            (begin
              ;; Create user panel record
              (map-set user-panels {owner: caller, panel-id: panel-id} {
                model: model,
                purchase-block: stacks-block-height,
                installation-block: (+ stacks-block-height u1),
                total-generated: u0,
                status: "active"
              })
              ;; Create payment plan
              (map-set payment-plans {user: caller, plan-id: plan-id} {
                total-amount: panel-price,
                down-payment: down-payment,
                monthly-payment: monthly-payment,
                interest-rate: interest-rate,
                term-months: term-months,
                payments-made: u0,
                balance-remaining: loan-amount,
                next-payment-due: (+ stacks-block-height (* BLOCKS-PER-DAY u30)),
                status: "active"
              })
              ;; Update panel inventory
              (map-set panel-models model (merge panel-data {available-count: (- available u1)}))
              ;; Update user stats
              (map-set users caller (merge user-data {total-panels: (+ (get total-panels user-data) u1)}))
              ;; Update counters
              (var-set next-panel-id (+ panel-id u1))
              (var-set next-plan-id (+ plan-id u1))
              (ok panel-id))
            ERR-INVALID-AMOUNT))
        ERR-NOT-FOUND)
      ERR-NOT-FOUND)))

;; =============================================================================
;; PUBLIC FUNCTIONS - PAYMENT MANAGEMENT
;; =============================================================================

(define-public (make-payment (plan-id uint) (amount uint))
  (let ((caller tx-sender))
    (match (map-get? payment-plans {user: caller, plan-id: plan-id})
      plan-data
      (match (map-get? users caller)
        user-data
        (let ((balance-remaining (get balance-remaining plan-data))
              (monthly-payment (get monthly-payment plan-data))
              (next-due (get next-payment-due plan-data))
              (is-late (> stacks-block-height next-due))
              (payment-amount (if (<= amount balance-remaining) amount balance-remaining)))
          (if (> payment-amount u0)
            (let ((new-balance (- balance-remaining payment-amount))
                  (new-payments-made (+ (get payments-made plan-data) u1))
                  (new-total-payments (+ (get total-payments user-data) u1))
                  (new-late-payments (if is-late 
                                       (+ (get late-payments user-data) u1) 
                                       (get late-payments user-data))))
              (map-set payment-plans {user: caller, plan-id: plan-id}
                (merge plan-data {
                  payments-made: new-payments-made,
                  balance-remaining: new-balance,
                  next-payment-due: (+ next-due (* BLOCKS-PER-DAY u30)),
                  status: (if (is-eq new-balance u0) "completed" "active")
                }))
              (map-set users caller 
                (merge user-data {
                  total-payments: new-total-payments,
                  late-payments: new-late-payments
                }))
              (unwrap-panic (update-user-credit-score caller))
              (ok payment-amount))
            ERR-INVALID-AMOUNT))
        ERR-NOT-FOUND)
      ERR-NOT-FOUND)))

;; =============================================================================
;; PUBLIC FUNCTIONS - ENERGY MANAGEMENT
;; =============================================================================

(define-public (generate-energy (panel-id uint) (amount uint))
  (let ((caller tx-sender))
    (match (map-get? user-panels {owner: caller, panel-id: panel-id})
      panel-data
      (match (map-get? users caller)
        user-data
        (if (and (is-eq (get status panel-data) "active") (> amount u0))
          (let ((new-total-generated (+ (get total-generated panel-data) amount))
                (new-energy-balance (+ (get energy-balance user-data) amount)))
            (map-set user-panels {owner: caller, panel-id: panel-id}
              (merge panel-data {total-generated: new-total-generated}))
            (map-set users caller
              (merge user-data {energy-balance: new-energy-balance}))
            (var-set total-energy-generated (+ (var-get total-energy-generated) amount))
            (ok amount))
          ERR-INVALID-AMOUNT)
        ERR-NOT-FOUND)
      ERR-NOT-FOUND)))

(define-public (consume-energy (amount uint))
  (let ((caller tx-sender))
    (match (map-get? users caller)
      user-data
      (let ((current-balance (get energy-balance user-data)))
        (if (and (> amount u0) (>= current-balance amount))
          (begin
            (map-set users caller 
              (merge user-data {energy-balance: (- current-balance amount)}))
            (var-set total-energy-consumed (+ (var-get total-energy-consumed) amount))
            (ok amount))
          ERR-INSUFFICIENT-BALANCE))
      ERR-NOT-FOUND)))

(define-public (trade-energy (buyer principal) (amount uint) (price-per-kwh uint))
  (let ((seller tx-sender)
        (transaction-id (var-get next-transaction-id)))
    (match (map-get? users seller)
      seller-data
      (match (map-get? users buyer)
        buyer-data
        (let ((seller-balance (get energy-balance seller-data))
              (total-price (* amount (/ price-per-kwh u1000))))
          (if (and (> amount u0) (>= seller-balance amount))
            (begin
              (map-set energy-transactions transaction-id {
                seller: seller,
                buyer: buyer,
                amount: amount,
                price-per-kwh: price-per-kwh,
                timestamp: stacks-block-height,
                status: "completed"
              })
              (map-set users seller
                (merge seller-data {energy-balance: (- seller-balance amount)}))
              (map-set users buyer
                (merge buyer-data {energy-balance: (+ (get energy-balance buyer-data) amount)}))
              (var-set next-transaction-id (+ transaction-id u1))
              (ok transaction-id))
            ERR-INSUFFICIENT-BALANCE))
        ERR-NOT-FOUND)
      ERR-NOT-FOUND)))

;; =============================================================================
;; PUBLIC FUNCTIONS - ADMINISTRATIVE
;; =============================================================================

(define-public (set-admin (user principal) (admin-status bool))
  (if (is-eq tx-sender CONTRACT-OWNER)
    (begin
      (map-set admins user admin-status)
      (ok "Admin status updated"))
    ERR-UNAUTHORIZED))

(define-public (update-interest-rate (new-rate uint))
  (if (is-admin tx-sender)
    (begin
      (map-set system-config "base-interest-rate" {value: new-rate})
      (ok "Interest rate updated"))
    ERR-UNAUTHORIZED))

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-user (user principal))
  (map-get? users user))

(define-read-only (get-panel (owner principal) (panel-id uint))
  (map-get? user-panels {owner: owner, panel-id: panel-id}))

(define-read-only (get-panel-model (model (string-ascii 32)))
  (map-get? panel-models model))

(define-read-only (get-payment-info (user principal) (plan-id uint))
  (map-get? payment-plans {user: user, plan-id: plan-id}))

(define-read-only (get-energy-balance (user principal))
  (match (map-get? users user)
    user-data (some (get energy-balance user-data))
    none))

(define-read-only (get-credit-score (user principal))
  (calculate-credit-score user))

(define-read-only (get-energy-transaction (transaction-id uint))
  (map-get? energy-transactions transaction-id))

(define-read-only (get-admin (user principal))
  (is-admin user))

(define-read-only (get-system-stats)
  {
    total-users: (var-get total-users),
    total-energy-generated: (var-get total-energy-generated),
    total-energy-consumed: (var-get total-energy-consumed),
    next-panel-id: (var-get next-panel-id),
    next-plan-id: (var-get next-plan-id),
    next-transaction-id: (var-get next-transaction-id)
  })

;; =============================================================================
;; INITIALIZATION
;; =============================================================================

;; Initialize contract owner as admin
(map-set admins CONTRACT-OWNER true)

;; Set initial system configuration
(map-set system-config "base-interest-rate" {value: BASE-INTEREST-RATE})
(map-set system-config "max-credit-score" {value: MAX-CREDIT-SCORE})
(map-set system-config "min-credit-score" {value: MIN-CREDIT-SCORE})

;; Add initial solar panel models
(map-set panel-models "SOLAR-100W" {
  price: u1000000, ;; 1 STX in microSTX
  capacity: u100,
  warranty-blocks: u525600, ;; ~1 year
  available-count: u50,
  description: "100W Basic Solar Panel - Perfect for small homes"
})

(map-set panel-models "SOLAR-300W" {
  price: u2500000, ;; 2.5 STX in microSTX
  capacity: u300,
  warranty-blocks: u1051200, ;; ~2 years
  available-count: u30,
  description: "300W Standard Solar Panel - Ideal for medium households"
})

(map-set panel-models "SOLAR-500W" {
  price: u4000000, ;; 4 STX in microSTX
  capacity: u500,
  warranty-blocks: u1576800, ;; ~3 years
  available-count: u20,
  description: "500W Premium Solar Panel - High efficiency for large homes"
})

