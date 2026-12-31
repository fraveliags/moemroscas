-- ============================================================================
-- Moem Roscas - Esquema de Base de Datos en Supabase (PostgreSQL)
-- Ejecuta este script en el SQL Editor de tu proyecto de Supabase.
-- ============================================================================

-- Extensión para generación de UUIDs (generalmente ya habilitada en Supabase)
create extension if not exists pgcrypto;

-- ----------------------------------------------------------------------------
-- Función genérica para mantener actualizado el campo updated_at
-- ----------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ============================================================================
-- 1. CATÁLOGO DE TAMAÑOS DE ROSCA
-- ============================================================================
create table if not exists public.tamanos_rosca (
  id uuid primary key default gen_random_uuid(),
  nombre text not null unique,
  descripcion text,
  porciones integer not null default 8 check (porciones > 0),
  cantidad_munecos integer not null default 4 check (cantidad_munecos >= 0),
  precio_base numeric(10, 2) not null check (precio_base >= 0),
  precio_compra numeric(10, 2) not null default 0 check (precio_compra >= 0),
  comision_venta numeric(10, 2) not null default 0 check (comision_venta >= 0),
  activo boolean not null default true,
  orden integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_tamanos_rosca_updated_at on public.tamanos_rosca;
create trigger trg_tamanos_rosca_updated_at
  before update on public.tamanos_rosca
  for each row execute function public.set_updated_at();

create index if not exists idx_tamanos_rosca_activo_orden
  on public.tamanos_rosca (activo, orden, nombre);

-- ============================================================================
-- 2. CATÁLOGO DE TIPOS DE RELLENO
-- ============================================================================
create table if not exists public.tipos_relleno (
  id uuid primary key default gen_random_uuid(),
  nombre text not null unique,
  descripcion text,
  precio_extra numeric(10, 2) not null default 0 check (precio_extra >= 0),
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_tipos_relleno_updated_at on public.tipos_relleno;
create trigger trg_tipos_relleno_updated_at
  before update on public.tipos_relleno
  for each row execute function public.set_updated_at();

create index if not exists idx_tipos_relleno_activo_nombre
  on public.tipos_relleno (activo, nombre);

-- ============================================================================
-- 2B. CATÁLOGO DE VENDEDORES
-- ============================================================================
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

-- ============================================================================
-- 3. PEDIDOS
-- Estados soportados: en_espera | en_preparacion | preparada | en_ruta | entregada
-- ============================================================================
create table if not exists public.pedidos (
  id uuid primary key default gen_random_uuid(),
  folio bigint generated always as identity unique,
  cliente_nombre text not null,
  cliente_telefono text,
  tipo_entrega text not null default 'recoge_tienda'
    check (tipo_entrega in ('recoge_tienda', 'domicilio')),
  direccion_entrega text,
  ubicacion_url text,
  foto_referencia_url text,
  fecha_entrega timestamptz not null,
  estado text not null default 'en_espera'
    constraint pedidos_estado_check
    check (estado in ('en_espera', 'en_preparacion', 'preparada', 'en_ruta', 'entregada')),
  total numeric(10, 2) not null default 0 check (total >= 0),
  costo_envio numeric(10, 2) not null default 0 check (costo_envio >= 0),
  anticipo numeric(10, 2) not null default 0 check (anticipo >= 0),
  metodo_pago_anticipo text
    check (metodo_pago_anticipo in ('efectivo', 'transferencia')),
  monto_pago_entrega numeric(10, 2) not null default 0 check (monto_pago_entrega >= 0),
  metodo_pago_entrega text
    check (metodo_pago_entrega in ('efectivo', 'transferencia')),
  pagado boolean not null default false,
  vendedor_id uuid references public.vendedores (id) on delete set null,
  vendedor_nombre text,
  comision_total numeric(10, 2) not null default 0 check (comision_total >= 0),
  repartidor_id uuid references public.vendedores (id) on delete set null,
  repartidor_nombre text,
  notas text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_pedidos_updated_at on public.pedidos;
create trigger trg_pedidos_updated_at
  before update on public.pedidos
  for each row execute function public.set_updated_at();

create index if not exists idx_pedidos_estado_fecha
  on public.pedidos (estado, fecha_entrega);

create index if not exists idx_pedidos_fecha_entrega
  on public.pedidos (fecha_entrega desc);

create index if not exists idx_pedidos_vendedor
  on public.pedidos (vendedor_id);

create index if not exists idx_pedidos_repartidor
  on public.pedidos (repartidor_id);

-- ============================================================================
-- 4. DETALLE DE PEDIDO (Múltiples roscas por pedido)
-- ============================================================================
create table if not exists public.pedido_items (
  id uuid primary key default gen_random_uuid(),
  pedido_id uuid not null references public.pedidos (id) on delete cascade,
  tamano_id uuid references public.tamanos_rosca (id) on delete set null,
  relleno_id uuid references public.tipos_relleno (id) on delete set null,
  -- Snapshot histórico para que cambios de catálogo no alteren pedidos pasados
  tamano_nombre text not null,
  relleno_nombre text not null default 'Sin relleno (Tradicional)',
  precio_unitario numeric(10, 2) not null check (precio_unitario >= 0),
  costo_unitario numeric(10, 2) not null default 0 check (costo_unitario >= 0),
  comision_unitaria numeric(10, 2) not null default 0 check (comision_unitaria >= 0),
  cantidad integer not null default 1 check (cantidad > 0),
  subtotal numeric(10, 2) not null check (subtotal >= 0),
  costo_total numeric(10, 2) not null default 0 check (costo_total >= 0),
  comision_total numeric(10, 2) not null default 0 check (comision_total >= 0),
  notas_item text,
  created_at timestamptz not null default now()
);

create index if not exists idx_pedido_items_pedido_id
  on public.pedido_items (pedido_id);

-- ============================================================================
-- 5. COMPRAS DE INVENTARIO (Carga de roscas compradas y costo de compra)
-- ============================================================================
create table if not exists public.compras_inventario (
  id uuid primary key default gen_random_uuid(),
  tamano_id uuid references public.tamanos_rosca (id) on delete set null,
  -- Snapshot del nombre para conservar el historial financiero si se elimina un tamaño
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

-- ============================================================================
-- 5B. GASTOS EN INSUMOS (Rellenos, empaques, operación, etc.)
-- ============================================================================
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

-- ============================================================================
-- 6. ROW LEVEL SECURITY (RLS) - Acceso interno directo (sin login)
-- Nota: Si después agregas Supabase Auth, restringe estas políticas a
-- `to authenticated` en lugar de `to anon, authenticated`.
-- ============================================================================
alter table public.tamanos_rosca enable row level security;
alter table public.tipos_relleno enable row level security;
alter table public.vendedores enable row level security;
alter table public.pedidos enable row level security;
alter table public.pedido_items enable row level security;
alter table public.compras_inventario enable row level security;
alter table public.gastos_insumos enable row level security;

drop policy if exists "Acceso interno tamanos_rosca" on public.tamanos_rosca;
create policy "Acceso interno tamanos_rosca"
  on public.tamanos_rosca
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno tipos_relleno" on public.tipos_relleno;
create policy "Acceso interno tipos_relleno"
  on public.tipos_relleno
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno pedidos" on public.pedidos;
create policy "Acceso interno pedidos"
  on public.pedidos
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno pedido_items" on public.pedido_items;
create policy "Acceso interno pedido_items"
  on public.pedido_items
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno compras_inventario" on public.compras_inventario;
create policy "Acceso interno compras_inventario"
  on public.compras_inventario
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno vendedores" on public.vendedores;
create policy "Acceso interno vendedores"
  on public.vendedores
  for all
  to anon, authenticated
  using (true)
  with check (true);

drop policy if exists "Acceso interno gastos_insumos" on public.gastos_insumos;
create policy "Acceso interno gastos_insumos"
  on public.gastos_insumos
  for all
  to anon, authenticated
  using (true)
  with check (true);

-- ============================================================================
-- 7. REALTIME (opcional, para ver actualizaciones en vivo entre dispositivos)
-- ============================================================================
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'pedidos'
  ) then
    alter publication supabase_realtime add table public.pedidos;
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'compras_inventario'
  ) then
    alter publication supabase_realtime add table public.compras_inventario;
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'vendedores'
  ) then
    alter publication supabase_realtime add table public.vendedores;
  end if;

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

-- ============================================================================
-- 8. STORAGE PARA FOTOS DE REFERENCIA DE ROSCAS
-- ============================================================================
insert into storage.buckets (id, name, public)
values ('pedidos-fotos', 'pedidos-fotos', true)
on conflict (id) do update set public = true;

drop policy if exists "Acceso publico lectura pedidos-fotos" on storage.objects;
create policy "Acceso publico lectura pedidos-fotos"
  on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'pedidos-fotos');

drop policy if exists "Acceso interno escritura pedidos-fotos" on storage.objects;
create policy "Acceso interno escritura pedidos-fotos"
  on storage.objects
  for insert
  to anon, authenticated
  with check (bucket_id = 'pedidos-fotos');

drop policy if exists "Acceso interno actualizacion pedidos-fotos" on storage.objects;
create policy "Acceso interno actualizacion pedidos-fotos"
  on storage.objects
  for update
  to anon, authenticated
  using (bucket_id = 'pedidos-fotos')
  with check (bucket_id = 'pedidos-fotos');

drop policy if exists "Acceso interno eliminacion pedidos-fotos" on storage.objects;
create policy "Acceso interno eliminacion pedidos-fotos"
  on storage.objects
  for delete
  to anon, authenticated
  using (bucket_id = 'pedidos-fotos');
