alter table public.paies add column arrondi_5c boolean;
CREATE OR REPLACE FUNCTION public.fk_sauver_paies_bonus(ev uuid, lignes jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
if auth.uid() is distinct from '180c9c6c-962f-468c-b3a4-142c65659b24'::uuid or not public.is_responsable() then raise exception 'Réservé à Jordan';end if;
perform 1 from public.evenements where id=ev for update;
if not found or jsonb_typeof(lignes) is distinct from 'array' then raise exception 'Fiche invalide';end if;

if exists(select from jsonb_populate_recordset(null::public.paies,lignes) p where bonus_personnel>0 and (coalesce(prestation,0)<bonus_personnel+coalesce(bonus_points,0) )) then raise exception 'Vérifie les bonus personnels';end if;
if exists(select from public.paies p left join jsonb_populate_recordset(null::public.paies,lignes) n on lower(p.prenom)=lower(n.prenom) where p.evenement_id=ev and (p.paye or p.bonus_personnel>0) and (p.bonus_personnel>0 or coalesce(n.bonus_personnel,0)>0) and (n.prenom is null or (p.paye and (p.bonus_personnel,p.motif_bonus,p.paye,p.prestation) is distinct from (n.bonus_personnel,n.motif_bonus,n.paye,n.prestation)))) then raise exception 'Bonus déjà payé ou fiche modifiée. Recharge la fiche.';end if;
delete from public.paies where evenement_id=ev;
insert into public.paies(evenement_id,prenom,deplacement,prestation,bonus_points,nb_points,benefice_points,paye,paye_le,bonus_personnel,motif_bonus,arrondi_5c)
select ev,prenom,deplacement,prestation,bonus_points,nb_points,benefice_points,paye,paye_le,bonus_personnel,motif_bonus,arrondi_5c from jsonb_populate_recordset(null::public.paies,lignes);
end $function$
;
CREATE OR REPLACE FUNCTION public.fk_mes_paiements_arrondis()
 RETURNS TABLE(evenement_id uuid, date date, titre text, deplacement numeric, prestation numeric, paye boolean, paye_le date, bonus_points numeric, bonus_personnel numeric, nb_points integer, arrondi_5c boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with moi as (
select lower(trim(m.prenom)) as nom from public.equipe m join auth.users u on lower(m.email)=lower(u.email)
where u.id=auth.uid() and u.deleted_at is null and nullif(trim(m.prenom),'') is not null
and (select count(*) from public.equipe t where lower(trim(t.prenom))=lower(trim(m.prenom)))=1
and (select count(*) from public.equipe t where lower(t.email)=lower(u.email))=1)
select p.evenement_id,e.date,coalesce(nullif(e.titre,''),'Prestation'),p.deplacement,p.prestation,p.paye,p.paye_le,p.bonus_points,p.bonus_personnel,p.nb_points,p.arrondi_5c
from public.paies p join public.evenements e on e.id=p.evenement_id join moi on lower(trim(p.prenom))=moi.nom
where e.statut<>'annule' order by e.date desc
$function$
;
revoke all on function public.fk_mes_paiements_arrondis() from public,anon;
grant execute on function public.fk_mes_paiements_arrondis() to authenticated;
notify pgrst,'reload schema';