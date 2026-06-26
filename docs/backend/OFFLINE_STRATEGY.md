# Offline Strategy

Trip Wallet uses Supabase as the collaborative source of truth. Offline behavior should improve usability without allowing local state to become authoritative.

## Local Cache

The app should maintain a local read cache for trips, members, budgets, expenses, splits, settlements, categories, and receipt metadata. The cache should be scoped by authenticated user and cleared on sign out.

## Pending Writes

When offline, user actions should be queued as explicit pending operations. Each operation should contain:

- Stable client-generated UUIDs
- Target table and operation type
- Payload
- Created timestamp
- Last retry timestamp
- Retry count
- Sync status

## Synchronization

On reconnect:

1. Refresh the Supabase session if needed.
2. Pull latest server state for trips the user belongs to.
3. Replay pending operations in creation order.
4. Reconcile server responses into the local cache.
5. Subscribe to realtime channels for active trips.

## Conflict Handling

Conflict handling should be conservative:

- Server state wins for collaborative records by default.
- Pending writes that violate RLS or constraints should fail visibly.
- Expense edits should compare `updated_at` before applying.
- Deleted or removed membership should prevent further queued writes for that trip.
- Receipt uploads should be idempotent by deterministic storage path.

## Current Milestone

This milestone documents the strategy and prepares repository boundaries. Full offline cache and sync are intentionally deferred until after backend foundations are validated.
