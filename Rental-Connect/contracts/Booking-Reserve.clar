;; Decentralized Property Rental Marketplace Smart Contract
;; A blockchain-based platform that facilitates trustless short-term property rentals
;; with automated escrow payments, calendar management, and decentralized reputation tracking

;; Contract owner who has administrative privileges
(define-constant contract-administrator tx-sender)

;; Authorization and validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-PROPERTY-NOT-FOUND (err u101))
(define-constant ERR-BOOKING-NOT-FOUND (err u102))
(define-constant ERR-INVALID-DATE-RANGE (err u103))
(define-constant ERR-DATES-UNAVAILABLE (err u104))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u105))
(define-constant ERR-INVALID-BOOKING-STATE (err u106))
(define-constant ERR-REVIEW-EXISTS (err u107))
(define-constant ERR-INVALID-RATING (err u108))
(define-constant ERR-PROPERTY-EXISTS (err u109))
(define-constant ERR-DEADLINE-PASSED (err u110))
(define-constant ERR-INVALID-INPUT (err u111))
(define-constant ERR-EMPTY-STRING (err u112))
(define-constant ERR-INVALID-PRICE (err u400))
(define-constant ERR-INVALID-CAPACITY (err u401))
(define-constant ERR-INVALID-STATUS (err u402))
(define-constant ERR-INVALID-FEE (err u403))

;; Auto-incrementing identifiers for tracking entities
(define-data-var next-property-identifier uint u0)
(define-data-var next-booking-identifier uint u0)
(define-data-var platform-commission-basis-points uint u250)

;; Property listing states
(define-constant property-status-active u1)
(define-constant property-status-inactive u2)

;; Reservation states throughout the booking lifecycle
(define-constant reservation-status-pending u1)
(define-constant reservation-status-confirmed u2)
(define-constant reservation-status-completed u3)
(define-constant reservation-status-cancelled u4)

;; Storage for property listing information
(define-map property-listings
  { property-identifier: uint }
  {
    property-owner: principal,
    listing-title: (string-ascii 100),
    listing-description: (string-ascii 500),
    property-location: (string-ascii 100),
    nightly-rate: uint,
    maximum-occupancy: uint,
    listing-status: uint,
    completed-reservations: uint,
    cumulative-rating: uint,
    total-reviews: uint
  }
)

;; Storage for reservation records
(define-map reservation-records
  { reservation-identifier: uint }
  {
    associated-property: uint,
    renting-guest: principal,
    arrival-date: uint,
    departure-date: uint,
    total-nights: uint,
    payment-amount: uint,
    reservation-status: uint,
    booking-timestamp: uint
  }
)

;; Tracks which dates are available or blocked for each property
(define-map property-date-availability
  { property-identifier: uint, calendar-date: uint }
  { date-is-available: bool }
)

;; Guest feedback and ratings for completed stays
(define-map guest-reviews
  { property-identifier: uint, review-author: principal }
  {
    associated-reservation: uint,
    star-rating: uint,
    review-text: (string-ascii 500),
    review-timestamp: uint
  }
)

;; User activity and reputation tracking
(define-map platform-user-profiles
  { user-address: principal }
  {
    owned-properties-count: uint,
    completed-bookings-count: uint,
    user-reputation-score: uint,
    account-verified: bool
  }
)

;; Validates that a string contains at least one character
(define-private (string-has-content (text-input (string-ascii 500)))
  (> (len text-input) u0)
)

;; Confirms property identifier exists in the system
(define-private (property-exists (property-identifier uint))
  (and (> property-identifier u0) (<= property-identifier (var-get next-property-identifier)))
)

;; Confirms booking identifier exists in the system
(define-private (reservation-exists (reservation-identifier uint))
  (and (> reservation-identifier u0) (<= reservation-identifier (var-get next-booking-identifier)))
)

;; Validates timestamp is within acceptable range
(define-private (timestamp-is-valid (unix-timestamp uint))
  (and (> unix-timestamp u0) (< unix-timestamp u4294967295))
)

