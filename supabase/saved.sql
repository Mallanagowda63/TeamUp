-- TeamUp saved startups and builders. Run ONCE in the Supabase SQL Editor, after schema.sql.

begin;

create table public.saved (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  startup_id uuid references public.startups (id) on delete cascade,
  profile_id uuid references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (num_nonnulls(startup_id, profile_id) = 1), -- a startup or a builder, not both
  check (user_id <> profile_id),
  unique (user_id, startup_id),
  unique (user_id, profile_id)
);

revoke all on public.saved from anon, authenticated;
grant select, insert (user_id, startup_id, profile_id), delete on public.saved to authenticated;

alter table public.saved enable row level security;

create policy "Read own saved" on public.saved for select to authenticated
  using (user_id = (select auth.uid()));
create policy "Save for yourself" on public.saved for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "Remove own saved" on public.saved for delete to authenticated
  using (user_id = (select auth.uid()));

commit;
