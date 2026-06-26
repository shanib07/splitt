alter table public.trips
add column if not exists cover_image_url text;

create table if not exists public.trip_invites (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  code text not null unique,
  created_by uuid not null references auth.users(id) on delete restrict,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint trip_invites_code_format check (code ~ '^TW-[A-Z2-9]{6}$')
);

create index if not exists trip_invites_trip_id_idx on public.trip_invites(trip_id);
create index if not exists trip_invites_code_idx on public.trip_invites(code);

drop trigger if exists trip_invites_set_updated_at on public.trip_invites;
create trigger trip_invites_set_updated_at
before update on public.trip_invites
for each row execute function public.set_updated_at();

alter table public.trip_invites enable row level security;

drop policy if exists "trip owners can view invites" on public.trip_invites;
create policy "trip owners can view invites"
on public.trip_invites for select
to authenticated
using (public.is_trip_owner(trip_id));

drop policy if exists "trip owners can create invites" on public.trip_invites;
create policy "trip owners can create invites"
on public.trip_invites for insert
to authenticated
with check (public.is_trip_owner(trip_id) and created_by = auth.uid());

drop policy if exists "trip owners can revoke invites" on public.trip_invites;
create policy "trip owners can revoke invites"
on public.trip_invites for update
to authenticated
using (public.is_trip_owner(trip_id))
with check (public.is_trip_owner(trip_id));

drop policy if exists "trip owners can delete trips" on public.trips;
create policy "trip owners can delete trips"
on public.trips for delete
to authenticated
using (owner_id = auth.uid());

drop policy if exists "trip admins can update trips" on public.trips;
create policy "trip admins can update trips"
on public.trips for update
to authenticated
using ((public.is_trip_admin(id) or owner_id = auth.uid()) and archived_at is null)
with check (public.is_trip_admin(id) or owner_id = auth.uid());

drop policy if exists "members can leave trips" on public.trip_members;
create policy "members can leave trips"
on public.trip_members for update
to authenticated
using (user_id = auth.uid() and removed_at is null and role <> 'owner')
with check (user_id = auth.uid() and role <> 'owner' and removed_at is not null);

create or replace function public.join_trip_with_invite(
  invite_code text,
  member_display_name text
)
returns table (trip_id uuid)
language plpgsql
security definer
set search_path = public
as $$
declare
  invite_row public.trip_invites%rowtype;
  existing_member_id uuid;
  clean_display_name text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select *
  into invite_row
  from public.trip_invites ti
  where ti.code = upper(trim(invite_code))
    and ti.revoked_at is null
  limit 1;

  if invite_row.id is null then
    raise exception 'Invite code is invalid';
  end if;

  select tm.id
  into existing_member_id
  from public.trip_members tm
  where tm.trip_id = invite_row.trip_id
    and tm.user_id = auth.uid()
    and tm.removed_at is null
  limit 1;

  if existing_member_id is null then
    clean_display_name := nullif(trim(member_display_name), '');

    insert into public.trip_members (
      trip_id,
      user_id,
      display_name,
      role,
      invited_by,
      joined_at
    )
    values (
      invite_row.trip_id,
      auth.uid(),
      coalesce(clean_display_name, 'Traveler'),
      'member',
      invite_row.created_by,
      now()
    );
  end if;

  return query select invite_row.trip_id;
end;
$$;

grant execute on function public.join_trip_with_invite(text, text) to authenticated;
