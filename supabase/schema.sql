-- TeamUp database. Paste ALL of this into Supabase > SQL Editor and press Run ONCE.

begin;

-- ---------- TABLES ----------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  photo_url text,
  city text not null,
  bio text not null default '' check (char_length(bio) <= 500),
  role text not null check (role in ('Founder', 'Builder', 'Both')),
  skills text[] not null default '{}',
  commitment text not null check (commitment in ('Full-time', 'Part-time', 'Weekends')),
  wants text[] not null default '{}' check (wants <@ array['Equity', 'Salary', 'Experience']),
  languages text[] not null default '{}',
  open_to text[] not null default '{}' check (open_to <@ array['Co-founder', 'Team member', 'Part-time', 'Intern']),
  linkedin_url text check (linkedin_url like 'https://%'),
  github_url text check (github_url like 'https://%'),
  created_at timestamptz not null default now()
);

create table public.startups (
  id uuid primary key default gen_random_uuid(),
  founder_id uuid not null unique references public.profiles (id) on delete cascade, -- one startup per founder
  name text not null check (char_length(name) between 1 and 80),
  one_liner text not null check (char_length(one_liner) between 1 and 140),
  description text not null default '' check (char_length(description) <= 2000),
  stage text not null check (stage in ('Idea', 'Prototype', 'Launched')),
  created_at timestamptz not null default now()
);

create table public.startup_roles (
  id uuid primary key default gen_random_uuid(),
  startup_id uuid not null references public.startups (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  role_type text not null check (role_type in ('Co-founder', 'Team member', 'Part-time', 'Intern')),
  skills text[] not null default '{}'
);

create table public.connections (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles (id) on delete cascade,
  receiver_id uuid not null references public.profiles (id) on delete cascade,
  startup_id uuid references public.startups (id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  check (sender_id <> receiver_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.connections (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table public.push_tokens (
  token text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade
);

create table public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  reported_id uuid not null references public.profiles (id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 1 and 1000),
  created_at timestamptz not null default now()
);

-- One connection per pair of people, whoever sent it.
create unique index connections_one_per_pair
  on public.connections (least(sender_id, receiver_id), greatest(sender_id, receiver_id));
create index connections_receiver on public.connections (receiver_id);
create index messages_by_chat on public.messages (connection_id, created_at);
create index startup_roles_startup on public.startup_roles (startup_id);

-- ---------- HELPER FUNCTIONS ----------
-- They live in a "private" schema that the app cannot call directly.

create schema private;
grant usage on schema private to authenticated;

-- True if the logged-in user and the other person have a block between them.
create function private.blocked_with(other uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.blocks
    where (blocker_id = (select auth.uid()) and blocked_id = other)
       or (blocker_id = other and blocked_id = (select auth.uid()))
  );
$$;

-- True if the startup belongs to this person.
create function private.owns_startup(startup uuid, person uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.startups where id = startup and founder_id = person);
$$;

-- True if the logged-in user is in this accepted, unblocked connection.
create function private.can_chat(connection uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.connections c
    where c.id = connection
      and c.status = 'accepted'
      and (select auth.uid()) in (c.sender_id, c.receiver_id)
      and not private.blocked_with(case when c.sender_id = (select auth.uid()) then c.receiver_id else c.sender_id end)
  );
$$;

revoke execute on all functions in schema private from public;
grant execute on all functions in schema private to authenticated;

-- Deletes the logged-in user's account and, through "on delete cascade", their data.
create function public.delete_account() returns void
language sql security definer set search_path = '' as $$
  delete from auth.users where id = (select auth.uid());
$$;
revoke execute on function public.delete_account() from public, anon;
grant execute on function public.delete_account() to authenticated;

-- ---------- BASIC PERMISSIONS ----------
-- Remove automatic access, then give logged-in users only what the app needs.

revoke all on public.profiles, public.startups, public.startup_roles, public.connections,
  public.messages, public.push_tokens, public.blocks, public.reports from anon, authenticated;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.startups, public.startup_roles to authenticated;
grant select, insert (sender_id, receiver_id, startup_id), update (status) on public.connections to authenticated;
grant select, insert (connection_id, sender_id, body) on public.messages to authenticated;
grant select, insert, update, delete on public.push_tokens to authenticated;
grant select, insert, delete on public.blocks to authenticated;
grant insert on public.reports to authenticated;

-- ---------- ROW LEVEL SECURITY ----------

alter table public.profiles enable row level security;
alter table public.startups enable row level security;
alter table public.startup_roles enable row level security;
alter table public.connections enable row level security;
alter table public.messages enable row level security;
alter table public.push_tokens enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;

create policy "Read profiles" on public.profiles for select to authenticated
  using (not private.blocked_with(id));
create policy "Create own profile" on public.profiles for insert to authenticated
  with check (id = (select auth.uid()));
create policy "Edit own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "Read startups" on public.startups for select to authenticated
  using (not private.blocked_with(founder_id));
create policy "Founders create own startup" on public.startups for insert to authenticated
  with check (
    founder_id = (select auth.uid())
    and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role in ('Founder', 'Both'))
  );
create policy "Edit own startup" on public.startups for update to authenticated
  using (founder_id = (select auth.uid())) with check (founder_id = (select auth.uid()));
create policy "Delete own startup" on public.startups for delete to authenticated
  using (founder_id = (select auth.uid()));

create policy "Read roles" on public.startup_roles for select to authenticated
  using (exists (select 1 from public.startups s where s.id = startup_id));
create policy "Add own roles" on public.startup_roles for insert to authenticated
  with check (private.owns_startup(startup_id, (select auth.uid())));
create policy "Edit own roles" on public.startup_roles for update to authenticated
  using (private.owns_startup(startup_id, (select auth.uid())))
  with check (private.owns_startup(startup_id, (select auth.uid())));
create policy "Delete own roles" on public.startup_roles for delete to authenticated
  using (private.owns_startup(startup_id, (select auth.uid())));

create policy "Read own connections" on public.connections for select to authenticated
  using (
    (select auth.uid()) in (sender_id, receiver_id)
    and not private.blocked_with(case when sender_id = (select auth.uid()) then receiver_id else sender_id end)
  );
create policy "Send request" on public.connections for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and not private.blocked_with(receiver_id)
    and (private.owns_startup(startup_id, sender_id) or private.owns_startup(startup_id, receiver_id))
  );
create policy "Receiver answers request" on public.connections for update to authenticated
  using (receiver_id = (select auth.uid()) and status = 'pending')
  with check (receiver_id = (select auth.uid()) and status in ('accepted', 'declined'));

create policy "Read chat" on public.messages for select to authenticated
  using (private.can_chat(connection_id));
create policy "Send message" on public.messages for insert to authenticated
  with check (sender_id = (select auth.uid()) and private.can_chat(connection_id));

create policy "Own push tokens" on public.push_tokens for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "Own blocks" on public.blocks for all to authenticated
  using (blocker_id = (select auth.uid())) with check (blocker_id = (select auth.uid()));

create policy "Create report" on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

-- ---------- REALTIME ----------

alter publication supabase_realtime add table public.messages, public.connections;

-- ---------- PROFILE PHOTOS ----------
-- Each user may only touch files inside a folder named after their own user id.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy "Own avatar files" on storage.objects for all to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

commit;
