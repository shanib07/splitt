# Features

This document captures planned Trip Wallet capabilities. It is intentionally broader than the MVP, but future ideas should still support travel expense sharing.

## Core Features

### MVP Application

- Launch into a native session-restore state
- Sign in and sign up with email/password through the authentication repository
- Navigate from authentication to trip list to trip detail using native SwiftUI navigation
- Create trips and join trips through modal sheets
- Edit trips, archive completed trips, and delete owned trips
- View active, upcoming, completed, and archived trip sections
- Use trip detail as the primary trip wallet surface with trip information, budget, members, expenses, and settlements visible in one flow
- Present thoughtful empty, loading, and error states across the MVP
- Use subtle native animations for refreshed trip, expense, budget, and settlement read models

### Trip Creation

- Create trips with name, destination, date range, and default currency
- Archive completed trips
- Review a financial summary after a trip ends
- Capture budget per person for live trip budget tracking
- Generate invite codes for member joins

### Members

- Add trip members
- Assign display names and optional avatars
- Track who participated in each expense
- Support local-only members for offline trips
- Join shared trips with invite codes
- Leave trips as a non-owner member
- Remove members as the trip owner

### Shared Budget

- Set budget per person
- Automatically calculate total trip budget from active member count
- Show total spent and remaining budget
- Show budget utilization percentage
- Show each member's budget, spent amount, remaining amount, and utilization percentage
- Calculate member spending from expense split allocations, not payer records or settlements
- Recompute budget summaries when expenses or trip members change
- Visualize budget progress with lightweight progress bars
- Warn when a trip is close to or over budget

### Expenses

- Add expense amount, date, payer, category, and note
- Add title, amount, currency, date, category, payer records, split method, notes, and receipt placeholder
- Attach, view, and delete receipt placeholder metadata without OCR
- Edit or delete expenses
- View expense history grouped by Today, Yesterday, and Earlier inside each trip
- Filter by member, category, date, or payer

### Splitting

- Equal split
- Exact amount split
- Percentage split
- Share-based split
- Exclude selected members
- Support one or many payers per expense
- Store explicit split amounts for future budget and settlement calculations

### Settlements

- Calculate current balances from actual payer records and split allocations
- Apply completed settlement transfers to reduce outstanding balances
- Suggest minimized settlement payments through the shared Settlement Engine
- Mark settlements complete and persist completion state
- Show total outstanding, settlement recommendations, and completed settlement history

### Dashboard

- Show trip budget status
- Show member balances
- Show category spending
- Show recent expenses
- Show end-of-trip summary

## Future Ideas

### Receipt Scanning

- OCR receipt amount, date, and merchant
- Suggest category
- Attach receipt image to expense
- Allow manual correction before saving

### Currency

- Trip default currency
- Expense-level currency
- Manual exchange rate override
- Historical rate lookup

### Sharing and Collaboration

- Invite members to a shared trip
- Share trip summary
- Export settlement instructions
- Cloud sync if product demand justifies it

### Export

- Export trip summary as PDF
- Export expenses as CSV
- Share final balances

### Premium UI Enhancements

- Rich trip dashboard
- Visual spending timeline
- Editorial-style category summaries
- Polished empty states
- App icon and launch experience

## Explicit Non-Goals

- Full accounting system
- Bank reconciliation
- Tax preparation
- Payroll or business expense management
- Social networking
- Payments as a first-party payment processor
- Receipt OCR, analytics, notifications, and payment integrations in the MVP test application milestone
