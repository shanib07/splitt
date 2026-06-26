# Current State

## Status

Trip Wallet has a backend foundation and a functional MVP iOS application for the core trip-wallet loop.

Completed:

- Minimal iOS SwiftUI project shell
- Layered project structure
- Supabase backend migration scaffold
- Initial PostgreSQL schema for collaborative trips
- Row Level Security policy definitions
- Supabase Realtime publication setup for core collaborative tables
- Private Supabase Storage bucket setup for receipt images
- Authentication repository abstraction
- Supabase authentication repository for email/password and Apple identity-token sign-in
- Keychain-backed session persistence
- Repository/service abstractions for trips, expenses, budgets, settlements, realtime, and receipt storage
- Development and production configuration placeholders
- Live Supabase project link for project ref `yddmxdertyahfnszroqa`
- Local ignored development configuration for the live Supabase URL and public anon key
- App dependency assembly for live repository construction
- Milestone 3 Trip Management domain models, repository methods, application use cases, and SwiftUI screens
- Trip creation, editing, deletion, archiving, joining, leaving, owner member removal, and invite-code generation
- Initial budget storage during trip creation/editing, without budget tracking UI
- Trip list sections for upcoming, active, completed, and archived trips
- Trip detail screen with members, status, currency, dates, budget value, and the expense engine entry point
- Milestone 4 Expense Engine domain models, use cases, Supabase repository implementation, realtime refresh, and SwiftUI expense screens
- Expense list inside trip detail grouped by Today, Yesterday, and Earlier
- Expense creation, editing, and deletion for creator-owned expenses
- Split engine for equal, custom amount, percentage, and shares splits with excluded-member support
- Multiple payer storage through `expense_payers`
- Trip custom categories plus updated default expense categories
- Receipt placeholder metadata support without OCR or parsing
- Milestone 5 Budget Engine domain read models, budget calculation engine, use cases, repository composition, realtime refresh, and SwiftUI budget cards
- Trip creation and editing now capture budget per person; total trip budget is computed as budget per person multiplied by active member count
- Trip detail now displays group budget, total spent, remaining budget, budget utilization, and individual member budget consumption from expense split allocations
- Milestone 6 Settlement Engine domain read models, settlement calculation engine, Supabase repository composition, realtime refresh, and SwiftUI settlement cards
- Trip detail now displays total outstanding, net member balances, optimized settlement recommendations, and completed settlement history
- Settlement recommendations can be marked completed and are persisted to the existing `settlements` table
- Milestone 7 MVP Test Application SwiftUI flow for launch, authentication, trip list, trip detail, expenses, budget, and settlements
- Polished authentication, session restore, trip creation/join/edit, expense creation/edit, budget, member, and settlement presentation states
- Premium empty, loading, and error states across the MVP application without adding backend features
- Trip list sections for active, upcoming, completed, and archived trips with create, join, edit, archive, and delete actions exposed through native navigation and context menus
- Trip detail organized around trip information, budget, members, expenses, and settlements with modal sheets for trip and expense workflows
- Personal budget and settlement views that render existing Budget Engine and Settlement Engine read models
- Supabase migration `20260626143000_trip_lifecycle` applied to the live project
- Supabase migration `20260626150000_trip_ownership_transfer` applied to the live project for architecture-only ownership transfer support
- Supabase migration `20260626170000_expense_engine` applied to the live project

Not started:

- Dashboard and analytics
- Receipt scanning
- Notifications
- Payment integrations
- Offline cache implementation
- Sign in with Apple provider configuration in Supabase dashboard

## Validation

Verified locally:

- Xcode project recognizes the `TripWallet` target and scheme.
- Repository and service abstractions compile.
- App builds successfully for iOS Simulator.
- Generated app `Info.plist` contains the live Supabase URL and a non-empty public key.
- Milestone 3 code builds successfully for iOS Simulator.
- Milestone 4 Expense Engine code builds successfully for iOS Simulator.
- Milestone 5 Budget Engine code builds successfully for iOS Simulator using the available iPhone 17 simulator.
- Milestone 6 Settlement Engine code builds successfully for iOS Simulator using the available iPhone 17 simulator.
- Milestone 7 MVP application builds successfully for iPhone 17 Simulator.
- Milestone 7 MVP application builds successfully for a generic iOS device target with code signing disabled.
- Remote migration history includes `20260626143000_trip_lifecycle`.
- Remote migration history includes `20260626150000_trip_ownership_transfer`.
- Remote migration history includes `20260626170000_expense_engine`.

