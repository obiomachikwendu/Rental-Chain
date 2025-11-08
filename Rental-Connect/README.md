# Decentralized Property Rental Marketplace Smart Contract

## Overview

A blockchain-based platform built on Stacks that facilitates trustless short-term property rentals with automated escrow payments, calendar management, and decentralized reputation tracking. This smart contract eliminates the need for intermediaries while providing secure payment handling and transparent booking management.

## Features

- **Property Listing Management**: Create and manage rental property listings with detailed information
- **Automated Escrow**: Secure payment handling with funds held in contract until checkout
- **Calendar Management**: Track property availability by date to prevent double bookings
- **Reputation System**: Decentralized ratings and reviews for properties
- **User Profiles**: Track booking history and property ownership
- **Platform Fees**: Configurable commission system (default 2.5%)
- **Cancellation Policy**: Guest cancellations with 90% refund before check-in
- **Admin Controls**: Administrative functions for platform management

## Contract Constants

### Status Codes

**Property Status**
- `property-status-active`: 1
- `property-status-inactive`: 2

**Reservation Status**
- `reservation-status-pending`: 1
- `reservation-status-confirmed`: 2
- `reservation-status-completed`: 3
- `reservation-status-cancelled`: 4

### Error Codes

- `ERR-UNAUTHORIZED-ACCESS`: 100 - Caller lacks required permissions
- `ERR-PROPERTY-NOT-FOUND`: 101 - Property does not exist
- `ERR-BOOKING-NOT-FOUND`: 102 - Booking does not exist
- `ERR-INVALID-DATE-RANGE`: 103 - Invalid date range provided
- `ERR-DATES-UNAVAILABLE`: 104 - Requested dates are not available
- `ERR-INSUFFICIENT-PAYMENT`: 105 - Payment amount too low
- `ERR-INVALID-BOOKING-STATE`: 106 - Operation not allowed in current booking state
- `ERR-REVIEW-EXISTS`: 107 - Review already submitted
- `ERR-INVALID-RATING`: 108 - Rating must be between 1-5
- `ERR-PROPERTY-EXISTS`: 109 - Property ID already exists
- `ERR-DEADLINE-PASSED`: 110 - Action deadline has passed
- `ERR-INVALID-INPUT`: 111 - Invalid input parameter
- `ERR-EMPTY-STRING`: 112 - Required string is empty
- `ERR-INVALID-PRICE`: 400 - Price must be greater than zero
- `ERR-INVALID-CAPACITY`: 401 - Occupancy must be 1-100
- `ERR-INVALID-STATUS`: 402 - Invalid status value
- `ERR-INVALID-FEE`: 403 - Fee exceeds maximum allowed

## Core Functions

### Property Management

#### create-property-listing
Creates a new property listing on the platform.

**Parameters:**
- `listing-title` (string-ascii 100): Property title
- `listing-description` (string-ascii 500): Detailed description
- `property-location` (string-ascii 100): Location information
- `nightly-rate` (uint): Price per night in microSTX
- `maximum-occupancy` (uint): Maximum number of guests (1-100)

**Returns:** Property identifier

**Requirements:**
- All strings must be non-empty
- Nightly rate must be greater than 0
- Maximum occupancy between 1-100

#### modify-listing-status
Toggle property between active and inactive states.

**Parameters:**
- `property-identifier` (uint): Property ID
- `updated-status` (uint): New status (1=active, 2=inactive)

**Returns:** Boolean success

**Requirements:**
- Caller must be property owner
- Valid status value

#### adjust-nightly-rate
Update the nightly rental rate for a property.

**Parameters:**
- `property-identifier` (uint): Property ID
- `updated-rate` (uint): New nightly rate in microSTX

**Returns:** Boolean success

**Requirements:**
- Caller must be property owner
- Rate must be greater than 0

### Booking Management

#### initiate-reservation
Create a new booking with payment held in escrow.

**Parameters:**
- `property-identifier` (uint): Property ID
- `arrival-date` (uint): Check-in timestamp
- `departure-date` (uint): Check-out timestamp

**Returns:** Reservation identifier

**Payment Calculation:**
- Total = (nightly-rate × nights) + platform fee
- Platform fee = 2.5% of accommodation cost (configurable)

**Requirements:**
- Property must be active
- Dates must be available
- Check-out after check-in
- Duration between 1-365 nights
- Sufficient payment provided

#### finalize-reservation
Complete booking and release payment to property owner after checkout.

**Parameters:**
- `reservation-identifier` (uint): Booking ID

**Returns:** Boolean success

**Requirements:**
- Current block height >= departure date
- Booking status must be confirmed
- Transfers 97.5% to owner, retains 2.5% platform fee

#### terminate-reservation
Cancel booking with 90% refund to guest.

**Parameters:**
- `reservation-identifier` (uint): Booking ID

**Returns:** Boolean success

**Requirements:**
- Caller must be the guest
- Booking status must be confirmed
- Must be before check-in date
- Refunds 90% to guest, retains 10% cancellation fee

### Review System

#### publish-guest-review
Submit a rating and review after completed stay.

**Parameters:**
- `property-identifier` (uint): Property ID
- `reservation-identifier` (uint): Booking ID
- `star-rating` (uint): Rating 1-5
- `review-text` (string-ascii 500): Review content

