-- Les réponses sont privées, sauf pour les responsables/gestionnaires
-- qui disposent déjà de la gestion des sondages.
alter policy sondages_dispo_reponses_lire
on public.sondages_dispo_reponses
to authenticated
using (
  (select auth.uid()) is not null
  and exists (
    select 1 from public.equipe e
    where lower(btrim(e.email)) = lower(btrim((select auth.jwt()) ->> 'email'))
      and (
        lower(btrim(sondages_dispo_reponses.email)) = lower(btrim(e.email))
        or coalesce(e.responsable,false)
        or coalesce(e.gestionnaire,false)
      )
  )
);

-- Les deux tâches automatiques peuvent révéler les non-votants.
-- Elles restent accessibles au serveur et au cron postgres.
revoke execute on function public.relancer_sondages_dispo() from public, anon, authenticated;
revoke execute on function public.prendre_push_sondages_dispo() from public, anon, authenticated;
grant execute on function public.relancer_sondages_dispo() to service_role;
grant execute on function public.prendre_push_sondages_dispo() to service_role;
