create function fk_repas.limite(j date) returns timestamptz language sql immutable set search_path='' as $$
 select (j-((extract(isodow from j)::int+2)%7+1)+time '08:00') at time zone 'Europe/Brussels';
$$;
create table fk_repas.exports(ev uuid primary key references public.evenements(id) on delete cascade, cree timestamptz default now());
alter table fk_repas.exports enable row level security;
alter table public.courses add column repas_ev uuid references public.evenements(id) on delete set null,add column repas_type smallint;
create unique index courses_repas_unique on public.courses(repas_ev,repas_type);
create or replace function public.fk_petits_pains(eid uuid,action text default 'lire',quantites integer[] default null,precision_autre text default '') returns jsonb language plpgsql security definer set search_path='' as $$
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
 if action='ouvrir' and clock_timestamp()>=fk_repas.limite(e.date) then raise exception 'La commande du jeudi est clôturée.';end if;
 if action in ('fermer','ouvrir') and patron then
   if action='fermer' then insert into fk_repas.clotures values(eid) on conflict do nothing;
   else delete from fk_repas.clotures where ev=eid; end if;
 elsif action not in ('lire','commander') then raise exception 'Action non autorisée';end if;
 ferme:=clock_timestamp()>=fk_repas.limite(e.date) or e.date<(now() at time zone 'Europe/Brussels')::date or e.statut='termine' or exists(select from fk_repas.clotures where ev=eid);
 if action='commander' then
   if not ok then raise exception 'Inscription requise';end if;
   if ferme then raise exception 'Commandes clôturées';end if;
   if quantites is null or array_ndims(quantites) is distinct from 1 or cardinality(quantites)<>7 or array_lower(quantites,1)<>1 or array_position(quantites,null) is not null or 0>any(quantites) or 999<any(quantites) then raise exception 'Quantités invalides';end if;
   note:=case when quantites[7]>0 then trim(coalesce(precision_autre,'')) else '' end;
   if length(note)>240 or (quantites[7]>0 and note='') then raise exception 'Précise la garniture souhaitée';end if;
   insert into fk_repas.commandes(ev,membre,q,autre) values(eid,m.id,quantites,note) on conflict(ev,membre) do update set q=excluded.q,autre=excluded.autre,maj=now();
   update public.notifications_app set lue_le=now() where type='repas' and evenement_id=eid::text and lower(destinataire_email)=lower(m.email) and lue_le is null;
 end if;
 select c.q,c.autre into q,note from fk_repas.commandes c where c.ev=eid and c.membre=m.id;
 if patron then
   select jsonb_agg(jsonb_build_object('nom',a.prenom,'q',c.q,'autre',c.autre,'actif',coalesce(lower(trim(a.prenom))=any(liste),false)) order by a.prenom)
   into recap from public.equipe a left join fk_repas.commandes c on c.ev=eid and c.membre=a.id
   where lower(trim(a.prenom))=any(liste) or c.membre is not null;
 end if;
 return jsonb_build_object('limite',fk_repas.limite(e.date),'exporte',exists(select from fk_repas.exports where ev=eid),'admin',patron,'ferme',ferme,'q',q,'autre',note,'liste',recap);
end $$;

create function fk_repas.planifier() returns void language plpgsql security definer set search_path='' as $$
declare e public.evenements; local_now timestamp:=now() at time zone 'Europe/Brussels'; jeudi date; membres text[]; lib text;
begin
 for e in select v.* from public.evenements v where v.type_evenement='evenement' and v.statut not in ('termine','annule')
 and v.date between local_now::date and local_now::date+9 and coalesce(v.theme_app,'')<>'nuit' and concat(v.titre,' ',v.theme)!~* 'nuit\s*magique'
 and not exists(select from fk_repas.exports x where x.ev=v.id)
 for update skip locked loop
 jeudi:=(fk_repas.limite(e.date) at time zone 'Europe/Brussels')::date;
 select array_agg(distinct lower(trim(split_part(n,'(',1)))) into membres from unnest(string_to_array(e.animateurs,',')) n where trim(n)<>'';
 if now()>=fk_repas.limite(e.date) then
   insert into fk_repas.clotures(ev) values(e.id) on conflict do nothing;
   lib:=coalesce(nullif(trim(e.titre),''),'Événement')||' '||to_char(e.date,'DD/MM');
   insert into public.courses(liste,magasin,article,quantite,ordre,repas_ev,repas_type)
   select lib,'Petits pains mous',(array['Jambon','Fromage','Poulet curry','Salade végé','Américain','Thon mayo','Autres'])[i]||
    case when i=7 then ' · '||string_agg(c.q[7]::text||' × '||c.autre,' · ' order by c.autre) else '' end,
    sum(c.q[i])::text,1000+i,e.id,i
   from fk_repas.commandes c join public.equipe a on a.id=c.membre cross join generate_series(1,7) as g(i)
   where c.ev=e.id and lower(trim(a.prenom))=any(membres) and c.q[i]>0 group by i
   on conflict(repas_ev,repas_type) do nothing;
   insert into fk_repas.exports(ev) values(e.id) on conflict do nothing;
 elsif local_now::date in (jeudi-2,jeudi-1) and local_now::time>=time '18:00' and not exists(select from fk_repas.clotures where ev=e.id) then
   insert into public.notifications_app(destinataire_email,titre,message,type,evenement_id,lien,cle_unique)
   select a.email,'🥪 Petits pains · '||coalesce(e.titre,'Événement'),
   'Merci de choisir tes garnitures ou « Je ne commande rien » pour le mercredi '||to_char(jeudi-1,'DD/MM')||'. Clôture jeudi à 8 h.',
   'repas',e.id::text,'./index.html?vue=mine','repas:'||e.id||':'||a.id||':'||local_now::date
   from public.equipe a where lower(trim(a.prenom))=any(membres) and nullif(trim(a.email),'') is not null
   and not exists(select from fk_repas.commandes c where c.ev=e.id and c.membre=a.id)
   on conflict(cle_unique) do nothing;
 end if;
 end loop;
 update public.notifications_app n set lue_le=now() where n.type='repas' and n.lue_le is null and not exists(
 select from public.evenements v join public.equipe a on lower(a.email)=lower(n.destinataire_email)
 where v.id::text=n.evenement_id and v.statut not in ('annule','termine') and fk_repas.limite(v.date)>now()
 and exists(select from unnest(string_to_array(v.animateurs,',')) t where lower(trim(split_part(t,'(',1)))=lower(trim(a.prenom)))
 and not exists(select from fk_repas.clotures where ev=v.id)
 and not exists(select from fk_repas.commandes where ev=v.id and membre=a.id)
 and not exists(select from public.notifications_app n2 where n2.type='repas' and n2.evenement_id=n.evenement_id and n2.destinataire_email=n.destinataire_email and n2.cree_le>n.cree_le));
end $$;
revoke all on function fk_repas.limite(date),fk_repas.planifier() from public,anon,authenticated;
select cron.schedule('fk_repas_jeudi','*/5 * * * *','select fk_repas.planifier()');