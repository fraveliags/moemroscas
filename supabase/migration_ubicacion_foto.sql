-- ============================================================================
-- Moem Roscas - Migración para Ubicación de Entrega y Foto de Referencia
-- Ejecuta este script en el SQL Editor de Supabase. Es seguro correrlo más de una vez.
-- ============================================================================

-- 1. Agregar ubicación y URL de foto de referencia en pedidos
alter table public.pedidos
  add column if not exists ubicacion_url text;

alter table public.pedidos
  add column if not exists foto_referencia_url text;

-- 2. Crear bucket público en Supabase Storage para fotos de referencia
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
