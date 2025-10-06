;; Product Review Platform Smart Contract
;; A decentralized platform for managing product listings and customer reviews with
;; immutable storage, real-time rating aggregation, and community-driven content moderation

;; Error codes for request validation and authorization
(define-constant ERR-UNAUTHORIZED-ACCESS u1)
(define-constant ERR-PRODUCT-NOT-FOUND u2)
(define-constant ERR-INSUFFICIENT-PERMISSIONS u3)
(define-constant ERR-INVALID-RATING-SCORE u4)
(define-constant ERR-REVIEW-NOT-FOUND u5)
(define-constant ERR-PRODUCT-ALREADY-EXISTS u6)
(define-constant ERR-PRODUCT-INACTIVE u7)
(define-constant ERR-OPERATION-FAILED u8)
(define-constant ERR-INVALID-PAGE-NUMBER u9)
(define-constant ERR-INVALID-INPUT-DATA u10)
(define-constant ERR-PRODUCT-NAME-TOO-LONG u11)
(define-constant ERR-DESCRIPTION-TOO-LONG u12)
(define-constant ERR-INVALID-PRODUCT-ID u13)
(define-constant ERR-INVALID-REVIEW-ID u14)

;; Business rules and platform constraints
(define-constant min-rating-value u1)
(define-constant max-rating-value u5)
(define-constant reviews-per-page u20)
(define-constant max-product-name-length u50)
(define-constant max-description-length u500)

;; Platform state tracking
(define-data-var contract-owner principal tx-sender)
(define-data-var product-id-nonce uint u1)
(define-data-var review-id-nonce uint u1)

;; Product catalog storage
(define-map products
  { product-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 500),
    creator: principal,
    created-at-block: uint,
    is-active: bool
  }
)

;; Review content and metadata storage
(define-map reviews
  { review-id: uint }
  {
    product-id: uint,
    author: principal,
    rating: uint,
    content: (string-ascii 500),
    created-at-block: uint,
    verified-purchase: bool
  }
)

;; Product-review relationship tracking
(define-map product-review-links
  { product-id: uint, review-id: uint }
  { is-active: bool }
)

;; Aggregated rating statistics per product
(define-map product-metrics
  { product-id: uint }
  { 
    total-reviews: uint, 
    cumulative-rating: uint 
  }
)

;; Paginated review lists for efficient browsing
(define-map review-pages
  { product-id: uint, page-number: uint }
  { review-ids: (list 20 uint) }
)

;; Validates whether a product exists in the registry
(define-private (product-exists (pid uint))
  (is-some (map-get? products { product-id: pid }))
)

;; Validates whether a review exists in storage
(define-private (review-exists (rid uint))
  (is-some (map-get? reviews { review-id: rid }))
)

;; Checks if rating falls within acceptable range
(define-private (valid-rating (rating uint))
  (and (>= rating min-rating-value) (<= rating max-rating-value))
)

;; Comprehensive product ID validation
(define-private (valid-product-id (pid uint))
  (and 
    (>= pid u1)
    (< pid (var-get product-id-nonce))
    (product-exists pid)
  )
)

;; Comprehensive review ID validation
(define-private (valid-review-id (rid uint))
  (and 
    (>= rid u1) 
    (< rid (var-get review-id-nonce))
    (review-exists rid)
  )
)

;; Validates product name length requirements
(define-private (valid-product-name (name (string-ascii 50)))
  (and 
    (> (len name) u0)
    (<= (len name) max-product-name-length)
  )
)

;; Validates description length requirements
(define-private (valid-description (desc (string-ascii 500)))
  (<= (len desc) max-description-length)
)

;; Links a review to a product and updates aggregated metrics
(define-private (link-review-to-product (pid uint) (rid uint) (rating uint))
  (begin
    (asserts! (valid-product-id pid) false)
    (asserts! (valid-review-id rid) false)
    (asserts! (valid-rating rating) false)
    
    ;; Create the relationship link
    (map-insert product-review-links 
      { product-id: pid, review-id: rid }
      { is-active: true }
    )
    
    ;; Update or initialize product metrics
    (match (map-get? product-metrics { product-id: pid })
      current-metrics 
        (map-set product-metrics 
          { product-id: pid }
          { 
            total-reviews: (+ (get total-reviews current-metrics) u1),
            cumulative-rating: (+ (get cumulative-rating current-metrics) rating)
          })
      (map-insert product-metrics 
        { product-id: pid }
        { total-reviews: u1, cumulative-rating: rating })
    )
    
    ;; Add review to appropriate page
    (let 
      (
        (updated-metrics (unwrap-panic (map-get? product-metrics { product-id: pid })))
        (review-count (get total-reviews updated-metrics))
        (page-index (/ (- review-count u1) reviews-per-page))
        (position-on-page (mod (- review-count u1) reviews-per-page))
      )
      (match (map-get? review-pages { product-id: pid, page-number: page-index })
        current-page 
          (if (< (len (get review-ids current-page)) reviews-per-page)
            (map-set review-pages
              { product-id: pid, page-number: page-index }
              { review-ids: (unwrap-panic 
                  (as-max-len? 
                    (append (get review-ids current-page) rid) 
                    u20)) })
            (map-insert review-pages
              { product-id: pid, page-number: (+ u1 page-index) }
              { review-ids: (list rid) }))
        (map-insert review-pages
          { product-id: pid, page-number: page-index }
          { review-ids: (list rid) })
      )
    )
    
    true
  )
)

