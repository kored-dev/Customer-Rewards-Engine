# Tiered Loyalty Rewards Platform

A blockchain-based customer loyalty program built on the Stacks blockchain using Clarity smart contracts. This platform enables businesses to implement sophisticated loyalty programs featuring multi-tier membership levels, points accumulation with tier-based multipliers, time-bound point expiration, merchant integration, reward redemption catalog, and peer-to-peer point transfers.

## Overview

The Tiered Loyalty Rewards Platform provides a comprehensive solution for businesses looking to implement transparent, immutable, and decentralized loyalty reward systems. By leveraging blockchain technology, the platform ensures that all transactions are recorded permanently and cannot be altered, providing complete transparency for both merchants and customers.

## Core Features

### Multi-Tier Membership System
The platform implements a four-tier membership structure that rewards customer loyalty with increasing benefits:

- **Bronze Tier**: Entry level (0+ lifetime points)
- **Silver Tier**: 1,000+ lifetime points (10% earning bonus)
- **Gold Tier**: 5,000+ lifetime points (25% earning bonus)
- **Platinum Tier**: 15,000+ lifetime points (50% earning bonus)

### Points Management
- Points accumulation through merchant purchases
- Tier-based earning multipliers that increase rewards as customers advance
- Time-bound point expiration to encourage active participation
- Batch tracking system for efficient expiration management
- Comprehensive transaction ledger for complete audit trail

### Merchant Integration
- Merchant registration and account management
- Customizable points earning rates per merchant
- Tracking of total points distributed by each merchant
- Active/inactive status control for merchant accounts

### Reward Catalog
- Flexible reward creation with customizable point costs
- Tier-restricted rewards for premium offerings
- Merchant-specific reward issuance
- Redemption tracking and analytics

### Peer-to-Peer Transfers
- Direct point transfers between customer accounts
- Enables gift-giving and sharing within the community
- Maintains full transaction history for transparency

### Administrative Controls
- Platform-wide pause functionality for emergency situations
- Configurable point expiration periods
- Owner-only administrative functions
- Comprehensive configuration management

## Technical Architecture

### Data Structures

#### Customer Loyalty Accounts
Each customer account maintains:
- Total accumulated points (all-time)
- Currently available points (spendable balance)
- Lifetime points earned
- Lifetime points redeemed
- Current membership tier level
- Tier advancement progress percentage
- Last transaction timestamp

#### Point Expiration Batches
Points are managed in batches with:
- Customer wallet address
- Unique batch identifier
- Point amount in batch
- Expiration block height
- Block height when points were earned

#### Merchant Accounts
Registered merchants have:
- Business display name
- Points earning rate
- Active/inactive status
- Total points distributed

#### Reward Catalog Items
Each reward includes:
- Unique reward identifier
- Display name and description
- Points cost for redemption
- Issuing merchant wallet
- Active/inactive status
- Total redemptions count
- Minimum tier requirement

#### Transaction Ledger
All platform transactions are logged with:
- Customer wallet address
- Transaction type (earn, redeem, transfer, expire)
- Point amount
- Related merchant (if applicable)
- Related reward (if applicable)
- Unix timestamp
- Block height

### Constants and Configuration

**Precision and Time**
- Points precision: 6 decimals
- Seconds in day: 86,400
- Days in year: 365

**Tier Thresholds**
- Bronze: 0 points
- Silver: 1,000 points
- Gold: 5,000 points
- Platinum: 15,000 points

**Default Settings**
- Point expiration period: 365 days
- Platform operations: Active (not paused)

## Main Functions

### Administrative Functions

#### register-new-merchant
Registers a new merchant account on the platform.

**Parameters:**
- `merchant-wallet` (principal): Merchant's wallet address
- `business-name` (string-ascii 50): Business display name
- `earning-rate` (uint): Points earning rate per STX spent

**Access:** Contract owner only

#### add-reward-to-catalog
Creates a new reward item in the redemption catalog.

**Parameters:**
- `reward-name` (string-ascii 100): Reward display name
- `description` (string-ascii 500): Detailed reward description
- `points-cost` (uint): Points required for redemption
- `merchant-wallet` (principal): Issuing merchant
- `min-tier` (string-ascii 10): Minimum tier requirement

**Access:** Contract owner only

#### modify-merchant-earning-rate
Updates the earning rate for a registered merchant.

**Parameters:**
- `merchant-wallet` (principal): Target merchant
- `new-rate` (uint): New earning rate

**Access:** Contract owner only

#### toggle-merchant-status
Activates or deactivates a merchant account.

**Parameters:**
- `merchant-wallet` (principal): Target merchant

