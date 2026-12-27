-- Mois calendaires. Un type professionnel indiqué par Wix reste à traiter immédiatement.
create or replace function public.ouverture_animation(j date, formule text, titre text, notes text)
returns date language sql immutable set search_path = pg_catalog as $$
  select case
    when notes ~* '(^|\n)Type[ ]*:[^\n]*(professionnel|entreprise|corporate|team building)' then null
    else (j - make_interval(months => case
      when (extract(month from j)=12 and extract(day from j)<=25)
        or coalesce(formule,'')||' '||coalesce(titre,'') ~* 'no[ëe]l' then 6
      when (extract(month from j)=10 and extract(day from j)>=24)
        or coalesce(formule,'')||' '||coalesce(titre,'') ~* 'halloween' then 5
      when coalesce(nullif(formule,''),titre,'') ~* 'superstar' then 4
      else 3 end))::date end;
$$;

create or replace function public.suivre_demande_anticipee()
returns trigger language plpgsql security definer
set search_path = public, pg_temp as $$
declare
  v_ouverture date;
  v_suivi public.demandes_anticipees%rowtype;
  v_aujourd_hui date := (now() at time zone 'Europe/Brussels')::date;
begin
  select * into v_suivi from public.demandes_anticipees
    where evenement_id = new.id for update;

  v_ouverture := public.ouverture_animation(new.date::date,new.theme,new.titre,new.notes);
  if v_ouverture is null or coalesce(new.type_evenement, 'animation') <> 'animation'
    or new.statut <> 'en_attente' then
    if found and v_suivi.statut <> 'cloturee' then
      update public.demandes_anticipees
        set statut = 'cloturee', token_hash = null, modifie_le = now()
        where evenement_id = new.id;
    end if;
    return new;
  end if;


  if tg_op = 'INSERT' then
    if v_ouverture > v_aujourd_hui then
      insert into public.demandes_anticipees (evenement_id, date_ouverture)
      values (new.id, v_ouverture) on conflict (evenement_id) do nothing;
    end if;
    return new;
  end if;

  if not found then return new; end if;
  if new.date is not distinct from old.date then
    -- Une correction de formule ne redémarre jamais une relance déjà envoyée.
    if v_suivi.statut='anticipee' and v_suivi.ouverture_envoyee_le is null
       and v_ouverture is distinct from v_suivi.date_ouverture
       and v_ouverture is distinct from public.ouverture_animation(old.date::date,old.theme,old.titre,old.notes) then
      update public.demandes_anticipees set date_ouverture=v_ouverture,modifie_le=now()
      where evenement_id=new.id;
    end if;
  else
    update public.demandes_anticipees set
      date_ouverture = v_ouverture,
      version = version + 1,
      token_hash = null,
      -- Si la nouvelle date est déjà dans la période ouverte, envoyer directement
      -- la demande d'intérêt plutôt que le message « agenda pas encore ouvert ».
      premier_email_le = case when v_ouverture <= v_aujourd_hui then now() else null end,
      ouverture_envoyee_le = null,
      rappel_j7_le = null,
      reponse_le = null,
      admin_notifie_le = null,
      statut = case
        when statut in ('abandonnee', 'cloturee') then statut
        else 'anticipee'
      end,
      modifie_le = now()
    where evenement_id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists tr_suivre_demande_anticipee on public.evenements;
create trigger tr_suivre_demande_anticipee
after insert or update of date, statut, type_evenement, theme, titre, notes on public.evenements
for each row execute function public.suivre_demande_anticipee();

-- Avancer uniquement les ouvertures futures encore en attente, sans renvoyer l'accusé.
update public.demandes_anticipees d
set date_ouverture=public.ouverture_animation(e.date::date,e.theme,e.titre,e.notes), modifie_le=now()
from public.evenements e
where d.evenement_id=e.id and e.statut='en_attente' and e.type_evenement='animation'
  and d.statut='anticipee' and d.ouverture_envoyee_le is null and d.reponse_le is null
  and public.ouverture_animation(e.date::date,e.theme,e.titre,e.notes) > (now() at time zone 'Europe/Brussels')::date
  and public.ouverture_animation(e.date::date,e.theme,e.titre,e.notes) < d.date_ouverture
  and not exists(select 1 from public.devis v where v.evenement_id=e.id and (v.envoye_le is not null or v.accepte_le is not null));

do $$ begin
 if public.ouverture_animation('2027-05-03','Superstar Experience',null,null) is distinct from date '2027-01-03'
 or public.ouverture_animation('2027-10-31','Flash',null,null) is distinct from date '2027-05-31'
 or public.ouverture_animation('2027-12-25','Flash',null,null) is distinct from date '2027-06-25'
 or public.ouverture_animation('2027-12-26','Flash','Noël',null) is distinct from date '2027-06-26'
 or public.ouverture_animation('2028-05-31','Flash',null,null) is distinct from date '2028-02-29'
 or public.ouverture_animation('2027-12-25','Flash',null,E'Wix\nType : Fête d’entreprise') is not null then raise exception 'Dates incorrectes'; end if;
end $$;
