CREATE POLICY fk_caisse_physique_jordan ON public.reglages AS RESTRICTIVE FOR ALL TO PUBLIC
USING (cle !~ '^(caisse_presta_|cpd_)' OR (SELECT auth.uid()) = '180c9c6c-962f-468c-b3a4-142c65659b24'::uuid)
WITH CHECK (cle !~ '^(caisse_presta_|cpd_)' OR (SELECT auth.uid()) = '180c9c6c-962f-468c-b3a4-142c65659b24'::uuid);