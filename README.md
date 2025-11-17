
A blockchain-based traffic violation fine collection and management system that provides transparent, immutable proof of violations and streamlines the payment process.

## Overview

This smart contract system enables traffic authorities to issue, track, and collect fines for traffic violations while maintaining an auditable on-chain record. The system handles violation recording, fine calculation, payment processing, dispute management, and evidence storage.

## Core Features

### Violation Management
- Record traffic violations with complete metadata (location, time, type, severity)
- Attach evidence hashes for photo/video proof
- Support multiple violation categories with configurable penalties
- Track violation status throughout lifecycle

### Fine Administration
- Automatic fine calculation based on violation type and severity
- Progressive penalty system for repeat offenders
- Grace periods before late fees apply
- Configurable discount for early payments

### Payment Processing
- Direct fine payment with STX tokens
- Payment installment plans for high-value fines
- Automatic receipt generation
- Payment history tracking per vehicle/driver

### Dispute Resolution
- File disputes with supporting documentation
- Authority review and resolution workflow
- Appeal tracking and status updates
- Refund processing for overturned violations

### Administrative Controls
- Authority role management
- Violation type configuration
- Fee structure updates
- System parameter adjustments

## Data Structures

### Violations
Each violation stores:
- Unique violation ID
- Vehicle registration and driver ID
- Violation type and severity level
- Location coordinates and timestamp
- Evidence hash reference
- Fine amount and payment status
- Due date and late fee tracking

### Payment Records
- Payment transaction history
- Amount paid and date
- Payment method reference
- Outstanding balance tracking

### Dispute Records
- Dispute reason and evidence
- Filing timestamp
- Review status and outcome
- Resolution notes

## Key Functions

### For Vehicle Owners
- `pay-fine`: Submit payment for issued violation
- `file-dispute`: Contest a violation with evidence
- `get-violation-details`: View violation information
- `check-payment-status`: Verify payment and balance

### For Authorities
- `issue-violation`: Create new violation record
- `review-dispute`: Process dispute claims
- `update-violation-status`: Modify violation state
- `apply-late-fees`: Process overdue fines

### Administrative
- `add-authority`: Grant authority permissions
- `set-violation-penalty`: Configure fine amounts
- `update-grace-period`: Adjust payment deadlines
- `get-system-stats`: Retrieve system metrics

## Security Features

- Role-based access control for authority functions
- Owner-only administrative operations
- Payment verification and validation
- Dispute evidence requirements
- Status transition guards

## Installation

```bash
# Clone the repository
cd traffic-fine-payments

# Check contract syntax
clarinet check

# Run tests
npm test
```

## Configuration

Edit `Clarinet.toml` to configure:
- Contract deployment settings
- Network parameters
- Testing accounts

## Usage Examples

### Issue a Violation
Authorities can issue violations by providing vehicle ID, violation type, location, and evidence hash.

### Pay a Fine
Vehicle owners submit payment with violation ID and amount covering the fine.

### File a Dispute
Drivers can dispute violations within allowed timeframe by providing reason and supporting evidence hash.

### Review Dispute
Authorities review submitted disputes and approve or deny based on evidence.

## Development

Built with Clarinet for Stacks blockchain development. Uses Clarity smart contract language for secure, decidable on-chain logic.

## License

MIT License
