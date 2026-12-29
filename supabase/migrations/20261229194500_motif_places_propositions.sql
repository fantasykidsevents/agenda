-- L'horloge peut avoir déjà arrêté les tours, donc actifs et libres valent alors zéro.
do $migration$
declare d text;
begin
 select pg_get_functiondef(oid) into strict d from pg_proc where pronamespace='fk_offres'::regnamespace and proname='suivant';
 if strpos(d,'when libres<actifs then')=0 then raise exception 'Version de suivant inattendue';end if;
 execute replace(d,'when libres<actifs then',
 $message$when e.statut not in ('confirme','en_attente') then 'La prestation n’est plus active.'
 when libres<=0 then 'Toutes les places proposées pour ce rôle sont occupées. Pour ajouter une personne, lance une proposition supplémentaire.'
 when libres<actifs then$message$);
end $migration$;
