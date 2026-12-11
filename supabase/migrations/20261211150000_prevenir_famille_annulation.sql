create table public.mails_annulations_reservations (
 id uuid primary key default gen_random_uuid(), reservation_id uuid not null,
 evenement_id uuid not null, email text not null, nom text, sans_acompte boolean not null,
 statut text not null default 'attente' check(statut in ('attente','envoi','accepte','echec','retire')),
 cree_le timestamptz not null default now(), traite_le timestamptz);
alter table public.mails_annulations_reservations enable row level security;
revoke all on public.mails_annulations_reservations from public,anon,authenticated;
grant select,update on public.mails_annulations_reservations to service_role;
create index mails_annulations_a_traiter on public.mails_annulations_reservations(reservation_id) where statut='attente';
create function public.preparer_mail_annulation_reservation() returns trigger language plpgsql security definer set search_path='' as $$
declare avant integer; apres integer;
begin
 select greatest(0,old.places-coalesce(sum((a->>'n')::integer),0)) into avant from jsonb_array_elements(coalesce(old.annulations,'[]'::jsonb)) a;
 select greatest(0,new.places-coalesce(sum((a->>'n')::integer),0)) into apres from jsonb_array_elements(coalesce(new.annulations,'[]'::jsonb)) a;
 if apres>0 then
    update public.mails_annulations_reservations set statut='retire' where reservation_id=new.id and statut='attente';
 elsif avant>0 and old.annulations is distinct from new.annulations and nullif(btrim(new.email),'') is not null then
    insert into public.mails_annulations_reservations(reservation_id,evenement_id,email,nom,sans_acompte)
    values(new.id,new.evenement_id,btrim(new.email),new.nom,coalesce(new.acompte_recu,0)=0 and coalesce(new.paye_jour,0)=0 and coalesce(new.avoir_utilise,0)=0);
 end if;
 return new;
end $$;
create trigger preparer_mail_annulation after update of annulations,places on public.reservations for each row when(old.annulations is distinct from new.annulations or old.places is distinct from new.places) execute function public.preparer_mail_annulation_reservation();
grant select(statut,cree_le,reservation_id) on public.mails_annulations_reservations to authenticated;
create policy consulter_statut on public.mails_annulations_reservations for select to authenticated using (public.is_responsable());