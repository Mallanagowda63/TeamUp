-- TeamUp Discover ranking. Run ONCE in the Supabase SQL Editor, after onboarding.sql.

begin;

-- When each person last opened the app. In the private schema, so other users cannot read it.
create table private.activity (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  last_seen timestamptz not null default now()
);
alter table private.activity enable row level security;

create function public.touch_activity() returns void
language sql security definer set search_path = '' as $$
  insert into private.activity (user_id)
  select p.id from public.profiles p where p.id = (select auth.uid())
  on conflict (user_id) do update set last_seen = now();
$$;
revoke execute on function public.touch_activity() from public, anon;
grant execute on function public.touch_activity() to authenticated;

create function private.active_recently(person uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.activity a where a.user_id = person and a.last_seen > now() - interval '7 days');
$$;

-- Scores everyone the logged-in user may see. kind: 'startups', 'builders' or 'founders'.
-- Runs with the user's own permissions, so block rules still hide people.
-- Reasons are short codes such as 'industry:Ed-tech'; the app turns them into text.
create function private.ranked(kind text)
returns table (person_id uuid, startup_id uuid, person_city text, score int, reasons text[])
language sql stable set search_path = '' as $$
  with me as (
    select p.*, p.solo_founder and p.role = 'Founder' as solo,
      array(
        select distinct s from public.startups st
        join public.startup_roles r on r.startup_id = st.id
        cross join unnest(r.skills) s
        where st.founder_id = p.id
      ) as needs
    from public.profiles p where p.id = (select auth.uid())
  ),
  posts as (
    select st.id, st.founder_id, count(r.id) > 0 as has_roles,
      coalesce(array_agg(distinct s) filter (where s is not null), '{}') as needs
    from public.startups st
    left join public.startup_roles r on r.startup_id = st.id
    left join lateral unnest(r.skills) s on true
    group by st.id, st.founder_id
  ),
  pairs as (
    select me as m, p as p, me.solo as my_solo, post.id as post_id, coalesce(post.has_roles, false) as has_roles,
      case
        when me.solo and p.solo_founder and p.role = 'Founder' then 25
        when me.solo and p.role <> 'Founder' and 'A startup to join' = any (p.looking_for) then 25
        when p.solo_founder and p.role = 'Founder' and me.role <> 'Founder'
          and 'A startup to join' = any (me.looking_for) then 25
        when me.role = 'Both' or p.role = 'Both' or me.role <> p.role then 20
      end as fit,
      -- Which skills are needed, and who has them
      case when kind = 'startups' or (kind = 'founders' and cardinality(me.needs) = 0)
        then coalesce(post.needs, '{}') else me.needs end as need,
      case when kind = 'startups' or (kind = 'founders' and cardinality(me.needs) = 0)
        then me.skills else p.skills end as have,
      kind = 'startups' or (kind = 'founders' and cardinality(me.needs) = 0) as i_help,
      array_position(array['Student', '0–2 years', '3–5 years', '5+ years'], me.experience) as my_level,
      array_position(array['Student', '0–2 years', '3–5 years', '5+ years'], p.experience) as their_level
    from me
    join public.profiles p on p.id <> me.id
    left join posts post on post.founder_id = p.id
    where case kind
      when 'startups' then post.id is not null and p.role <> 'Builder'
      when 'builders' then p.role <> 'Founder'
      when 'founders' then p.role <> 'Builder'
      else false end
  ),
  parts as (
    select pr.*,
      array(select unnest(need) intersect select unnest(have) order by 1) as matched,
      array(
        select unnest((m).industries) intersect select unnest((p).industries)
        except select 'Other' order by 1
      ) as shared,
      (select coalesce(avg(case wish
          when 'Co-founder' then ('Co-founder' = any ((p).open_to) or 'Co-founder' = any ((p).looking_for))::int
          when 'Team members' then ((p).role <> 'Founder' and (p).open_to && array['Team member', 'Part-time', 'Intern'])::int
          when 'A startup to join' then has_roles::int
          when 'Mentor' then coalesce((p).experience = '5+ years', false)::int
        end), 0) from unnest((m).looking_for) wish) as wishes
    from pairs pr
    where fit is not null
  ),
  points as (
    select pt.*,
      case when cardinality(need) = 0 then 0
        else 25.0 * cardinality(matched) / (select count(distinct n) from unnest(need) n) end as skill_points,
      case when cardinality(shared) > 0 then 15 else 0 end as industry_points,
      case when (m).commitment = (p).commitment then 15 else 0 end as time_points,
      10 * wishes as wish_points,
      case when (m).start_when = (p).start_when then 5 else 0 end as start_points,
      case abs(my_level - their_level) when 0 then 5 when 1 then 3 when 2 then 1 when 3 then 5 else 0 end as level_points,
      case when (p).photo_url is not null and (p).bio <> '' and cardinality((p).skills) > 0
          and cardinality((p).wants) > 0 and cardinality((p).languages) > 0
          and ((p).linkedin_url is not null or (p).github_url is not null)
          and ((p).role = 'Founder' or cardinality((p).open_to) > 0) then 2 else 0 end
        + case when private.active_recently((p).id) then 1 else 0 end as boost
    from parts pt
  )
  select (p).id, post_id, (p).city,
    least(100, round(fit + skill_points + industry_points + time_points + wish_points
      + start_points + level_points + boost))::int,
    array(
      select code from (values
        (case when (m).city = (p).city and (p).city <> 'Other' then 'city' end, 15.5),
        (case when cardinality(matched) > 0
          then case when i_help then 'needs:' else 'has:' end || matched[1] end, skill_points),
        (case when cardinality(shared) > 0 then 'industry:' || shared[1] end, 15),
        (case when my_solo and (p).solo_founder and (p).role = 'Founder' then 'solo' end, 14),
        (case when time_points > 0 then 'time:' || (p).commitment end, 10),
        (case when start_points > 0 then 'start:' || (p).start_when end, 5)
      ) r (code, weight)
      where code is not null order by weight desc limit 2
    )
  from points;
