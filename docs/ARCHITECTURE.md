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
- Reusable financial engines such as `BudgetEngine` and `SettlementEngine`

Domain must not import SwiftUI, UIKit, SwiftData, Core Data, Supabase infrastructure, networking clients, or platform services.

### Application

The application layer coordinates user intentions.

Responsibilities:

- Use cases
- Workflow orchestration
- Transaction boundaries
- Sync coordination when offline support is implemented
- Expense split validation and allocation before persistence
- Budget read-model orchestration through `BudgetUseCases`
- Settlement read-model orchestration and completion actions through `SettlementUseCases`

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
- Budget repository composition over trip and expense repositories
- Settlement repository composition over trip and expense repositories before delegating to `SettlementEngine`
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
- MVP application surfaces for authentication, trip list, trip detail, trip forms, expense forms, budget read models, and settlement read models

UI depends on Application use cases and Domain read models. Avoid massive view models.

The Milestone 7 MVP app keeps the same dependency direction:

```text
SwiftUI screen
  -> small presentation object
  -> use case
  -> repository protocol
  -> Supabase-backed infrastructure
```

Realtime events are still handled as refresh triggers. SwiftUI does not calculate budgets or settlements and does not mutate backend records directly.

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

The budget feature opens realtime descriptors for the trip row, active member changes, the budget row, expenses, expense splits, and expense payers. Events trigger a fresh budget summary load through `BudgetUseCases`; SwiftUI never mutates or recalculates budget state directly.

The settlement feature opens realtime descriptors for the trip row, active member changes, expenses, expense splits, expense payers, and settlements. Events trigger a fresh settlement summary load through `SettlementUseCases`; SwiftUI never mutates or recalculates settlement state directly.

## Budget Engine

Budget tracking is implemented as a reusable domain calculation layer, not as view logic.

Flow:

```text
SwiftUI
  -> BudgetUseCases
  -> BudgetRepository
  -> TripRepository + ExpenseRepository
  -> BudgetEngine
  -> TripBudgetSummary
```

`budgets.amount` is treated as budget per person. `BudgetEngine` calculates:

- Total trip budget from budget per person multiplied by active member count
- Optional custom total budget override for future use
- Total spent from expense split allocation amounts
- Remaining group budget
- Group utilization percentage
- Each active member's spent, remaining, and utilization values

Budget consumption is based on `expense_splits.amount`, not `expense_payers` and not settlements. This means budgets represent consumed travel value, while future settlement logic can independently represent who owes whom.

## Settlement Engine

Settlement calculation is implemented as a reusable domain engine, not as view logic.

Flow:

```text
SwiftUI
  -> SettlementUseCases
  -> SettlementRepository
  -> SettlementEngine
  -> ExpenseRepository
  -> Supabase
```

The live `SupabaseSettlementRepository` composes reads from `TripRepository`, `ExpenseRepository`, and the existing `settlements` table before invoking `SettlementEngine`.

`SettlementEngine` calculates:

- Member balances from actual payments in `expense_payers.amount`
- Member obligations from persisted `expense_splits.amount`
- Completed settlement transfer effects from `settlements`
- Net creditor and debtor positions
- Pending settlement recommendations

Balance formula:

```text
memberBalance = totalPaidByMember - totalAllocatedToMember + completedPaymentsSent - completedPaymentsReceived
```

Positive balances are creditors. Negative balances are debtors.

Optimization uses a debtor/creditor netting pass:

1. Sort debtors by absolute owed amount.
2. Sort creditors by receivable amount.
3. Match the largest debtor with the largest creditor.
4. Emit a payment for the smaller remaining amount.
5. Advance whichever side reaches zero and continue until all balances are settled.

This produces the smallest practical number of payments for the computed net positions, without involving payment gateway integration.

Dashboard and analytics features must consume `SettlementEngine` outputs instead of duplicating balance or settlement calculations.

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
