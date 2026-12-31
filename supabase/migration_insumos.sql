-- ============================================================================
-- Moem Roscas - Migración para Gastos en Insumos
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

-- 1. Crear tabla de gastos en insumos
create table if not exists public.gastos_insumos (
  id uuid primary key default gen_random_uuid(),
  concepto text not null,
  categoria text not null default 'Ingredientes',
  monto numeric(10, 2) not null check (monto >= 0),
  fecha_gasto timestamptz not null default now(),
  notas text,
  created_at timestamptz not null default now()
);

create index if not exists idx_gastos_insumos_fecha
  on public.gastos_insumos (fecha_gasto desc);

-- 2. Row Level Security (RLS)
alter table public.gastos_insumos enable row level security;

drop policy if exists "Acceso interno gastos_insumos" on public.gastos_insumos;
create policy "Acceso interno gastos_insumos"
  on public.gastos_insumos
  for all
  to anon, authenticated
  using (true)
  with check (true);

-- 3. Realtime para gastos en insumos
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'gastos_insumos'
  ) then
    alter publication supabase_realtime add table public.gastos_insumos;
  end if;
end $$;
