alter table fk_offres.files add column genre text not null default 'animation',add column places int not null default 1 check(places>0),add column capacite int not null default 1 check(capacite>=places);
update fk_offres.files f set fin=null from public.evenements e where f.ev=e.id and f.etat='ouverte' and e.heure_fin is null and f.fin=f.h+interval '90 minutes';
CREATE OR REPLACE FUNCTION fk_offres.blocage(f fk_offres.files, m public.equipe)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select case
 when m.id is null or not exists(select from auth.users u where lower(u.email)=lower(m.email) and u.email_confirmed_at is not null and u.deleted_at is null) then 'Compte non activé'
 when exists(select from public.indispos i where lower(i.prenom)=lower(m.prenom) and f.jour between i.debut and coalesce(i.fin,i.debut)) then 'Indisponible'
 when exists(select from public.evenements e, lateral unnest(string_to_array(e.animateurs,',')) a where e.date=f.jour and e.statut<>'annule' and lower(trim(split_part(a,'(',1)))=lower(trim(m.prenom)) and
 (e.id=f.ev or (f.h is not null and f.fin is not null and e.heure_debut is not null and e.heure_fin is not null and e.date+e.heure_debut<f.jour+f.fin+interval '1 hour' and e.date+e.heure_fin>f.jour+f.h-interval '1 hour'))) then 'Déjà attribué ou conflit horaire' end;
