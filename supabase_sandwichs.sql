do $migration$
declare d text;
begin
 select pg_get_functiondef('fk_repas.planifier()'::regprocedure) into d;
 d:=replace(replace(d,'Petits pains mous','Sandwichs'),'Petits pains ·','Sandwichs ·');
 if d ilike '%petits pains%' then raise exception 'Libellé inattendu'; end if;
 execute d;
end $migration$;