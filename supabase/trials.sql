-- TeamUp trial projects. Run ONCE in the Supabase SQL Editor, after schema.sql.

begin;

create table public.trials (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references public.connections (id) on delete cascade,
  proposer_id uuid not null references public.profiles (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 100),
  description text not null check (char_length(btrim(description)) between 1 and 1000),
  deadline date not null,
  status text not null default 'proposed' check (status in ('proposed', 'accepted', 'cancelled', 'completed')),
  proposer_done boolean not null default false,
  other_done boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.trial_reviews (
  trial_id uuid not null references public.trials (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  stars smallint not null check (stars between 1 and 5),
  comment text not null default '' check (char_length(comment) <= 300),
  primary key (trial_id, reviewer_id)
);

-- One active trial per connection.
create unique index trials_one_active on public.trials (connection_id) where status in ('proposed', 'accepted');
create index trials_by_connection on public.trials (connection_id);

-- Permissions: people read and create directly; status changes go through the functions below.
revoke all on public.trials, public.trial_reviews from anon, authenticated;
grant select, insert (connection_id, proposer_id, title, description, deadline) on public.trials to authenticated;
grant select, insert (trial_id, reviewer_id, stars, comment) on public.trial_reviews to authenticated;

alter table public.trials enable row level security;
alter table public.trial_reviews enable row level security;

create policy "Read own trials" on public.trials for select to authenticated
  using (private.can_chat(connection_id));
create policy "Propose trial" on public.trials for insert to authenticated
  with check (
    proposer_id = (select auth.uid())
    and private.can_chat(connection_id)
    and deadline - (now() at time zone 'Asia/Kolkata')::date between 7 and 14
  );

-- The trials policy above already limits these to the two people in the trial.
create policy "Read reviews" on public.trial_reviews for select to authenticated
  using (exists (select 1 from public.trials t where t.id = trial_id));
create policy "Review a completed trial" on public.trial_reviews for insert to authenticated
  with check (
    reviewer_id = (select auth.uid())
    and exists (select 1 from public.trials t where t.id = trial_id and t.status = 'completed')
  );

-- Only the person who did NOT propose the trial can accept it.
create function public.accept_trial(trial uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.trials t set status = 'accepted'
  where t.id = trial and t.status = 'proposed'
    and t.proposer_id <> (select auth.uid()) and private.can_chat(t.connection_id);
  if not found then raise exception 'This trial has changed. Please refresh.'; end if;
end;
$$;

-- Decline, withdraw, or cancel: either person, until the trial is complete.
create function public.cancel_trial(trial uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.trials t set status = 'cancelled'
  where t.id = trial and t.status in ('proposed', 'accepted') and private.can_chat(t.connection_id);
  if not found then raise exception 'This trial has changed. Please refresh.'; end if;
end;
$$;

-- Marks only the caller's side complete. When both sides are, the trial is completed.
create function public.complete_trial(trial uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.trials t set
    proposer_done = t.proposer_done or t.proposer_id = (select auth.uid()),
    other_done = t.other_done or t.proposer_id <> (select auth.uid()),
    status = case
      when (t.proposer_done or t.proposer_id = (select auth.uid()))
       and (t.other_done or t.proposer_id <> (select auth.uid())) then 'completed'
      else t.status end
  where t.id = trial and t.status = 'accepted' and private.can_chat(t.connection_id);
  if not found then raise exception 'This trial has changed. Please refresh.'; end if;
end;
$$;

revoke execute on function public.accept_trial(uuid) from public, anon;
revoke execute on function public.cancel_trial(uuid) from public, anon;
revoke execute on function public.complete_trial(uuid) from public, anon;
grant execute on function public.accept_trial(uuid) to authenticated;
grant execute on function public.cancel_trial(uuid) to authenticated;
grant execute on function public.complete_trial(uuid) to authenticated;

commit;
