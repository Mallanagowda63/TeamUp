-- TeamUp onboarding answers. Run ONCE in the Supabase SQL Editor, after schema.sql.
-- The existing profile rules cover these columns: everyone logged in can read, only you can edit yours.

begin;

alter table public.profiles
  add column solo_founder boolean not null default false,
  add column looking_for text[] not null default '{}'
    check (looking_for <@ array['Co-founder', 'Team members', 'Mentor', 'A startup to join']),
  add column industries text[] not null default '{}'
    check (industries <@ array['Tech / SaaS', 'Ed-tech', 'Fin-tech', 'Health', 'Agri-tech', 'E-commerce', 'Social impact', 'Other']),
  add column idea_stage text check (idea_stage in ('Idea', 'Prototype', 'Launched')),
  add column experience text check (experience in ('Student', '0–2 years', '3–5 years', '5+ years')),
  add column start_when text check (start_when in ('Right now', 'In 1–3 months', 'Just exploring'));

commit;
