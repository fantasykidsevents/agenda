create table fk_repas.push_envoyes(notif uuid primary key references public.notifications_app(id) on delete cascade, pris_le timestamptz not null default now());
alter table fk_repas.push_envoyes enable row level security;
create function public.fk_prendre_push_repas() returns table(email text,titre text,message text,ev text)
language sql security definer set search_path='' as $$
with candidats as (
 select n.id,a.email::text,n.titre::text,n.message::text,e.id::text as ev
 from public.notifications_app n join public.evenements e on e.id::text=n.evenement_id
 join public.equipe a on lower(a.email)=lower(n.destinataire_email)
 where n.type='repas' and n.lue_le is null and n.cree_le>now()-interval '2 hours'
 and n.cle_unique='repas:'||e.id||':'||a.id||':'||(now() at time zone 'Europe/Brussels')::date
 and e.type_evenement='evenement' and e.statut not in ('termine','annule')
 and coalesce(e.theme_app,'')<>'nuit' and concat(e.titre,' ',e.theme)!~* 'nuit\s*magique'
 and (fk_repas.limite(e.date) at time zone 'Europe/Brussels')::date-(now() at time zone 'Europe/Brussels')::date in (1,2)
 and exists(select from unnest(string_to_array(e.animateurs,',')) t where lower(trim(split_part(t,'(',1)))=lower(trim(a.prenom)))
 and not exists(select from fk_repas.commandes c where c.ev=e.id and c.membre=a.id)
 and not exists(select from fk_repas.clotures f where f.ev=e.id)
 and not exists(select from fk_repas.exports x where x.ev=e.id)
), prises as (insert into fk_repas.push_envoyes(notif) select id from candidats on conflict do nothing returning notif)
select k.email,k.titre,k.message,k.ev from candidats k join prises p on p.notif=k.id;
$$;
revoke all on function public.fk_prendre_push_repas() from public,anon,authenticated;
grant execute on function public.fk_prendre_push_repas() to service_role;