Verified against the live Supabase project:

- Remote migration history matches local migration `20260626120000`.
- Email authentication works with a disposable confirmed verification user.
- Authenticated category reads return seeded categories.
- Authenticated non-member trip reads return no trip data.
- Private `receipt-images` storage bucket exists.
- Realtime publication includes `trips`, `trip_members`, `expenses`, `expense_splits`, `settlements`, and `budgets`.
- Trip lifecycle schema additions exist remotely through the applied migration: `cover_image_url`, `trip_invites`, invite-code join RPC, owner delete policy, member self-leave policy, and archived-trip read-only update policy.
- Ownership transfer RPC exists remotely for future UI use.
- Expense engine schema exists remotely: expense titles, `expense_payers`, custom category fields, creator-owned expense edit/delete policies, receipt placeholder metadata, and realtime publication additions.

Not fully verified:

- Sign in with Apple, because the Apple provider is not enabled in the live Supabase Auth settings.
- End-to-end trip lifecycle actions with multiple live auth users from the app UI. The repository and UI compile, and the database migration is deployed, but this workspace does not include reusable test-user credentials.
- Realtime event delivery between two signed-in devices. The app now opens a Supabase Realtime websocket for trip, member, and budget changes and refreshes through the repository when events arrive; multi-device delivery still needs a manual two-device auth test.
- Realtime event delivery between two signed-in devices for expense creates, edits, deletes, split changes, payer changes, receipt placeholders, and custom categories. The repository refresh path is implemented; multi-device delivery still needs a manual two-device auth test.
- Realtime event delivery between two signed-in devices for budget recomputation after expense, split, payer, member, trip, and budget-row changes. The Budget Engine refresh path is implemented; multi-device delivery still needs a manual two-device auth test.
- Realtime event delivery between two signed-in devices for settlement completion and recommendation recomputation after expense, split, payer, member, trip, and settlement changes. The Settlement Engine refresh path is implemented; multi-device delivery still needs a manual two-device auth test.
- Receipt image upload with a real trip membership. Milestone 4 supports receipt placeholder metadata only; OCR, parsing, and real image upload from the expense form remain out of scope.
- Complete two-user end-to-end app test from authentication through settlement completion. The UI and repository flows compile, but this workspace still does not include reusable test-user credentials.

## Implementation Notes

The app now boots through `RootView` into a production-style authentication gate, restores persisted sessions, and then opens the Trips feature as the primary application surface. SwiftUI talks to application use cases, which call repository and realtime service protocols. Supabase access remains isolated in infrastructure implementations. Expense creation and editing pass through `ExpenseUseCases`, where split validation and allocation are performed before the Supabase repository persists expense rows, payer rows, split rows, categories, and receipt placeholder metadata.

Budget tracking is implemented as a read-model workflow. `BudgetUseCases` requests a `TripBudgetSummary` from `BudgetRepository`; the live `SupabaseBudgetRepository` refreshes the trip and expenses through the existing trip and expense repositories, then delegates all calculations to `BudgetEngine`. `BudgetEngine` treats `budgets.amount` as budget per person, calculates total budget from active member count, and derives member spending from `expense_splits.amount` rather than payers or settlements.

Settlement tracking is implemented as a read-model workflow with persisted completion state. `SettlementUseCases` requests a `TripSettlementSummary` from `SettlementRepository`; the live `SupabaseSettlementRepository` refreshes the trip and expenses through the existing repositories, reads settlement rows, then delegates all calculations to `SettlementEngine`. `SettlementEngine` calculates balances from `expense_payers.amount` minus `expense_splits.amount`, applies completed settlement transfers, and uses a debtor/creditor netting pass to produce the smallest practical set of pending payments. Marking a recommendation completed inserts a completed settlement row; realtime events trigger summary reloads rather than direct SwiftUI mutation.

Milestone 7 did not add backend capabilities. It exposed the existing authentication, trip lifecycle, expense, budget, settlement, and realtime foundations through a complete native SwiftUI MVP application.
