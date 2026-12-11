create table public.comptages_caisse_archives (
id uuid primary key, evenement_id uuid not null references public.evenements(id), cree_le timestamptz not null default now(), auteur text not null default public.mon_prenom(), nom text not null check(length(trim(nom)) between 1 and 100), origine text not null, destination text not null, resultat jsonb not null
);
alter table public.comptages_caisse_archives enable row level security;
revoke all on public.comptages_caisse_archives from public, anon, authenticated;
grant select,insert on public.comptages_caisse_archives to authenticated;
create policy consulter on public.comptages_caisse_archives for select to authenticated using(public.is_responsable());
create policy archiver on public.comptages_caisse_archives for insert to authenticated with check(public.is_responsable() and auteur=public.mon_prenom());
create index on public.comptages_caisse_archives(evenement_id, cree_le desc);