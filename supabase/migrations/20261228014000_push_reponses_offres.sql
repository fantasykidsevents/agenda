-- Réutiliser la prise atomique des avis et la tâche authentifiée existante.
do $migration$
declare d text; appel text;
begin
 select pg_get_functiondef(oid) into strict d from pg_proc
 where pronamespace='public'::regnamespace and proname='fk_offre_animation';
 if strpos(d,'Une prestation a été déclinée. Consulte ton accueil.')=0 then raise exception 'Réponse non reconnue'; end if;
 execute replace(d,$a$perform fk_offres.message(chef,'Une prestation a été déclinée. Consulte ton accueil.');$a$,
 $b$perform fk_offres.message(chef,coalesce((select prenom from public.equipe where id=t.membre),'Un membre')||' refuse '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');$b$);
 select pg_get_functiondef('public.fk_push_propositions()'::regprocedure) into d;
 if strpos(d,'where n.lue_le is null and')=0 then raise exception 'File non reconnue'; end if;
 execute replace(d,'where n.lue_le is null and',
 $a$where (n.lue_le is null or n.message like '% accepte %' or n.message like '% refuse %') and$a$);
 select command into strict appel from cron.job where jobname='rappels';
 appel:=replace(replace(appel,'"RAPPELS"','"PUSH_OFFRES"'),'''5000''','''30000''');
 if strpos(appel,'"PUSH_OFFRES"')=0 or strpos(appel,'30000')=0 then raise exception 'Planificateur non reconnu'; end if;
 perform cron.schedule('fk_push_reponses_offres','* * * * *',
   rtrim(appel,E'; \r\n\t')||' where exists (select 1 from fk_offres.avis_chef a join public.notifications_app n using(id) where n.cree_le>now()-interval ''2 hours'')');
end $migration$;
