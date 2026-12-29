-- Trigger queues one immediate HTTP call per proposal transaction; pg_net sends after commit.
-- The authorized existing cron credential is used internally; it is never returned or stored in source.
create or replace function fk_offres.declencher_push_proposition()
returns trigger language plpgsql security definer set search_path to ''
as $$
declare jeton text;
begin
  if new.type is distinct from 'proposition' or current_setting('fk_offres.push_demande',true)='1' then return new; end if;
  select (regexp_match(j.command,'Bearer ([A-Za-z0-9._-]+)'))[1] into jeton
  from cron.job j where j.jobname='fk_push_reponses_offres' and j.active limit 1;
  if jeton is null then return new; end if;
  perform set_config('fk_offres.push_demande','1',true);
  perform net.http_post(
    url=>'https://shyrdgepnvqszevbowmc.supabase.co/functions/v1/notifier',
    headers=>jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||jeton),
    body=>jsonb_build_object('type','PUSH_OFFRES'),timeout_milliseconds=>30000);
  return new;
exception when others then
  -- The proposal stays saved; minute cron remains the fallback.
  return new;
end $$;
revoke all on function fk_offres.declencher_push_proposition() from public, anon, authenticated;
drop trigger if exists fk_declencher_push_proposition on public.notifications_app;
create trigger fk_declencher_push_proposition after insert on public.notifications_app
for each row when (new.type='proposition') execute function fk_offres.declencher_push_proposition();

-- Change only the condition and timeout of the existing scheduled jobs, retaining credentials and cadence.
do $$
declare j record; nouv text;
begin
  select jobid,command into j from cron.job where jobname='fk_push_reponses_offres';
  if not found then raise exception 'Cron propositions introuvable'; end if;
  nouv:=regexp_replace(j.command,'(?i)where exists \(select 1 from fk_offres\.avis_chef a join public\.notifications_app n using\(id\) where n\.cree_le>now\(\)-interval ''2 hours''\)\s*;?\s*$','where fk_offres.push_a_traiter();');
  if nouv=j.command and position('fk_offres.push_a_traiter()' in j.command)=0 then raise exception 'Condition cron inattendue'; end if;
  if nouv<>j.command then perform cron.alter_job(j.jobid,command=>nouv);end if;
  select jobid,command into j from cron.job where jobname='rappels';
  if not found then raise exception 'Cron rappels introuvable'; end if;
  nouv:=regexp_replace(j.command,'timeout_milliseconds\s*:?=\s*''?5000''?','timeout_milliseconds:=30000');
  if nouv=j.command and position('timeout_milliseconds:=30000' in j.command)=0 then raise exception 'Timeout cron inattendu'; end if;
  if nouv<>j.command then perform cron.alter_job(j.jobid,command=>nouv);end if;
end $$;
notify pgrst,'reload schema';