create table public.transferts_caisses (id uuid primary key, evenement_id uuid not null references public.evenements(id), source text not null check(source in ('vente','tombola')), centimes integer not null check(centimes>0), cree_le timestamptz not null default now(), auteur text not null default public.mon_prenom());
create index on public.transferts_caisses(evenement_id);
alter table public.transferts_caisses enable row level security;
revoke all on public.transferts_caisses from public,anon,authenticated;
grant select,insert on public.transferts_caisses to authenticated;
create policy consulter on public.transferts_caisses for select to authenticated using(public.is_responsable());
create policy enregistrer on public.transferts_caisses for insert to authenticated with check(public.is_responsable() and auteur=public.mon_prenom());