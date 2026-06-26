# Project Structure

Trip Wallet uses a layered, feature-oriented structure. Backend access is isolated behind domain protocols and infrastructure implementations.

```text
TripWallet/
  App/
    Info.plist
    AppDependencies.swift
  Configuration/
    Development.xcconfig
    Development.local.xcconfig
    Production.xcconfig
  Features/
    TripsView.swift
  Shared/
  Domain/
    Models/
    Repositories/
    Services/
  Application/
    UseCases/
      TripUseCases.swift
    Coordinators/
  Infrastructure/
    Auth/
    Persistence/
    Networking/
    Repositories/
    Supabase/
  Services/
  Models/
  Utilities/
  Resources/
  DesignSystem/
    Foundations/
    Components/
supabase/
  config.toml
  migrations/
docs/
  backend/
TripWallet.xcodeproj/
```

## Responsibilities

### App

App entry point, root composition, dependency assembly, and top-level navigation.

### Configuration

Environment-specific build configuration. Supabase URL and anon key are injected through build settings or environment values. Credentials must not be hardcoded in Swift.

`*.local.xcconfig` files are ignored and may contain local developer credentials or public project keys. The server-side Supabase secret key must never be placed in the iOS app.

### Features

Feature-oriented UI and presentation code. The Trips feature currently owns Trip Management plus the in-trip Expense Engine screens, lightweight presentation state, and form flows.

### Shared

Shared UI helpers, extensions, formatters, and lightweight reusable code that does not belong to the design system or domain.

### Domain

Core business concepts, backend-facing value types, repository protocols, and service contracts. Domain must not import SwiftUI or concrete Supabase infrastructure.

### Application

Use cases and workflow orchestration. Application code should depend on domain protocols, not concrete Supabase implementations. `TripUseCases` coordinates trip lifecycle operations and realtime refresh triggers. `ExpenseUseCases` coordinates expense CRUD, category creation, realtime refresh triggers, and split-engine validation/allocation.

### Infrastructure

Concrete implementations for auth, Supabase REST access, realtime descriptors, receipt image storage, local persistence, and future external integrations.

### Infrastructure/Auth

Session storage and authentication support. Current implementation stores Supabase sessions in Keychain.

### Infrastructure/Repositories

Concrete repository adapters. Current adapters implement Supabase-backed authentication, trip lifecycle workflows, expense CRUD, category reads/creation, split persistence, payer persistence, and receipt placeholder metadata.

### Infrastructure/Supabase

Supabase configuration, HTTP client, realtime service preparation, and storage adapter.

### Resources

Assets, app icons, preview assets, localization files, and bundled static resources.

### DesignSystem

Visual foundations and reusable UI components.

### supabase

Supabase project configuration and migrations. Backend schema, RLS, realtime, storage, seed data, and expense-engine additions such as `expense_payers` live here.

### docs/backend

Backend policy and offline strategy documentation.
