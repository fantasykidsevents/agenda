create or replace function public.fk_confirmer_resa_site()
returns trigger language plpgsql security invoker set search_path='' as $$
begin
  if current_user <> 'service_role' or new.source is distinct from 'site'
    or nullif(trim(new.wix_submission_id),'') is null or new.confirmee_le is not null
    or new.invitation or coalesce(new.adultes,0)<1 or coalesce(new.enfants,-1)<0
    or new.places is distinct from new.adultes + new.enfants
    or coalesce(new.email,'') !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
    or coalesce(trim(new.nom),'') in ('','?') then return new; end if;
  -- Même verrou que confirmer_liste_attente, avant de compter le groupe entier.
  perform pg_advisory_xact_lock(hashtextextended(new.evenement_id::text,0));
  if exists(select from public.places_evenements_calcul() p
    join public.evenements e on e.id=p.evenement_id
    where p.evenement_id=new.evenement_id and p.restantes>=new.places
    and e.statut='confirme') then
    new.confirmee_le:=now();
  end if;
  return new;
end $$;
revoke all on function public.fk_confirmer_resa_site() from public,anon,authenticated;
create trigger fk_confirmer_resa_site before insert on public.reservations
for each row execute function public.fk_confirmer_resa_site();
