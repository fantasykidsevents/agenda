alter table public.depenses add column mode_paiement text
  check (mode_paiement in ('liquide','carte','virement','autre'));
