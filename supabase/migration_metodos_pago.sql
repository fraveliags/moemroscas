-- ============================================================================
-- Moem Roscas - Migración para Métodos de Pago (Efectivo / Transferencia)
-- en anticipo y al momento de la entrega.
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

alter table public.pedidos
  add column if not exists metodo_pago_anticipo text
    check (metodo_pago_anticipo in ('efectivo', 'transferencia'));

alter table public.pedidos
  add column if not exists monto_pago_entrega numeric(10, 2) not null default 0
    check (monto_pago_entrega >= 0);

alter table public.pedidos
  add column if not exists metodo_pago_entrega text
    check (metodo_pago_entrega in ('efectivo', 'transferencia'));