;; Validates principal address is not the burn address
(define-private (principal-is-valid (user-address principal))
  (not (is-eq user-address 'SP000000000000000000002Q6VF78))
)

;; Creates a new property listing available for booking
(define-public (create-property-listing 
  (listing-title (string-ascii 100))
  (listing-description (string-ascii 500))
  (property-location (string-ascii 100))
  (nightly-rate uint)
  (maximum-occupancy uint))
  (let
    (
      (new-property-identifier (+ (var-get next-property-identifier) u1))
    )
    ;; Validate all input parameters before creating listing
    (asserts! (string-has-content listing-title) ERR-EMPTY-STRING)
    (asserts! (string-has-content listing-description) ERR-EMPTY-STRING)
    (asserts! (string-has-content property-location) ERR-EMPTY-STRING)
    (asserts! (> nightly-rate u0) ERR-INVALID-PRICE)
    (asserts! (and (> maximum-occupancy u0) (<= maximum-occupancy u100)) ERR-INVALID-CAPACITY)
    (asserts! (is-none (map-get? property-listings { property-identifier: new-property-identifier })) ERR-PROPERTY-EXISTS)
    
    ;; Store the new property listing
    (map-set property-listings
      { property-identifier: new-property-identifier }
      {
        property-owner: tx-sender,
        listing-title: listing-title,
        listing-description: listing-description,
        property-location: property-location,
        nightly-rate: nightly-rate,
        maximum-occupancy: maximum-occupancy,
        listing-status: property-status-active,
        completed-reservations: u0,
        cumulative-rating: u0,
        total-reviews: u0
      }
    )
    
    ;; Update the host's profile with new property count
    (map-set platform-user-profiles
      { user-address: tx-sender }
      (merge
        (default-to 
          { owned-properties-count: u0, completed-bookings-count: u0, user-reputation-score: u0, account-verified: false }
          (map-get? platform-user-profiles { user-address: tx-sender })
        )
        { owned-properties-count: (+ (get owned-properties-count (default-to { owned-properties-count: u0, completed-bookings-count: u0, user-reputation-score: u0, account-verified: false } (map-get? platform-user-profiles { user-address: tx-sender }))) u1) }
      )
    )
    
    ;; Increment the global property counter
    (var-set next-property-identifier new-property-identifier)
    (ok new-property-identifier)
  )
)

;; Toggles property availability between active and inactive states
(define-public (modify-listing-status (property-identifier uint) (updated-status uint))
  (let
    (
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
    )
    ;; Verify caller is property owner and status is valid
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (or (is-eq updated-status property-status-active) (is-eq updated-status property-status-inactive)) ERR-INVALID-STATUS)
    (asserts! (is-eq tx-sender (get property-owner listing-data)) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Apply status change
    (map-set property-listings
      { property-identifier: property-identifier }
      (merge listing-data { listing-status: updated-status })
    )
    (ok true)
  )
)

;; Updates the nightly rental rate for a property
(define-public (adjust-nightly-rate (property-identifier uint) (updated-rate uint))
  (let
    (
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
    )
    ;; Verify caller is property owner and new rate is valid
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (> updated-rate u0) ERR-INVALID-PRICE)
    (asserts! (is-eq tx-sender (get property-owner listing-data)) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Update pricing
    (map-set property-listings
      { property-identifier: property-identifier }
      (merge listing-data { nightly-rate: updated-rate })
    )
    (ok true)
  )
)

;; Initiates a new booking with payment held in escrow
(define-public (initiate-reservation (property-identifier uint) (arrival-date uint) (departure-date uint))
  (let
    (
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
      (new-reservation-identifier (+ (var-get next-booking-identifier) u1))
      (duration-nights (- departure-date arrival-date))
      (accommodation-cost (* (get nightly-rate listing-data) duration-nights))
      (service-fee (/ (* accommodation-cost (var-get platform-commission-basis-points)) u10000))
      (grand-total (+ accommodation-cost service-fee))
    )
    ;; Validate reservation parameters and property availability
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (timestamp-is-valid arrival-date) ERR-INVALID-DATE-RANGE)
    (asserts! (timestamp-is-valid departure-date) ERR-INVALID-DATE-RANGE)
    (asserts! (is-eq (get listing-status listing-data) property-status-active) ERR-DATES-UNAVAILABLE)
    (asserts! (< arrival-date departure-date) ERR-INVALID-DATE-RANGE)
    (asserts! (> duration-nights u0) ERR-INVALID-DATE-RANGE)
    (asserts! (<= duration-nights u365) ERR-INVALID-DATE-RANGE)
    (asserts! (>= stx-liquid-supply grand-total) ERR-INSUFFICIENT-PAYMENT)
    
    ;; Verify requested dates are available
    (asserts! (check-date-availability property-identifier arrival-date) ERR-DATES-UNAVAILABLE)
    (asserts! (check-date-availability property-identifier (+ arrival-date u1)) ERR-DATES-UNAVAILABLE)
    (asserts! (check-date-availability property-identifier (+ arrival-date u2)) ERR-DATES-UNAVAILABLE)
    
    ;; Transfer guest payment to contract escrow
    (try! (stx-transfer? grand-total tx-sender (as-contract tx-sender)))
    
    ;; Record the reservation
    (map-set reservation-records
      { reservation-identifier: new-reservation-identifier }
      {
        associated-property: property-identifier,
        renting-guest: tx-sender,
        arrival-date: arrival-date,
        departure-date: departure-date,
        total-nights: duration-nights,
        payment-amount: grand-total,
        reservation-status: reservation-status-confirmed,
        booking-timestamp: block-height
      }
    )
    
    ;; Mark dates as unavailable
    (update-date-status property-identifier arrival-date false)
    (update-date-status property-identifier (+ arrival-date u1) false)
    (update-date-status property-identifier (+ arrival-date u2) false)
    
    ;; Increment global booking counter
    (var-set next-booking-identifier new-reservation-identifier)
    
    ;; Update property booking statistics
    (map-set property-listings
      { property-identifier: property-identifier }
      (merge listing-data { completed-reservations: (+ (get completed-reservations listing-data) u1) })
    )
    
    ;; Update guest booking history
    (map-set platform-user-profiles
      { user-address: tx-sender }
      (merge
        (default-to 
          { owned-properties-count: u0, completed-bookings-count: u0, user-reputation-score: u0, account-verified: false }
          (map-get? platform-user-profiles { user-address: tx-sender })
        )
        { completed-bookings-count: (+ (get completed-bookings-count (default-to { owned-properties-count: u0, completed-bookings-count: u0, user-reputation-score: u0, account-verified: false } (map-get? platform-user-profiles { user-address: tx-sender }))) u1) }
      )
    )
    
    (ok new-reservation-identifier)
  )
)

;; Finalizes booking and releases payment to property owner
(define-public (finalize-reservation (reservation-identifier uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
      (listing-data (unwrap! (map-get? property-listings { property-identifier: (get associated-property reservation-data) }) ERR-PROPERTY-NOT-FOUND))
      (owner-payout (- (get payment-amount reservation-data) (/ (* (get payment-amount reservation-data) (var-get platform-commission-basis-points)) u10000)))
    )
    ;; Ensure checkout date has passed and booking is confirmed
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (>= block-height (get departure-date reservation-data)) ERR-DEADLINE-PASSED)
    (asserts! (is-eq (get reservation-status reservation-data) reservation-status-confirmed) ERR-INVALID-BOOKING-STATE)
    
    ;; Transfer funds to property owner
    (try! (as-contract (stx-transfer? owner-payout tx-sender (get property-owner listing-data))))
    
    ;; Mark reservation as completed
    (map-set reservation-records
      { reservation-identifier: reservation-identifier }
      (merge reservation-data { reservation-status: reservation-status-completed })
    )
    
    (ok true)
  )
)