$function$
;
CREATE OR REPLACE FUNCTION fk_offres.valide(f fk_offres.files)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select exists(select from public.evenements e where e.id=f.ev and e.type_evenement in ('animation','evenement','contrat_pro') and coalesce(theme_app,'')<>'nuit' and concat(titre,' ',theme)!~* 'nuit\s*magique' and e.type_evenement=coalesce(f.genre,'animation') and e.statut in ('confirme','en_attente') and e.date=f.jour and e.heure_debut is not distinct from f.h and e.heure_fin is not distinct from f.fin and e.theme is not distinct from f.formule and coalesce(f.jour+f.h,f.jour+f.fin,(f.jour+1)::timestamp) at time zone 'Europe/Brussels'>now() and coalesce(f.capacite,1)>(select count(*) from unnest(string_to_array(e.animateurs,',')) a where lower(trim(trim(trailing ')' from split_part(a,'(',2))))=lower(f.role)));
$function$
;
CREATE OR REPLACE FUNCTION fk_offres.suivant(c uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare f fk_offres.files; m public.equipe; u uuid; chef uuid;
begin
 select uid into chef from fk_offres.chef;
 select * into f from fk_offres.files where id=c and etat='ouverte' for update;
 if not found then return;end if;
 if not fk_offres.valide(f) then
 update fk_offres.files set etat='arrêtée' where id=c;
 perform fk_offres.message(chef,'Fiche modifiée ou rôle déjà occupé. Vérifie la prestation.');return;
 end if;
 while f.pos<=cardinality(f.ordre) loop
 select * into m from public.equipe where id=f.ordre[f.pos];
 if fk_offres.blocage(f,m) is null then
 select id into u from auth.users where lower(email)=lower(m.email) and email_confirmed_at is not null and deleted_at is null;
 update fk_offres.files set pos=f.pos where id=c;
 insert into fk_offres.tours(file_id,membre,uid) values(c,m.id,u);
 perform fk_offres.message(u,'Jordan te propose une prestation. Consulte ton accueil pour répondre.');return;
 end if;
 f.pos:=f.pos+1;
 end loop;
 if exists(select from fk_offres.tours where file_id=c and etat='acceptée') then
 update fk_offres.files set etat='partielle' where id=c;
 perform fk_offres.message(chef,'Liste épuisée, poste à compléter pour '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');return;
 end if;
 update fk_offres.files set etat='sans attribution' where id=c;
 perform fk_offres.message(chef,'Aucune attribution pour '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');
end $function$
;
CREATE OR REPLACE FUNCTION public.fk_offre_animation(op text, p jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); chef uuid; admin boolean; f fk_offres.files;t fk_offres.tours;m public.equipe;e public.evenements;
texte text:=trim(p->>'texte');ordre uuid[];rol text:=trim(p->>'role');c uuid; info jsonb;
begin
 select uid into chef from fk_offres.chef;
 admin:=coalesce(u=chef,false);
 if u is null or not exists(select from public.equipe a join auth.users b on lower(b.email)=lower(a.email) where b.id=u and b.deleted_at is null and (not admin or a.responsable)) then raise exception 'Accès refusé';end if;
 if op='liste' then
 if admin then
 return jsonb_build_object('chef',true,'files',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'ev',a.ev,'role',a.role,'jour',a.jour,'etat',a.etat,'ordre',a.ordre,'pos',a.pos,'places',a.places,'tours',(select jsonb_agg(jsonb_build_object('id',b.id,'membre',b.membre,'etat',b.etat,'fil',b.fil,'limite',b.debut+interval '24 hours') order by b.cree) from fk_offres.tours b where b.file_id=a.id)) order by a.jour) from fk_offres.files a where a.etat='ouverte' or a.jour>=current_date-30),'[]'));
 end if;
 return jsonb_build_object('chef',false,'files',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'role',a.role,'jour',a.jour,'h',a.h,'fin',a.fin,'lieu',a.lieu,'formule',case a.genre when 'evenement' then 'Événement' when 'contrat_pro' then 'Contrat pro' else a.formule end,'prix',a.prix,'etat',b.etat,'fil',b.fil,'limite',b.debut+interval '24 hours') order by a.jour) from fk_offres.tours b join fk_offres.files a on a.id=b.file_id where b.uid=u and a.etat='ouverte' and fk_offres.valide(a) and (b.etat='question' or b.etat='attente' and b.debut>now()-interval '24 hours')),'[]'));
 end if;
 if op in ('choix','lancer','priorites') and admin then
 select * into e from public.evenements where id=(p->>'ev')::uuid and type_evenement in ('animation','evenement','contrat_pro') and coalesce(theme_app,'')<>'nuit' and concat(titre,' ',theme)!~* 'nuit\s*magique' and statut in ('confirme','en_attente') for update;
 if not found or e.date is null then raise exception 'Enregistre la date de la prestation.';end if;
 f.ev:=e.id;f.jour:=e.date;f.h:=e.heure_debut;f.fin:=e.heure_fin;f.formule:=e.theme;f.role:=rol; f.genre:=e.type_evenement;

 if op='choix' then
 return jsonb_build_object('prefs',coalesce((select jsonb_object_agg(a.role,a.ordre) from fk_offres.prefs a),'{}'),'membres',(select jsonb_agg(jsonb_build_object('id',a.id,'nom',a.prenom,'bloc',fk_offres.blocage(f,a),'incertain',exists(select from public.evenements v where v.date=f.jour and v.id<>f.ev and v.statut<>'annule' and (f.h is null or f.fin is null or v.heure_debut is null or v.heure_fin is null) and exists(select from unnest(string_to_array(v.animateurs,',')) z where lower(trim(split_part(z,'(',1)))=lower(trim(a.prenom)))),'propositions',(select count(*) from fk_offres.tours b where b.membre=a.id and b.cree>now()-interval '30 days'),'premier',(select count(*) from fk_offres.files b where b.ordre[1]=a.id and b.cree>now()-interval '30 days')) order by a.prenom) from public.equipe a where lower(a.email)<>(select lower(email) from auth.users where id=chef)));
 end if;
 select array_agg(v::uuid order by n) into ordre from jsonb_array_elements_text(p->'ordre') with ordinality as x(v,n);
 if coalesce(rol,'')='' or length(rol)>80 or rol like '%,%' or coalesce(cardinality(ordre),0)=0 or cardinality(ordre)<>(select count(distinct a.id) from public.equipe a where a.id=any(ordre) and lower(a.email)<>(select lower(email) from auth.users where id=chef)) then raise exception 'Vérifie le rôle et la sélection.';end if;
 if op='priorites' then insert into fk_offres.prefs values(lower(rol),ordre) on conflict(role) do update set ordre=excluded.ordre;return 'true';end if;
 f.places:=case when f.genre='evenement' then coalesce((p->>'places')::int,1) else 1 end;
 if f.places<1 or f.places>cardinality(ordre) or rol~'[()]' then raise exception 'Vérifie le rôle et le nombre de candidats.';end if;
 f.capacite:=f.places;
 if f.genre='evenement' then
 select f.places+count(*) into f.capacite from unnest(string_to_array(e.animateurs,',')) a where lower(trim(trim(trailing ')' from split_part(a,'(',2))))=lower(rol);
 end if;
 if exists(select from fk_offres.files x where x.ev=e.id and lower(x.role)=lower(rol) and x.etat='ouverte') then raise exception 'Une proposition est déjà en cours pour ce poste.';end if;
 if not fk_offres.valide(f) or f.jour is distinct from (p->>'jour')::date or f.h is distinct from nullif(p->>'h','')::time then raise exception 'Rôle déjà pris, date passée ou horaires à vérifier.';end if;
 if exists(select from public.equipe a where a.id=any(ordre) and fk_offres.blocage(f,a) is not null) then raise exception 'Une disponibilité a changé. Vérifie ton ordre.';end if;
 if coalesce(trim(p->>'lieu'),'')='' or length(p->>'lieu')>100 or (p->>'prix')::numeric<0 then raise exception 'Vérifie la commune et le tarif.';end if;
 insert into fk_offres.files(ev,role,ordre,jour,h,fin,lieu,formule,prix,genre,places,capacite) values(e.id,rol,ordre,f.jour,f.h,f.fin,trim(p->>'lieu'),f.formule,(p->>'prix')::numeric,f.genre,f.places,f.capacite) returning id into c;
 perform fk_offres.suivant(c);return 'true';
 end if;
 if admin and op='stop' then
 update fk_offres.files set etat='arrêtée' where id=(p->>'id')::uuid and etat='ouverte';
 update fk_offres.tours set etat='arrêtée' where file_id=(p->>'id')::uuid and etat in ('attente','question');return 'true';
 end if;
 select a.file_id into c from fk_offres.tours a where a.id=(p->>'id')::uuid and (a.uid=u or admin);
 select * into f from fk_offres.files where id=c and etat='ouverte' for update;
 if not found then raise exception 'Proposition terminée.';end if;
 select * into t from fk_offres.tours where file_id=c and id=(p->>'id')::uuid and etat in ('question','attente') for update;
 if not found or (t.etat='attente' and t.debut<=now()-interval '24 hours') then raise exception 'Proposition terminée.';end if;
 if op='decliner' and u=t.uid then
 update fk_offres.tours set etat='déclinée' where id=t.id;
 update fk_offres.files set pos=pos+1 where id=c;
 perform fk_offres.message(chef,'Une prestation a été déclinée. Consulte ton accueil.');
 perform fk_offres.suivant(c);return 'true';
 end if;
 if not fk_offres.valide(f) then raise exception 'Prestation indisponible.';end if;
 if (op='question' and u=t.uid) or (op='repondre' and admin and t.etat='question') then
 if coalesce(texte,'')='' or length(texte)>1500 then raise exception 'Message requis, 1 500 caractères maximum.';end if;
 update fk_offres.tours set etat=case when admin then 'attente' else 'question' end,debut=now(),rappel=false,fil=fil||jsonb_build_array(jsonb_build_object('jordan',admin,'texte',texte)) where id=t.id;
 perform fk_offres.message(case when admin then t.uid else chef end,case when admin then 'Jordan a répondu à ta question.' else 'Une question attend ta réponse.' end);return 'true';
 end if;
 if op='accepter' and u=t.uid then
 select * into m from public.equipe where id=t.membre and lower(email)=lower(auth.jwt()->>'email') for update;
 if not found then raise exception 'Compte à vérifier.';end if;
 perform 1 from public.evenements where id=f.ev for update;
 if not fk_offres.valide(f) or fk_offres.blocage(f,m) is not null then raise exception 'Horaire ou disponibilité à vérifier avec Jordan.';end if;
 update public.evenements set animateurs=concat_ws(', ',nullif(trim(animateurs),''),m.prenom||' ('||f.role||')') where id=f.ev;
 insert into public.paies(evenement_id,prenom,prestation,deplacement)
 select f.ev,m.prenom,coalesce(f.prix,0),0 where not exists(select from public.paies a where a.evenement_id=f.ev and lower(a.prenom)=lower(m.prenom));
 update fk_offres.tours set etat='acceptée' where id=t.id;
 if (select count(*) from fk_offres.tours where file_id=c and etat='acceptée')>=f.places or not fk_offres.valide(f) then
 update fk_offres.files set etat='attribuée' where id=c;
 else
 update fk_offres.files set pos=pos+1 where id=c;
 perform fk_offres.suivant(c);
 end if;
 perform fk_offres.message(chef,m.prenom||' accepte '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');return 'true';
 end if;
 raise exception 'Action non disponible.';
end $function$
;