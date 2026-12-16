begin;
set local lock_timeout = '5s';

-- Performance reviews were removed from the application. Teams stay.
drop function public.review_save(uuid,uuid,integer,jsonb);
drop function public.review_share(uuid,uuid,integer);
drop function public.review_acknowledge(uuid,uuid,text);
drop table public.performance_reviews;

notify pgrst, 'reload schema';
commit;
