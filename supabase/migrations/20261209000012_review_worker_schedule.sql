-- Runs the review-worker edge function every minute, but only when there is work:
-- uploads waiting for the automatic check, or emails waiting to be sent.
--
-- Needs two Vault secrets (created once, not stored in git):
--   select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/review-worker', 'review_worker_url');
--   select vault.create_secret('<same value as the WORKER_SECRET edge function secret>', 'review_worker_secret');
--
-- pg_cron and pg_net only exist on Supabase; on a plain Postgres (local tests) this migration does nothing.
do $migration$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
     or not exists (select 1 from pg_available_extensions where name = 'pg_net') then
    raise notice 'pg_cron or pg_net not available: review-worker schedule skipped';
    return;
  end if;
  create extension if not exists pg_cron;
  create extension if not exists pg_net;
  perform cron.schedule('review-worker', '* * * * *', $job$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'review_worker_url'),
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-worker-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'review_worker_secret')),
      body := '{}'::jsonb,
      timeout_milliseconds := 60000)
    where exists (select 1 from public.resources where review_status = 'pending')
       or exists (select 1 from public.email_outbox where status = 'queued');
  $job$);
end $migration$;
