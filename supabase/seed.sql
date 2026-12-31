-- ============================================================================
-- Moem Roscas - Datos iniciales de ejemplo (Opcional)
-- Ejecuta este script después de schema.sql si deseas precargar el catálogo.
-- ============================================================================

insert into public.tamanos_rosca (nombre, descripcion, porciones, cantidad_munecos, precio_base, precio_compra, comision_venta, orden)
values
  ('Individual', 'Rosca personal ideal para antojo o regalo', 1, 1, 65.00, 35.00, 5.00, 1),
  ('Chica', 'Ideal para reuniones pequeñas o parejas', 6, 3, 240.00, 130.00, 20.00, 2),
  ('Mediana', 'Tamaño clásico familiar', 10, 5, 360.00, 195.00, 30.00, 3),
  ('Grande', 'Perfecta para fiestas y oficinas', 16, 8, 520.00, 290.00, 45.00, 4),
  ('Jumbo', 'Para eventos grandes y posadas de Reyes', 24, 12, 740.00, 420.00, 60.00, 5)
on conflict (nombre) do nothing;

insert into public.tipos_relleno (nombre, descripcion, precio_extra)
values
  ('Sin relleno (Tradicional)', 'Receta clásica de naranja y mantequilla con costra de azúcar y ate', 0.00),
  ('Nutella', 'Relleno generoso de crema de avellana con cacao', 90.00),
  ('Queso crema con zarzamora', 'Queso crema suave con mermelada artesanal de zarzamora', 85.00),
  ('Cajeta con nuez', 'Cajeta envinada con trozos de nuez tostada', 80.00),
  ('Crema pastelera', 'Crema pastelera casera con vainilla natural', 65.00),
  ('Nata', 'Nata batida fresca ligeramente endulzada', 95.00)
on conflict (nombre) do nothing;

-- Inventario inicial de ejemplo (solo se inserta si no hay compras previas)
insert into public.compras_inventario (tamano_id, tamano_nombre, cantidad, costo_unitario, costo_total, proveedor, notas)
select
  t.id,
  t.nombre,
  seed.cantidad,
  t.precio_compra,
  seed.cantidad * t.precio_compra,
  'Panaderia Yolis',
  'Lote inicial de ejemplo'
from public.tamanos_rosca t
join (
  values
    ('Individual', 20),
    ('Chica', 15),
    ('Mediana', 12),
    ('Grande', 10),
    ('Jumbo', 6)
) as seed(nombre, cantidad)
  on seed.nombre = t.nombre
where not exists (select 1 from public.compras_inventario);

-- Vendedores de ejemplo (opcional)
insert into public.vendedores (nombre, telefono, notas)
values
  ('Ana López', '55 2109 4411', 'Zona centro'),
  ('Diego Morales', '55 7712 8830', 'Pedidos en oficina y redes')
on conflict (nombre) do nothing;

-- Gastos en insumos de ejemplo (solo si aún no existen registros)
insert into public.gastos_insumos (concepto, categoria, monto, notas)
select concepto, categoria, monto, notas
from (
  values
    ('Nutella cubeta 3 kg', 'Ingredientes', 520.00, 'Para rellenos de rosca'),
    ('Queso crema y zarzamora', 'Ingredientes', 310.00, 'Compra de ingredientes'),
    ('Cajas y etiquetas (paquete)', 'Empaque', 240.00, 'Empaque para entregas')
) as seed(concepto, categoria, monto, notas)
where not exists (select 1 from public.gastos_insumos);
