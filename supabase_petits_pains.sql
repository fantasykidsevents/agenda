create schema fk_repas;
revoke all on schema fk_repas from public,anon,authenticated;
create table fk_repas.commandes(
 ev uuid references public.evenements(id) on delete cascade,
 membre uuid not null, q integer[] not null, autre text not null, maj timestamptz not null default now(),
 primary key(ev,membre),check(cardinality(q)=7 and array_ndims(q)=1 and 0<=all(q) and 999>=all(q)),check(length(autre)<=240));
create table fk_repas.clotures(ev uuid primary key references public.evenements(id) on delete cascade);
alter table fk_repas.commandes enable row level security;
alter table fk_repas.clotures enable row level security;
create function public.fk_petits_pains(eid uuid,action text default 'lire',quantites integer[] default null,precision_autre text default '') returns jsonb language plpgsql security definer set search_path='' as $$
declare e public.evenements; m public.equipe; patron boolean; ferme boolean; liste text[]; q integer[]; note text; ok boolean; recap jsonb;
begin
 select a.* into m from public.equipe a join auth.users u on lower(u.email)=lower(a.email) where u.id=auth.uid() and u.deleted_at is null and u.email_confirmed_at is not null;
 if not found then raise exception 'Membre introuvable'; end if;
 patron:=coalesce(m.responsable,false) and exists(select from fk_offres.chef where uid=auth.uid());
 select * into e from public.evenements where id=eid and type_evenement='evenement' and statut<>'annule' and coalesce(theme_app,'')<>'nuit' and concat(titre,' ',theme)!~* 'nuit\s*magique' and date<>'2000-01-01' for update;
 if not found then raise exception 'Événement indisponible'; end if;
 select array_agg(distinct lower(trim(split_part(n,'(',1)))) into liste from unnest(string_to_array(e.animateurs,',')) n where trim(n)<>'';
 ok:=coalesce(lower(trim(m.prenom))=any(liste),false);
 if not patron and not ok then raise exception 'Réservé aux membres de cette journée'; end if;
 if action in ('fermer','ouvrir') and patron then
   if action='fermer' then insert into fk_repas.clotures values(eid) on conflict do nothing;
   else delete from fk_repas.clotures where ev=eid; end if;
 elsif action not in ('lire','commander') then raise exception 'Action non autorisée';end if;
 ferme:=e.date<(now() at time zone 'Europe/Brussels')::date or e.statut='termine' or exists(select from fk_repas.clotures where ev=eid);
 if action='commander' then
   if ferme then raise exception 'Commandes clôturées';end if;
   if quantites is null or array_ndims(quantites) is distinct from 1 or cardinality(quantites)<>7 or array_lower(quantites,1)<>1 or array_position(quantites,null) is not null or 0>any(quantites) or 999<any(quantites) then raise exception 'Quantités invalides';end if;
   note:=case when quantites[7]>0 then trim(coalesce(precision_autre,'')) else '' end;
   if length(note)>240 or (quantites[7]>0 and note='') then raise exception 'Précise la garniture souhaitée';end if;
   insert into fk_repas.commandes(ev,membre,q,autre) values(eid,m.id,quantites,note) on conflict(ev,membre) do update set q=excluded.q,autre=excluded.autre,maj=now();
 end if;
 select c.q,c.autre into q,note from fk_repas.commandes c where c.ev=eid and c.membre=m.id;
 if patron then
   select jsonb_agg(jsonb_build_object('nom',a.prenom,'q',c.q,'autre',c.autre,'actif',a.id=m.id or coalesce(lower(trim(a.prenom))=any(liste),false)) order by a.prenom)
   into recap from public.equipe a left join fk_repas.commandes c on c.ev=eid and c.membre=a.id
   where lower(trim(a.prenom))=any(liste) or c.membre is not null;
 end if;
 return jsonb_build_object('admin',patron,'ferme',ferme,'q',q,'autre',note,'liste',recap);
end $$;
revoke all on function public.fk_petits_pains(uuid,text,integer[],text) from public,anon;
grant execute on function public.fk_petits_pains(uuid,text,integer[],text) to authenticated;