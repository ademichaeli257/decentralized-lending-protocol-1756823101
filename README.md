# Decentralized Lending Protocol

A sophisticated decentralized lending protocol built with Clarity smart contracts for the Stacks blockchain, featuring dual-slope interest rate models, comprehensive user position tracking, and secure collateralized lending.

## Overview

This protocol enables users to:
- **Supply STX tokens** to earn competitive interest rates
- **Borrow STX tokens** against collateral with flexible terms  
- **Enjoy transparent**, algorithmically determined interest rates
- **Track comprehensive** position analytics and history
- **Benefit from safety features** including liquidation protection

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────┐
│                    DECENTRALIZED LENDING PROTOCOL                       │
└─────────────────────────────────────────────────────────────────────────┘
                                    │
                  ┌─────────────────┼─────────────────┐
                  │                 │                 │
         ┌────────▼────────┐       │        ┌────────▼────────┐
         │ Interest Rate   │       │        │  Lending Pool   │
         │   Calculator    │       │        │                 │
         │                 │       │        │                 │
         │ • Dual-slope    │       │        │ • Supply/Borrow │
         │   rate model    │       │        │ • Collateral    │
         │ • Utilization   │       │        │   management    │
         │   tracking      │       │        │ • User positions│
         │ • Rate history  │       │        │ • Pool analytics│
         │ • Admin control │       │        │ • Safety checks │
         └─────────────────┘       │        └─────────────────┘
                  │                 │                 │
                  └─────────────────┼─────────────────┘
                                    │
                          ┌────────▼────────┐
                          │  STX Transfers  │
                          │   & Storage     │
                          └─────────────────┘
```

The protocol consists of two main smart contracts:

### 1. Interest Rate Calculator (`interest-rate-calculator.clar`)
- **Dual-slope interest rate model** with configurable parameters
- **Dynamic rate calculation** based on pool utilization
- **Historical rate tracking** for analytics
- **Administrative controls** for rate model updates
- **Supply and borrow rate computation** with reserve factors

### 2. Lending Pool (`lending-pool.clar`)
- **STX token deposits** and withdrawals with interest accrual
- **Collateralized borrowing** with health factor monitoring  
- **Comprehensive user position tracking** and analytics
- **Pool utilization management** with safety limits
- **Emergency controls** and administrative functions

## Smart Contract APIs

### Interest Rate Calculator Contract

#### Read-Only Functions
```clarity
;; Get utilization rate for given amounts
(get-utilization-rate (total-supplied uint) (total-borrowed uint))

;; Get borrow rate for utilization
(get-borrow-rate (utilization uint))

;; Get supply rate for utilization  
(get-supply-rate (utilization uint))

;; Get both rates in one call
(get-interest-rates (total-supplied uint) (total-borrowed uint))

;; Get current rate model parameters
(get-rate-model)
```

#### Public Functions
```clarity
;; Update rate model parameters (admin only)
(set-rate-parameters (new-base uint) (new-slope1 uint) (new-slope2 uint) 
                     (new-optimal uint) (new-reserve uint))

;; Record and store rate calculation
(record-rate-calculation (total-supplied uint) (total-borrowed uint))
```

### Lending Pool Contract

#### Core Operations
```clarity
;; Supply STX to earn interest
(supply (amount uint))

;; Withdraw supplied STX plus interest
(withdraw (amount uint))

;; Borrow STX against collateral
(borrow (amount uint) (collateral-amount uint))

;; Repay borrowed STX and reclaim collateral
(repay (amount uint))
```

#### Information Functions
```clarity
;; Get comprehensive pool statistics
(get-pool-info)

;; Get user's complete position
(get-user-position (user principal))

;; Get user's net worth in protocol
(get-user-net-worth (user principal))

;; Calculate borrow capacity for collateral
(calculate-borrow-capacity (collateral-amount uint))

