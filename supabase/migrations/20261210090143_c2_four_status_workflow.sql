-- One simple workflow for every category: Backlog -> In Progress -> In Review -> Done.
-- Existing items are mapped onto the nearest of the four statuses; no row is removed.
begin;
set local lock_timeout = '5s';

update public.work_workflows set statuses = array['backlog','in_progress','review','done'];

update public.work_items set
  status = case when status = 'ready' then 'backlog' else 'review' end,
  revision = revision + 1,
  updated_at = now()
where status in ('ready','code_review','qa','approval','ready_for_release','deployed');

commit;
