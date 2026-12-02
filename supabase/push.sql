-- TeamUp push notifications. Run ONCE, after schema.sql.
-- Nothing is sent until the Vault secret "push_secret" exists and the "push" Edge Function is deployed.

begin;

create extension if not exists pg_net;

-- Saves this phone's notification address for the logged-in user.
-- Also moves it over if a different account logs in on the same phone.
create function public.register_push_token(new_token text) returns void
language sql security definer set search_path = '' as $$
  insert into public.push_tokens (token, user_id) values (new_token, (select auth.uid()))
  on conflict (token) do update set user_id = excluded.user_id;
$$;
revoke execute on function public.register_push_token(text) from public, anon;
grant execute on function public.register_push_token(text) to authenticated;

-- Asks the "push" Edge Function to notify one person. A failure here never blocks a request or message.
create function private.send_push(person uuid, title text, body text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  tokens text[];
  secret text;
begin
  select array_agg(t.token) into tokens from public.push_tokens t where t.user_id = person;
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

create function private.on_new_connection() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.send_push(
    new.receiver_id,
    'New request',
    (select p.name from public.profiles p where p.id = new.sender_id) || ' wants to connect with you'
  );
  return new;
end;
$$;

create function private.on_new_message() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.send_push(
    (select case when c.sender_id = new.sender_id then c.receiver_id else c.sender_id end
     from public.connections c where c.id = new.connection_id),
    (select p.name from public.profiles p where p.id = new.sender_id),
    left(new.body, 100)
  );
  return new;
end;
$$;

revoke execute on function private.send_push(uuid, text, text) from public;
revoke execute on function private.on_new_connection() from public;
revoke execute on function private.on_new_message() from public;

create trigger push_new_connection after insert on public.connections
  for each row execute function private.on_new_connection();
create trigger push_new_message after insert on public.messages
  for each row execute function private.on_new_message();

commit;