**Access:** Contract owner only

#### toggle-reward-status
Activates or deactivates a reward in the catalog.

**Parameters:**
- `reward-id` (uint): Target reward identifier

**Access:** Contract owner only

#### update-expiration-period
Modifies the point expiration period.

**Parameters:**
- `new-period-days` (uint): New expiration period in days

**Access:** Contract owner only

#### toggle-platform-operations
Pauses or resumes all platform operations.

**Access:** Contract owner only

### Customer Functions

#### award-purchase-points
Awards loyalty points to a customer for a purchase.

**Parameters:**
- `customer-wallet` (principal): Recipient customer
- `purchase-amount-stx` (uint): Purchase amount in microSTX

**Access:** Registered merchants only

**Logic:**
1. Validates merchant and customer
2. Calculates base points from purchase amount and merchant rate
3. Applies tier multiplier bonus
4. Credits points to customer account
5. Creates expiration batch
6. Records transaction in ledger

#### redeem-catalog-reward
Redeems points for a reward from the catalog.

**Parameters:**
- `reward-catalog-id` (uint): Reward to redeem

**Access:** All customers

**Requirements:**
- Sufficient available points
- Meets minimum tier requirement
- Reward must be active
- Platform must not be paused

#### transfer-points-to-user
Transfers points to another customer.

**Parameters:**
- `recipient-wallet` (principal): Recipient address
- `transfer-amount` (uint): Points to transfer

**Access:** All customers

**Requirements:**
- Sufficient available points
- Valid recipient address
- Cannot transfer to self
- Platform must not be paused

#### remove-expired-point-batch
Removes an expired batch of points from customer account.

**Parameters:**
- `customer-wallet` (principal): Customer address
- `batch-identifier` (uint): Batch to remove

**Access:** Public

**Logic:**
- Verifies batch has expired
- Deducts points from customer account
- Removes batch from tracking
- Logs expiration transaction

### Read-Only Functions

#### get-customer-account-details
Returns complete account information for a customer.

**Parameters:**
- `customer-wallet` (principal): Customer address

**Returns:** Account details or none

#### get-merchant-account-details
Returns merchant account information.

**Parameters:**
- `merchant-wallet` (principal): Merchant address

**Returns:** Merchant details or none

#### get-reward-catalog-item-details
Returns details for a specific reward.

**Parameters:**
- `reward-catalog-id` (uint): Reward identifier

**Returns:** Reward details or none

#### get-transaction-ledger-entry
Returns a specific transaction record.

**Parameters:**
- `transaction-id` (uint): Transaction identifier

**Returns:** Transaction details or none

#### get-point-batch-expiration-details
Returns expiration information for a point batch.

**Parameters:**
- `customer-wallet` (principal): Customer address
- `batch-identifier` (uint): Batch identifier

**Returns:** Batch details or none

#### get-platform-configuration-settings
Returns current platform configuration.

**Returns:** Configuration object with expiration days, pause status, next IDs, and owner

#### verify-customer-can-redeem-reward
Checks if a customer can redeem a specific reward.

**Parameters:**
- `customer-wallet` (principal): Customer address
- `reward-catalog-id` (uint): Reward identifier

**Returns:** Object with sufficient-points, meets-tier, and can-redeem flags

#### get-membership-tier-thresholds
Returns the point thresholds for all membership tiers.

**Returns:** Object with bronze, silver, gold, and platinum thresholds

## Error Codes

The contract implements comprehensive error handling:

- **u100**: Unauthorized access
- **u101**: Insufficient points balance
- **u102**: Invalid amount value
- **u103**: Merchant does not exist
- **u104**: Reward does not exist
- **u105**: Insufficient points for redemption
- **u106**: Points batch expired
- **u107**: Tier requirement not met
- **u108**: Entity already exists
- **u109**: Invalid percentage value
- **u110**: Points already expired
- **u111**: Invalid input parameters

## Deployment and Setup

### Prerequisites
- Stacks blockchain node or connection to Stacks network
- Clarity CLI tools for deployment
- Sufficient STX for contract deployment fees

### Deployment Steps

1. Clone or download the contract code
2. Review and adjust constants if needed (tier thresholds, expiration periods)
3. Deploy to Stacks blockchain using Clarity tools
4. Record the deployed contract address
5. Begin registering merchants using the contract owner account

### Initial Configuration

After deployment, the contract owner should:

1. Register initial merchants using `register-new-merchant`
2. Add rewards to catalog using `add-reward-to-catalog`
3. Configure expiration period if different from default
4. Communicate contract address to merchants and customers