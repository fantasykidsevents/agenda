do $migration$
declare r record; d text; n int:=0;
begin
for r in select pg_get_functiondef(oid) def from pg_proc where (pronamespace='fk_offres'::regnamespace and proname='horloge') or (pronamespace='public'::regnamespace and proname in ('fk_offre_animation','fk_prendre_push_offres')) loop
 d:=replace(replace(r.def,'''24 hours''','''12 hours'''),'''48 hours''','''24 hours''');
 if position('''48 hours''' in r.def)=0 then raise exception 'Version inattendue';end if;
 execute d;n:=n+1;
end loop;
if n<>3 then raise exception 'Fonctions manquantes';end if;
end $migration$;