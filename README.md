# 🏥 Telemedicine Payment System

A blockchain-based prepaid appointment system for telemedicine consultations with automatic refunds for no-shows.

## 🚀 Features

- 👨‍⚕️ **Doctor Registration**: Healthcare providers can register and set consultation fees
- 📅 **Appointment Booking**: Patients can book and prepay for appointments
- 💰 **Automatic Payments**: Smart contract handles payment distribution
- 🔄 **Refund System**: Automatic refunds for cancellations and no-shows
- 🛡️ **Secure Escrow**: Funds held safely until appointment completion
- 📊 **Platform Fees**: Configurable platform fee collection

## 📋 Contract Functions

### Doctor Functions
- `register-doctor` - Register as a healthcare provider
- `update-consultation-fee` - Update consultation pricing
- `deactivate-doctor` - Deactivate doctor profile
- `complete-appointment` - Mark appointment as completed
- `mark-no-show` - Handle patient no-shows

### Patient Functions
- `book-appointment` - Book and pay for appointment
- `cancel-appointment` - Cancel appointment (24 blocks before scheduled time)
- `request-refund` - Request refund for doctor no-shows

### Admin Functions
- `withdraw-platform-fees` - Withdraw accumulated platform fees
- `update-platform-fee` - Update platform fee percentage

### Read-Only Functions
- `get-doctor-info` - Get doctor details
- `get-appointment` - Get appointment information
- `get-appointment-payment` - Get payment details
- `calculate-total-cost` - Calculate total appointment cost

## 🔧 Usage Instructions

### 1. Doctor Registration
```clarity
(contract-call? .telemedicine-payment register-doctor "Dr. Smith" "Cardiology" u1000000)
```

### 2. Book Appointment
```clarity
(contract-call? .telemedicine-payment book-appointment 'SP1DOCTOR... u1000)
```

### 3. Complete Appointment
```clarity
(contract-call? .telemedicine-payment complete-appointment u1)
```

### 4. Cancel Appointment
```clarity
(contract-call? .telemedicine-payment cancel-appointment u1)
```

## ⏰ Time Rules

- **Cancellation Window**: 24 blocks before scheduled time
- **Refund Window**: 6 blocks after scheduled time for patient refunds
- **No-Show Window**: 144 blocks after scheduled time for doctor to claim no-show

## 💎 Payment Structure

- **Platform Fee**: 5% (configurable)
- **Doctor Fee**: Set by individual doctors
- **Total Cost**: Doctor fee + Platform fee

## 🛠️ Development

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain testnet access

### Testing
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## 🔒 Security Features

- ✅ Authorization checks for all functions
- ✅ Payment validation and escrow
- ✅ Time-based access controls
- ✅ Refund protection mechanisms
- ✅ Platform fee management

## 📈 Contract State

The contract maintains:
- Doctor profiles and fees
- Appointment schedules and status
- Payment tracking and refund status
- Platform configuration

## 🎯 MVP Scope

This MVP includes core functionality for:
- Basic doctor/patient interactions
- Prepaid appointment system
- Automated refund handling
- Platform fee collection

Future enhancements could include appointment scheduling UI, reputation systems, and multi-token support.
```



