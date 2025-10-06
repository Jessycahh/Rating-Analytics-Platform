# Product Review Platform Contract

A decentralized smart contract for managing product listings and customer reviews on the Stacks blockchain. This platform provides immutable storage, real-time rating aggregation, and community-driven content moderation.

## Overview

The Product Review Platform enables users to create product listings, submit reviews with ratings, and browse paginated review content. All data is stored on-chain, ensuring transparency and immutability of reviews and ratings.

## Features

- **Product Management**: Create and update product listings with name and description
- **Review System**: Submit, update, and delete reviews with 1-5 star ratings
- **Rating Aggregation**: Automatic calculation of average ratings and review counts
- **Pagination**: Efficient browsing of reviews with 20 reviews per page
- **Access Control**: Owner-based permissions for administrative functions
- **Verified Purchases**: Track whether reviews come from verified purchasers

## Contract Constants

### Error Codes
- `ERR-UNAUTHORIZED-ACCESS (u1)`: Caller lacks required permissions
- `ERR-PRODUCT-NOT-FOUND (u2)`: Product does not exist
- `ERR-INSUFFICIENT-PERMISSIONS (u3)`: User cannot perform this action
- `ERR-INVALID-RATING-SCORE (u4)`: Rating outside valid range (1-5)
- `ERR-REVIEW-NOT-FOUND (u5)`: Review does not exist
- `ERR-PRODUCT-ALREADY-EXISTS (u6)`: Product ID already registered
- `ERR-PRODUCT-INACTIVE (u7)`: Product is marked inactive
- `ERR-OPERATION-FAILED (u8)`: Operation could not be completed
- `ERR-INVALID-PAGE-NUMBER (u9)`: Page number out of range
- `ERR-INVALID-INPUT-DATA (u10)`: Invalid input parameters
- `ERR-PRODUCT-NAME-TOO-LONG (u11)`: Product name exceeds limit
- `ERR-DESCRIPTION-TOO-LONG (u12)`: Description exceeds limit
- `ERR-INVALID-PRODUCT-ID (u13)`: Product ID is invalid
- `ERR-INVALID-REVIEW-ID (u14)`: Review ID is invalid

### Platform Limits
- Rating range: 1-5 stars
- Reviews per page: 20
- Maximum product name length: 50 characters
- Maximum description length: 500 characters

## Data Structures

### Products
```clarity
{
  name: (string-ascii 50),
  description: (string-ascii 500),
  creator: principal,
  created-at-block: uint,
  is-active: bool
}
```

### Reviews
```clarity
{
  product-id: uint,
  author: principal,
  rating: uint,
  content: (string-ascii 500),
  created-at-block: uint,
  verified-purchase: bool
}
```

### Product Metrics
```clarity
{
  total-reviews: uint,
  cumulative-rating: uint
}
```

## Public Functions

### create-product
Creates a new product listing in the catalog.

**Parameters:**
- `name` (string-ascii 50): Product name
- `description` (string-ascii 500): Product description

**Returns:** `(response bool uint)`

**Access:** Contract owner only

**Example:**
```clarity
(contract-call? .product-review create-product "Wireless Headphones" "High-quality Bluetooth headphones with noise cancellation")
```

### update-product
Updates an existing product's information and active status.

**Parameters:**
- `pid` (uint): Product ID
- `name` (string-ascii 50): Updated product name
- `description` (string-ascii 500): Updated description
- `active` (bool): Active status

**Returns:** `(response bool uint)`

**Access:** Contract owner or product creator

### create-review
Submits a new review for a product.

**Parameters:**
- `pid` (uint): Product ID
- `rating` (uint): Rating from 1-5
- `content` (string-ascii 500): Review content
- `verified` (bool): Verified purchase status

**Returns:** `(response uint uint)` - Returns the new review ID

**Access:** Any user

**Example:**
```clarity
(contract-call? .product-review create-review u1 u5 "Excellent product, highly recommended!" true)
```

### update-review
Updates an existing review's rating and content.

**Parameters:**
- `rid` (uint): Review ID
- `rating` (uint): Updated rating
- `content` (string-ascii 500): Updated content

**Returns:** `(response bool uint)`

**Access:** Review author only

### delete-review
Removes a review from the platform.

**Parameters:**
- `rid` (uint): Review ID

**Returns:** `(response bool uint)`

**Access:** Contract owner or review author

### transfer-ownership
Transfers contract ownership to a new address.

**Parameters:**
- `new-owner` (principal): New owner's principal address

**Returns:** `(response bool uint)`

**Access:** Contract owner only

## Read-Only Functions

### get-product
Retrieves complete product information.

**Parameters:**
- `pid` (uint): Product ID

**Returns:** `(optional {...})` - Product data or none

### get-review
Retrieves complete review information.

**Parameters:**
- `rid` (uint): Review ID

**Returns:** `(optional {...})` - Review data or none

### get-product-stats
Retrieves aggregated metrics for a product.

**Parameters:**
- `pid` (uint): Product ID

**Returns:** `{ total-reviews: uint, cumulative-rating: uint }`

### get-average-rating
Calculates the average rating for a product.

**Parameters:**
- `pid` (uint): Product ID

**Returns:** `uint` - Average rating (0 if no reviews)

### get-total-pages
Calculates the total number of review pages for a product.

**Parameters:**
- `pid` (uint): Product ID

**Returns:** `uint` - Number of pages

### get-review-page
Retrieves review IDs for a specific page.

**Parameters:**
- `pid` (uint): Product ID
- `page` (uint): Page number (0-indexed)

**Returns:** `{ review-ids: (list 20 uint) }`

### get-reviews-with-details
Retrieves detailed review data for a specific page.

**Parameters:**
- `pid` (uint): Product ID
- `page` (uint): Page number (0-indexed)

**Returns:** `(list 20 (optional {...}))` - List of review details

### is-contract-owner
Checks if the caller is the contract owner.

**Returns:** `bool`

## Usage Examples

### Creating a Product and Adding Reviews

```clarity
;; Create a product (as contract owner)
(contract-call? .product-review create-product 
  "Smart Watch" 
  "Advanced fitness tracking with heart rate monitor")

;; Add a review
(contract-call? .product-review create-review 
  u1 
  u4 
  "Great battery life and accurate tracking" 
  true)

;; Get product statistics
(contract-call? .product-review get-product-stats u1)

;; Get average rating
(contract-call? .product-review get-average-rating u1)

;; Browse reviews (first page)
(contract-call? .product-review get-reviews-with-details u1 u0)
```

## Security Considerations

- Only the contract owner can create new products
- Product creators and the contract owner can update products
- Only review authors can update their own reviews
- Review authors and the contract owner can delete reviews
- All rating calculations are performed on-chain
- Product and review IDs are sequential and immutable

## Technical Details

### Pagination Logic
Reviews are automatically organized into pages of 20 reviews each. The page number is calculated based on the review count, and reviews are appended to the appropriate page during creation.

### Rating Aggregation
Product ratings are aggregated in real-time. The contract maintains a cumulative rating sum and total review count, allowing for efficient average rating calculations without iterating through all reviews.

### Data Immutability
While review content can be updated by authors, the creation timestamps and authorship information remain immutable once set.