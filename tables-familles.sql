create table public.tables_familles(
 evenement_id uuid not null references public.evenements(id) on delete cascade,
 indice integer not null check(indice>=0),
 cle uuid not null unique default gen_random_uuid(),
 primary key(evenement_id,indice)
);
alter table public.tables_familles enable row level security;
revoke all on public.tables_familles from public,anon,authenticated;
grant select,insert on public.tables_familles to authenticated;
create policy gerer_tables_familles on public.tables_familles to authenticated using(public.is_responsable()) with check(public.is_responsable());
create function public.etat_table_famille(jeton_table uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('titre',e.titre,'numero',f.indice+1,'livre',l.jeton,
 'photo',case when (e.caisse_config#>'{_tournante,photo,cur}') @> jsonb_build_array(f.indice) then 'appel'
              when (e.caisse_config#>'{_tournante,photo,fait}') @> jsonb_build_array(f.indice) then 'fini' else 'attente' end,
 'buffet',case when (e.caisse_config#>'{_tournante,buffet,cur}') @> jsonb_build_array(f.indice) then 'appel'
               when (e.caisse_config#>'{_tournante,buffet,fait}') @> jsonb_build_array(f.indice) then 'fini' else 'attente' end)
 from public.tables_familles f join public.evenements e on e.id=f.evenement_id
 left join public.livres_fantasy l on l.evenement_id=e.id and l.ouvert
 where f.cle=jeton_table and e.statut is distinct from 'annule'
 and f.indice < case when jsonb_typeof(e.resa_tables)='array' then coalesce(nullif(jsonb_array_length(e.resa_tables),0),12) else 12 end
$$;
revoke all on function public.etat_table_famille(uuid) from public;
grant execute on function public.etat_table_famille(uuid) to anon,authenticated;
