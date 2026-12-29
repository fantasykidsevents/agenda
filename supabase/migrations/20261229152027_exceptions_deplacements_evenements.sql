-- Enregistrement atomique des exceptions et des lignes de paie.
-- Les paiements déjà effectués restent intacts (mêmes montants et mêmes identifiants).
create or replace function public.fk_sauver_exceptions_deplacements(
  p_ev uuid, p_detail jsonb, p_lignes jsonb
) returns void language plpgsql security invoker set search_path = '' as $$
declare
  ancien jsonb;
  groupes jsonb;
  type_fiche text;
  g jsonb;
  montant numeric;
  n integer;
begin
  if auth.uid() is null or not coalesce(public.is_responsable(),false) then
    raise exception 'Réservé aux responsables';
  end if;
  select type_evenement::text into type_fiche from public.evenements where id=p_ev for update;
  if not found or jsonb_typeof(p_detail) is distinct from 'object' or jsonb_typeof(p_lignes) is distinct from 'array' then
    raise exception 'Fiche invalide';
  end if;
  groupes:=p_detail->'exceptions_deplacements';
  if jsonb_typeof(groupes) is distinct from 'array' then raise exception 'Exceptions invalides'; end if;
  if jsonb_array_length(groupes)>0 and type_fiche not in ('evenement','repetition','montage') then raise exception 'Type de fiche incompatible'; end if;
  select coalesce(km_detail->'exceptions_deplacements','[]'::jsonb) into ancien from public.evenements_prive where id=p_ev for update;
  if not found then raise exception 'Fiche privée introuvable'; end if;
  if auth.uid() is distinct from '180c9c6c-962f-468c-b3a4-142c65659b24'::uuid and ancien is distinct from groupes then
    raise exception 'Seul Jordan peut modifier les exceptions de déplacement';
  end if;
  perform 1 from public.paies where evenement_id=p_ev for update;
  if exists(select from jsonb_populate_recordset(null::public.paies,p_lignes) x where nullif(btrim(prenom),'') is null or coalesce(deplacement,0)<0 or coalesce(prestation,0)<0)
    or exists(select from jsonb_populate_recordset(null::public.paies,p_lignes) x group by lower(btrim(prenom)) having count(*)>1)
    then raise exception 'Lignes de paie invalides ou en double'; end if;
  if exists(select from jsonb_populate_recordset(null::public.paies,p_lignes) x where bonus_personnel>0 and coalesce(prestation,0)<bonus_personnel+coalesce(bonus_points,0))
    then raise exception 'Vérifie les bonus personnels'; end if;
  -- Bloquer un formulaire périmé et toute modification des sommes déjà payées.
  if exists(
    select from public.paies p left join jsonb_populate_recordset(null::public.paies,p_lignes) x
      on lower(btrim(x.prenom))=lower(btrim(p.prenom))
    where p.evenement_id=p_ev and ((p.paye and (
      x.prenom is null or not coalesce(x.paye,false) or
      (coalesce(p.deplacement,0),coalesce(p.prestation,0),coalesce(p.bonus_points,0),p.nb_points,p.benefice_points,coalesce(p.bonus_personnel,0),nullif(p.motif_bonus,''),p.paye_le,p.arrondi_5c,p.mode_paiement)
        is distinct from (coalesce(x.deplacement,0),coalesce(x.prestation,0),coalesce(x.bonus_points,0),x.nb_points,x.benefice_points,coalesce(x.bonus_personnel,0),nullif(x.motif_bonus,''),x.paye_le,x.arrondi_5c,x.mode_paiement)
      or (select a from jsonb_array_elements(ancien) a where lower(btrim(a->>'prenom'))=lower(btrim(p.prenom)))
        is distinct from (select a from jsonb_array_elements(groupes) a where lower(btrim(a->>'prenom'))=lower(btrim(p.prenom)))
    )) or (p.bonus_personnel>0 and x.prenom is null))
  ) or exists(select from jsonb_populate_recordset(null::public.paies,p_lignes) x where x.paye and not exists(select from public.paies p where p.evenement_id=p_ev and p.paye and lower(btrim(p.prenom))=lower(btrim(x.prenom)))) then
    raise exception 'Paiement ou bonus déjà enregistré, ou fiche modifiée. Recharge la fiche.';
  end if;
  if exists(select from jsonb_array_elements(groupes) a group by lower(btrim(a->>'prenom')) having count(*)>1) then raise exception 'Exceptions en double'; end if;
  for g in select value from jsonb_array_elements(groupes) loop
    if nullif(btrim(g->>'prenom'),'') is null or jsonb_typeof(g->'base') is distinct from 'number' or (g->>'base')::numeric<0 or jsonb_typeof(g->'trajets') is distinct from 'array'
      then raise exception 'Exception invalide'; end if;
    if jsonb_array_length(g->'trajets')=0 or exists(
      select from jsonb_array_elements(g->'trajets') t where
      nullif(btrim(t->>'motif'),'') is null or nullif(t->>'date','') is null
      or coalesce(t->>'mode','') not in ('supplement','remplacement')
      or coalesce(t->>'unite','') not in ('km','fixe')
      or jsonb_typeof(t->'montant') is distinct from 'number' or (t->>'montant')::numeric<0
      or jsonb_typeof(t->'valeur') is distinct from 'number' or (t->>'valeur')::numeric<0
      or (t->>'unite'='km' and (jsonb_typeof(t->'tarif') is distinct from 'number' or (t->>'tarif')::numeric<0))
      or (t->>'montant')::numeric is distinct from round((t->>'valeur')::numeric * case when t->>'unite'='km' then (t->>'tarif')::numeric else 1 end,2)
      ) then raise exception 'Trajet exceptionnel invalide'; end if;
    select count(*) into n from jsonb_array_elements(g->'trajets') t where t->>'mode'='remplacement';
    if n>1 then raise exception 'Un seul remplacement par membre'; end if;
    select coalesce(max((t->>'montant')::numeric) filter(where t->>'mode'='remplacement'),(g->>'base')::numeric)+coalesce(sum((t->>'montant')::numeric) filter(where t->>'mode'='supplement'),0)
      into montant from jsonb_array_elements(g->'trajets') t;
    if not exists(select from jsonb_populate_recordset(null::public.paies,p_lignes) x where lower(btrim(x.prenom))=lower(btrim(g->>'prenom')) and coalesce(x.deplacement,0)=montant)
      then raise exception 'Total des exceptions incohérent'; end if;
  end loop;
  delete from public.paies where evenement_id=p_ev and not coalesce(paye,false);
  insert into public.paies(evenement_id,prenom,deplacement,prestation,bonus_points,nb_points,benefice_points,paye,paye_le,bonus_personnel,motif_bonus,arrondi_5c,mode_paiement)
    select p_ev,prenom,deplacement,prestation,bonus_points,nb_points,benefice_points,false,null,bonus_personnel,motif_bonus,arrondi_5c,null
    from jsonb_populate_recordset(null::public.paies,p_lignes) x where not coalesce(paye,false);
  update public.evenements_prive set km_detail=p_detail where id=p_ev;
end;
$$;
revoke all on function public.fk_sauver_exceptions_deplacements(uuid,jsonb,jsonb) from public, anon;
grant execute on function public.fk_sauver_exceptions_deplacements(uuid,jsonb,jsonb) to authenticated;