;; Verifies active link between product and review
(define-private (review-linked-to-product (pid uint) (rid uint))
  (default-to 
    false
    (get is-active (map-get? product-review-links { product-id: pid, review-id: rid }))
  )
)

;; Updates metrics after review removal
(define-private (decrement-product-metrics (pid uint) (rating uint))
  (begin
    (asserts! (valid-product-id pid) false)
    (asserts! (valid-rating rating) false)
    
    (match (map-get? product-metrics { product-id: pid })
      current-metrics 
        (let 
          (
            (new-total (if (> (get total-reviews current-metrics) u0) 
                         (- (get total-reviews current-metrics) u1) 
                         u0))
            (new-cumulative (if (>= (get cumulative-rating current-metrics) rating)
                              (- (get cumulative-rating current-metrics) rating)
                              u0))
          )
          (map-set product-metrics 
            { product-id: pid }
            { total-reviews: new-total, cumulative-rating: new-cumulative })
          true
        )
      false
    )
  )
)

;; Retrieves complete product information
(define-read-only (get-product (pid uint))
  (if (valid-product-id pid)
    (map-get? products { product-id: pid })
    none
  )
)

;; Retrieves complete review information
(define-read-only (get-review (rid uint))
  (if (valid-review-id rid)
    (map-get? reviews { review-id: rid })
    none
  )
)

