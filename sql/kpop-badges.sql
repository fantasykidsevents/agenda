-- Fantasy App / K-pop Day. À exécuter manuellement dans le SQL Editor.
begin;
create extension if not exists unaccent with schema extensions;
create table if not exists public.reservation_enfants (
 id uuid primary key default gen_random_uuid(),
 reservation_id uuid not null references public.reservations(id) on delete cascade,
 evenement_id uuid not null references public.evenements(id) on delete cascade,
 prenom text not null check (char_length(btrim(prenom)) between 1 and 20),
 age integer not null check (age between 2 and 14),
 numero_badge integer not null check (numero_badge>0),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(evenement_id,numero_badge)
);
create index if not exists reservation_enfants_reservation_idx on public.reservation_enfants(reservation_id);
alter table public.reservation_enfants enable row level security;
revoke all on public.reservation_enfants from public, anon, authenticated;
grant select on public.reservation_enfants to authenticated;
grant all on public.reservation_enfants to service_role;
drop policy if exists enfants_responsables on public.reservation_enfants;
create policy enfants_responsables on public.reservation_enfants for select to authenticated using (public.fk_factures_est_responsable());
create table if not exists public.reservation_liens_enfants (
 reservation_id uuid primary key references public.reservations(id) on delete cascade,
 jeton_hash text not null unique, created_at timestamptz not null default now()
);
alter table public.reservation_liens_enfants enable row level security;
revoke all on public.reservation_liens_enfants from public, anon, authenticated;
grant all on public.reservation_liens_enfants to service_role;
-- Compteur durable : les badges supprimés ne seront jamais réattribués.
create schema if not exists fantasy_badges_private;
revoke all on schema fantasy_badges_private from public,anon,authenticated;
create table if not exists fantasy_badges_private.compteurs (
 evenement_id uuid primary key references public.evenements(id) on delete cascade,
 dernier integer not null default 0
);
create table if not exists fantasy_badges_private.campagnes (
 evenement_id uuid primary key references public.evenements(id) on delete cascade,
 ouverte_le timestamptz not null default now()
);
-- Seul l'événement K-pop concerné est éligible.
create or replace function fantasy_badges_private.eligible(p_ev uuid) returns boolean
language sql stable set search_path='' as $$
 select p_ev='5a2ec0c3-6910-5b09-8515-1b96afe8cd64'::uuid
$$;
create or replace function fantasy_badges_private.active(p_places integer,p_annulations jsonb) returns boolean
language sql immutable set search_path='' as $$
 select coalesce(p_places,0)>coalesce((select sum(greatest(0,coalesce((a->>'n')::integer,0))) from jsonb_array_elements(coalesce(p_annulations,'[]'::jsonb)) a),0)
$$;
create or replace function fantasy_badges_private.cle(p text) returns text
language sql stable set search_path='' as $$
 select lower(extensions.unaccent(btrim(p)))
$$;
create or replace function fantasy_badges_private.infos(p_res uuid) returns jsonb
language sql stable set search_path='' as $$
 select jsonb_build_object(
 'evenement_titre',e.titre,'evenement_date',e.date,'famille',r.nom,
 'places_enfants',greatest(0,coalesce(r.enfants,0)),
 'modifiable', (now() at time zone 'Europe/Brussels')::date < e.date-3
    and coalesce(e.statut,'')<>'annule' and fantasy_badges_private.active(r.places,r.annulations),
 'enfants',coalesce((select jsonb_agg(jsonb_build_object('prenom',c.prenom,'age',c.age,'numero_badge',c.numero_badge) order by c.numero_badge)
 from public.reservation_enfants c where c.reservation_id=r.id),'[]'::jsonb))
 from public.reservations r join public.evenements e on e.id=r.evenement_id
 where r.id=p_res and fantasy_badges_private.eligible(e.id)
