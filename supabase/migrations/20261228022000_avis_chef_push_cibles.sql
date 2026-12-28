-- L'API Supabase exige un DELETE ciblé. Ne prendre que les avis du responsable.
do $migration$
declare d text;
begin
 select pg_get_functiondef('public.fk_push_propositions()'::regprocedure) into d;
 if strpos(d,'delete from fk_offres.avis_chef returning id')=0 then
   raise exception 'Vérifier la définition de fk_push_propositions';
 end if;
 execute replace(d,'delete from fk_offres.avis_chef returning id',$cible$delete from fk_offres.avis_chef a
 where exists (
   select 1 from public.notifications_app n
   join auth.users u on lower(u.email)=lower(n.destinataire_email)
   join fk_offres.chef c on c.uid=u.id
   where n.id=a.id and n.cree_le<=now() and u.deleted_at is null
 ) returning a.id$cible$);
end $migration$;
