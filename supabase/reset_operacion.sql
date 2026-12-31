-- ============================================================================
-- Moem Roscas - Inicialización de Producción (Limpieza de Pruebas)
-- Ejecuta este script en el SQL Editor de tu proyecto de Supabase.
--
-- QUÉ HACE:
--   - Elimina todos los pedidos y su detalle (pedido_items).
--   - Reinicia el consecutivo de folio de pedidos a #1 (RESTART IDENTITY).
--   - Elimina las compras de inventario y los gastos en insumos de prueba
--     para dejar las ganancias y el inventario en $0 / 0 piezas.
--
-- QUÉ CONSERVA INTACTO:
--   - Catálogo de tamaños de rosca (tamanos_rosca)
--   - Catálogo de tipos de relleno (tipos_relleno)
--   - Catálogo de vendedores (vendedores)
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- OPCIÓN A (Completa): Reiniciar pedidos + inventario + gastos (ganancias en $0)
-- ----------------------------------------------------------------------------
truncate table
  public.pedido_items,
  public.pedidos,
  public.compras_inventario,
  public.gastos_insumos
restart identity cascade;

-- ----------------------------------------------------------------------------
-- OPCIÓN B (Solo pedidos): Si YA capturaste compras reales de inventario o
-- gastos reales de insumos y NO quieres borrarlos, comenta la OPCIÓN A de arriba
-- y descomenta las siguientes líneas:
-- ----------------------------------------------------------------------------
-- truncate table
--   public.pedido_items,
--   public.pedidos
-- restart identity cascade;

commit;

-- ============================================================================
-- Verificación: comprobar conteo de registros después de inicializar
-- ============================================================================
select 'pedidos' as tabla, count(*) as registros from public.pedidos
union all
select 'pedido_items', count(*) from public.pedido_items
union all
select 'compras_inventario', count(*) from public.compras_inventario
union all
select 'gastos_insumos', count(*) from public.gastos_insumos
union all
select 'tamanos_rosca (conservado)', count(*) from public.tamanos_rosca
union all
select 'tipos_relleno (conservado)', count(*) from public.tipos_relleno
union all
select 'vendedores (conservado)', count(*) from public.vendedores;
