-- Test transactionnel sans envoi réseau. Attendu : 2 prises, 0 doublon.
begin;
select fk_offres.message(uid,'Test refuse Zoey le 23/01.') from fk_offres.chef;
select fk_offres.message(uid,'Test accepte Elsa le 23/01.') from fk_offres.chef;
update public.notifications_app set lue_le=now() where cree_le=now() and message like 'Test %';
set local role service_role;
do $$ begin
 if pg_get_functiondef('public.fk_push_propositions()'::regprocedure) ~* 'delete from fk_offres.avis_chef[[:space:]]+returning' then raise exception 'Suppression non ciblée refusée par API';end if;
end $$;
create temp table essai as select * from public.fk_push_propositions();
select count(*) filter(where contenu like 'Test %') as prises,(select count(*) from public.fk_push_propositions() where contenu like 'Test %') as doublons from essai;
rollback;
