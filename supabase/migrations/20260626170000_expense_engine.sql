alter table public.expenses
add column if not exists title text;

update public.expenses
set title = coalesce(nullif(trim(title), ''), nullif(trim(merchant), ''), 'Expense')
where title is null or trim(title) = '';

alter table public.expenses
alter column title set not null;

alter table public.categories
add column if not exists trip_id uuid references public.trips(id) on delete cascade,
add column if not exists created_by uuid references auth.users(id) on delete set null;

alter table public.categories
alter column system_name drop not null;

create unique index if not exists categories_unique_custom_name_per_trip
on public.categories(trip_id, lower(name))
where trip_id is not null;

create index if not exists categories_trip_id_idx on public.categories(trip_id);

create table if not exists public.expense_payers (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  member_id uuid not null references public.trip_members(id) on delete restrict,
  amount numeric(12, 2) not null check (amount > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (expense_id, member_id)
);

create index if not exists expense_payers_expense_id_idx on public.expense_payers(expense_id);
create index if not exists expense_payers_member_id_idx on public.expense_payers(member_id);

drop trigger if exists expense_payers_set_updated_at on public.expense_payers;
create trigger expense_payers_set_updated_at
before update on public.expense_payers
for each row execute function public.set_updated_at();

alter table public.expense_payers enable row level security;
alter table public.expense_payers replica identity full;

do $$
begin
  alter publication supabase_realtime add table public.expense_payers;
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.receipt_images;
exception
  when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.categories;
exception
  when duplicate_object then null;
end $$;

create or replace function public.can_manage_expense(target_expense_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.expenses e
    where e.id = target_expense_id
      and e.created_by = auth.uid()
  );
$$;

drop policy if exists "authenticated users can view categories" on public.categories;
create policy "members can view system and trip categories"
on public.categories for select
to authenticated
using (trip_id is null or public.is_trip_member(trip_id));

drop policy if exists "members can create custom categories" on public.categories;
create policy "members can create custom categories"
on public.categories for insert
to authenticated
with check (
  trip_id is not null
  and public.is_trip_member(trip_id)
  and created_by = auth.uid()
);

drop policy if exists "category creators can update custom categories" on public.categories;
create policy "category creators can update custom categories"
on public.categories for update
to authenticated
using (trip_id is not null and created_by = auth.uid())
with check (trip_id is not null and public.is_trip_member(trip_id) and created_by = auth.uid());

drop policy if exists "expense creators and admins can update expenses" on public.expenses;
create policy "expense creators can update expenses"
on public.expenses for update
to authenticated
using (created_by = auth.uid())
with check (
  public.is_trip_member(trip_id)
  and created_by = auth.uid()
  and public.member_trip_id(payer_member_id) = trip_id
);

drop policy if exists "expense creators and admins can delete expenses" on public.expenses;
create policy "expense creators can delete expenses"
on public.expenses for delete
to authenticated
using (created_by = auth.uid());

drop policy if exists "members can view expense payers" on public.expense_payers;
create policy "members can view expense payers"
on public.expense_payers for select
to authenticated
using (public.is_trip_member(public.expense_trip_id(expense_id)));

drop policy if exists "expense creators can create payers" on public.expense_payers;
create policy "expense creators can create payers"
on public.expense_payers for insert
to authenticated
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

drop policy if exists "expense creators can update payers" on public.expense_payers;
create policy "expense creators can update payers"
on public.expense_payers for update
to authenticated
using (public.can_manage_expense(expense_id))
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

drop policy if exists "expense creators can delete payers" on public.expense_payers;
create policy "expense creators can delete payers"
on public.expense_payers for delete
to authenticated
using (public.can_manage_expense(expense_id));

drop policy if exists "expense creators and admins can create splits" on public.expense_splits;
create policy "expense creators can create splits"
on public.expense_splits for insert
to authenticated
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

drop policy if exists "expense creators and admins can update splits" on public.expense_splits;
create policy "expense creators can update splits"
on public.expense_splits for update
to authenticated
using (public.can_manage_expense(expense_id))
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

drop policy if exists "expense creators and admins can delete splits" on public.expense_splits;
create policy "expense creators can delete splits"
on public.expense_splits for delete
to authenticated
using (public.can_manage_expense(expense_id));

drop policy if exists "uploaders and admins can update receipt image metadata" on public.receipt_images;
create policy "uploaders can update receipt image metadata"
on public.receipt_images for update
to authenticated
using (uploaded_by = auth.uid())
with check (public.is_trip_member(trip_id) and uploaded_by = auth.uid());

drop policy if exists "uploaders and admins can delete receipt image metadata" on public.receipt_images;
create policy "uploaders can delete receipt image metadata"
on public.receipt_images for delete
to authenticated
using (uploaded_by = auth.uid());

insert into public.categories (system_name, name, icon_name, color_token, sort_order)
values
  ('food', 'Food', 'fork.knife', 'category.food', 10),
  ('transport', 'Transport', 'tram.fill', 'category.transport', 20),
  ('accommodation', 'Accommodation', 'bed.double.fill', 'category.accommodation', 30),
  ('shopping', 'Shopping', 'bag.fill', 'category.shopping', 40),
  ('activities', 'Activities', 'ticket.fill', 'category.activities', 50),
  ('fuel', 'Fuel', 'fuelpump.fill', 'category.fuel', 60),
  ('entertainment', 'Entertainment', 'music.note', 'category.entertainment', 70),
  ('miscellaneous', 'Miscellaneous', 'ellipsis.circle.fill', 'category.miscellaneous', 80)
on conflict (system_name) do update
set
  name = excluded.name,
  icon_name = excluded.icon_name,
  color_token = excluded.color_token,
  sort_order = excluded.sort_order;

insert into public.expense_payers (expense_id, member_id, amount)
select e.id, e.payer_member_id, e.amount
from public.expenses e
where not exists (
  select 1
  from public.expense_payers ep
  where ep.expense_id = e.id
);
