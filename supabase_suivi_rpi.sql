create table public.suivi_rpi (
 evenement_id uuid not null references public.evenements(id) on delete cascade,
 prenom text not null check(length(trim(prenom))>0),
 statut text not null check(statut in ('encode','sans_objet','a_encoder')),
 prestation numeric not null check(prestation>0),
 date_prestation date not null,
 modifie_le timestamptz not null default now(),
 primary key(evenement_id,prenom)
);
alter table public.suivi_rpi enable row level security;
revoke all on public.suivi_rpi from public,anon,authenticated;
grant select,insert,update on public.suivi_rpi to authenticated;
create policy suivi_rpi_responsable on public.suivi_rpi for all to authenticated
using ((select public.fk_factures_est_responsable()))
with check ((select public.fk_factures_est_responsable()));
notify pgrst, 'reload schema';