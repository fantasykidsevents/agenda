alter table public.pointages add column points_regles integer;
update public.pointages set points_regles = floor(extract(epoch from(fin-debut))/3600)::integer +
(case when mod(floor(extract(epoch from(fin-debut))/60)::integer,60) >= greatest(1,least(60,coalesce((select nullif(valeur,'')::integer from public.reglages where cle='point_seuil'),30))) then 1 else 0 end)
where paye_le is not null and fin is not null;
create function public.points_fin_journee(p public.pointages) returns boolean language sql stable security definer set search_path='' as $$
select coalesce((select j.fin >= t.debut and j.fin <= coalesce(t.fin,now())
from public.pointages t cross join lateral (
select z.fin from public.pointages z where lower(z.prenom)='jordan'
and z.evenement_id is not distinct from t.evenement_id
and (z.debut at time zone 'Europe/Brussels')::date=(t.debut at time zone 'Europe/Brussels')::date
order by z.debut desc limit 1) j where t.id=p.id and
(public.is_responsable() or lower(t.prenom)=lower(public.mon_prenom()))),false) $$;
revoke all on function public.points_fin_journee(public.pointages) from public, anon;
grant execute on function public.points_fin_journee(public.pointages) to authenticated;
create function public.figer_points_regles() returns trigger language plpgsql set search_path='' as $$
begin
if new.paye_le is null then new.points_regles:=null;
elsif old.paye_le is null and new.fin is not null then
new.points_regles:=case when public.points_fin_journee(old) then ceil(extract(epoch from(new.fin-new.debut))/3600) else floor(extract(epoch from(new.fin-new.debut))/3600) end;
end if; return new; end $$;
create trigger figer_points_regles before update of paye_le on public.pointages for each row execute function public.figer_points_regles();
notify pgrst,'reload schema';