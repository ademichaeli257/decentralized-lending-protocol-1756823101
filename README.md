# Decentralized Lending Protocol

A decentralized lending protocol built with Clarity smart contracts for the Stacks blockchain.

## Overview

This protocol enables users to:
- Supply STX tokens to earn interest
- Borrow STX tokens against collateral
- Enjoy transparent, algorithmically determined interest rates

## Architecture

The protocol consists of two main smart contracts:
- **Interest Rate Calculator**: Manages interest rate calculations based on utilization
- **Lending Pool**: Handles deposits, withdrawals, borrowing, and repayments

## Development

This project uses Clarinet for smart contract development and testing.

### Prerequisites
- Clarinet v2.0+
- Node.js v16+

### Getting Started

```bash
# Clone the repository
git clone https://github.com/ademichaeli257/decentralized-lending-protocol-1756823101.git
cd decentralized-lending-protocol-1756823101

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

## Security

This protocol is for educational and development purposes. Always conduct thorough audits before deploying to production.

## License

MIT License
