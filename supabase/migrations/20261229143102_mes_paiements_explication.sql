-- Member payment breakdown: no data changes, no access to event profits or other members' payments.
create or replace function public.fk_mes_paiements_explication()
returns table(evenement_id uuid, date date, titre text, deplacement numeric, prestation numeric, paye boolean, paye_le date, bonus_points numeric, bonus_personnel numeric, nb_points integer, arrondi_5c boolean, motif_bonus text, type_evenement text)
language sql stable security definer
set search_path to ''
as $function$
with moi as (
  select lower(trim(m.prenom)) as nom
  from public.equipe m join auth.users u on lower(m.email)=lower(u.email)
  where auth.uid() is not null and u.id=auth.uid() and u.deleted_at is null
    and nullif(trim(m.prenom),'') is not null
    and (select count(*) from public.equipe t where lower(trim(t.prenom))=lower(trim(m.prenom)))=1
    and (select count(*) from public.equipe t where lower(t.email)=lower(u.email))=1
)
select p.evenement_id,e.date,coalesce(nullif(e.titre,''),'Prestation'),
  p.deplacement,p.prestation,p.paye,p.paye_le,p.bonus_points,p.bonus_personnel,p.nb_points,p.arrondi_5c,
  case when coalesce(p.bonus_personnel,0)>0 then nullif(trim(p.motif_bonus),'') else null end,
  e.type_evenement::text
from public.paies p join public.evenements e on e.id=p.evenement_id
join moi on lower(trim(p.prenom))=moi.nom
where e.statut<>'annule'
order by e.date desc
$function$;
revoke all on function public.fk_mes_paiements_explication() from public, anon;
grant execute on function public.fk_mes_paiements_explication() to authenticated;
notify pgrst, 'reload schema';
