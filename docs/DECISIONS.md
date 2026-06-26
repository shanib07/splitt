# Decisions

This document records important product and architecture decisions.

## 001: Use Backend Source of Truth With Local Cache

Decision: Supabase is the collaborative source of truth. The app may use a local cache and queued pending writes, but shared trip data is authoritative on the backend.

Reasoning: Every trip is shared between multiple users. Trip membership, expenses, budgets, settlements, receipts, and permissions need a shared backend foundation before product features are built.

Status: Accepted

## 002: Use Feature-Oriented Organization

Decision: UI code will be organized by product workflow under `Features`.

Reasoning: Trip Wallet workflows map naturally to trips, expenses, budgets, settlements, dashboards, and receipts. Grouping by feature keeps related views and presentation state together.

Status: Accepted

## 003: Keep Domain Independent

Decision: Domain code must not depend on SwiftUI, persistence frameworks, networking, or platform services.

Reasoning: Expense splitting, budget tracking, and settlement calculations need high testability and should remain stable even if UI or storage changes.

Status: Accepted

## 004: Avoid Massive View Models

Decision: The app should avoid large all-purpose view models.

Reasoning: Large view models tend to mix navigation, formatting, persistence, and business rules. Trip Wallet should prefer small feature presentation objects, use cases, and domain services.

Status: Accepted

## 005: Keep the MVP Narrow

Decision: The MVP will focus on trip expense sharing, shared budget tracking, and settlements.

Reasoning: The product should feel premium and simple. Generic accounting features, bank integrations, payment processing, and broad finance tooling are out of scope.

Status: Accepted

## 006: Design for Premium Travel Context

Decision: Visual direction will follow a Swiss editorial, museum/gallery-inspired, Apple-style UI language.

Reasoning: Travel spending data should feel clear and elevated, not like a dense accounting ledger. Strong hierarchy, contrast, typography, and whitespace are part of the product value.

Status: Accepted

## 007: Delay Receipt Scanning Until Core Flows Work

Decision: Receipt scanning is planned after trip, expense, budget, settlement, and dashboard foundations.

Reasoning: OCR is useful but not core to proving the main product loop. The app should first make manual expense entry excellent.

Status: Accepted

## 008: Use Supabase for Backend Foundation

Decision: Trip Wallet will use Supabase Authentication, PostgreSQL, Realtime, and Storage for the initial backend foundation.

Reasoning: Supabase provides the required collaborative primitives while allowing the app to keep backend access behind repositories and services.

Status: Accepted

## 009: Keep Supabase Out of SwiftUI Views

Decision: SwiftUI views must not call Supabase directly.

Reasoning: Backend access belongs behind domain repository and service protocols so UI remains replaceable and testable.

Status: Accepted