;; Checks if caller is the contract owner
(define-read-only (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Retrieves aggregated metrics for a product
(define-read-only (get-product-stats (pid uint))
  (if (valid-product-id pid)
    (default-to 
      { total-reviews: u0, cumulative-rating: u0 } 
      (map-get? product-metrics { product-id: pid }))
    { total-reviews: u0, cumulative-rating: u0 }
  )
)

;; Calculates average rating for a product
(define-read-only (get-average-rating (pid uint))
  (let 
    (
      (stats (get-product-stats pid))
      (total (get total-reviews stats))
      (cumulative (get cumulative-rating stats))
    )
    (if (> total u0)
      (/ cumulative total)
      u0)
  )
)

;; Calculates total number of pages for product reviews
(define-read-only (get-total-pages (pid uint))
  (let 
    (
      (stats (get-product-stats pid))
      (total (get total-reviews stats))
    )
    (+ (/ total reviews-per-page) 
       (if (> (mod total reviews-per-page) u0) u1 u0))
  )
)

;; Retrieves review IDs for a specific page
(define-read-only (get-review-page (pid uint) (page uint))
  (if (not (valid-product-id pid))
    { review-ids: (list) }
    (let 
      (
        (total-pages (get-total-pages pid))
      )
      (if (or (>= page total-pages) (is-eq total-pages u0))
        { review-ids: (list) }
        (default-to 
          { review-ids: (list) } 
          (map-get? review-pages { product-id: pid, page-number: page }))
      )
    )
  )
)

;; Retrieves detailed review data for a specific page
(define-read-only (get-reviews-with-details (pid uint) (page uint))
  (if (not (valid-product-id pid))
    (list)
    (let 
      (
        (page-data (get-review-page pid page))
        (review-ids (get review-ids page-data))
        (review-details (map get-review review-ids))
      )
      review-details
    )
  )
)

;; Creates a new product listing in the catalog
(define-public (create-product (name (string-ascii 50)) (description (string-ascii 500)))
  (let
    (
      (new-pid (var-get product-id-nonce))
    )
    (asserts! (valid-product-name name) (err ERR-PRODUCT-NAME-TOO-LONG))
    (asserts! (valid-description description) (err ERR-DESCRIPTION-TOO-LONG))
    (asserts! (is-eq tx-sender (var-get contract-owner)) (err ERR-UNAUTHORIZED-ACCESS))
    
    (var-set product-id-nonce (+ new-pid u1))
    
    (ok (map-insert products 
      { product-id: new-pid }
      {
        name: name,
        description: description,
        creator: tx-sender,
        created-at-block: block-height,
        is-active: true
      }
    ))
  )
)

;; Updates existing product information
(define-public (update-product (pid uint) 
                               (name (string-ascii 50)) 
                               (description (string-ascii 500)) 
                               (active bool))
  (begin
    (asserts! (valid-product-id pid) (err ERR-INVALID-PRODUCT-ID))
    (asserts! (valid-product-name name) (err ERR-PRODUCT-NAME-TOO-LONG))
    (asserts! (valid-description description) (err ERR-DESCRIPTION-TOO-LONG))
    
    (let
      (
        (current-product (map-get? products { product-id: pid }))
      )
      (asserts! (is-some current-product) (err ERR-PRODUCT-NOT-FOUND))
      
      (asserts! (or 
        (is-eq tx-sender (var-get contract-owner))
        (is-eq tx-sender (get creator (unwrap-panic current-product)))
      ) (err ERR-INSUFFICIENT-PERMISSIONS))
      
      (ok (map-set products
        { product-id: pid }
        {
          name: name,
          description: description,
          creator: (get creator (unwrap-panic current-product)),
          created-at-block: (get created-at-block (unwrap-panic current-product)),
          is-active: active
        }
      ))
    )
  )
)

;; Submits a new review for a product
(define-public (create-review (pid uint) 
                              (rating uint) 
                              (content (string-ascii 500)) 
                              (verified bool))
  (begin
    (asserts! (valid-product-id pid) (err ERR-INVALID-PRODUCT-ID))
    (asserts! (valid-rating rating) (err ERR-INVALID-RATING-SCORE))
    (asserts! (valid-description content) (err ERR-DESCRIPTION-TOO-LONG))
    
    (let
      (
        (new-rid (var-get review-id-nonce))
        (target-product (map-get? products { product-id: pid }))
      )
      (asserts! (is-some target-product) (err ERR-PRODUCT-NOT-FOUND))
      (asserts! (get is-active (unwrap-panic target-product)) (err ERR-PRODUCT-INACTIVE))
      
      (var-set review-id-nonce (+ new-rid u1))
      
      (begin
        (map-insert reviews
          { review-id: new-rid }
          {
            product-id: pid,
            author: tx-sender,
            rating: rating,
            content: content,
            created-at-block: block-height,
            verified-purchase: verified
          }
        )
        
        (asserts! (link-review-to-product pid new-rid rating) (err ERR-OPERATION-FAILED))
        
        (ok new-rid)
      )
    )
  )
)

;; Updates an existing review's rating and content
(define-public (update-review (rid uint) 
                              (rating uint) 
                              (content (string-ascii 500)))
  (begin
    (asserts! (valid-review-id rid) (err ERR-INVALID-REVIEW-ID))
    (asserts! (valid-rating rating) (err ERR-INVALID-RATING-SCORE))
    (asserts! (valid-description content) (err ERR-DESCRIPTION-TOO-LONG))
    
    (let
      (
        (current-review (map-get? reviews { review-id: rid }))
      )
      (asserts! (is-some current-review) (err ERR-REVIEW-NOT-FOUND))
      (asserts! (is-eq tx-sender (get author (unwrap-panic current-review))) (err ERR-INSUFFICIENT-PERMISSIONS))
      
      (let 
        (
          (review-data (unwrap-panic current-review))
          (old-rating (get rating review-data))
          (pid (get product-id review-data))
          (current-stats (unwrap-panic (map-get? product-metrics { product-id: pid })))
          (old-cumulative (get cumulative-rating current-stats))
          (new-cumulative (+ (- old-cumulative old-rating) rating))
        )
        (map-set product-metrics 
          { product-id: pid }
          { total-reviews: (get total-reviews current-stats), cumulative-rating: new-cumulative }
        )
        
        (ok (map-set reviews
          { review-id: rid }
          {
            product-id: pid,
            author: tx-sender,
            rating: rating,
            content: content,
            created-at-block: (get created-at-block review-data),
            verified-purchase: (get verified-purchase review-data)
          }
        ))
      )
    )
  )
)

;; Removes a review from the platform
(define-public (delete-review (rid uint))
  (begin
    (asserts! (valid-review-id rid) (err ERR-INVALID-REVIEW-ID))
    
    (let
      (
        (target-review (map-get? reviews { review-id: rid }))
      )
      (asserts! (is-some target-review) (err ERR-REVIEW-NOT-FOUND))
      
      (asserts! (or 
        (is-eq tx-sender (var-get contract-owner))
        (is-eq tx-sender (get author (unwrap-panic target-review)))
      ) (err ERR-INSUFFICIENT-PERMISSIONS))
      
      (let
        (
          (review-data (unwrap-panic target-review))
          (pid (get product-id review-data))
          (rating (get rating review-data))
        )
        (asserts! (decrement-product-metrics pid rating) (err ERR-OPERATION-FAILED))
        
        (begin
          (map-delete reviews { review-id: rid })
          (map-delete product-review-links { 
            product-id: pid, 
            review-id: rid 
          })
          (ok true)
        )
      )
    )
  )
)

;; Transfers contract ownership to a new address
(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (not (is-eq new-owner 'SP000000000000000000002Q6VF78)) (err ERR-INVALID-INPUT-DATA))
    
    (var-set contract-owner new-owner)
    (ok true)
  )
)