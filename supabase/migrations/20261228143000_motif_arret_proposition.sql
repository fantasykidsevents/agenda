do $migration$
declare d text;
begin
 select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace='fk_offres'::regnamespace and proname='suivant';
 if strpos(d,'Fiche modifiée ou rôle déjà occupé. Vérifie la prestation.')=0 then raise exception 'Message inattendu';end if;
 execute replace(d,$old$'Fiche modifiée ou rôle déjà occupé. Vérifie la prestation.'$old$,
 $new$concat('Proposition arrêtée · ',f.role,' le ',to_char(f.jour,'DD/MM'),' · ',
 (select case
 when e.date is distinct from f.jour then 'Nouvelle date : '||to_char(e.date,'DD/MM')
 when e.heure_debut is distinct from f.h or e.heure_fin is distinct from f.fin then
 concat('Horaire modifié : ',to_char(f.h,'HH24:MI'),'–',to_char(f.fin,'HH24:MI'),' → ',to_char(e.heure_debut,'HH24:MI'),'–',to_char(e.heure_fin,'HH24:MI'))
 when e.theme is distinct from f.formule then concat('Formule modifiée : ',coalesce(f.formule,'—'),' → ',coalesce(e.theme,'—'))
 when libres<actifs then 'Il ne reste plus assez de places pour ce rôle.'
 else 'Vérifie la date et le statut de la prestation.' end from public.evenements e where e.id=f.ev))$new$);
end $migration$;