;; Cancels reservation with 90% refund to guest
(define-public (terminate-reservation (reservation-identifier uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
      (refund-total (/ (* (get payment-amount reservation-data) u90) u100))
    )
    ;; Verify guest authorization and cancellation eligibility
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender (get renting-guest reservation-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get reservation-status reservation-data) reservation-status-confirmed) ERR-INVALID-BOOKING-STATE)
    (asserts! (> (get arrival-date reservation-data) block-height) ERR-DEADLINE-PASSED)
    
    ;; Process refund to guest
    (try! (as-contract (stx-transfer? refund-total tx-sender (get renting-guest reservation-data))))
    
    ;; Free up the previously blocked dates
    (update-date-status (get associated-property reservation-data) (get arrival-date reservation-data) true)
    (update-date-status (get associated-property reservation-data) (+ (get arrival-date reservation-data) u1) true)
    (update-date-status (get associated-property reservation-data) (+ (get arrival-date reservation-data) u2) true)
    
    ;; Update reservation state
    (map-set reservation-records
      { reservation-identifier: reservation-identifier }
      (merge reservation-data { reservation-status: reservation-status-cancelled })
    )
    
    (ok true)
  )
)

;; Allows guests to leave ratings and feedback after checkout
(define-public (publish-guest-review (property-identifier uint) (reservation-identifier uint) (star-rating uint) (review-text (string-ascii 500)))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
    )
    ;; Validate review eligibility and authenticity
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (and (>= star-rating u1) (<= star-rating u5)) ERR-INVALID-RATING)
    (asserts! (string-has-content review-text) ERR-EMPTY-STRING)
    (asserts! (is-eq tx-sender (get renting-guest reservation-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get associated-property reservation-data) property-identifier) ERR-BOOKING-NOT-FOUND)
    (asserts! (is-eq (get reservation-status reservation-data) reservation-status-completed) ERR-INVALID-BOOKING-STATE)
    (asserts! (is-none (map-get? guest-reviews { property-identifier: property-identifier, review-author: tx-sender })) ERR-REVIEW-EXISTS)
    
    ;; Save review to blockchain
    (map-set guest-reviews
      { property-identifier: property-identifier, review-author: tx-sender }
      {
        associated-reservation: reservation-identifier,
        star-rating: star-rating,
        review-text: review-text,
        review-timestamp: block-height
      }
    )
    
    ;; Recalculate property average rating
    (let
      (
        (existing-review-count (get total-reviews listing-data))
        (previous-rating-sum (get cumulative-rating listing-data))
        (updated-review-count (+ existing-review-count u1))
        (recalculated-average (/ (+ (* previous-rating-sum existing-review-count) star-rating) updated-review-count))
      )
      (map-set property-listings
        { property-identifier: property-identifier }
        (merge listing-data { 
          cumulative-rating: recalculated-average,
          total-reviews: updated-review-count
        })
      )
    )
    
    (ok true)
  )
)

