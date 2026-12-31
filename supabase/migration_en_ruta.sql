-- ============================================================================
-- Moem Roscas - Migración para estado "En ruta", costo de envío y repartidor
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

-- 1. Actualizar restricción de estados en pedidos para incluir 'en_ruta'
do $$
declare
  c_name text;
begin
  for c_name in
    select conname
    from pg_constraint
    where conrelid = 'public.pedidos'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%estado%'
  loop
    execute format('alter table public.pedidos drop constraint %I', c_name);
  end loop;
end $$;

alter table public.pedidos
  add constraint pedidos_estado_check
  check (estado in ('en_preparacion', 'preparada', 'en_ruta', 'entregada'));

-- 2. Agregar costo de envío y vendedor asignado como repartidor al salir a ruta
alter table public.pedidos
  add column if not exists costo_envio numeric(10, 2) not null default 0 check (costo_envio >= 0);

alter table public.pedidos
  add column if not exists repartidor_id uuid references public.vendedores (id) on delete set null;

alter table public.pedidos
  add column if not exists repartidor_nombre text;

create index if not exists idx_pedidos_repartidor
  on public.pedidos (repartidor_id);
