# Decentralized Auction Settlement and Rewards Protocol

## Overview

This smart contract implements a comprehensive auction platform on the Stacks blockchain. It manages the complete auction lifecycle including bidding, settlement, asset ownership transfers, and reward distribution through loyalty points and referral systems.

## Key Features

### Auction Management
- Create and manage auctions with customizable duration
- Real-time bid tracking and validation
- Automatic winner determination
- Secure settlement and asset transfer

### Loyalty Rewards System
- Earn loyalty points for every bid placed
- Points accumulate based on bid amount
- Redeem points for STX tokens
- Admin can award bonus points

### Referral Program
- Earn commission for referring new bidders
- Referred users receive bonus loyalty point multipliers
- Track referral statistics and earnings
- Self-referral protection

### Asset Registry
- Register digital assets with metadata
- Track asset ownership
- Categorize assets
- Transfer ownership upon auction completion

## Contract Constants

### Configuration Parameters
- `points-per-stx-bid`: 10 points per STX bid
- `referral-bonus-percentage`: 5% commission
- `marketplace-fee-basis-points`: 250 (2.5%)
- `loyalty-redemption-ratio`: 100 points = 1 STX
- `referred-user-point-multiplier`: 2x points for referred users
- `min-auction-duration`: 10 blocks minimum
- `max-auction-duration`: 52,560 blocks maximum

### Maximum Limits
- `max-referral-rate`: 100%
- `max-platform-fee`: 1000 basis points (10%)
- `max-loyalty-rate`: 1000 points per STX

## Data Structures

### Auction State
```clarity
{
  auction-creator: principal,
  asset-identifier: uint,
  winning-bidder: (optional principal),
  winning-bid-amount: uint,
  auction-end-block: uint,
  settlement-complete: bool,
  ownership-transferred: bool
}
```

### Asset Registry
```clarity
{
  current-owner: principal,
  metadata-location: (string-ascii 256),
  asset-category: (string-ascii 50)
}
```

### Loyalty Points
```clarity
{
  accumulated-points: uint
}
```

### Referral Statistics
```clarity
{
  successful-referrals: uint,
  earned-commission: uint
}
```

## Core Functions

### Asset Management

#### `register-new-asset`
Register a new asset in the system.

**Parameters:**
- `asset-identifier`: Unique asset ID
- `metadata-location`: URI to asset metadata (max 256 characters)
- `asset-category`: Asset category label (max 50 characters)

**Returns:** `(ok true)` on success

### Auction Operations

#### `initialize-auction`
Create a new auction for a registered asset.

**Parameters:**
- `auction-identifier`: Unique auction ID
- `asset-identifier`: ID of the asset being auctioned
- `duration-blocks`: Auction duration in blocks (10-52,560)

**Requirements:**
- Caller must own the asset
- Asset must be registered
- Auction ID must not already exist

#### `submit-bid`
Place a bid on an active auction.

**Parameters:**
- `auction-identifier`: ID of the auction
- `bid-value`: Bid amount in microSTX

**Behavior:**
- Bid must exceed current winning bid
- Previous winning bidder is automatically refunded
- Loyalty points are awarded
- New bid is held in contract

#### `complete-auction-settlement`
Finalize an auction after it ends.

**Behavior:**
- Transfers payment to auction creator (minus fees)
- Transfers platform fee to contract administrator
- Transfers asset ownership to winner
- Marks auction as settled

### Loyalty System

#### `record-bid-and-reward`
Record a bid and award loyalty points.

**Parameters:**
- `auction-identifier`: Auction ID
- `bidder-address`: Bidder's principal
- `bid-value`: Bid amount

**Authorization:** Bidder or contract administrator only

#### `award-bonus-loyalty`
Grant bonus loyalty points to a participant.

**Parameters:**
- `participant-address`: Recipient principal
- `bonus-amount`: Points to award

**Authorization:** Contract administrator or self only

#### `exchange-points-for-stx`
Convert loyalty points to STX tokens.

**Parameters:**
- `points-to-convert`: Number of points to redeem

**Conversion Rate:** 100 points = 1 STX

### Referral System

#### `process-referral-rewards`
Process referral rewards for a new bidder.

**Parameters:**
- `referrer-address`: Principal who made the referral
- `referred-bidder`: New bidder's principal
- `bid-value`: Bid amount

**Rewards:**
- Referrer receives commission payment
- Referred bidder receives 2x loyalty points

## Administrative Functions

### `update-loyalty-rate`
Modify the loyalty points earning rate.

**Parameters:**
- `new-rate-value`: New rate (max 1000)

**Authorization:** Contract administrator only

### `update-referral-commission`
Adjust referral commission percentage.

**Parameters:**
- `new-commission-rate`: New rate (max 100%)

**Authorization:** Contract administrator only

### `update-platform-fee`
Change the marketplace fee percentage.

**Parameters:**
- `new-fee-percentage`: New fee in basis points (max 1000)

**Authorization:** Contract administrator only

## Read-Only Functions

### Query Functions
- `get-auction-details`: Retrieve auction information
- `get-asset-information`: Get asset details
- `get-participant-points`: Check loyalty point balance
- `get-referrer-performance`: View referral statistics
- `check-auction-completion`: Verify if auction has ended
- `compute-marketplace-fee`: Calculate fee for a transaction
- `get-current-loyalty-rate`: Get current loyalty point rate
- `get-current-referral-rate`: Get current referral rate
- `get-current-platform-fee`: Get current platform fee

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-UNAUTHORIZED-ACCESS | Caller lacks permission |
| u101 | ERR-AUCTION-DOES-NOT-EXIST | Auction not found |
| u102 | ERR-AUCTION-STILL-ACTIVE | Auction not yet ended |
| u103 | ERR-SETTLEMENT-ALREADY-COMPLETED | Auction already settled |
| u104 | ERR-NO-VALID-WINNER | No winning bid exists |
| u105 | ERR-ASSET-TRANSFER-FAILURE | Asset transfer failed |
| u106 | ERR-BALANCE-TOO-LOW | Insufficient balance |
| u107 | ERR-SELF-REFERRAL-NOT-ALLOWED | Cannot refer yourself |
| u108 | ERR-RATE-EXCEEDS-MAXIMUM | Rate above maximum limit |
| u109 | ERR-FEE-LIMIT-EXCEEDED | Fee above maximum limit |
| u110 | ERR-BID-TOO-LOW | Bid too low |
| u111 | ERR-INVALID-INPUT | Invalid input parameter |
| u112 | ERR-AUCTION-ALREADY-EXISTS | Auction ID taken |
| u113 | ERR-ASSET-ALREADY-EXISTS | Asset ID taken |
| u114 | ERR-INVALID-DURATION | Duration out of range |