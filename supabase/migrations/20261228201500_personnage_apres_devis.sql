create or replace function public.fk_personnage_apres_devis(p_id uuid,p_theme text,p_solde numeric,p_retirer boolean)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare e public.evenements; tarif numeric; libelle text:='Personnage supplémentaire après devis';
begin
 if not public.is_responsable() then raise exception 'Réservé aux responsables';end if;
 select * into strict e from public.evenements where id=p_id for update;
 if e.type_evenement is distinct from 'animation' or e.statut='annule'
    or e.theme is distinct from p_theme or e.solde is distinct from p_solde or e.solde is null
    or coalesce(e.solde_encaisse,'non')<>'non' or e.solde_remis_jordan_le is not null
    or not exists(select from public.devis where evenement_id=e.id and accepte_le is not null)
 then raise exception 'Vérifie la fiche, le devis et le solde avant de continuer.'; end if;
 tarif:=case when e.theme ~* 'superstar|pack' then null
 when e.theme ~* '^(flash|rising star)' then 40 when e.theme ~* '^idol party' then 45
 when e.theme ~* '^(magic|surprise)' then 65 when e.theme ~* '^fantastic' then 80
 when e.theme ~* '^c[ée]l[ée]bration' then 90 end;
 if tarif is null or exists(select from jsonb_each_text(coalesce(e.options::jsonb,'{}')) o
 where left(o.key,6)='perso_' and o.value not in ('0','false','')) then
 raise exception 'Formule incompatible ou personnage déjà inclus.';end if;
 if p_retirer then
   if e.supplement_note is distinct from libelle or e.supplement is distinct from tarif then raise exception 'Supplément différent, actualise la fiche.';end if;
   tarif:=null;libelle:=null;
 elsif coalesce(e.supplement,0)<>0 or coalesce(e.supplement_note,'')<>'' then
   raise exception 'Un supplément existe déjà. Vérifie le solde.';end if;
 update public.evenements set supplement=tarif,supplement_note=libelle where id=e.id;
 return jsonb_build_object('supplement',tarif,'supplement_note',libelle);
end $$;
revoke all on function public.fk_personnage_apres_devis(uuid,text,numeric,boolean) from public,anon;
grant execute on function public.fk_personnage_apres_devis(uuid,text,numeric,boolean) to authenticated;
