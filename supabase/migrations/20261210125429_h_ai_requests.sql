begin;
set local lock_timeout = '5s';

-- Phase H: every question sent to the AI is recorded (audit and cost control). Additive only.
create table public.ai_requests (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles(id) on delete cascade,
  question text not null check (char_length(question) between 3 and 1000),
  answer text check (char_length(answer) <= 40000),
  model text,
  input_tokens integer,
  output_tokens integer,
  created_at timestamptz not null default now()
);
create index ai_requests_actor_idx on public.ai_requests (actor_id, created_at desc);

alter table public.ai_requests enable row level security;
revoke all on public.ai_requests from anon, authenticated;
grant select on public.ai_requests to authenticated;
grant all on public.ai_requests to service_role;
create policy ai_requests_read on public.ai_requests for select to authenticated
  using (atomx_okr_private.is_active_owner());

notify pgrst, 'reload schema';
commit;