$$;
-- Accès public exclusivement par un jeton de 256 bits, jamais par un identifiant.
create or replace function public.enfants_lien_infos(p_jeton text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare rid uuid;
begin
 if p_jeton is null or p_jeton !~ '^[0-9a-f]{64}$' then return null; end if;
 select reservation_id into rid from public.reservation_liens_enfants where jeton_hash=encode(extensions.digest(p_jeton,'sha256'),'hex');
 return fantasy_badges_private.infos(rid);
end $$;
create or replace function public.enfants_enregistrer(p_jeton text,p_enfants jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare rid uuid; r record; e record; item jsonb; nom text; a integer; c record; nouveau integer; gardes uuid[]:='{}';
begin
 if p_jeton is null or p_jeton !~ '^[0-9a-f]{64}$' then return jsonb_build_object('erreur','jeton_invalide'); end if;
 select reservation_id into rid from public.reservation_liens_enfants where jeton_hash=encode(extensions.digest(p_jeton,'sha256'),'hex') for update;
 if rid is null then return jsonb_build_object('erreur','jeton_invalide'); end if;
 select * into r from public.reservations where id=rid for update;
 if not found or not fantasy_badges_private.eligible(r.evenement_id) then return jsonb_build_object('erreur','jeton_invalide'); end if;
 select * into e from public.evenements where id=r.evenement_id for share;
 if not found or (now() at time zone 'Europe/Brussels')::date>=e.date-3 or coalesce(e.statut,'')='annule' or not fantasy_badges_private.active(r.places,r.annulations) then return jsonb_build_object('erreur','ferme'); end if;
 if jsonb_typeof(p_enfants) is distinct from 'array' then return jsonb_build_object('erreur','prenom_invalide'); end if;
 if jsonb_array_length(p_enfants)>greatest(0,coalesce(r.enfants,0)) then return jsonb_build_object('erreur','trop_enfants'); end if;
 for item in select value from jsonb_array_elements(p_enfants) loop
   if jsonb_typeof(item->'prenom') is distinct from 'string' or coalesce(char_length(btrim(item->>'prenom')),0) not between 1 and 20 then return jsonb_build_object('erreur','prenom_invalide'); end if;
   if jsonb_typeof(item->'age') is distinct from 'number' or coalesce(item->>'age','') !~ '^(?:[2-9]|1[0-4])$' then return jsonb_build_object('erreur','age_invalide'); end if;
 end loop;
 insert into fantasy_badges_private.compteurs(evenement_id,dernier)
 values(e.id,coalesce((select max(numero_badge) from public.reservation_enfants where evenement_id=e.id),0))
 on conflict(evenement_id) do nothing;
 perform 1 from fantasy_badges_private.compteurs where evenement_id=e.id for update;
 for item in select value from jsonb_array_elements(p_enfants) loop
   nom:=btrim(item->>'prenom'); a:=(item->>'age')::integer;
   select id,numero_badge into c from public.reservation_enfants
     where reservation_id=rid and not(id=any(gardes)) and fantasy_badges_private.cle(prenom)=fantasy_badges_private.cle(nom)
     order by numero_badge limit 1;
   if found then
     update public.reservation_enfants set prenom=nom,age=a,updated_at=now() where id=c.id;
     gardes:=array_append(gardes,c.id);
   else
     update fantasy_badges_private.compteurs set dernier=dernier+1 where evenement_id=e.id returning dernier into nouveau;
     insert into public.reservation_enfants(reservation_id,evenement_id,prenom,age,numero_badge)
       values(rid,e.id,nom,a,nouveau) returning id into c;
     gardes:=array_append(gardes,c.id);
   end if;
 end loop;
 delete from public.reservation_enfants where reservation_id=rid and not(id=any(gardes));
 return fantasy_badges_private.infos(rid);
end $$;
-- Fonctions réservées au service de mail. L'ouverture est manuelle.
create or replace function public.enfants_ouvrir_campagne(p_ev uuid) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if not fantasy_badges_private.eligible(p_ev) or not exists(select 1 from public.evenements where id=p_ev and coalesce(statut,'')<>'annule' and (now() at time zone 'Europe/Brussels')::date<date-3) then return false; end if;
 insert into fantasy_badges_private.campagnes(evenement_id) values(p_ev) on conflict do nothing;
 return true;
end $$;
create or replace function public.enfants_creer_lien(p_res uuid) returns text
language plpgsql security definer set search_path='' as $$
declare r record; j text;
begin
 select * into r from public.reservations where id=p_res;
 if not found or not fantasy_badges_private.eligible(r.evenement_id) or coalesce(r.enfants,0)<=0 or not fantasy_badges_private.active(r.places,r.annulations) then return null; end if;
 if not exists(select 1 from fantasy_badges_private.campagnes where evenement_id=r.evenement_id) or not exists(select 1 from public.evenements where id=r.evenement_id and coalesce(statut,'')<>'annule' and (now() at time zone 'Europe/Brussels')::date<date-3) then return null; end if;
 j:=encode(extensions.gen_random_bytes(32),'hex');
 insert into public.reservation_liens_enfants(reservation_id,jeton_hash) values(p_res,encode(extensions.digest(j,'sha256'),'hex'))
 on conflict(reservation_id) do update set jeton_hash=excluded.jeton_hash,created_at=now();
 return j;
end $$;
revoke all on function public.enfants_lien_infos(text),public.enfants_enregistrer(text,jsonb),public.enfants_ouvrir_campagne(uuid),public.enfants_creer_lien(uuid) from public,anon,authenticated;
grant execute on function public.enfants_lien_infos(text),public.enfants_enregistrer(text,jsonb) to anon,authenticated;
grant execute on function public.enfants_ouvrir_campagne(uuid),public.enfants_creer_lien(uuid) to service_role;
revoke all on all functions in schema fantasy_badges_private from public,anon,authenticated;
commit;
