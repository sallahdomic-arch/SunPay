
SunPay is a blockchain-based pay-as-you-go solar energy system that enables affordable access to clean energy through microcredit financing. The platform allows users to purchase solar panels through flexible payment plans and manage their energy credits on the Stacks blockchain.

## Features

### Core Functionality
- **User Registration**: Secure user onboarding with KYC verification status
- **Solar Panel Management**: Purchase and manage solar panel installations
- **Energy Credits**: Track and manage energy generation and consumption
- **Flexible Payments**: Support for installment-based payments with interest
- **Credit History**: Maintain payment history and creditworthiness scoring
- **Energy Trading**: Peer-to-peer energy credit trading capabilities

### Smart Contract Features
- User account management with verification levels
- Solar panel inventory and ownership tracking
- Energy credit generation and consumption monitoring
- Payment processing with automatic interest calculation
- Credit scoring based on payment history
- Energy marketplace for trading surplus credits

## System Architecture

### User Journey
1. **Registration**: Users register with basic information and verification status
2. **Panel Selection**: Choose from available solar panel models
3. **Financing**: Set up payment plan with down payment and installments
4. **Installation**: Panel activation and energy generation begins
5. **Energy Management**: Monitor generation, consumption, and trading
6. **Payments**: Make regular payments to maintain panel access
7. **Credit Building**: Build credit score through timely payments

### Technical Implementation
- Built on Stacks blockchain using Clarity smart contracts
- Secure data storage with proper access controls
- Energy credit tracking with generation/consumption balance
- Payment history and credit scoring algorithms
- Administrative functions for system management

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for transactions
- Basic understanding of Clarity smart contracts

### Installation
```bash
git clone <repository-url>
cd SunPay
clarinet check
```

### Usage
1. Deploy the contract to your preferred network
2. Register users through the registration function
3. Add solar panels to the inventory
4. Enable users to purchase panels with payment plans
5. Monitor energy generation and consumption
6. Process payments and update credit scores

## Contract Functions

### Public Functions
- `register-user`: Register new users in the system
- `purchase-panel`: Buy solar panels with payment plan
- `make-payment`: Process loan payments
- `generate-energy`: Record energy generation
- `consume-energy`: Record energy consumption
- `trade-energy`: Trade energy credits between users
- `update-verification`: Update user verification status

### Read-Only Functions
- `get-user`: Retrieve user information
- `get-panel`: Get solar panel details
- `get-energy-balance`: Check energy credit balance
- `get-payment-info`: View payment plan details
- `get-credit-score`: Check user's credit score
- `get-admin`: Verify admin status

### Administrative Functions
- `add-panel-model`: Add new solar panel types
- `set-admin`: Manage admin privileges
- `update-interest-rate`: Adjust system interest rates

## Data Structures

### User Profile
- Principal address, name, email, phone
- Verification status and credit score
- Energy balance and panel ownership

### Solar Panel
- Model specifications and pricing
- Installation and warranty details
- Energy generation capacity

### Payment Plan
- Loan amount, interest rate, and term
- Payment schedule and history
- Outstanding balance tracking

## Security Features

- Principal-based access control
- Admin-only administrative functions
- Input validation and error handling
- Secure data storage patterns
- Balance verification for transactions

## Future Enhancements

- Integration with IoT devices for real-time monitoring
- Advanced credit scoring algorithms
- Insurance and warranty management
- Community solar sharing programs
- Mobile app integration
- Multi-currency payment support

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions and support, please contact the development team or open an issue in the repository.