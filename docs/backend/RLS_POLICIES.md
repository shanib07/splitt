# Row Level Security Policies

This document mirrors the policies in the Supabase migrations.

## Helper Functions

- `is_trip_member(trip_id)`: returns true when the authenticated user has an active membership in the trip.
- `is_trip_admin(trip_id)`: returns true when the authenticated user is an active owner or admin.
- `is_trip_owner(trip_id)`: returns true when the authenticated user created and owns the trip.
- `expense_trip_id(expense_id)`: resolves an expense to its trip for split and receipt policies.
- `can_manage_expense(expense_id)`: returns true when the authenticated user created the expense.
- `member_trip_id(member_id)`: resolves a member row to its trip.
- `can_access_receipt_object(name)`: maps the first receipt storage path segment to a trip id and checks membership.
- `join_trip_with_invite(invite_code, member_display_name)`: validates an active invite code and inserts the authenticated user as a trip member.
- `transfer_trip_ownership(target_trip_id, new_owner_member_id)`: lets the current owner transfer ownership to another active member.

## Table Policies

- `profiles`: authenticated users can read profiles, insert their own profile, and update their own profile.
- `trips`: active trip members and trip owners can read trips; authenticated users can create trips where they are owner; trip admins and owners can update non-archived trip rows; owners can delete trips.
- `trip_members`: active trip members can read membership rows; trip admins and trip owners can insert members; trip admins can update membership rows; non-owner members can leave by setting their own `removed_at`.
- `trip_invites`: trip owners can view, create, and revoke invite codes for their trips. Non-members join through `join_trip_with_invite` instead of direct table writes.
- `categories`: authenticated users can read system categories and custom categories for trips they belong to; trip members can create custom trip categories.
- `budgets`: active trip members can read, create, and update budgets for their trips.
- `expenses`: active trip members can read and create expenses for their trips; expense creators can update or delete their own expenses.
- `expense_payers`: active trip members can read payer rows; expense creators can create, update, and delete payer rows only when the payer member belongs to the same trip as the expense.
- `expense_splits`: active trip members can read splits; expense creators can create, update, and delete splits only when the split member belongs to the same trip as the expense.
- `settlements`: active trip members can read, create, and update settlements where both members belong to the same trip.
- `receipt_images`: active trip members can read metadata; uploaders can update or delete metadata.
- `storage.objects`: active trip members can read, upload, update, and delete objects in the private `receipt-images` bucket when the first path segment is a trip id they belong to.