;; Check if position is healthy
(is-position-healthy (user principal))
```

## Key Features

### Interest Rate Model
- **Base Rate**: 2% annual starting rate
- **Optimal Utilization**: 80% target utilization
- **Dual Slopes**: 5% slope before optimal, 100% slope after
- **Reserve Factor**: 10% protocol fee on interest
- **Rate Bounds**: Min 0.1%, Max 500% annual rates

### Risk Management
- **Maximum LTV**: 80% loan-to-value ratio
- **Liquidation Threshold**: 85% debt-to-collateral ratio
- **Pool Utilization Cap**: 95% maximum utilization
- **Health Factor Monitoring**: Continuous position health tracking
- **Emergency Controls**: Admin pause functionality

### User Experience
- **Compound Interest**: Automatic interest accrual over time
- **Position Analytics**: Comprehensive tracking of user activity
- **Flexible Repayment**: Partial or full loan repayment
- **Proportional Collateral**: Collateral release proportional to repayment
- **Real-time Data**: Current rates, utilization, and position health

## Development

### Prerequisites
- **Clarinet v2.0+**: Clarity smart contract development toolkit
- **Node.js v18+**: For running tests and scripts
- **Git**: Version control
- **GitHub CLI (optional)**: For repository management

### Getting Started

```bash
# Clone the repository
git clone https://github.com/ademichaeli257/decentralized-lending-protocol-1756823101.git
cd decentralized-lending-protocol-1756823101

# Install dependencies
npm install

# Check contract syntax
npm run check
# or
clarinet check

# Run tests
npm test
# or  
vitest run

# Start console for interactive testing
npm run console
# or
clarinet console
```

### Available Scripts

```bash
npm run check       # Check contract syntax
npm run console     # Start interactive console
npm test           # Run unit tests
npm run test:report # Run tests with coverage
npm run test:watch  # Run tests in watch mode
```

### Contract Line Counts
- **Interest Rate Calculator**: 249 lines of Clarity code
- **Lending Pool**: 686 lines of Clarity code  
- **Total**: 935+ lines of production-ready smart contract code

## Testing

The project includes comprehensive TypeScript tests for both contracts:

```bash
# Run all tests
npm test

# Run tests with detailed output
npm run test:report

# Watch for changes and re-run tests
npm run test:watch
```

Test files are located in the `tests/` directory:
- `tests/interest-rate-calculator.test.ts`
- `tests/lending-pool.test.ts`

## Deployment Considerations

### Security Checklist
- [ ] **Code audit**: Professional security review
- [ ] **Integration testing**: Cross-contract interaction testing
- [ ] **Stress testing**: High utilization and edge case testing
- [ ] **Economic modeling**: Interest rate model validation
- [ ] **Access controls**: Admin function security review

### Configuration
- **Interest Rate Parameters**: Verify optimal utilization and slopes
- **Risk Parameters**: Confirm LTV and liquidation thresholds
- **Pool Limits**: Set appropriate minimum deposits and utilization caps
- **Admin Keys**: Secure administrative key management

## Economic Model

### Interest Rate Formula

**Below Optimal Utilization (≤80%)**:
```
Borrow Rate = Base Rate + (Utilization × Slope1) / Optimal Utilization
Supply Rate = Borrow Rate × Utilization × (1 - Reserve Factor)
```

**Above Optimal Utilization (>80%)**:
```
Borrow Rate = Base Rate + Slope1 + ((Utilization - Optimal) × Slope2) / (100% - Optimal)
Supply Rate = Borrow Rate × Utilization × (1 - Reserve Factor)
```

### Example Rates at Different Utilization
| Utilization | Borrow Rate | Supply Rate |
|------------|-------------|-------------|
| 0%         | 2.0%        | 0.0%        |
| 40%        | 4.5%        | 1.6%        |
| 80%        | 7.0%        | 5.0%        |
| 90%        | 57.0%       | 46.3%       |
| 95%        | 107.0%      | 91.3%       |

## Security

⚠️ **Important**: This protocol is for educational and development purposes. 

**Before production deployment**:
1. **Professional audit** by qualified security experts
2. **Comprehensive testing** including edge cases and attack vectors
3. **Economic model validation** by DeFi economists
4. **Gradual rollout** with limited initial capacity
5. **Monitoring infrastructure** for real-time protocol health

### Known Considerations
- **Oracle dependency**: Consider price feed integration for non-STX collateral
- **Liquidation mechanism**: Implement automated liquidation system
- **Governance**: Consider decentralized parameter updates
- **Flash loan protection**: Review for flash loan attack vectors
- **MEV protection**: Consider frontrunning and sandwich attack mitigation

## Contributing

Contributions are welcome! Please ensure:
1. **Code quality**: Follow Clarity best practices
2. **Testing**: Add comprehensive tests for new features  
3. **Documentation**: Update relevant documentation
4. **Security**: Consider security implications of changes

## License

MIT License - see [LICENSE](LICENSE) for details.

---

**Disclaimer**: This software is experimental and has not been audited. Use at your own risk.
