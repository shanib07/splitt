# Architecture

Trip Wallet uses a layered, feature-oriented architecture with Supabase as the collaborative source of truth. The app should remain simple at the UI level while keeping backend, business rules, and presentation concerns separated.

## Backend Direction

Trip Wallet is a shared travel expense app. Every trip can have multiple members, so the backend must own collaborative truth before product features are built.

Supabase provides:

- Authentication
- PostgreSQL
- Row Level Security
- Realtime
- Storage

SwiftUI views must never access Supabase directly. Backend access goes through repositories and services.

## Layers

### Domain

The domain layer contains product language, backend-facing value types, repository protocols, and service contracts.

Responsibilities:

- Core model language such as trips, members, expenses, splits, settlements, budgets, receipts, currencies, and categories
- Repository protocols such as `AuthenticationRepository`, `TripRepository`, `ExpenseRepository`, `BudgetRepository`, and `SettlementRepository`
- Service protocols such as realtime subscriptions and receipt image storage
- Business rules once feature work begins

Domain must not import SwiftUI, UIKit, SwiftData, Core Data, Supabase infrastructure, networking clients, or platform services.

### Application

The application layer coordinates user intentions.

Responsibilities:

- Use cases
- Workflow orchestration
- Transaction boundaries
- Sync coordination when offline support is implemented
- Expense split validation and allocation before persistence

Application depends on Domain. It should not depend on SwiftUI or concrete Supabase implementations.

### Infrastructure

The infrastructure layer contains implementation details.

Responsibilities:

- Supabase configuration
- Supabase Auth REST calls
- Keychain session persistence
- Supabase Realtime channel preparation
- Supabase Storage access
- Concrete repository implementations
- Future local cache and sync adapters

Infrastructure depends on Domain and Application contracts.

### UI

The UI layer contains SwiftUI screens, feature flows, and the design system.

Responsibilities:

- Feature views
- Lightweight presentation state
- View-specific formatting
- Navigation composition
- Design system components

UI depends on Application use cases and Domain read models. Avoid massive view models.

## Dependency Rules

- Domain has no outward dependencies.
- Application depends only on Domain.
- Infrastructure depends on Domain and Application contracts.
- UI depends on Application, Domain, Shared, and DesignSystem.
- Features must not reach directly into Supabase, Keychain, storage, or networking.
- Backend access must flow through repositories or services.

## Authentication

Authentication is abstracted behind `AuthenticationRepository`.

Current foundation:

- Email/password sign up
- Email/password sign in
- Apple identity-token sign in
- Session restore
- Session refresh
- Sign out
- Keychain session persistence

Future providers should be added behind the same repository contract.

Live project note: email authentication has been verified. The Sign in with Apple repository path is implemented for Apple identity tokens, but the Apple provider must still be enabled and configured in the Supabase dashboard before live Apple sign-in can succeed.

## Database

The initial Supabase PostgreSQL schema includes:

- `profiles`
- `trips`
- `trip_members`
- `trip_invites`
- `categories`
- `budgets`
- `expenses`
- `expense_payers`
- `expense_splits`
- `settlements`
- `receipt_images`

Tables use UUID primary keys and consistent `created_at` / `updated_at` timestamps.

## Security

Row Level Security is enabled for all application tables. The central rule is trip membership:

- Members can access trip data for trips they belong to.
- Non-members cannot access trip data.
- Expense creators can edit their own expense-owned records.
- Receipt image storage objects are private and trip-scoped.

Policy details are documented in `docs/backend/RLS_POLICIES.md`.

Trip lifecycle additions:

- Owners can delete trips.
- Members can leave trips by marking their own member row removed, except owners.
- Archived trips are read-only because trip updates only apply while `archived_at` is null.
- Invite-code joining uses the `join_trip_with_invite` RPC so non-members do not need broad membership insert rights.
- Ownership transfer is prepared through the `transfer_trip_ownership` RPC and repository/use-case method. It is not surfaced in the current UI.
- Trip members can create expenses and view all trip expenses.
- Expense creators can edit and delete their own expenses, payer rows, split rows, and receipt placeholder metadata. Trip owner admin-style expense management is reserved for a future capability.

## Realtime

Supabase Realtime is prepared for:

- Trip updates
- Member changes
- Expense creation
- Expense updates
- Settlement updates
- Budget updates

The Trips feature opens a Supabase Realtime websocket for `trips`, `trip_members`, and `budgets`. Realtime events do not mutate UI state directly; they trigger a refresh through `TripRepository`, keeping repositories as the source of backend reads.

The expense feature opens realtime descriptors for `expenses`, `expense_splits`, `expense_payers`, `receipt_images`, and `categories`. Events trigger `ExpenseRepository` refreshes instead of direct UI mutation.

## Storage

Supabase Storage is prepared with a private `receipt-images` bucket. Receipt object paths are trip-scoped so storage policies can enforce membership.

The bucket exists in the live Supabase project. Milestone 4 stores receipt placeholder metadata for expenses without OCR, parsing, or form-level binary upload. Full receipt image upload verification remains deferred.

## Offline Strategy

Supabase is the source of truth. Offline support should use a local cache plus queued pending writes. Server state wins by default during reconciliation. The full strategy is documented in `docs/backend/OFFLINE_STRATEGY.md`.

## Testing Strategy

Testing should focus on backend correctness before UI flows:

- Repository tests for auth/session behavior
- Migration tests against a local Supabase instance
- RLS tests with member and non-member users
- Realtime subscription tests once the Supabase project is linked
- Domain tests for financial calculations when feature implementation begins
