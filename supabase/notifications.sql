-- TeamUp: notify about request replies and new startups.
-- Run ONCE in the Supabase SQL Editor, after push.sql and onboarding.sql.

begin;

-- Like private.send_push, but for many people in one call.
create function private.send_push_many(people uuid[], title text, body text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  tokens text[];
  secret text;
begin
  select array_agg(t.token) into tokens from public.push_tokens t where t.user_id = any (people);
  select s.decrypted_secret into secret from vault.decrypted_secrets s where s.name = 'push_secret';
  if tokens is null or secret is null then
    return;
  end if;
  perform net.http_post(
    url := 'https://lskligmauugcoemytfxh.supabase.co/functions/v1/push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    body := jsonb_build_object('tokens', tokens, 'title', title, 'body', body)
  );
exception when others then
  raise warning 'push failed: %', sqlerrm;
end;
$$;

-- Tells the sender when their request is answered.
create function private.on_request_answered() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  answered_by text := (select p.name from public.profiles p where p.id = new.receiver_id);
begin
  if new.status = 'accepted' then
    perform private.send_push(new.sender_id, 'Request accepted 🎉', answered_by || ' accepted. You can chat now.');
  else
    perform private.send_push(new.sender_id, 'Request answered', answered_by || ' did not accept this time.');
  end if;
  return new;
end;
$$;

create trigger push_request_answered after update of status on public.connections
  for each row when (old.status = 'pending' and new.status in ('accepted', 'declined'))
  execute function private.on_request_answered();

-- When each founder last caused a "new startup" notification, so deleting and re-posting cannot spam people.
create table private.startup_notices (
  founder_id uuid primary key references public.profiles (id) on delete cascade,
  sent_at timestamptz not null default now()
);
alter table private.startup_notices enable row level security;

-- Tells people who could join: same city or a shared industry. At most once a week per founder.
create function private.on_new_startup() returns trigger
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
      and not exists (
        select 1 from public.blocks b
        where (b.blocker_id = p.id and b.blocked_id = founder.id)
           or (b.blocker_id = founder.id and b.blocked_id = p.id)
      )
    order by p.created_at desc
    limit 500
  ) x;
  perform private.send_push_many(people, 'New startup: ' || new.name, left(new.one_liner, 100));
  return new;
exception when others then
  raise warning 'new startup notice failed: %', sqlerrm;
  return new;
end;
$$;

create trigger push_new_startup after insert on public.startups
  for each row execute function private.on_new_startup();

revoke execute on function private.send_push_many(uuid[], text, text) from public;
revoke execute on function private.on_request_answered() from public;
revoke execute on function private.on_new_startup() from public;

commit;
