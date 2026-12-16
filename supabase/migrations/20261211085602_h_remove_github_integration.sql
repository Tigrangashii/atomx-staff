begin;
set local lock_timeout = '5s';

-- The GitHub integration was dropped before it ever reached production.
-- Both tables were empty. work_items.github_url is left in place, unused.
drop function public.integration_record_github(text,text,jsonb);
drop table public.work_item_links;
drop table public.integration_deliveries;

notify pgrst, 'reload schema';
commit;
