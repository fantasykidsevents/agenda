create table fk_offres.push_pris(tour text, debut timestamptz, rappel boolean, primary key(tour,debut,rappel));
alter table fk_offres.push_pris enable row level security;
create function public.fk_prendre_push_offres() returns table(email text,tour text,rappel boolean)
language sql security definer set search_path='' as $$
with candidats as (
 select t.id::text tour,t.debut,t.rappel,u.email::text email
 from fk_offres.tours t join fk_offres.files f on f.id=t.file_id
 join auth.users u on u.id=t.uid join public.equipe a on a.id=t.membre and lower(a.email)=lower(u.email)
 where f.etat='ouverte' and t.etat='attente' and u.deleted_at is null and fk_offres.valide(f)
 and t.debut<=now() and t.debut>now()-interval '24 hours'
 and (t.rappel or t.debut>now()-interval '12 hours')
), prises as (
 insert into fk_offres.push_pris(tour,debut,rappel) select tour,debut,rappel from candidats on conflict do nothing returning *
)
select c.email,c.tour,c.rappel from candidats c join prises p using(tour,debut,rappel);
$$;
revoke all on function public.fk_prendre_push_offres() from public,anon,authenticated;
grant execute on function public.fk_prendre_push_offres() to service_role;
create table fk_offres.avis_chef(id uuid primary key references public.notifications_app(id) on delete cascade);
alter table fk_offres.avis_chef enable row level security;
create or replace function fk_offres.message(dest uuid,txt text) returns void language sql set search_path='' as $$
 with avis as (insert into public.notifications_app(destinataire_email,titre,message,type,lien)
 select email,'✨ Proposition de prestation',txt,'proposition','./index.html?vue=mine' from auth.users where id=dest returning id)
 insert into fk_offres.avis_chef select id from avis where exists(select from fk_offres.chef where uid=dest);
$$;
do $migration$
declare d text;
begin
select pg_get_functiondef(oid) into strict d from pg_proc where proname='horloge' and pronamespace='fk_offres'::regnamespace;
execute replace(d,$a$update fk_offres.tours set etat='expirée' where id=t.id;$a$,$a$update fk_offres.tours set etat='expirée' where id=t.id;
 perform fk_offres.message((select uid from fk_offres.chef),'Délai expiré sans réponse pour '||f.role||' le '||to_char(f.jour,'DD/MM')||'.');$a$);
end $migration$;
create function public.fk_push_propositions() returns table(email text,tag text,contenu text)
language sql security definer set search_path='' as $$
with avis as (delete from fk_offres.avis_chef returning id)
select n.destinataire_email::text,'decision-'||n.id,n.message::text from avis join public.notifications_app n using(id)
join auth.users u on lower(u.email)=lower(n.destinataire_email) join fk_offres.chef c on c.uid=u.id
where n.lue_le is null and n.cree_le>now()-interval '2 hours' and u.deleted_at is null
union all
select p.email,'offre-'||p.tour,case when p.rappel then 'Petit rappel, une prestation attend ta réponse.'
when jsonb_array_length(t.fil)>0 then 'Jordan a répondu à ta question. Tu as 24 h pour décider.'
else 'Jordan te propose une prestation. Tu as 24 h pour répondre.' end
from public.fk_prendre_push_offres() p join fk_offres.tours t on t.id::text=p.tour;
$$;
revoke all on function public.fk_push_propositions() from public,anon,authenticated;
grant execute on function public.fk_push_propositions() to service_role;