;; Retrieves availability status for a specific date
(define-private (check-date-availability (property-identifier uint) (calendar-date uint))
  (default-to true (get date-is-available (map-get? property-date-availability { property-identifier: property-identifier, calendar-date: calendar-date })))
)

;; Modifies availability status for a specific date
(define-private (update-date-status (property-identifier uint) (calendar-date uint) (is-available bool))
  (map-set property-date-availability
    { property-identifier: property-identifier, calendar-date: calendar-date }
    { date-is-available: is-available }
  )
)

;; Marks multiple dates as unavailable for a confirmed booking
(define-public (reserve-multiple-dates (property-identifier uint) (reservation-identifier uint) (first-date uint) (second-date uint) (third-date uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
    )
    ;; Verify guest owns this reservation
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (timestamp-is-valid first-date) ERR-INVALID-DATE-RANGE)
    (asserts! (timestamp-is-valid second-date) ERR-INVALID-DATE-RANGE)
    (asserts! (timestamp-is-valid third-date) ERR-INVALID-DATE-RANGE)
    (asserts! (is-eq tx-sender (get renting-guest reservation-data)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get reservation-status reservation-data) reservation-status-confirmed) ERR-INVALID-BOOKING-STATE)
    
    ;; Mark dates as occupied
    (update-date-status property-identifier first-date false)
    (update-date-status property-identifier second-date false)
    (update-date-status property-identifier third-date false)
    (ok true)
  )
)

