create table fk_offres.sans_delai_event(membre uuid primary key references public.equipe(id) on delete cascade);
alter table fk_offres.sans_delai_event enable row level security;
insert into fk_offres.sans_delai_event select id from public.equipe where prenom in ('Océane','Mélanie','Mauraine','Mélissa','Alexandre','Loïc','Jordan');
do $$begin if (select count(*) from fk_offres.sans_delai_event)<>7 then raise exception 'Équipe à vérifier';end if;end$$;
alter table fk_offres.tours add column relance_manuelle timestamptz;
create function fk_offres.delai(g text,m uuid) returns integer language sql stable set search_path='' as $$
 select case when g='evenement' and exists(select from fk_offres.sans_delai_event x where x.membre=m) then null else fk_offres.heures_reponse(g) end;
$$;
revoke all on function fk_offres.delai(text,uuid) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION fk_offres.horloge()
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare f fk_offres.files;t fk_offres.tours;
begin
 for f in select * from fk_offres.files where etat='ouverte' for update skip locked loop
 for t in select * from fk_offres.tours where file_id=f.id and etat in ('attente','question') for update loop
 if not fk_offres.valide(f) then
 update fk_offres.tours set etat='arrêtée' where id=t.id;

 elsif t.etat='attente' and fk_offres.delai(f.genre,t.membre) is not null then
 if t.debut<=now()-make_interval(hours=>fk_offres.heures_reponse(f.genre)) then
 update fk_offres.tours set etat='expirée' where id=t.id;
 perform fk_offres.message((select uid from fk_offres.chef),'Délai expiré sans réponse pour '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');


 elsif not t.rappel and t.debut<=now()-interval '12 hours' then
 perform fk_offres.message(t.uid,'Petit rappel, une prestation attend ta réponse sur ton accueil.');
 update fk_offres.tours set rappel=true where id=t.id;
 end if;
 end if;
 end loop;
 perform fk_offres.suivant(f.id);
 end loop;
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
 if op in ('profil','sauver_profil') and admin then
 select * into m from public.equipe where id=(p->>'membre')::uuid;
 if not found then raise exception 'Membre introuvable';end if;
 if op='sauver_profil' then
 if jsonb_typeof(p->'personnages') is distinct from 'array' or not (p ? 'voiture') then raise exception 'Profil incomplet';end if;
 insert into fk_offres.profils(membre,voiture,personnages) values(m.id,(p->>'voiture')::boolean,array(select distinct trim(x) from jsonb_array_elements_text(p->'personnages') x where trim(x)<>'' order by 1))
 on conflict(membre) do update set voiture=excluded.voiture,personnages=excluded.personnages;
 end if;
 return jsonb_build_object('annuel',fk_offres.bilan_annuel(m),'profil',(select to_jsonb(pr) from fk_offres.profils pr where pr.membre=m.id));
 end if;
 if admin and op in ('brouillon','effacer_brouillon') then
 perform 1 from public.evenements where id=(p->>'ev')::uuid for update;
 if not found then raise exception 'Fiche introuvable'; end if;
 if op='effacer_brouillon' then
 delete from fk_offres.brouillons where ev=(p->>'ev')::uuid and contenu->>'envoi'=p->>'envoi';
 elsif not exists(select from fk_offres.files x where x.envoi=(p->>'envoi')::uuid) then
 insert into fk_offres.brouillons(ev,contenu) values((p->>'ev')::uuid,p) on conflict(ev) do update set contenu=excluded.contenu;
 end if;
 return 'true';
 end if;
 if op='liste' then
 if admin then
 return jsonb_build_object('chef',true,'brouillon',(select contenu from fk_offres.brouillons where ev=(p->>'fiche')::uuid),'files',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'ev',a.ev,'role',a.role,'jour',a.jour,'etat',a.etat,'ordre',a.ordre,'pos',a.pos,'places',a.places,'tours',(select jsonb_agg(jsonb_build_object('id',b.id,'membre',b.membre,'relance',b.relance_manuelle,'etat',b.etat,'fil',b.fil,'heures',fk_offres.delai(a.genre,b.membre),'limite',b.debut+make_interval(hours=>fk_offres.delai(a.genre,b.membre))) order by b.cree) from fk_offres.tours b where b.file_id=a.id)) order by a.jour) from fk_offres.files a where case when nullif(p->>'fiche','') is not null then a.ev=(p->>'fiche')::uuid else (a.etat='ouverte' or a.jour>=current_date-30) end),'[]'));
 end if;
 return jsonb_build_object('chef',false,'files',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'role',a.role,'jour',a.jour,'h',a.h,'fin',a.fin,'lieu',a.lieu,'formule',case a.genre when 'evenement' then 'Événement' when 'contrat_pro' then 'Contrat pro' else a.formule end,'prix',a.prix,'etat',b.etat,'fil',b.fil,'heures',fk_offres.delai(a.genre,b.membre),'limite',b.debut+make_interval(hours=>fk_offres.delai(a.genre,b.membre))) order by a.jour) from fk_offres.tours b join fk_offres.files a on a.id=b.file_id where b.uid=u and a.etat='ouverte' and fk_offres.valide(a) and (b.etat='question' or b.etat='attente' and (fk_offres.delai(a.genre,b.membre) is null or b.debut>now()-make_interval(hours=>fk_offres.delai(a.genre,b.membre))))),'[]'));
 end if;
 if op in ('choix','lancer','priorites') and admin then
 select * into e from public.evenements where id=(p->>'ev')::uuid and type_evenement in ('animation','evenement','contrat_pro') and coalesce(theme_app,'')<>'nuit' and concat(titre,' ',theme)!~* 'nuit\s*magique' and statut in ('confirme','en_attente') for update;
 if not found or e.date is null then raise exception 'Enregistre la date de la prestation.';end if;
 if op='lancer' and p->>'envoi' is not null then
 select jsonb_build_object('id',x.id,'etat',x.etat,'membre',(select b.membre from fk_offres.tours b where b.file_id=x.id order by array_position(x.ordre,b.membre) limit 1)) into info from fk_offres.files x where x.envoi=(p->>'envoi')::uuid and x.ev=e.id;
 if found then return info;end if;
 end if;
 f.ev:=e.id;f.jour:=e.date;f.h:=e.heure_debut;f.fin:=e.heure_fin;f.formule:=e.theme;f.role:=rol; f.genre:=e.type_evenement;

 if op='choix' then
 return jsonb_build_object('prefs',coalesce((select jsonb_object_agg(a.role,a.ordre) from fk_offres.prefs a),'{}'),'membres',(select jsonb_agg(jsonb_build_object('id',a.id,'nom',a.prenom,'sans_delai',fk_offres.delai(f.genre,a.id) is null,'annuel',fk_offres.bilan_annuel(a),'profil',(select to_jsonb(pr) from fk_offres.profils pr where pr.membre=a.id),'bloc',fk_offres.blocage(f,a),'incertain',exists(select from public.evenements v where v.date=f.jour and v.id<>f.ev and v.statut<>'annule' and (f.h is null or f.fin is null or v.heure_debut is null or v.heure_fin is null) and exists(select from unnest(string_to_array(v.animateurs,',')) z where lower(trim(split_part(z,'(',1)))=lower(trim(a.prenom)))),'propositions',(select count(*) from fk_offres.tours b where b.membre=a.id and extract(year from b.cree at time zone 'Europe/Brussels')=extract(year from now() at time zone 'Europe/Brussels')),'premier',(select count(*) from fk_offres.files b where b.ordre[1]=a.id and extract(year from b.cree at time zone 'Europe/Brussels')=extract(year from now() at time zone 'Europe/Brussels'))) order by a.prenom) from public.equipe a where lower(a.email)<>(select lower(email) from auth.users where id=chef)));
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
 insert into fk_offres.files(ev,role,ordre,jour,h,fin,lieu,formule,prix,genre,places,capacite,envoi) values(e.id,rol,ordre,f.jour,f.h,f.fin,trim(p->>'lieu'),f.formule,(p->>'prix')::numeric,f.genre,f.places,f.capacite,(p->>'envoi')::uuid) returning id into c;
 perform fk_offres.suivant(c);
 delete from fk_offres.brouillons where ev=e.id and contenu->>'envoi'=p->>'envoi';
 return (select jsonb_build_object('id',x.id,'etat',x.etat,'membre',(select b.membre from fk_offres.tours b where b.file_id=x.id order by array_position(x.ordre,b.membre) limit 1)) from fk_offres.files x where x.id=c);
 end if;
 if admin and op='stop' then
 update fk_offres.files set etat='arrêtée' where id=(p->>'id')::uuid and etat='ouverte';
 update fk_offres.tours set etat='arrêtée' where file_id=(p->>'id')::uuid and etat in ('attente','question');return 'true';
 end if;
 select a.file_id into c from fk_offres.tours a where a.id=(p->>'id')::uuid and (a.uid=u or admin);
 select * into f from fk_offres.files where id=c and etat='ouverte' for update;
 if not found then raise exception 'Proposition terminée.';end if;
 select * into t from fk_offres.tours where file_id=c and id=(p->>'id')::uuid and etat in ('question','attente') for update;
 if not found or (t.etat='attente' and t.debut<=now()-make_interval(hours=>fk_offres.delai(f.genre,t.membre))) then raise exception 'Proposition terminée.';end if;
 if op='relancer' and admin then
 if t.etat<>'attente' or not fk_offres.valide(f) or fk_offres.delai(f.genre,t.membre) is not null then raise exception 'Relance indisponible'; end if;
 if t.relance_manuelle>now()-interval '1 minute' then raise exception 'Relance déjà enregistrée'; end if;
 update fk_offres.tours set relance_manuelle=now() where id=t.id;
 perform fk_offres.message(t.uid,'Jordan te relance pour '||f.role||' le '||to_char(f.jour,'DD/MM')||'. Merci de répondre dans l’application.');
 return 'true';
 end if;
 if op='decliner' and u=t.uid then
 update fk_offres.tours set etat='déclinée' where id=t.id;

 perform fk_offres.message(chef,'Une prestation a été déclinée. Consulte ton accueil.');
 perform fk_offres.suivant(c);return 'true';
 end if;
 if not fk_offres.valide(f) then raise exception 'Prestation indisponible.';end if;
 if (op='question' and u=t.uid) or (op='repondre' and admin and t.etat='question') then
 if coalesce(texte,'')='' or length(texte)>1500 then raise exception 'Message requis, 1 500 caractères maximum.';end if;
 update fk_offres.tours set etat=case when admin then 'attente' else 'question' end,debut=now(),relance_manuelle=null,rappel=false,fil=fil||jsonb_build_array(jsonb_build_object('jordan',admin,'texte',texte)) where id=t.id;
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
 update fk_offres.tours set etat='arrêtée' where file_id=c and etat in ('attente','question');
 update fk_offres.files set etat='attribuée' where id=c;
 else

 perform fk_offres.suivant(c);
 end if;
 perform fk_offres.message(chef,m.prenom||' accepte '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');return 'true';
 end if;
 raise exception 'Action non disponible.';
end $function$
;
CREATE OR REPLACE FUNCTION public.fk_prendre_push_offres()
 RETURNS TABLE(email text, tour text, rappel boolean)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
with candidats as (
 select t.id::text tour,coalesce(t.relance_manuelle,t.debut) debut,(t.relance_manuelle is not null or t.rappel) rappel,u.email::text email
 from fk_offres.tours t join fk_offres.files f on f.id=t.file_id
 join auth.users u on u.id=t.uid join public.equipe a on a.id=t.membre and lower(a.email)=lower(u.email)
 where f.etat='ouverte' and t.etat='attente' and u.deleted_at is null and fk_offres.valide(f)
 and t.debut<=now() and (
 (fk_offres.delai(f.genre,t.membre) is null and coalesce(t.relance_manuelle,t.debut)>now()-interval '12 hours') or
 (t.debut>now()-make_interval(hours=>fk_offres.delai(f.genre,t.membre)) and (t.rappel or t.debut>now()-interval '12 hours')))
), prises as (
 insert into fk_offres.push_pris(tour,debut,rappel) select tour,debut,rappel from candidats on conflict do nothing returning *
)
select c.email,c.tour,c.rappel from candidats c join prises p using(tour,debut,rappel);
$function$
;
CREATE OR REPLACE FUNCTION public.fk_push_propositions()
 RETURNS TABLE(email text, tag text, contenu text)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
with avis as (delete from fk_offres.avis_chef returning id)
select n.destinataire_email::text,'decision-'||n.id,n.message::text from avis join public.notifications_app n using(id)
join auth.users u on lower(u.email)=lower(n.destinataire_email) join fk_offres.chef c on c.uid=u.id
where n.lue_le is null and n.cree_le>now()-interval '2 hours' and u.deleted_at is null
union all
select p.email,'offre-'||p.tour,case when p.rappel then 'Petit rappel, une prestation attend ta réponse.'
when fk_offres.delai(f.genre,t.membre) is null then case when jsonb_array_length(t.fil)>0 then 'Jordan a répondu à ta question.' else 'Jordan te propose un rôle pour un événement.' end
when jsonb_array_length(t.fil)>0 then 'Jordan a répondu à ta question. Tu as '||fk_offres.heures_reponse(f.genre)||' h pour décider.'
else 'Jordan te propose une prestation. Tu as '||fk_offres.heures_reponse(f.genre)||' h pour répondre.' end
from public.fk_prendre_push_offres() p join fk_offres.tours t on t.id::text=p.tour join fk_offres.files f on f.id=t.file_id;
$function$
;