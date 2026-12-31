-- ============================================================================
-- Moem Roscas - Migración para estado inicial "En espera"
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

-- 1. Actualizar restricción de estados en pedidos para incluir 'en_espera'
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
  check (estado in ('en_espera', 'en_preparacion', 'preparada', 'en_ruta', 'entregada'));

-- 2. Establecer 'en_espera' como estado por defecto para nuevos pedidos
alter table public.pedidos
  alter column estado set default 'en_espera';
