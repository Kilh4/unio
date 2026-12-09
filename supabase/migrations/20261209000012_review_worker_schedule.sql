-- Runs the review-worker edge function every minute, but only when there is work:
-- uploads waiting for the automatic check, or emails waiting to be sent.
--
-- Needs two Vault secrets (created once, not stored in git):
--   select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/review-worker', 'review_worker_url');
--   select vault.create_secret(encode(gen_random_bytes(32), 'hex'), 'review_worker_secret');
-- The edge function checks the header with public.worker_secret_ok(), so the secret lives only in Vault.
-- (Setting a WORKER_SECRET edge function secret with the same value also works.)
--
-- pg_cron and pg_net only exist on Supabase; on a plain Postgres (local tests) this migration does nothing.
create or replace function public.worker_secret_ok(p_secret text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_expected text;
begin
  if p_secret is null or length(p_secret) < 32 then
    return false;
  end if;
  if not exists (select 1 from pg_namespace where nspname = 'vault') then
    return false;
  end if;
  execute 'select decrypted_secret from vault.decrypted_secrets where name = $1'
    into v_expected using 'review_worker_secret';
  return v_expected is not null and v_expected = p_secret;
end;
$$;
revoke execute on function public.worker_secret_ok(text) from public, anon, authenticated;
grant execute on function public.worker_secret_ok(text) to service_role;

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
