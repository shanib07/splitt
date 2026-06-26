# Trip Wallet

Trip Wallet is a modern iOS travel expense-sharing app. It combines Splitwise-style splitting, shared trip budgeting, settlement guidance, and a premium travel-focused interface.

This repository is currently in the backend foundation phase. The app shell, folder structure, Supabase migration scaffold, and project documentation are initialized, but product features have not been implemented yet.

## Product Direction

Trip Wallet should be:

- Local-first where practical
- Simple and travel-focused
- Highly visual
- Premium in feel
- Easy for every trip member to use
- Focused on group travel expenses, not generic accounting

## Architecture

The project is organized around four main layers:

- `Domain`: Core business models, rules, and protocols
- `Application`: Use cases and app-level coordination
- `Infrastructure`: Persistence, external integrations, and concrete adapters
- `UI`: SwiftUI app, features, shared views, and design system

Dependency direction flows inward. UI and infrastructure depend on application/domain contracts. Domain does not depend on SwiftUI, persistence frameworks, networking, or platform services.

## Setup

1. Open `TripWallet.xcodeproj` in Xcode.
2. Select the `TripWallet` scheme.
3. Build and run on an iOS simulator.

Supabase credentials are injected through build settings:

- `TRIP_WALLET_SUPABASE_URL`
- `TRIP_WALLET_SUPABASE_ANON_KEY`

Do not hardcode credentials in Swift.

For local development, `TripWallet/Configuration/Development.local.xcconfig` can provide these values. Local xcconfig files are ignored by git.

## Documentation

Start with:

- [Architecture](docs/ARCHITECTURE.md)
- [Project Structure](docs/PROJECT_STRUCTURE.md)
- [Roadmap](docs/ROADMAP.md)
- [MVP](docs/MVP.md)
- [Data Model](docs/DATA_MODEL.md)
- [Decisions](docs/DECISIONS.md)
- [RLS Policies](docs/backend/RLS_POLICIES.md)
- [Offline Strategy](docs/backend/OFFLINE_STRATEGY.md)
