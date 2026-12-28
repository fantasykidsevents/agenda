alter table public.fk_avenants_perso add column trajet numeric not null default 0 check(trajet>=0 and trajet<=montant), add column trajet_initial numeric;
drop function public.fk_avenant_gestion(uuid,text,text,numeric,numeric,uuid);
create function public.fk_avenant_gestion(p_ev uuid,p_action text,p_nom text default null,p_montant numeric default null,p_solde numeric default null,p_id uuid default null,p_trajet numeric default 0)
returns jsonb language plpgsql security definer set search_path='' as $$
declare e public.evenements; a public.fk_avenants_perso; tarif numeric;
begin
 if auth.uid() is null or not public.is_responsable() then raise exception 'Accès réservé';end if;
 select * into strict e from public.evenements where id=p_ev for update;
 select * into a from public.fk_avenants_perso where ev=p_ev order by cree desc limit 1 for update;
 if p_action='annuler' then
   update public.fk_avenants_perso set etat='annule',reponse=now() where id=a.id and id=p_id and etat='attente' returning * into strict a;
 elsif p_action='proposer' then
   tarif:=case when e.theme ~* 'superstar|pack' then null
    when e.theme ~* '^(flash|rising star)' then 40 when e.theme ~* '^idol party' then 45
    when e.theme ~* '^(magic|surprise)' then 65 when e.theme ~* '^fantastic' then 80
    when e.theme ~* '^c[ée]l[ée]bration' then 90 end;
   if p_trajet is null or p_trajet<0 or p_trajet>9999 or round(p_trajet,2)<>p_trajet or tarif is null or tarif is distinct from p_montant or e.solde is distinct from p_solde
    or coalesce(length(trim(p_nom)),0) not between 1 and 80 or e.type_evenement<>'animation'
    or e.statut='annule' or e.date<(now() at time zone 'Europe/Brussels')::date
    or coalesce(e.solde_encaisse,'non')<>'non' or e.solde_remis_jordan_le is not null
    or coalesce(e.supplement,0)<>0 or coalesce(e.supplement_note,'')<>''
    or exists(select from jsonb_each_text(e.options::jsonb) o where left(o.key,6)='perso_' and o.value not in ('0','false',''))
    then raise exception 'Vérifie la formule, le supplément et le solde.';end if;
   insert into public.fk_avenants_perso(ev,accord_initial,jour,formule,personnage,destinataire,prix,acompte,solde,montant,trajet,trajet_initial)
   select e.id,d.accepte_le,e.date,e.theme,trim(p_nom),e.email,p.prix,case when p.acompte_paye then coalesce(p.acompte,0) else 0 end,e.solde,tarif+p_trajet,p_trajet,coalesce(p.deplacement_client,0)
   from public.devis d join public.evenements_prive p on p.id=d.evenement_id
   where d.evenement_id=e.id and d.accepte_le is not null and e.email like '%@%'
   returning * into strict a;
 end if;
 return to_jsonb(a)-'jeton'-'destinataire';
end $$;
revoke all on function public.fk_avenant_gestion from public,anon;
grant execute on function public.fk_avenant_gestion to authenticated;

create or replace function public.fk_avenant_client(p_jeton uuid,p_choix text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.fk_avenants_perso; e public.evenements;
begin
 select * into strict e from public.evenements where id=(select ev from public.fk_avenants_perso where jeton=p_jeton) for update;
 select * into strict a from public.fk_avenants_perso where jeton=p_jeton for update;
 if a.etat='annule' then return jsonb_build_object('etat','annule');end if;
 if a.etat='attente' then
   if e.statut='annule' or e.date is distinct from a.jour or e.theme is distinct from a.formule
     or e.email is distinct from a.destinataire or e.solde is distinct from a.solde
     or a.jour<(now() at time zone 'Europe/Brussels')::date
     or coalesce(e.solde_encaisse,'non')<>'non' or e.solde_remis_jordan_le is not null
     or coalesce(e.supplement,0)<>0 or coalesce(e.supplement_note,'')<>''
     or exists(select from jsonb_each_text(e.options::jsonb) o where left(o.key,6)='perso_' and o.value not in ('0','false',''))
     or not exists(select from public.devis d join public.evenements_prive p on p.id=d.evenement_id
       where p.id=e.id and d.accepte_le=a.accord_initial and p.prix=a.prix and (a.trajet_initial is null or coalesce(p.deplacement_client,0)=a.trajet_initial) and
       (case when p.acompte_paye then coalesce(p.acompte,0) else 0 end)=a.acompte)
     then return jsonb_build_object('etat','invalide');end if;
   if p_choix in ('accepte','refuse') then
     if p_choix='accepte' then
       update public.evenements set supplement=a.montant,supplement_note='Personnage supplémentaire après devis' where id=e.id;
     end if;
     update public.fk_avenants_perso set etat=p_choix,reponse=now() where id=a.id returning * into a;
     insert into public.notifications_app(destinataire_email,titre,message,type,lien)
     select email,case when p_choix='accepte' then '✅ Supplément accepté' else 'Supplément refusé' end,
       concat(a.personnage,' · ',to_char(a.jour,'DD/MM'),' · ',a.montant,' €'),'devis','./index.html?ev='||e.id
     from public.equipe where responsable and email is not null;
   end if;
 end if;
 return to_jsonb(a)-'id'-'ev'-'jeton'-'destinataire';
end $$;
revoke all on function public.fk_avenant_client from public;
grant execute on function public.fk_avenant_client to anon,authenticated;