$$;

-- One page (20) of Discover. city null = All India.
create function public.discover(
  kind text, city text, skills text[], commitment text, role_type text, industry text, page_start int
)
returns table (person jsonb, startup jsonb, score int, reasons text[], in_city boolean)
language sql stable set search_path = '' as $$
  with chosen as (
    select r.*, coalesce(r.person_city = discover.city, false) as local
    from private.ranked(discover.kind) r
    join public.profiles p on p.id = r.person_id
    where discover.kind in ('startups', 'builders')
      and (discover.commitment is null or p.commitment = discover.commitment)
      and (discover.industry is null or discover.industry = any (p.industries))
      and (coalesce(cardinality(discover.skills), 0) = 0 or case discover.kind
        when 'builders' then p.skills && discover.skills
        else exists (select 1 from public.startup_roles sr
          where sr.startup_id = r.startup_id and sr.skills && discover.skills) end)
      and (discover.role_type is null or case discover.kind
        when 'builders' then discover.role_type = any (p.open_to)
        else exists (select 1 from public.startup_roles sr
          where sr.startup_id = r.startup_id and sr.role_type = discover.role_type) end)
    order by local desc, r.score desc, r.person_id
    limit 20 offset greatest(discover.page_start, 0)
  )
  select to_jsonb(p), to_jsonb(st) || jsonb_build_object('startup_roles', (
      select coalesce(jsonb_agg(to_jsonb(sr)), '[]') from public.startup_roles sr where sr.startup_id = st.id
    )), c.score, c.reasons, c.local
  from chosen c
  join public.profiles p on p.id = c.person_id
  left join public.startups st on st.id = c.startup_id
  order by c.local desc, c.score desc, c.person_id;
$$;

-- Top 5 founders in a city. city null = All India.
create function public.like_minded(city text)
returns table (person jsonb, startup jsonb, score int, reasons text[], in_city boolean)
language sql stable set search_path = '' as $$
  with chosen as (
    select r.* from private.ranked('founders') r
    where like_minded.city is null or r.person_city = like_minded.city
    order by r.score desc, r.person_id limit 5
  )
  select to_jsonb(p), to_jsonb(st) || jsonb_build_object('startup_roles', (
      select coalesce(jsonb_agg(to_jsonb(sr)), '[]') from public.startup_roles sr where sr.startup_id = st.id
    )), c.score, c.reasons, like_minded.city is not null
  from chosen c
  join public.profiles p on p.id = c.person_id
  left join public.startups st on st.id = c.startup_id
  order by c.score desc, c.person_id;
$$;

revoke execute on function private.active_recently(uuid) from public;
revoke execute on function private.ranked(text) from public;
revoke execute on function public.discover(text, text, text[], text, text, text, int) from public, anon;
revoke execute on function public.like_minded(text) from public, anon;
grant execute on function private.active_recently(uuid) to authenticated;
grant execute on function private.ranked(text) to authenticated;
grant execute on function public.discover(text, text, text[], text, text, text, int) to authenticated;
grant execute on function public.like_minded(text) to authenticated;

create index profiles_city on public.profiles (city);
create index profiles_role on public.profiles (role);

commit;
