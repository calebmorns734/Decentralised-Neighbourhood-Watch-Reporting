# 🏘️ Decentralised Neighbourhood Watch Reporting

A smart contract system for community-driven incident reporting and verification on the Stacks blockchain.

## 📋 Overview

This contract enables communities to create a decentralized neighborhood watch system where residents can:
- 📢 Report incidents with location and severity details
- ✅ Verify reports from other community members
- 🏆 Build reputation through accurate reporting
- 🗳️ Participate in governance decisions

## 🏗️ Contract Features

### 🚨 Incident Reporting
- Submit detailed incident reports with location, type, description, and severity (1-5)
- Automatic timestamp and reporter tracking
- Reputation-based submission requirements
- Reward pool allocation based on severity

### ✅ Verification System
- Community members can verify or reject reports
- Weighted verification based on user reputation
- Automatic status updates (pending → verified/rejected)
- Reputation rewards for participation

### 🏆 Reputation System
- Dynamic reputation scoring based on participation quality
- Track total reports, verified reports, and last activity
- Reputation bonuses for high-quality contributors
- Reputation-weighted voting power

### 🗳️ Governance
- Create proposals for system parameter changes
- Community voting with reputation-weighted influence
- Automatic execution of approved proposals
- Control over verification thresholds and expiry periods

## 📊 Contract Parameters

| Parameter | Default Value | Description |
|-----------|---------------|-------------|
| `min-verification-threshold` | 3 | Minimum verifications needed to confirm a report |
| `report-expiry-blocks` | 1440 | Number of blocks before a report expires (~10 days) |
| `min-reporter-reputation` | 0 | Minimum reputation required to submit reports |
| `governance-voting-period` | 720 | Blocks for governance voting (~5 days) |

## 🔧 Usage Instructions

### 📝 Submitting an Incident Report

```clarity
(submit-incident-report 
  "Main Street & Oak Ave" 
  "Theft" 
  "Bike stolen from front yard around 3pm" 
  u3)
```

**Parameters:**
- `location`: String description of where the incident occurred
- `incident-type`: Category of incident (e.g., "Theft", "Vandalism")
- `description`: Detailed description of what happened
- `severity`: Urgency level from 1 (minor) to 5 (critical)

### ✅ Verifying a Report

```clarity
(verify-report u1 true u5)
```

**Parameters:**
- `report-id`: ID of the report to verify
- `is-valid`: `true` to verify, `false` to reject
- `stake-amount`: Amount to stake on your verification

### 🏛️ Creating a Governance Proposal

```clarity
(create-governance-proposal 
  "min-threshold" 
  "Increase minimum verifications to 5" 
  u5)
```

**Parameters:**
- `proposal-type`: Type of change ("min-threshold", "expiry-blocks")
- `description`: Explanation of the proposal
- `target-value`: New value to set

### 🗳️ Voting on Proposals

```clarity
(vote-on-proposal u1 true)
```

**Parameters:**
- `proposal-id`: ID of the proposal
- `vote-for`: `true` to support, `false` to oppose

## 📖 Read-Only Functions

### 📊 Get Report Information
```clarity
(get-report u1)
```

### 👤 Check User Statistics
```clarity
(get-user-stats 'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE)
```

### 🏛️ View Proposal Details
```clarity
(get-proposal u1)
```

### 🔍 Check Verification Status
```clarity
(get-verification u1 'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE)
```

### ℹ️ Contract Information
```clarity
(get-contract-info)
```

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet/) installed
- Basic understanding of Clarity smart contracts

### Setup
1. Clone this repository
2. Navigate to the project directory
3. Run `clarinet check` to verify the contract
4. Use `clarinet console` for testing

### Testing
```bash
npm install
npm test
```

## 🔒 Security Features

- ✅ Reputation-based access control
- 🛡️ Anti-spam measures through staking
- ⏰ Time-bound voting periods
- 🔐 Owner-only governance execution
- 🚫 Self-verification prevention

## 📈 Reputation Mechanics

### Earning Reputation
- **+1**: Submit a report
- **+2**: Reject an invalid report
- **+5**: Verify a valid report
- **+10**: Have your report verified by the community

### Verification Weights
- **Base weight**: 1 vote
- **High reputation bonus**: +2 votes (reputation > 100)

## 🏆 Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | `err-owner-only` | Only contract owner can perform this action |
| 101 | `err-not-found` | Requested item not found |
| 102 | `err-unauthorized` | Insufficient permissions |
| 103 | `err-invalid-input` | Invalid input parameters |
| 104 | `err-already-verified` | Action already completed |
| 105 | `err-insufficient-reputation` | Not enough reputation points |
| 106 | `err-report-expired` | Report or voting period expired |
| 107 | `err-already-voted` | User already participated |
| 108 | `err-invalid-status` | Invalid status for this operation |


## 📄 License

This project is open source and available under the [MIT License](LICENSE).

---

Built with ❤️ for safer communities using Stacks blockchain technology.
