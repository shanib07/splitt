# Current State

## Status

Trip Wallet has a backend foundation and the first product workflow: Trip Management.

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
- Supabase migration `20260626143000_trip_lifecycle` applied to the live project
- Supabase migration `20260626150000_trip_ownership_transfer` applied to the live project for architecture-only ownership transfer support
- Supabase migration `20260626170000_expense_engine` applied to the live project

Not started:

- Budget Tracking UI or workflows
- Settlement calculation engine
- Dashboard and analytics
- Receipt scanning
- Notifications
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
- Receipt image upload with a real trip membership. Milestone 4 supports receipt placeholder metadata only; OCR, parsing, and real image upload from the expense form remain out of scope.

## Implementation Notes

The app now boots through `RootView` into a small authentication gate and the Trips feature. SwiftUI talks to application use cases, which call repository and realtime service protocols. Supabase access remains isolated in infrastructure implementations. Expense creation and editing pass through `ExpenseUseCases`, where split validation and allocation are performed before the Supabase repository persists expense rows, payer rows, split rows, categories, and receipt placeholder metadata.
