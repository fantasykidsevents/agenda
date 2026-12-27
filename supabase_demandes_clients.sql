-- Conserver les contrôles d'accès, le verrou du tour et le délai entre deux relances.
-- Le début du délai peut changer après une question. Afficher l'envoi initial.
do $migration$
declare
  source text := pg_get_functiondef('public.fk_offre_animation(text,jsonb)'::regprocedure);
  limite text := ' or fk_offres.delai(f.genre,t.membre) is not null then raise exception ''Relance indisponible''';
  tour text := '''membre'',b.membre,''relance'',b.relance_manuelle';
begin
  if strpos(source,'''propose_le'',b.cree')>0 and strpos(source,limite)=0 then return; end if;
  if strpos(source,limite)=0 or strpos(source,tour)=0 or strpos(source,'if op=''relancer'' and admin then')=0 then
    raise exception 'Vérifie la version des propositions avant installation';
  end if;
  source := replace(source,limite,' then raise exception ''Relance indisponible''');
  execute replace(source,tour,'''propose_le'',b.cree,'||tour);
end
$migration$;
