create or replace function public.transfer_trip_ownership(
  target_trip_id uuid,
  new_owner_member_id uuid
)
returns table (trip_id uuid)
language plpgsql
security definer
set search_path = public
as $$
declare
  target_member public.trip_members%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not public.is_trip_owner(target_trip_id) then
    raise exception 'Only the current owner can transfer ownership';
  end if;

  select *
  into target_member
  from public.trip_members tm
  where tm.id = new_owner_member_id
    and tm.trip_id = target_trip_id
    and tm.user_id is not null
    and tm.removed_at is null
  limit 1;

  if target_member.id is null then
    raise exception 'New owner must be an active trip member';
  end if;

  update public.trips
  set owner_id = target_member.user_id
  where id = target_trip_id;

  update public.trip_members
  set role = 'member'
  where trip_id = target_trip_id
    and user_id = auth.uid()
    and removed_at is null;

  update public.trip_members
  set role = 'owner'
  where id = target_member.id;

  return query select target_trip_id;
end;
$$;

grant execute on function public.transfer_trip_ownership(uuid, uuid) to authenticated;