**Returns:** Boolean success

**Requirements:**
- Caller must be the guest from the booking
- Booking must be completed
- Rating between 1-5
- One review per guest per property
- Updates property average rating

### Calendar Management

#### reserve-multiple-dates
Mark multiple dates as unavailable for a confirmed booking.

**Parameters:**
- `property-identifier` (uint): Property ID
- `reservation-identifier` (uint): Booking ID
- `first-date`, `second-date`, `third-date` (uint): Dates to block

**Returns:** Boolean success

**Requirements:**
- Caller must be the guest
- Booking must be confirmed

#### release-multiple-dates
Free up previously blocked dates.

**Parameters:**
- `property-identifier` (uint): Property ID
- `reservation-identifier` (uint): Booking ID
- `first-date`, `second-date`, `third-date` (uint): Dates to release

**Returns:** Boolean success

**Requirements:**
- Caller must be guest, property owner, or admin

## Read-Only Functions

### fetch-property-details
Retrieve complete property information.

**Parameters:**
- `property-identifier` (uint): Property ID

**Returns:** Property data or none

### fetch-reservation-details
Retrieve complete booking information.

**Parameters:**
- `reservation-identifier` (uint): Booking ID

**Returns:** Reservation data or none

### fetch-user-profile
Retrieve user activity and reputation data.

**Parameters:**
- `user-address` (principal): User's address

**Returns:** User profile data or none

### fetch-property-review
Retrieve a specific review for a property.

**Parameters:**
- `property-identifier` (uint): Property ID
- `review-author` (principal): Reviewer's address

**Returns:** Review data or none

### verify-date-availability
Check if a specific date is available for booking.

**Parameters:**
- `property-identifier` (uint): Property ID
- `calendar-date` (uint): Date to check

**Returns:** Boolean availability status

### fetch-commission-rate
Get current platform commission rate in basis points.

**Returns:** Commission rate (250 = 2.5%)

### fetch-total-listings
Get total number of properties listed.

**Returns:** Property count

### fetch-total-reservations
Get total number of bookings made.

**Returns:** Reservation count

## Administrative Functions

### configure-platform-commission
Adjust the platform commission rate.

**Parameters:**
- `new-commission-bps` (uint): New rate in basis points (max 1000 = 10%)

**Returns:** Boolean success

**Requirements:**
- Caller must be contract administrator
- Rate cannot exceed 10%

### certify-user-account
Mark a user account as verified.

**Parameters:**
- `user-address` (principal): User to verify

**Returns:** Boolean success

**Requirements:**
- Caller must be contract administrator

### force-cancel-reservation
Emergency cancellation with full refund.

**Parameters:**
- `reservation-identifier` (uint): Booking ID

**Returns:** Boolean success

**Requirements:**
- Caller must be contract administrator
- Provides 100% refund to guest
- Releases all blocked dates

## Data Structures

### Property Listing
- `property-owner`: Principal address of owner
- `listing-title`: Property name
- `listing-description`: Detailed description
- `property-location`: Location information
- `nightly-rate`: Price per night
- `maximum-occupancy`: Max guest count
- `listing-status`: Active/inactive status
- `completed-reservations`: Number of completed bookings
- `cumulative-rating`: Average rating
- `total-reviews`: Review count

### Reservation Record
- `associated-property`: Property ID
- `renting-guest`: Guest's principal address
- `arrival-date`: Check-in timestamp
- `departure-date`: Check-out timestamp
- `total-nights`: Duration
- `payment-amount`: Total payment in microSTX
- `reservation-status`: Current status
- `booking-timestamp`: Creation block height

### User Profile
- `owned-properties-count`: Number of listings owned
- `completed-bookings-count`: Number of bookings made
- `user-reputation-score`: Reputation score
- `account-verified`: Verification status

### Review
- `associated-reservation`: Booking ID
- `star-rating`: Rating 1-5
- `review-text`: Review content
- `review-timestamp`: Submission block height

## Security Considerations

1. **Escrow Protection**: All payments held in contract until checkout completion
2. **Authorization Checks**: Strict access control on all state-changing functions
3. **Input Validation**: Comprehensive validation of all user inputs
4. **Date Management**: Prevents double bookings through availability tracking
5. **Refund Policy**: Clear cancellation rules with automated refund processing
6. **Admin Safeguards**: Emergency controls limited to contract administrator

## Usage Example

### For Property Owners

1. Call `create-property-listing` with property details
2. Manage availability using `modify-listing-status`
3. Adjust pricing with `adjust-nightly-rate`
4. After guest checkout, call `finalize-reservation` to receive payment

### For Guests

1. Check availability with `verify-date-availability`
2. Create booking with `initiate-reservation` (payment transferred to escrow)
3. After stay completion, contract administrator or property owner calls `finalize-reservation`
4. Submit review with `publish-guest-review`
5. Cancel before check-in with `terminate-reservation` for 90% refund

## Platform Economics

- **Platform Fee**: 2.5% of accommodation cost (configurable up to 10%)
- **Cancellation Fee**: 10% retained on guest cancellations
- **Payment Distribution**: 97.5% to property owner, 2.5% to platform
- **Refund Policy**: 90% refund for guest-initiated cancellations before check-in