CREATE OR REPLACE FUNCTION public.suivi_client_action(p_id uuid, p_action text, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.devis%rowtype; e public.evenements%rowtype; s jsonb; h jsonb; t timestamptz:=now(); ext boolean; paye boolean; mode_s text; action_s text; proche boolean; sms_delai interval;
begin
 select * into d from public.devis where evenement_id=p_id for update;
 select * into e from public.evenements where id=p_id for update;
 if not found or e.type_evenement<>'animation' then return null; end if;
 s:=coalesce(e.suivi_client,'{}'::jsonb); h:=coalesce(s->'historique','[]'::jsonb);
 mode_s:=coalesce(s->>'mode','devis');
 proche:=d.envoye_le is not null and e.date <= (d.envoye_le at time zone 'Europe/Brussels')::date + 7;
 sms_delai:=case when proche then interval '24 hours' else interval '48 hours' end;
 select exists(select 1 from public.devis_reponses_externes x where x.evenement_id=p_id and x.envoi=d.envoye_le) into ext;
 select exists(select 1 from public.evenements_prive x where x.id=p_id and x.acompte_paye is true) into paye;
 if p_action='rouvrir' then
   if e.statut<>'annule' or s->>'etat' is distinct from 'cloture' or s->>'mail'='envoi' then return null; end if;
   update public.devis set token=gen_random_uuid()::text,envoye_le=null,echeance_relance=null,auto_suivi=false,auto_relance_etat=null,relance_le=null,relance_nombre=0,reponse_client=null,reponse_motif=null,reponse_message=null,reponse_le=null,reponse_push_le=null where evenement_id=p_id and accepte_le is null;
   update public.evenements set statut='en_attente',suivi_client=jsonb_build_object('etat','rouvert','historique',h||jsonb_build_array(jsonb_build_object('action','rouvert','date',t))) where id=p_id;
   return jsonb_build_object('ok',true);
 end if;
 if p_action='mail_cloture' then
   if e.statut<>'annule' or s->>'etat' is distinct from 'cloture' or s->>'mail' is distinct from 'attente' then return null; end if;
   update public.evenements set suivi_client=s||jsonb_build_object('mail','envoi') where id=p_id;
   return jsonb_build_object('ok',true);
 end if;
 if e.statut<>'en_attente' or d.accepte_le is not null or paye then return null; end if;
 if p_action='question' then
   if s->>'etat' in ('question','relance_question','envoi_question') then return null; end if;
   update public.devis set auto_suivi=false,echeance_relance=null where evenement_id=p_id;
   s:=jsonb_build_object('mode','question','etat','question','debut',t,'note',left(coalesce(p_note,''),500));
 elsif p_action='reponse' then
   if s->>'etat' not in ('question','relance_question','echec_question') or s->>'etat' is null then return null; end if;
   s:=s||jsonb_build_object('etat','reponse','reponse_le',t);
 elsif p_action='relance_question' then
   if s->>'etat' is distinct from 'question' or (s->>'debut')::timestamptz>t-interval '72 hours' then return null; end if;
   s:=s||jsonb_build_object('etat','envoi_question');
 elsif p_action='sms_devis' then
   -- Le responsable confirme un SMS réellement envoyé, pour le devis exact affiché.
   if d.envoye_le is null or coalesce(p_note,'')='' or p_note::timestamptz is distinct from d.envoye_le or d.reponse_client is not null or ext
      or d.auto_suivi is not true or coalesce(e.ne_pas_relancer,false) or coalesce(s->>'etat','') in ('question','relance_question','envoi_question','echec_question','reponse')
      or length(regexp_replace(coalesce(e.telephone,''),'[^0-9]','','g'))<6 then return null; end if;
   if s->>'sms_devis_envoi' is not null and (s->>'sms_devis_envoi')::timestamptz=d.envoye_le and s->>'sms_devis_le' is not null then return jsonb_build_object('ok',true); end if;
   s:=s||jsonb_build_object('sms_devis_envoi',d.envoye_le,'sms_devis_le',t);
   update public.devis set echeance_relance=greatest(d.echeance_relance,d.envoye_le+case when proche then interval '96 hours' else interval '168 hours' end,t+sms_delai) where evenement_id=p_id;
 elsif p_action='relance_devis' and d.cycle='v2' then
   -- Devis éloignés : J+3, J+5. Devis proches : J+1, J+3. La clôture attend le SMS.
   if d.auto_suivi is not true or coalesce(e.ne_pas_relancer,false) or d.auto_relance_etat in ('envoi','echec') or d.envoye_le is null or d.reponse_client is not null or ext
      or coalesce(s->>'etat','') in ('question','relance_question','envoi_question','echec_question')
      or not ((coalesce(d.relance_nombre,0)=0 and d.envoye_le<=t-(case when proche then interval '24 hours' else interval '72 hours' end)) or (coalesce(d.relance_nombre,0)=1 and d.envoye_le<=t-(case when proche then interval '72 hours' else interval '120 hours' end))) then return null; end if;
   update public.devis set auto_relance_etat='envoi' where evenement_id=p_id;
   return jsonb_build_object('ok',true,'numero',coalesce(d.relance_nombre,0)+1);
 elsif p_action='relance_devis' then
   if d.auto_suivi is not true or d.auto_relance_etat is not null or d.envoye_le is null or d.envoye_le>t-interval '72 hours' or d.relance_le is not null or d.reponse_client is not null or ext or coalesce(s->>'etat','') in ('question','relance_question','envoi_question','echec_question') then return null; end if;
   update public.devis set auto_relance_etat='envoi' where evenement_id=p_id;
   return jsonb_build_object('ok',true);
 elsif p_action in ('cloture_auto','cloture_manuelle') then
   if s->>'etat' in ('envoi_question') or d.auto_relance_etat='envoi' then return null; end if;
   if p_action='cloture_auto' then
     if s->>'etat'='relance_question' then
       if (s->>'relance')::timestamptz>t-interval '72 hours' or (d.reponse_le is not null and d.reponse_le >= (s->>'debut')::timestamptz) or exists(select 1 from public.devis_reponses_externes x where x.evenement_id=p_id and x.recue_le >= (s->>'debut')::timestamptz) then return null; end if;
       mode_s:='question';
     else
       if coalesce(s->>'etat','') in ('question','reponse','echec_question') or d.echeance_relance is null or d.echeance_relance>t or d.reponse_client is not null or ext
          or d.auto_suivi is not true or coalesce(e.ne_pas_relancer,false)
          or s->>'sms_devis_envoi' is null or (s->>'sms_devis_envoi')::timestamptz is distinct from d.envoye_le
          or s->>'sms_devis_le' is null or (s->>'sms_devis_le')::timestamptz < d.envoye_le
          or (s->>'sms_devis_le')::timestamptz + sms_delai > t then return null; end if;
       mode_s:='devis';
     end if;
   else
     if d.reponse_client is not null and mode_s<>'question' then return null; end if;
   end if;
   -- Cycle 2027 : expiration silencieuse (aucun mail au client), la date est libérée.
   s:=s||jsonb_build_object('mode',mode_s,'etat','cloture','cloture',t,'expire',(d.cycle='v2' and mode_s='devis'),'mail',case when d.cycle='v2' and mode_s='devis' then 'non' when coalesce(e.email,'')~'^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then 'attente' else 'sans_email' end);
   update public.devis set auto_suivi=false,echeance_relance=null where evenement_id=p_id;
   update public.evenements set statut='annule',suivi_client=s||jsonb_build_object('historique',h||jsonb_build_array(jsonb_build_object('action',p_action,'date',t))) where id=p_id;
   return jsonb_build_object('ok',true);
 else return null;
 end if;
 update public.evenements set suivi_client=s||jsonb_build_object('historique',h||jsonb_build_array(jsonb_build_object('action',p_action,'date',t))) where id=p_id;
 return jsonb_build_object('ok',true);
end $function$;

-- Allonge uniquement les devis actifs, sans réouvrir les dossiers clôturés ni réinitialiser leurs rappels.
update public.devis d set echeance_relance=greatest(d.echeance_relance,d.envoye_le + case when e.date <= (d.envoye_le at time zone 'Europe/Brussels')::date+7 then interval '96 hours' else interval '168 hours' end) from public.evenements e where e.id=d.evenement_id and e.statut='en_attente' and e.type_evenement='animation' and e.date >= (now() at time zone 'Europe/Brussels')::date and d.envoye_le is not null and d.accepte_le is null and d.reponse_client is null and d.auto_suivi is true and d.cycle='v2' and not exists(select 1 from public.devis_reponses_externes x where x.evenement_id=e.id and x.envoi=d.envoye_le);