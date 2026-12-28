-- Test transactionnel : aucun mail, aucune réservation conservée.
begin;
set local role service_role;
do $$
declare ev uuid; n int; ok boolean; i int;
begin
 select evenement_id,restantes into strict ev,n from public.places_evenements_calcul() where restantes>=2 limit 1;
 for i in 1..4 loop
 insert into public.reservations(evenement_id,source,nom,email,wix_submission_id,places,adultes,enfants,bebes)
 values(ev,'site','Test','test@example.invalid',gen_random_uuid()::text,
 case i when 1 then n+1 when 2 then n else 1 end,
 case i when 1 then n+1 when 2 then n when 4 then null else 1 end,0,1)
 returning confirmee_le is not null into ok;
 if ok is distinct from (i=2) then raise exception 'Échec cas %',i;end if;
 if i=1 then delete from public.reservations where evenement_id=ev and email='test@example.invalid' and created_at=now();end if;
 end loop;
end $$;
rollback;
