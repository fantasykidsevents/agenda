-- Durable outbox for member proposals and replies. No historical push claims are reset.
create table if not exists fk_offres.push_livraisons (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  tag text not null,
  contenu text not null,
  cree_le timestamptz not null default now(),
  prochaine_tentative timestamptz not null default now(),
  tentatives integer not null default 0,
  bail uuid,
  bail_jusque timestamptz,
  etat text not null default 'attente' check(etat in ('attente','envoye','ignore','echec')),
  resultat text,
  termine_le timestamptz
);
alter table fk_offres.push_livraisons enable row level security;
revoke all on fk_offres.push_livraisons from public, anon, authenticated;
create index if not exists push_livraisons_attente_idx on fk_offres.push_livraisons(prochaine_tentative) where etat='attente';

-- Verify a scheduled caller using PostgREST's authenticated service role, never an unverified JWT claim.
create or replace function public.fk_verifier_planificateur()
returns boolean language sql stable security invoker set search_path to ''
as $$ select current_user = 'service_role' $$;
revoke all on function public.fk_verifier_planificateur() from public, anon, authenticated;
grant execute on function public.fk_verifier_planificateur() to service_role;

-- The existing claim and outbox insert are one transaction. A lost HTTP response no longer loses the alert.
create or replace function public.fk_reclamer_push_propositions()
returns table(id uuid,email text,tag text,contenu text,bail uuid)
language plpgsql security definer set search_path to ''
as $$
begin
  delete from fk_offres.push_livraisons q where q.termine_le<now()-interval '14 days';
  insert into fk_offres.push_livraisons(email,tag,contenu)
  select p.email,p.tag,p.contenu from public.fk_push_propositions() p;
  -- Skip expired, obsolete or no-longer-assigned proposals, without retrying historical claims.
  update fk_offres.push_livraisons q set etat='ignore',resultat='expiree_ou_terminee',termine_le=now(),bail=null,bail_jusque=null
  where q.etat='attente' and (q.bail_jusque is null or q.bail_jusque<=now()) and
    (q.cree_le<=now()-interval '1 hour' or
      (q.tag like 'offre-%' and not exists(
        select from fk_offres.tours t join fk_offres.files f on f.id=t.file_id
          join auth.users u on u.id=t.uid join public.equipe a on a.id=t.membre
        where 'offre-'||t.id::text=q.tag and f.etat='ouverte' and t.etat='attente'
          and fk_offres.valide(f) and u.deleted_at is null and lower(u.email)=lower(q.email) and lower(a.email)=lower(u.email)
          and coalesce(t.relance_manuelle,t.debut)<=q.cree_le
          and (fk_offres.delai(f.genre,t.membre) is null or t.debut>now()-make_interval(hours=>fk_offres.delai(f.genre,t.membre)))
      )) or (q.tag like 'decision-%' and not exists(
        select from public.notifications_app n join auth.users u on lower(u.email)=lower(n.destinataire_email)
          join fk_offres.chef c on c.uid=u.id
        where 'decision-'||n.id::text=q.tag and lower(n.destinataire_email)=lower(q.email)
          and u.deleted_at is null and (n.lue_le is null or n.message like '% accepte %' or n.message like '% refuse %')
      )));
  update fk_offres.push_livraisons q set etat='echec',resultat='limite_tentatives',termine_le=now(),bail=null,bail_jusque=null
  where q.etat='attente' and q.tentatives>=5 and (q.bail_jusque is null or q.bail_jusque<=now());
  return query
    with emprunts as (
      select q.id from fk_offres.push_livraisons q
      where q.etat='attente' and q.tentatives<5 and q.prochaine_tentative<=now() and (q.bail_jusque is null or q.bail_jusque<=now())
      order by q.prochaine_tentative,q.cree_le,q.id limit 10 for update skip locked
    ), prises as (
      update fk_offres.push_livraisons q set tentatives=q.tentatives+1,bail=gen_random_uuid(),bail_jusque=now()+interval '3 minutes'
      from emprunts e where q.id=e.id returning q.id,q.email,q.tag,q.contenu,q.bail
    ) select p.id,p.email,p.tag,p.contenu,p.bail from prises p;
end $$;
revoke all on function public.fk_reclamer_push_propositions() from public, anon, authenticated;
grant execute on function public.fk_reclamer_push_propositions() to service_role;

-- Ignore means the member explicitly opted out. Zero or an exception is retryable; a stale lease cannot acknowledge another worker's attempt.
create or replace function public.fk_confirmer_push_proposition(p_id uuid,p_bail uuid,p_resultat text)
returns boolean language plpgsql security definer set search_path to ''
as $$
begin
  if p_resultat is null or p_resultat not in ('envoye','desactive','echec') then raise exception 'Résultat invalide'; end if;
  update fk_offres.push_livraisons q set
    etat=case when p_resultat='envoye' then 'envoye' when p_resultat='desactive' then 'ignore' when q.tentatives>=5 then 'echec' else 'attente' end,
    resultat=p_resultat,termine_le=case when p_resultat in ('envoye','desactive') or q.tentatives>=5 then now() else null end,
    prochaine_tentative=case when p_resultat='echec' then now()+make_interval(mins=>2*q.tentatives) else q.prochaine_tentative end,
    bail=null,bail_jusque=null
  where q.id=p_id and q.bail=p_bail and q.etat='attente';
  return found;
end $$;
revoke all on function public.fk_confirmer_push_proposition(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.fk_confirmer_push_proposition(uuid,uuid,text) to service_role;

-- Minute cron checks eligible new offers, supervisor replies and pending retries (not just supervisor replies).
create or replace function fk_offres.push_a_traiter()
returns boolean language sql stable set search_path to ''
as $$
select exists(
  select from fk_offres.avis_chef a join public.notifications_app n using(id) where n.cree_le>now()-interval '2 hours'
) or exists(
  select from fk_offres.push_livraisons q where q.etat='attente' and q.prochaine_tentative<=now() and (q.bail_jusque is null or q.bail_jusque<=now())
) or exists(
  select from fk_offres.tours t join fk_offres.files f on f.id=t.file_id
  join auth.users u on u.id=t.uid join public.equipe a on a.id=t.membre and lower(a.email)=lower(u.email)
  where f.etat='ouverte' and t.etat='attente' and u.deleted_at is null and fk_offres.valide(f) and t.debut<=now()
  and ((fk_offres.delai(f.genre,t.membre) is null and coalesce(t.relance_manuelle,t.debut)>now()-interval '12 hours')
    or (t.debut>now()-make_interval(hours=>fk_offres.delai(f.genre,t.membre)) and (t.rappel or t.debut>now()-interval '12 hours')))
  and not exists(select from fk_offres.push_pris p where p.tour=t.id::text and p.debut=coalesce(t.relance_manuelle,t.debut) and p.rappel=(t.relance_manuelle is not null or t.rappel))
)
$$;
revoke all on function fk_offres.push_a_traiter() from public, anon, authenticated;


notify pgrst,'reload schema';
