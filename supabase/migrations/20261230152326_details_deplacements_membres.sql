-- Member-visible travel details: expose only the member's own amounts and necessary carpool relationships.
CREATE OR REPLACE FUNCTION fk_offres.detail_deplacement_membre(d jsonb, membre text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO '' AS $$
WITH equipe AS (
  SELECT x FROM jsonb_array_elements(CASE WHEN jsonb_typeof(d->'equipe')='array' THEN d->'equipe' ELSE '[]'::jsonb END) x
), moi AS (
  SELECT x FROM equipe WHERE lower(trim(x->>'prenom'))=lower(trim(membre)) LIMIT 1
), covoit AS (
  SELECT coalesce(jsonb_agg(DISTINCT x->>'prenom'),'[]'::jsonb) AS passagers
  FROM equipe WHERE jsonb_typeof(x->'prenom')='string' AND lower(trim(x->>'passagerDe'))=lower(trim(membre))
), g AS (
  SELECT x FROM jsonb_array_elements(CASE WHEN jsonb_typeof(d->'exceptions_deplacements')='array' THEN d->'exceptions_deplacements' ELSE '[]'::jsonb END) x
  WHERE lower(trim(x->>'prenom'))=lower(trim(membre)) LIMIT 1
), t AS (
  SELECT coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'date',case when jsonb_typeof(a.x->'date')='string' then a.x->'date' end,
    'motif',case when jsonb_typeof(a.x->'motif')='string' then a.x->'motif' end,
    'mode',case when a.x->>'mode' in ('remplacement','supplement') then a.x->'mode' end,
    'unite',case when a.x->>'unite' in ('km','fixe') then a.x->'unite' end,
    'valeur',case when jsonb_typeof(a.x->'valeur')='number' then a.x->'valeur' end,
    'tarif',case when jsonb_typeof(a.x->'tarif')='number' then a.x->'tarif' end,
    'montant',case when jsonb_typeof(a.x->'montant')='number' then a.x->'montant' end
  )) ORDER BY ord),'[]'::jsonb) AS trajets
  FROM g CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(g.x->'trajets')='array' THEN g.x->'trajets' ELSE '[]'::jsonb END) WITH ORDINALITY AS a(x,ord)
), frais AS (
  SELECT coalesce(jsonb_agg(jsonb_build_object('type',case when x->>'type'='billet' then 'billet' else 'parking' end,'montant',x->'montant')),'[]'::jsonb) AS lignes
  FROM jsonb_array_elements(CASE WHEN jsonb_typeof(d->'parkings')='array' THEN d->'parkings' ELSE '[]'::jsonb END) x
  WHERE lower(trim(x->>'prenom'))=lower(trim(membre)) AND jsonb_typeof(x->'montant')='number'
)
SELECT jsonb_strip_nulls(jsonb_build_object(
  'mode',case when d->>'mode' in ('evt','animation_v2') then d->'mode' end,
  'tarif',case when jsonb_typeof(d->'tarifEquipe')='number' then d->'tarifEquipe' end,
  'repet',d->>'repet'='true',
  'viaFantasy',d->>'trajetPro'='via_fantasy',
  'trajet', (SELECT jsonb_strip_nulls(jsonb_build_object(
    'mode',case when x->>'mode' in ('voiture','avec','bus','train') then x->'mode' end,
    'conducteur',x->>'conducteur'='true',
    'transport',x->>'transport'='true',
    'km',case when jsonb_typeof(x->'km')='number' then x->'km' end,
    'kmDirect',case when jsonb_typeof(x->'kmDirect')='number' then x->'kmDirect' end,
    'kmRdv',case when jsonb_typeof(x->'kmRdv')='number' then x->'kmRdv' end,
    'montant',case when jsonb_typeof(x->'montant')='number' then x->'montant' end,
    'montantKm',case when jsonb_typeof(x->'montantKm')='number' then x->'montantKm' end,
    'montantDirect',case when jsonb_typeof(x->'montantDirect')='number' then x->'montantDirect' end,
    'billet',case when jsonb_typeof(x->'billet')='number' then x->'billet' end,
    'passagerDe',case when jsonb_typeof(x->'passagerDe')='string' then x->'passagerDe' end,
    'passagers', CASE WHEN jsonb_typeof(x->'passagers')='array' THEN
      (SELECT coalesce(jsonb_agg(p),'[]'::jsonb) FROM jsonb_array_elements(x->'passagers') p WHERE jsonb_typeof(p)='string')
      ELSE (SELECT passagers FROM covoit) END
  )) FROM moi),
  'frais',(SELECT lignes FROM frais),
  'exceptions',(SELECT trajets FROM t),
  'base', (SELECT CASE WHEN jsonb_typeof(x->'base')='number' THEN x->'base' END FROM g)
))
$$;
REVOKE ALL ON FUNCTION fk_offres.detail_deplacement_membre(jsonb,text) FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.fk_mes_paiements_complets()
RETURNS SETOF jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO '' AS $$
WITH moi AS (
  SELECT lower(trim(m.prenom)) AS nom
  FROM public.equipe m JOIN auth.users u ON lower(m.email)=lower(u.email)
  WHERE auth.uid() IS NOT NULL AND u.id=auth.uid() AND u.deleted_at IS NULL
    AND nullif(trim(m.prenom),'') IS NOT NULL
    AND (SELECT count(*) FROM public.equipe t WHERE lower(trim(t.prenom))=lower(trim(m.prenom)))=1
    AND (SELECT count(*) FROM public.equipe t WHERE lower(t.email)=lower(u.email))=1
)
SELECT to_jsonb(p)||jsonb_build_object('detail_deplacement',fk_offres.detail_deplacement_membre(v.km_detail,moi.nom))
FROM public.fk_mes_paiements_explication() p
CROSS JOIN moi
LEFT JOIN public.evenements_prive v ON v.id=p.evenement_id
ORDER BY p.date DESC
$$;
REVOKE ALL ON FUNCTION public.fk_mes_paiements_complets() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fk_mes_paiements_complets() TO authenticated;
