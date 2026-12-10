alter table public.mots_fantasy
 add column note smallint check(note between 1 and 5),
 add column animations smallint check(animations between 1 and 5),
 add column accueil smallint check(accueil between 1 and 5),
 add column retour text check(retour in ('Oui','Peut-être','Non')),
 add column raisons text[], add column precision_avis text,
 drop constraint mots_fantasy_mot_check,
 add constraint mot_longueur check(length(mot)<=800),
 add constraint explication check(least(note,animations,accueil)>3 or length(btrim(coalesce(precision_avis,'')))>=2);
create or replace function public.livre_fantasy(cle uuid, texte text default null, auteur text default '') returns text
language sql stable security definer set search_path='' as $$
 select coalesce(e.titre,'Fantasy Kids Events') from public.livres_fantasy l join public.evenements e on e.id=l.evenement_id
 where texte is null and l.jeton=cle and l.ouvert and e.statut is distinct from 'annule'
$$;
create function public.avis_fantasy(cle uuid, envoi uuid, generale int, animation int, organisation int,
 revenir text, motifs text[], precision_mot text, texte text, auteur text) returns boolean
language plpgsql security definer set search_path='' as $$
declare ev uuid; faible boolean:=least(generale,animation,organisation)<=3;
begin
 select l.evenement_id into ev from public.livres_fantasy l join public.evenements e on e.id=l.evenement_id
 where l.jeton=cle and l.ouvert and e.statut is distinct from 'annule' for update of l;
 if ev is null then return false; end if;
 if generale is null or envoi is null or length(precision_mot)>800 or cardinality(motifs)>9 or
 not (motifs <@ array['Temps d’attente','Organisation','Accueil','Personnages','Animations et ateliers','Décoration','Nourriture et boissons','Rapport qualité-prix','Autre']) or
 (faible and length(regexp_replace(coalesce(precision_mot,''),'[[:space:]]','','g'))<2) or
 (select count(*) from public.mots_fantasy where evenement_id=ev and cree>now()-interval '1 minute')>=60
 then raise exception 'Avis invalide ou trop nombreux'; end if;
 insert into public.mots_fantasy(id,evenement_id,signature,mot,note,animations,accueil,retour,raisons,precision_avis)
 values(envoi,ev,trim(auteur),trim(texte),generale,animation,organisation,revenir,
 case when faible then motifs end,case when faible then trim(precision_mot) end)
 on conflict(id) do nothing;
 return true;
end $$;
revoke all on function public.avis_fantasy(uuid,uuid,int,int,int,text,text[],text,text,text) from public;
grant execute on function public.avis_fantasy(uuid,uuid,int,int,int,text,text[],text,text,text) to anon,authenticated;
