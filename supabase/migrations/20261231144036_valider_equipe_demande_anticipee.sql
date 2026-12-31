alter table public.demandes_anticipees
  add column if not exists equipe_validee text,
  add column if not exists equipe_validee_le timestamptz;

create or replace function public.fk_valider_equipe_anticipee(p_ev uuid, p_equipe text)
returns boolean language plpgsql security definer
set search_path = ''
as $$
declare
  e public.evenements%rowtype;
  a public.demandes_anticipees%rowtype;
  noms integer;
  roles text[];
begin
  if auth.uid() is null or not exists (
    select 1 from public.equipe m join auth.users u on lower(btrim(u.email))=lower(btrim(m.email))
    where u.id=auth.uid() and u.deleted_at is null and m.responsable is true
  ) then raise exception 'Action réservée au responsable.'; end if;
  select * into e from public.evenements where id=p_ev for update;
  if not found or e.statut<>'en_attente' or e.type_evenement<>'animation' then
    raise exception 'La demande n’est plus en attente.'; end if;
  select * into a from public.demandes_anticipees where evenement_id=p_ev for update;
  if not found or a.statut not in ('anticipee','a_traiter') or a.date_ouverture<=(now() at time zone 'Europe/Brussels')::date then
    raise exception 'Cette demande n’est plus en attente anticipée.'; end if;
  if nullif(btrim(coalesce(p_equipe,'')),'') is null or e.animateurs is distinct from p_equipe then
    raise exception 'L’équipe a changé, actualise la fiche.'; end if;
  if exists(select 1 from fk_offres.files f where f.ev=p_ev and f.etat='ouverte') then
    raise exception 'Une proposition attend encore une réponse.'; end if;
  with attribution as (
    select lower(btrim(split_part(x,'(',1))) nom,
      lower(btrim(substring(x from '\(([^()]*)\)\s*$'))) role
    from regexp_split_to_table(e.animateurs,',') x
  ), costumes as (
    select * from attribution where nom<>'' and nullif(role,'') is not null and role not in ('acc','accompagnement')
      and exists(select from public.equipe m where lower(btrim(m.prenom))=attribution.nom)
  )
  select count(distinct nom),array_agg(distinct role) into noms,roles from costumes;
  if noms<1 or (coalesce(e.theme,e.titre,'') ilike '%superstar%' and
     (noms<3 or not coalesce(roles @> array['rumi','mira','zoey'],false))) then
    raise exception 'Les personnages requis ne sont pas encore attribués.'; end if;
  update public.demandes_anticipees set statut='a_traiter', equipe_validee=p_equipe,
    equipe_validee_le=now(), token_hash=null, modifie_le=now() where evenement_id=p_ev;
  return true;
end $$;
revoke execute on function public.fk_valider_equipe_anticipee(uuid,text) from public, anon;
grant execute on function public.fk_valider_equipe_anticipee(uuid,text) to authenticated;