;; Frees up previously blocked dates
(define-public (release-multiple-dates (property-identifier uint) (reservation-identifier uint) (first-date uint) (second-date uint) (third-date uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
      (listing-data (unwrap! (map-get? property-listings { property-identifier: property-identifier }) ERR-PROPERTY-NOT-FOUND))
    )
    ;; Allow guest, host, or admin to release dates
    (asserts! (property-exists property-identifier) ERR-INVALID-INPUT)
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (timestamp-is-valid first-date) ERR-INVALID-DATE-RANGE)
    (asserts! (timestamp-is-valid second-date) ERR-INVALID-DATE-RANGE)
    (asserts! (timestamp-is-valid third-date) ERR-INVALID-DATE-RANGE)
    (asserts! (or (is-eq tx-sender (get renting-guest reservation-data)) (is-eq tx-sender (get property-owner listing-data)) (is-eq tx-sender contract-administrator)) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Mark dates as available again
    (update-date-status property-identifier first-date true)
    (update-date-status property-identifier second-date true)
    (update-date-status property-identifier third-date true)
    (ok true)
  )
)

;; Retrieves complete property listing information
(define-read-only (fetch-property-details (property-identifier uint))
  (if (property-exists property-identifier)
    (map-get? property-listings { property-identifier: property-identifier })
    none
  )
)

;; Retrieves complete booking information
(define-read-only (fetch-reservation-details (reservation-identifier uint))
  (if (reservation-exists reservation-identifier)
    (map-get? reservation-records { reservation-identifier: reservation-identifier })
    none
  )
)

;; Retrieves user activity and reputation data
(define-read-only (fetch-user-profile (user-address principal))
  (map-get? platform-user-profiles { user-address: user-address })
)

;; Retrieves guest review for a property
(define-read-only (fetch-property-review (property-identifier uint) (review-author principal))
  (if (property-exists property-identifier)
    (map-get? guest-reviews { property-identifier: property-identifier, review-author: review-author })
    none
  )
)

;; Checks if a specific date is available for booking
(define-read-only (verify-date-availability (property-identifier uint) (calendar-date uint))
  (if (and (property-exists property-identifier) (timestamp-is-valid calendar-date))
    (check-date-availability property-identifier calendar-date)
    false
  )
)

;; Returns current platform commission rate
(define-read-only (fetch-commission-rate)
  (var-get platform-commission-basis-points)
)

;; Returns total number of properties listed
(define-read-only (fetch-total-listings)
  (var-get next-property-identifier)
)

;; Returns total number of bookings made
(define-read-only (fetch-total-reservations)
  (var-get next-booking-identifier)
)

;; Allows administrator to adjust platform commission
(define-public (configure-platform-commission (new-commission-bps uint))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-commission-bps u1000) ERR-INVALID-FEE)
    (var-set platform-commission-basis-points new-commission-bps)
    (ok true)
  )
)

;; Marks a user account as verified by administrator
(define-public (certify-user-account (user-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (principal-is-valid user-address) ERR-INVALID-INPUT)
    (map-set platform-user-profiles
      { user-address: user-address }
      (merge
        (default-to 
          { owned-properties-count: u0, completed-bookings-count: u0, user-reputation-score: u0, account-verified: false }
          (map-get? platform-user-profiles { user-address: user-address })
        )
        { account-verified: true }
      )
    )
    (ok true)
  )
)

;; Emergency cancellation with full refund by administrator
(define-public (force-cancel-reservation (reservation-identifier uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservation-records { reservation-identifier: reservation-identifier }) ERR-BOOKING-NOT-FOUND))
    )
    ;; Verify administrator authorization
    (asserts! (reservation-exists reservation-identifier) ERR-INVALID-INPUT)
    (asserts! (is-eq tx-sender contract-administrator) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Process full refund to guest
    (try! (as-contract (stx-transfer? (get payment-amount reservation-data) tx-sender (get renting-guest reservation-data))))
    
    ;; Release all blocked dates for the property
    (update-date-status (get associated-property reservation-data) (get arrival-date reservation-data) true)
    (update-date-status (get associated-property reservation-data) (+ (get arrival-date reservation-data) u1) true)
    (update-date-status (get associated-property reservation-data) (+ (get arrival-date reservation-data) u2) true)
    
    ;; Mark booking as cancelled
    (map-set reservation-records
      { reservation-identifier: reservation-identifier }
      (merge reservation-data { reservation-status: reservation-status-cancelled })
    )
    
    (ok true)
  )
)