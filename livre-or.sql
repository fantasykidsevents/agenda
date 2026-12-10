alter table public.mailings_evenements drop constraint mailings_evenements_filtre_check,
  add constraint mailings_evenements_filtre_check check(filtre in ('tous','confirmes','acomptes_manquants','presents'));
create table public.livres_fantasy(
 evenement_id uuid primary key references public.evenements(id) on delete cascade,
 jeton uuid unique not null default gen_random_uuid(), ouvert boolean not null default true
);
create table public.mots_fantasy(
 id uuid primary key default gen_random_uuid(),
 evenement_id uuid not null references public.livres_fantasy(evenement_id) on delete cascade,
 signature text not null check(length(signature)<=50),
 mot text not null check(length(mot) between 2 and 800),
 cree timestamptz not null default now()
);
create index mots_fantasy_date on public.mots_fantasy(evenement_id,cree desc);
alter table public.livres_fantasy enable row level security;
alter table public.mots_fantasy enable row level security;
revoke all on public.livres_fantasy,public.mots_fantasy from public,anon,authenticated;
grant select,insert,update on public.livres_fantasy to authenticated;
grant select,delete on public.mots_fantasy to authenticated;
create policy gerer_livres on public.livres_fantasy to authenticated using(public.is_responsable()) with check(public.is_responsable());
create policy gerer_mots on public.mots_fantasy to authenticated using(public.is_responsable());
create function public.livre_fantasy(cle uuid, texte text default null, auteur text default '') returns text
language plpgsql security definer set search_path='' as $$
declare ev uuid; titre_ev text;
begin
 select l.evenement_id,e.titre into ev,titre_ev from public.livres_fantasy l join public.evenements e on e.id=l.evenement_id
 where l.jeton=cle and l.ouvert and e.statut is distinct from 'annule' for update of l;
 if ev is null then return null; end if;
 if texte is not null then
   if length(trim(texte)) not between 2 and 800 or length(auteur)>50 or
     (select count(*) from public.mots_fantasy where evenement_id=ev and cree>now()-interval '1 minute')>=60
     then raise exception 'Message refusé'; end if;
   if not exists(select 1 from public.mots_fantasy where evenement_id=ev and signature=trim(coalesce(auteur,'')) and mot=trim(texte) and cree>now()-interval '5 minutes') then
     insert into public.mots_fantasy(evenement_id,signature,mot) values(ev,trim(coalesce(auteur,'')),trim(texte));
   end if;
 end if;
 return coalesce(titre_ev,'Fantasy Kids Events');
end $$;
revoke all on function public.livre_fantasy(uuid,text,text) from public;
grant execute on function public.livre_fantasy(uuid,text,text) to anon,authenticated;
