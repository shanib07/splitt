# Roadmap

## Milestone 1: Project Foundation

Goal: establish the base architecture before implementing product features.

Completed:

- Minimal iOS SwiftUI project shell
- Initial folder structure
- Documentation baseline
- Architecture and product decisions

Remaining foundation work:

- Add test targets
- Add design system foundations
- Add formatting and linting conventions

## Milestone 2: Backend Foundation

Goal: establish Supabase as the collaborative source of truth before feature development begins.

Completed:

- Supabase schema migration for core tables
- RLS policies for trip-scoped access
- Realtime publication setup for collaborative tables
- Private receipt image storage bucket setup
- Authentication repository abstraction
- Supabase authentication implementation for email/password and Apple identity-token sign-in
- Keychain session persistence
- Repository and service boundaries for backend access
- Development and production configuration placeholders
- Offline strategy documentation

Remaining external validation:

- Link a Supabase project
- Deploy migrations
- Enable Email and Apple auth providers in Supabase
- Verify RLS policies with member and non-member users
- Verify Realtime events
- Verify receipt image storage policies

## Milestone 3: Trip Management

Goal: allow authenticated users to create and manage shared trips.

Completed:

- Create trip
- Edit trip details
- Add and remove members
- Set trip currency
- Set trip dates and destination metadata
- Display trip list and trip detail shell
- Generate invite codes
- Join trips with invite codes
- Leave trips
- Delete trips as owner
- Archive completed trips
- Store initial budget value without budget tracking UI
- Refresh trip lists from Supabase Realtime events
- Prepare ownership transfer at the repository/RPC layer

## Milestone 4: Expense System

Goal: support core expense entry and splitting.

Completed:

- Add expense
- Assign payer
- Support multiple payers
- Assign category
- Add custom trip categories
- Split equally
- Split by amount
- Split by percentage
- Split by shares
- Exclude members from an expense
- Edit and delete expenses
- Refresh expense lists from Supabase Realtime events
- Store receipt placeholder metadata without OCR or parsing

## Milestone 5: Budget Tracking

Goal: make trip budget visible and useful.

Completed:

- Capture budget per person during trip creation and editing
- Automatically calculate total trip budget from budget per person and active member count
- Show total spent
- Show remaining budget
- Show budget utilization percentage
- Show individual member budget, spent, remaining, and utilization
- Calculate individual spending from expense split allocations
- Recompute budgets after expense creation, editing, deletion, split changes, and member changes
- Refresh budget summaries from Supabase Realtime events through repository/use-case boundaries

Deferred:

- Budget warnings
- Category budget breakdowns

## Milestone 6: Settlement Engine

Goal: calculate and present efficient settlements.

Completed:

- Calculate balances
- Minimize settlement transactions
- Mark settlements as completed
- Show who owes whom
- Generate settlement summary
- Refresh settlement summaries from Supabase Realtime events through repository/use-case boundaries

## Milestone 7: MVP Test Application

Goal: expose the existing backend, trip, expense, budget, and settlement foundations through the first complete, installable iPhone application.

Completed:

- Production-style launch and session restore flow
- Polished email sign-in and sign-up screens
- Native navigation from authentication to trip list to trip detail
- Trip list sections for active, upcoming, completed, and archived trips
- Create trip, join trip, edit trip, archive trip, and delete trip flows using existing trip use cases
- Trip detail organized into trip information, budget, members, expenses, and settlements
- Add, edit, and delete expense flows using existing expense use cases
- Group and personal budget views using existing budget read models
- You owe, people owe you, recommended settlement, and completed settlement views using existing settlement read models
- Loading, error, and empty states across the MVP application
- Subtle native animations for refreshed list/read-model changes
- iPhone simulator and generic iOS device builds

Explicitly not included:

- Receipt OCR
- Dashboard analytics
- Notifications
- Payment integrations
- New backend systems

## Milestone 8: Dashboard & Analytics

Goal: create a focused trip financial overview after the core MVP app has been validated.

Planned work:

- Spending timeline
- Category breakdown
- Member contribution view
- Budget health view
- End-of-trip financial summary

## Milestone 9: Receipt Scanning

Goal: accelerate expense entry through receipts.

Planned work:

- Attach receipt image
- Extract receipt metadata
- Suggest amount, merchant, date, and category
- Preserve receipt with expense
- Support manual correction

## Milestone 10: Polish & App Store Preparation

Goal: make the app production-ready.

Planned work:

- Accessibility pass
- Localization readiness
- Empty, loading, and error states
- App icon and launch assets
- Privacy documentation
- Performance checks
- App Store screenshots and metadata
