alter table public.mots_fantasy add constraint nom_avis_obligatoire
 check(note is null or signature ~ '[[:alpha:]]') not valid;
