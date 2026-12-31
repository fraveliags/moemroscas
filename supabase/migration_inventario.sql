-- ============================================================================
-- Moem Roscas - Migración para Módulo de Inventario, Compras y Ganancias
-- Ejecuta este script en el SQL Editor de Supabase si ya habías corrido
-- schema.sql anteriormente. Es seguro ejecutarlo más de una vez.
-- ============================================================================

-- 1. Agregar precio de compra en el catálogo de tamaños de rosca
alter table public.tamanos_rosca
  add column if not exists precio_compra numeric(10, 2) not null default 0 check (precio_compra >= 0);

-- 2. Agregar costo de compra histórico en el detalle de pedidos
alter table public.pedido_items
  add column if not exists costo_unitario numeric(10, 2) not null default 0 check (costo_unitario >= 0);

alter table public.pedido_items
  add column if not exists costo_total numeric(10, 2) not null default 0 check (costo_total >= 0);

-- 3. Crear tabla de compras de inventario (lotes de roscas compradas)
create table if not exists public.compras_inventario (
  id uuid primary key default gen_random_uuid(),
  tamano_id uuid references public.tamanos_rosca (id) on delete set null,
  tamano_nombre text not null,
  cantidad integer not null check (cantidad > 0),
  costo_unitario numeric(10, 2) not null check (costo_unitario >= 0),
  costo_total numeric(10, 2) not null check (costo_total >= 0),
  proveedor text default 'Panaderia Yolis',
  fecha_compra timestamptz not null default now(),
  notas text,
  created_at timestamptz not null default now()
);

create index if not exists idx_compras_inventario_tamano
  on public.compras_inventario (tamano_id, fecha_compra desc);

create index if not exists idx_compras_inventario_fecha
  on public.compras_inventario (fecha_compra desc);

-- 3. Row Level Security (RLS)
alter table public.compras_inventario enable row level security;

drop policy if exists "Acceso interno compras_inventario" on public.compras_inventario;
create policy "Acceso interno compras_inventario"
  on public.compras_inventario
  for all
  to anon, authenticated
  using (true)
  with check (true);

-- 4. Realtime para sincronizar inventario entre dispositivos
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'compras_inventario'
  ) then
    alter publication supabase_realtime add table public.compras_inventario;
  end if;
end $$;
