-- TeamUp Notifications tab, profile views and new matching people.
-- Run ONCE in the Supabase SQL Editor, after notifications.sql.

begin;

-- The list shown in the Notifications tab. Only the database adds rows.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('request', 'answer', 'startup', 'view', 'joined')),
  title text not null,
  body text not null,
  person_id uuid references public.profiles (id) on delete cascade, -- empty for profile views: they stay anonymous
  startup_id uuid references public.startups (id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index notifications_by_user on public.notifications (user_id, created_at desc);

revoke all on public.notifications from anon, authenticated;
grant select, update (read_at) on public.notifications to authenticated;
alter table public.notifications enable row level security;

create policy "Read own notifications" on public.notifications for select to authenticated
  using (user_id = (select auth.uid()) and (person_id is null or not private.blocked_with(person_id)));
create policy "Mark own notifications read" on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Saves a notification for each person and sends the push. A failure never blocks the original action.
create function private.notify(people uuid[], kind text, title text, body text, person uuid, startup uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, kind, title, body, person_id, startup_id)
  select u, notify.kind, notify.title, notify.body, notify.person, notify.startup from unnest(people) u;
  perform private.send_push_many(people, notify.title, notify.body);
exception when others then
  raise warning 'notify failed: %', sqlerrm;
end;
$$;

-- Limits busy kinds of notification to one per person per day. Returns who may be notified now.
create table private.notice_log (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  sent_at timestamptz not null default now(),
  primary key (user_id, kind)
);
alter table private.notice_log enable row level security;

create function private.once_a_day(people uuid[], notice text) returns uuid[]
language plpgsql security definer set search_path = '' as $$
declare
  allowed uuid[];
begin
  with logged as (
    insert into private.notice_log as l (user_id, kind)
    select u, notice from unnest(people) u
    on conflict (user_id, kind) do update set sent_at = now() where l.sent_at < now() - interval '1 day'
    returning l.user_id
  )
  select array_agg(user_id) into allowed from logged;
  return allowed;
end;
$$;

-- ---------- Requests, answers and startups also go into the list ----------

create or replace function private.on_new_connection() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.notify(
    array[new.receiver_id], 'request', 'New request',
    (select p.name from public.profiles p where p.id = new.sender_id) || ' wants to connect with you',
    new.sender_id, new.startup_id
  );
  return new;
end;
$$;

create or replace function private.on_request_answered() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  answered_by text := (select p.name from public.profiles p where p.id = new.receiver_id);
begin
  if new.status = 'accepted' then
    perform private.notify(array[new.sender_id], 'answer', 'Request accepted 🎉',
      answered_by || ' accepted. You can chat now.', new.receiver_id, new.startup_id);
  else
    perform private.notify(array[new.sender_id], 'answer', 'Request answered',
      answered_by || ' did not accept this time.', new.receiver_id, new.startup_id);
  end if;
  return new;
end;
$$;

create or replace function private.on_new_startup() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  founder public.profiles;
  people uuid[];
begin
  insert into private.startup_notices as n (founder_id) values (new.founder_id)
  on conflict (founder_id) do update set sent_at = now() where n.sent_at < now() - interval '7 days';
  if not found then
    return new;
  end if;
  select * into founder from public.profiles p where p.id = new.founder_id;
  select array_agg(x.id) into people from (
    select p.id from public.profiles p
    where p.id <> founder.id
      and (p.role <> 'Founder' or p.solo_founder)
      and ((p.city = founder.city and p.city <> 'Other')
        or array_remove(p.industries, 'Other') && founder.industries)
      and not private.blocked_with(p.id)
    order by p.created_at desc
    limit 500
  ) x;
  perform private.notify(people, 'startup', 'New startup: ' || new.name, left(new.one_liner, 100),
    new.founder_id, new.id);
  return new;
exception when others then
  raise warning 'new startup notice failed: %', sqlerrm;
  return new;
end;
$$;

-- ---------- A new matching person joined ----------

-- Runs when someone finishes the questions for the first time. Once per person, ever.
create table private.joined_notices (
  user_id uuid primary key references public.profiles (id) on delete cascade
);
alter table private.joined_notices enable row level security;

create function private.on_person_joined() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  people uuid[];
begin
  insert into private.joined_notices (user_id) values (new.id) on conflict do nothing;
  if not found then
    return new;
  end if;
  select array_agg(x.id) into people from (
    select p.id from public.profiles p
    where p.id <> new.id
      and p.city = new.city and p.city <> 'Other'
      and array_remove(p.industries, 'Other') && new.industries
      and (p.role <> new.role or p.role = 'Both' or (p.solo_founder and new.solo_founder))
      and not private.blocked_with(p.id)
    order by p.created_at desc
    limit 500
  ) x;
  perform private.notify(private.once_a_day(people, 'joined'), 'joined', 'New like-minded person in ' || new.city,
    new.name || ' joined as a ' || case new.role when 'Both' then 'founder and builder' else lower(new.role) end,
    new.id, null);
  return new;
exception when others then
  raise warning 'joined notice failed: %', sqlerrm;
  return new;
end;
$$;

create trigger push_person_joined after update of start_when on public.profiles
  for each row when (old.start_when is null and new.start_when is not null)
  execute function private.on_person_joined();

-- ---------- Profile views ----------

-- Who opened whose profile. Private: nobody can read this list through the app.
create table private.profile_views (
  viewer_id uuid not null references public.profiles (id) on delete cascade,
  person_id uuid not null references public.profiles (id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (viewer_id, person_id)
);
alter table private.profile_views enable row level security;

-- The app calls this when a profile opens. Each viewer counts once a week, and the person
-- hears about views at most once a day, without the viewer's name.
create function public.record_view(person uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  viewer_role text := (select p.role from public.profiles p where p.id = (select auth.uid()));
begin
  if viewer_role is null or person = (select auth.uid()) or private.blocked_with(person)
    or not exists (select 1 from public.profiles p where p.id = person) then
    return;
  end if;
  insert into private.profile_views as v (viewer_id, person_id) values ((select auth.uid()), person)
  on conflict (viewer_id, person_id) do update set viewed_at = now()
    where v.viewed_at < now() - interval '7 days';
  if not found then
    return;
  end if;
  perform private.notify(private.once_a_day(array[person], 'view'), 'view', 'Your profile was viewed',
    case viewer_role when 'Founder' then 'A founder' when 'Builder' then 'A builder' else 'A founder and builder' end
      || ' looked at your profile', null, null);
end;
$$;

revoke execute on function private.notify(uuid[], text, text, text, uuid, uuid) from public;
revoke execute on function private.once_a_day(uuid[], text) from public;
revoke execute on function private.on_person_joined() from public;
revoke execute on function public.record_view(uuid) from public, anon;
grant execute on function public.record_view(uuid) to authenticated;

commit;
