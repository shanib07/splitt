# Data Model

This document defines the intended core entities and their initial Supabase-backed shape. Product workflows are not implemented yet.

## Entity Overview

```text
Trip
  has many TripMember
  has one Budget
  has many Expense
  has many Settlement

Expense
  belongs to Trip
  has primary paid-by TripMember
  has many ExpensePayer
  has many ExpenseSplit
  may have one Receipt
  has one Currency
  has one Category

ExpenseSplit
  belongs to Expense
  assigned to TripMember

Settlement
  belongs to Trip
  from TripMember
  to TripMember
```

## Trip

Represents a shared travel context.

Initial backend fields:

- `id`
- `ownerId`
- `name`
- `destination`
- `startsOn`
- `endsOn`
- `defaultCurrencyCode`
- `coverImageURL`
- `createdAt`
- `updatedAt`
- `archivedAt`

Trip status is derived in the app:

- Upcoming: start date is after today and the trip is not archived.
- Active: today is inside the date range, or dates are incomplete and the trip is not completed/archived.
- Completed: end date is before today and the trip is not archived.
- Archived: `archivedAt` is set.

## TripMember

Represents a person participating in a trip.

Initial backend fields:

- `id`
- `tripId`
- `userId`
- `displayName`
- `role`
- `invitedBy`
- `joinedAt`
- `removedAt`
- `createdAt`
- `updatedAt`

Owners are represented twice for operational clarity: `trips.ownerId` is the authoritative owner id, and the owner's active `trip_members` row has role `owner`.

## TripInvite

Represents a simple Version 1 invite code.

Backend fields:

- `id`
- `tripId`
- `code`
- `createdBy`
- `revokedAt`
- `createdAt`
- `updatedAt`

Invite codes use the `TW-XXXXXX` format. Joining happens through the `join_trip_with_invite` security-definer RPC so non-members can join without direct write access to arbitrary trip membership rows.

## Expense

Represents money paid by one or more trip members for the group.

Initial backend fields:

- `id`
- `tripId`
- `payerMemberId` as the primary payer for compatibility
- `title`
- `amount`
- `currencyCode`
- `categoryId`
- `spentOn`
- `merchant` retained as a compatibility mirror of title
- `note`
- `createdBy`
- `createdAt`
- `updatedAt`

## ExpensePayer

Represents who actually paid money for an expense. This supports cases like one dinner being paid partly by two members. Settlement calculation is still deferred.

Backend fields:

- `id`
- `expenseId`
- `memberId`
- `amount`
- `createdAt`
- `updatedAt`

## ExpenseSplit

Represents how an expense is allocated across members.

Initial backend fields:

- `id`
- `expenseId`
- `memberId`
- `splitMethod`
- `amount`
- `percentage`
- `shares`

Supported split methods:

- Equal
- Exact amount
- Percentage
- Shares

Excluded members are represented by the absence of an `expense_splits` row for that member. The application layer stores explicit split amounts for all methods so future budget and settlement layers can read stable historical allocation values.

## Settlement

Represents a recommended or completed payment between two members.

Initial backend fields:

- `id`
- `tripId`
- `fromMemberId`
- `toMemberId`
- `amount`
- `currencyCode`
- `status`
- `createdBy`
- `createdAt`
- `updatedAt`
- `completedAt`

Statuses:

- Pending in the app domain, stored as `suggested` in the current database enum for compatibility
- Completed

Settlement read models are computed by `SettlementEngine`, not by SwiftUI.

`TripSettlementSummary` contains:

- `totalOutstanding`
- `balances`
- `recommendations`
- `completedSettlements`

`MemberBalance` contains:

- `memberId`
- `displayName`
- `amount`

Positive balance amounts mean the member should receive money. Negative balance amounts mean the member owes money.

`SettlementRecommendation` contains:

- `fromMemberId`
- `fromDisplayName`
- `toMemberId`
- `toDisplayName`
- `amount`
- `currencyCode`
- `status`

Completed settlement rows are applied back into balances as transfers from debtor to creditor, so marking a settlement complete reduces future outstanding recommendations.

## Budget

Represents the trip budget input used by the Budget Engine.

Initial backend fields:

- `id`
- `tripId`
- `amount` as budget per person
- `currencyCode`
- `warningThreshold`
- `createdBy`
- `createdAt`
- `updatedAt`

The current milestone does not require a schema migration. Total trip budget is a computed value:

```text
totalBudget = budgetPerPerson * activeMemberCount
```

The Budget Engine also supports an optional custom total budget override in its calculation API so a future migration can add that product behavior without changing SwiftUI.

## Budget Read Models

Budget screens consume computed read models, not raw expense rows.

`TripBudgetSummary` contains:

- `budgetPerPerson`
- `activeMemberCount`
- `totalBudget`
- `totalSpent`
- `remainingBudget`
- `utilization`
- `members`

`MemberBudgetSummary` contains:

- `memberId`
- `displayName`
- `budget`
- `spent`
- `remaining`
- `utilization`

Member spending is calculated from `expense_splits.amount`. Payers are intentionally ignored for budget consumption because budgets track who consumed the expense, not who paid for it.

## Receipt

Represents receipt image metadata and optional extracted metadata. Binary files live in the private Supabase Storage `receipt-images` bucket.

Initial backend fields:

- `id`
- `expenseId`
- `tripId`
- `storageBucket`
- `storagePath`
- `contentType`
- `uploadedBy`
- `recognizedAmount`
- `recognizedMerchant`
- `recognizedDate`
- `recognizedText`
- `createdAt`
- `updatedAt`

Milestone 4 uses this table only for receipt placeholder metadata. Real image upload from the expense form, OCR, parsing, and recognized fields are deferred.

## Currency

Represents monetary currency.

Planned fields:

- `code`
- `symbol`
- `displayName`
- `decimalPlaces`

Examples:

- USD
- EUR
- GBP
- ILS
- INR

## Category

Represents expense grouping.

Planned fields:

- `id`
- `tripId` for custom trip categories, null for system categories
- `name`
- `systemName`
- `iconName`
- `colorToken`
- `createdBy`

Initial categories:

- Food
- Transport
- Accommodation
- Shopping
- Activities
- Fuel
- Entertainment
- Miscellaneous

## Money Handling

Money should be represented with decimal-safe values, not floating-point math. The exact implementation should be selected during Milestone 1 before expense logic begins.

## Identity

Entities should use stable identifiers. Local-first storage can use UUIDs initially. Sync-ready identifiers can be introduced later if cloud collaboration becomes a priority.
