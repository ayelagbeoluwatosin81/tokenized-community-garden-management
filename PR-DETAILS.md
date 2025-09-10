# Smart Contracts for Garden Management

## Overview

This pull request introduces two comprehensive smart contracts for the tokenized community garden management system:

### Contracts Added

#### 1. **Harvest Tracker Contract** (`harvest-tracker.clar`)
- **Purpose**: Manages and records harvest activities, yield tracking, and distribution
- **Key Features**:
  - Plot registration and management with size and location tracking
  - Comprehensive harvest recording with timestamps, quality grades, and notes
  - Seasonal data tracking for analytics and planning
  - Harvest distribution management with recipient tracking
  - Permission-based access control for plot activities
  - Quality scoring system with grade mapping
  - Plot productivity calculations and yield analytics

#### 2. **Plot Shares Contract** (`plot-shares.clar`)
- **Purpose**: Handles plot ownership, sharing mechanisms, and access rights through tokenization
- **Key Features**:
  - Tokenized plot ownership with fractional shares (GPS tokens)
  - Permission-based access control tied to share ownership thresholds
  - Staking mechanism for maintenance commitments
  - Share transfer and approval system
  - Price history tracking for market analysis
  - Enhanced permissions for committed stakers
  - SIP-010 token standard compliance

## Smart Contract Architecture

### Data Management
- **Plot Registry**: Comprehensive plot information storage
- **Share Balances**: Track individual ownership across all plots
- **Harvest Records**: Detailed harvest logging with quality metrics
- **Access Permissions**: Granular permission system based on stake and ownership
- **Seasonal Analytics**: Long-term trend tracking and yield optimization

### Security Features
- Owner-only administrative functions
- Permission validation for all operations
- Share balance verification before transfers
- Stake commitment enforcement
- Quality data validation

### Permission System
- **Maintenance Rights**: 1% ownership threshold
- **Harvest Rights**: 2% ownership threshold  
- **Planting Rights**: 5% ownership threshold
- **Enhanced Staker Permissions**: Full access for committed maintainers

## Benefits

### For Community Gardens
- **Transparency**: All activities recorded on blockchain
- **Fair Distribution**: Algorithmic harvest distribution
- **Efficient Management**: Automated permission and access control
- **Data-Driven Decisions**: Comprehensive analytics for optimization

### For Community Members
- **Fractional Ownership**: Accessible participation through share ownership
- **Accountability**: Clear tracking of contributions and benefits
- **Flexible Participation**: Various engagement levels through share thresholds
- **Investment Protection**: Secure, verifiable ownership records

## Technical Implementation

### Contract Validation
- ✅ All contracts pass `clarinet check`
- ✅ Comprehensive error handling
- ✅ Gas-optimized operations
- ✅ Secure access controls

### Code Quality
- Clean, readable Clarity syntax
- Comprehensive inline documentation
- Modular function design
- Efficient data structures

## Testing & Deployment

The contracts are ready for:
- Local testing with Clarinet
- Integration testing
- Testnet deployment
- Production deployment

## Integration Points

Both contracts are designed to work together:
- Harvest tracker can reference plot share ownership
- Share ownership determines harvest distribution rights
- Staking in shares enhances harvest recording permissions
- Unified permission system across both contracts

This implementation provides a solid foundation for tokenized community garden management with room for future enhancements and integrations.
