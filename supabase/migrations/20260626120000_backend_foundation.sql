create extension if not exists "pgcrypto";

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.safe_uuid(value text)
returns uuid
language plpgsql
immutable
as $$
begin
  if value ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return value::uuid;
  end if;

  return null;
end;
$$;

create type public.trip_member_role as enum ('owner', 'admin', 'member');
create type public.expense_split_method as enum ('equal', 'exact_amount', 'percentage', 'shares');
create type public.settlement_status as enum ('suggested', 'completed', 'dismissed');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.trips (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete restrict,
  name text not null,
  destination text,
  starts_on date,
  ends_on date,
  default_currency_code char(3) not null default 'USD',
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint trips_date_order check (ends_on is null or starts_on is null or ends_on >= starts_on)
);

create table public.trip_members (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  display_name text not null,
  role public.trip_member_role not null default 'member',
  invited_by uuid references auth.users(id) on delete set null,
  joined_at timestamptz,
  removed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index trip_members_unique_user_per_trip
on public.trip_members(trip_id, user_id)
where user_id is not null and removed_at is null;

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  system_name text not null unique,
  name text not null,
  icon_name text not null,
  color_token text not null,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.budgets (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null unique references public.trips(id) on delete cascade,
  amount numeric(12, 2) not null check (amount >= 0),
  currency_code char(3) not null,
  warning_threshold numeric(5, 2) not null default 0.80 check (warning_threshold >= 0 and warning_threshold <= 1),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  payer_member_id uuid not null references public.trip_members(id) on delete restrict,
  category_id uuid references public.categories(id) on delete set null,
  amount numeric(12, 2) not null check (amount > 0),
  currency_code char(3) not null,
  spent_on date not null default current_date,
  merchant text,
  note text,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.expense_splits (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  member_id uuid not null references public.trip_members(id) on delete cascade,
  split_method public.expense_split_method not null,
  amount numeric(12, 2) check (amount is null or amount >= 0),
  percentage numeric(7, 4) check (percentage is null or (percentage >= 0 and percentage <= 1)),
  shares numeric(12, 4) check (shares is null or shares >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (expense_id, member_id)
);

create table public.settlements (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  from_member_id uuid not null references public.trip_members(id) on delete restrict,
  to_member_id uuid not null references public.trip_members(id) on delete restrict,
  amount numeric(12, 2) not null check (amount > 0),
  currency_code char(3) not null,
  status public.settlement_status not null default 'suggested',
  created_by uuid not null references auth.users(id) on delete restrict,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint settlements_distinct_members check (from_member_id <> to_member_id)
);

create table public.receipt_images (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  trip_id uuid not null references public.trips(id) on delete cascade,
  storage_bucket text not null default 'receipt-images',
  storage_path text not null unique,
  content_type text not null,
  uploaded_by uuid not null references auth.users(id) on delete restrict,
  recognized_amount numeric(12, 2),
  recognized_merchant text,
  recognized_date date,
  recognized_text text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index trip_members_trip_id_idx on public.trip_members(trip_id);
create index trip_members_user_id_idx on public.trip_members(user_id);
create index budgets_trip_id_idx on public.budgets(trip_id);
create index expenses_trip_id_idx on public.expenses(trip_id);
create index expenses_payer_member_id_idx on public.expenses(payer_member_id);
create index expense_splits_expense_id_idx on public.expense_splits(expense_id);
create index expense_splits_member_id_idx on public.expense_splits(member_id);
create index settlements_trip_id_idx on public.settlements(trip_id);
create index receipt_images_trip_id_idx on public.receipt_images(trip_id);
create index receipt_images_expense_id_idx on public.receipt_images(expense_id);

create trigger profiles_set_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger trips_set_updated_at before update on public.trips for each row execute function public.set_updated_at();
create trigger trip_members_set_updated_at before update on public.trip_members for each row execute function public.set_updated_at();
create trigger categories_set_updated_at before update on public.categories for each row execute function public.set_updated_at();
create trigger budgets_set_updated_at before update on public.budgets for each row execute function public.set_updated_at();
create trigger expenses_set_updated_at before update on public.expenses for each row execute function public.set_updated_at();
create trigger expense_splits_set_updated_at before update on public.expense_splits for each row execute function public.set_updated_at();
create trigger settlements_set_updated_at before update on public.settlements for each row execute function public.set_updated_at();
create trigger receipt_images_set_updated_at before update on public.receipt_images for each row execute function public.set_updated_at();

create or replace function public.is_trip_member(target_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trip_members tm
    where tm.trip_id = target_trip_id
      and tm.user_id = auth.uid()
      and tm.removed_at is null
  );
$$;

create or replace function public.is_trip_admin(target_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trip_members tm
    where tm.trip_id = target_trip_id
      and tm.user_id = auth.uid()
      and tm.removed_at is null
      and tm.role in ('owner', 'admin')
  );
$$;

create or replace function public.is_trip_owner(target_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trips t
    where t.id = target_trip_id
      and t.owner_id = auth.uid()
  );
$$;

create or replace function public.expense_trip_id(target_expense_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select e.trip_id
  from public.expenses e
  where e.id = target_expense_id;
$$;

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
      and (public.is_trip_admin(e.trip_id) or e.created_by = auth.uid())
  );
$$;

create or replace function public.member_trip_id(target_member_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select tm.trip_id
  from public.trip_members tm
  where tm.id = target_member_id;
$$;

create or replace function public.can_access_receipt_object(object_name text)
returns boolean
language sql
stable
security definer
set search_path = public, storage
as $$
  select public.is_trip_member(public.safe_uuid((storage.foldername(object_name))[1]));
$$;

alter table public.profiles enable row level security;
alter table public.trips enable row level security;
alter table public.trip_members enable row level security;
alter table public.categories enable row level security;
alter table public.budgets enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_splits enable row level security;
alter table public.settlements enable row level security;
alter table public.receipt_images enable row level security;

create policy "profiles are visible to authenticated users"
on public.profiles for select
to authenticated
using (true);

create policy "users can insert their own profile"
on public.profiles for insert
to authenticated
with check (id = auth.uid());

create policy "users can update their own profile"
on public.profiles for update
to authenticated
using (id = auth.uid())
with check (id = auth.uid());

create policy "members can view their trips"
on public.trips for select
to authenticated
using (public.is_trip_member(id) or owner_id = auth.uid());

create policy "authenticated users can create owned trips"
on public.trips for insert
to authenticated
with check (owner_id = auth.uid());

create policy "trip admins can update trips"
on public.trips for update
to authenticated
using (public.is_trip_admin(id) or owner_id = auth.uid())
with check (public.is_trip_admin(id) or owner_id = auth.uid());

create policy "members can view trip members"
on public.trip_members for select
to authenticated
using (public.is_trip_member(trip_id));

create policy "trip admins can add members"
on public.trip_members for insert
to authenticated
with check (public.is_trip_admin(trip_id) or public.is_trip_owner(trip_id));

create policy "trip admins can update members"
on public.trip_members for update
to authenticated
using (public.is_trip_admin(trip_id))
with check (public.is_trip_admin(trip_id));

create policy "authenticated users can view categories"
on public.categories for select
to authenticated
using (true);

create policy "members can view budgets"
on public.budgets for select
to authenticated
using (public.is_trip_member(trip_id));

create policy "members can create budgets"
on public.budgets for insert
to authenticated
with check (public.is_trip_member(trip_id) and created_by = auth.uid());

create policy "members can update budgets"
on public.budgets for update
to authenticated
using (public.is_trip_member(trip_id))
with check (public.is_trip_member(trip_id));

create policy "members can view expenses"
on public.expenses for select
to authenticated
using (public.is_trip_member(trip_id));

create policy "members can create expenses"
on public.expenses for insert
to authenticated
with check (
  public.is_trip_member(trip_id)
  and created_by = auth.uid()
  and public.member_trip_id(payer_member_id) = trip_id
);

create policy "expense creators and admins can update expenses"
on public.expenses for update
to authenticated
using (public.is_trip_admin(trip_id) or created_by = auth.uid())
with check (public.is_trip_member(trip_id));

create policy "expense creators and admins can delete expenses"
on public.expenses for delete
to authenticated
using (public.is_trip_admin(trip_id) or created_by = auth.uid());

create policy "members can view expense splits"
on public.expense_splits for select
to authenticated
using (public.is_trip_member(public.expense_trip_id(expense_id)));

create policy "expense creators and admins can create splits"
on public.expense_splits for insert
to authenticated
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

create policy "expense creators and admins can update splits"
on public.expense_splits for update
to authenticated
using (public.can_manage_expense(expense_id))
with check (
  public.can_manage_expense(expense_id)
  and public.member_trip_id(member_id) = public.expense_trip_id(expense_id)
);

create policy "expense creators and admins can delete splits"
on public.expense_splits for delete
to authenticated
using (public.can_manage_expense(expense_id));

create policy "members can view settlements"
on public.settlements for select
to authenticated
using (public.is_trip_member(trip_id));

create policy "members can create settlements"
on public.settlements for insert
to authenticated
with check (
  public.is_trip_member(trip_id)
  and created_by = auth.uid()
  and public.member_trip_id(from_member_id) = trip_id
  and public.member_trip_id(to_member_id) = trip_id
);

create policy "members can update settlements"
on public.settlements for update
to authenticated
using (public.is_trip_member(trip_id))
with check (public.is_trip_member(trip_id));

create policy "members can view receipt image metadata"
on public.receipt_images for select
to authenticated
using (public.is_trip_member(trip_id));

create policy "members can create receipt image metadata"
on public.receipt_images for insert
to authenticated
with check (
  public.is_trip_member(trip_id)
  and public.expense_trip_id(expense_id) = trip_id
  and uploaded_by = auth.uid()
);

create policy "uploaders and admins can update receipt image metadata"
on public.receipt_images for update
to authenticated
using (public.is_trip_admin(trip_id) or uploaded_by = auth.uid())
with check (public.is_trip_member(trip_id));

create policy "uploaders and admins can delete receipt image metadata"
on public.receipt_images for delete
to authenticated
using (public.is_trip_admin(trip_id) or uploaded_by = auth.uid());

alter table public.trips replica identity full;
alter table public.trip_members replica identity full;
alter table public.expenses replica identity full;
alter table public.expense_splits replica identity full;
alter table public.settlements replica identity full;
alter table public.budgets replica identity full;

alter publication supabase_realtime add table public.trips;
alter publication supabase_realtime add table public.trip_members;
alter publication supabase_realtime add table public.expenses;
alter publication supabase_realtime add table public.expense_splits;
alter publication supabase_realtime add table public.settlements;
alter publication supabase_realtime add table public.budgets;

insert into public.categories (system_name, name, icon_name, color_token, sort_order)
values
  ('food_drink', 'Food & Drink', 'fork.knife', 'category.food', 10),
  ('transport', 'Transport', 'tram.fill', 'category.transport', 20),
  ('lodging', 'Lodging', 'bed.double.fill', 'category.lodging', 30),
  ('activities', 'Activities', 'ticket.fill', 'category.activities', 40),
  ('shopping', 'Shopping', 'bag.fill', 'category.shopping', 50),
  ('groceries', 'Groceries', 'cart.fill', 'category.groceries', 60),
  ('flights', 'Flights', 'airplane', 'category.flights', 70),
  ('other', 'Other', 'ellipsis.circle.fill', 'category.other', 80)
on conflict (system_name) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'receipt-images',
  'receipt-images',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/heic', 'image/heif', 'image/webp']
)
on conflict (id) do update
set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "members can read receipt image objects"
on storage.objects for select
to authenticated
using (bucket_id = 'receipt-images' and public.can_access_receipt_object(name));

create policy "members can upload receipt image objects"
on storage.objects for insert
to authenticated
with check (bucket_id = 'receipt-images' and public.can_access_receipt_object(name));

create policy "members can update receipt image objects"
on storage.objects for update
to authenticated
using (bucket_id = 'receipt-images' and public.can_access_receipt_object(name))
with check (bucket_id = 'receipt-images' and public.can_access_receipt_object(name));

create policy "members can delete receipt image objects"
on storage.objects for delete
to authenticated
using (bucket_id = 'receipt-images' and public.can_access_receipt_object(name));
