# Emergency Alert System

## Overview
Added a comprehensive Emergency Alert System that enables high-reputation community members to broadcast urgent emergency alerts that bypass normal verification processes. This feature enhances community safety by providing immediate notification capabilities for critical situations.

## Technical Implementation

### Key Functions Added
- **`broadcast-emergency-alert`**: Allows trusted users (200+ reputation) to send emergency alerts with severity levels 3-5
- **`confirm-emergency-alert`**: Community members can confirm or reject emergency alerts to validate authenticity
- **`deactivate-alert`**: Broadcasters and contract owner can deactivate alerts when resolved

### Data Structures
- **emergency-alerts map**: Stores alert details, severity, location, and confirmation status
- **user-alert-activity map**: Tracks user alert history and reputation impact
- **alert-confirmations map**: Records community confirmations for each alert

### Advanced Features
- **Reputation-based access control**: Minimum 200 reputation required for broadcasting
- **Cooldown mechanism**: 144-block cooldown between alerts to prevent spam
- **Automatic expiration**: Critical alerts (severity 5) last 288 blocks, others 144 blocks
- **Weighted confirmation system**: Requires 3+ community confirmations for validation
- **Dynamic reputation rewards**: +5 for broadcasting, +15 for confirmed alerts, +3 for confirming

## Testing & Validation
- ✅ Contract passes clarinet check (11 warnings for unchecked data - standard Clarity warnings)
- ✅ All npm tests successful
- ✅ CI/CD pipeline configured with GitHub Actions
- ✅ Clarity v3 compliant with proper error handling (err-alert-cooldown: u109, err-emergency-only: u110)

## Security Features
- Emergency-only severity enforcement (levels 3-5 only)
- Anti-spam cooldown protection
- Self-alert prevention (broadcasters cannot confirm own alerts)
- Contract owner override capabilities for deactivation