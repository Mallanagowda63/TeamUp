-- TeamUp reports with recent chat messages. Run ONCE in the Supabase SQL Editor, after schema.sql.
-- Review reports in Table Editor > reports. App users can never read this table.

begin;

-- A copy of recent messages, only when the reporter chose to attach them.
alter table public.reports add column messages jsonb;

-- Reports now go only through the function below, so attached messages cannot be faked.
revoke insert on public.reports from authenticated;
drop policy "Create report" on public.reports;

create function public.report_user(person uuid, reason text, attach_messages boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  chat jsonb;
begin
  if person = me then
    raise exception 'You cannot report yourself.';
  end if;
  if attach_messages then
    -- Last 20 messages of the accepted chat between these two people, oldest first.
    select jsonb_agg(jsonb_build_object('from', x.sender, 'text', x.body, 'sent_at', x.created_at) order by x.created_at)
    into chat
    from (
      select case when m.sender_id = me then 'reporter' else 'reported' end as sender, m.body, m.created_at
      from public.messages m
      join public.connections c on c.id = m.connection_id
      where c.status = 'accepted'
        and ((c.sender_id = me and c.receiver_id = person) or (c.sender_id = person and c.receiver_id = me))
      order by m.created_at desc
      limit 20
    ) x;
  end if;
  insert into public.reports (reporter_id, reported_id, reason, messages)
  values (me, person, btrim(report_user.reason), chat);
end;
$$;
revoke execute on function public.report_user(uuid, text, boolean) from public, anon;
grant execute on function public.report_user(uuid, text, boolean) to authenticated;

commit;
