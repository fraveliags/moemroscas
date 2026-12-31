-- ============================================================================
-- Moem Roscas - Migración para Vendedores y Comisiones por Rosca
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

-- 1. Crear tabla de vendedores
create table if not exists public.vendedores (
  id uuid primary key default gen_random_uuid(),
  nombre text not null unique,
  telefono text,
  activo boolean not null default true,
  notas text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_vendedores_updated_at on public.vendedores;
create trigger trg_vendedores_updated_at
  before update on public.vendedores
  for each row execute function public.set_updated_at();

create index if not exists idx_vendedores_activo_nombre
  on public.vendedores (activo, nombre);

-- 2. Agregar comisión de venta por rosca en tamaños
alter table public.tamanos_rosca
  add column if not exists comision_venta numeric(10, 2) not null default 0 check (comision_venta >= 0);

-- 3. Agregar vendedor y comisión total en pedidos
alter table public.pedidos
  add column if not exists vendedor_id uuid references public.vendedores (id) on delete set null;

alter table public.pedidos
  add column if not exists vendedor_nombre text;

alter table public.pedidos
  add column if not exists comision_total numeric(10, 2) not null default 0 check (comision_total >= 0);

create index if not exists idx_pedidos_vendedor
  on public.pedidos (vendedor_id);

-- 4. Agregar comisión unitaria y total en pedido_items
alter table public.pedido_items
  add column if not exists comision_unitaria numeric(10, 2) not null default 0 check (comision_unitaria >= 0);

alter table public.pedido_items
  add column if not exists comision_total numeric(10, 2) not null default 0 check (comision_total >= 0);

-- 5. Row Level Security (RLS)
alter table public.vendedores enable row level security;

drop policy if exists "Acceso interno vendedores" on public.vendedores;
create policy "Acceso interno vendedores"
  on public.vendedores
  for all
  to anon, authenticated
  using (true)
  with check (true);

-- 6. Realtime para vendedores
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'vendedores'
  ) then
    alter publication supabase_realtime add table public.vendedores;
  end if;
end $$;
