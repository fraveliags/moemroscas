# Moem Roscas 👑🍞

Aplicación móvil en Flutter conectada a **Supabase** para la gestión y venta de **Roscas de Reyes**.

## Módulos incluidos

1. **Seguimiento de pedidos** (`lib/screens/seguimiento_screen.dart`):
   - Tablero con contadores por estado: **En preparación**, **Preparada**, **En ruta** (para pedidos a domicilio) y **Entregada**.
   - Al marcar un pedido como **Entregada**, se solicita definir si el pago en entrega fue en **Efectivo** o por **Transferencia bancaria**.
   - Al marcar un pedido a domicilio como **En ruta** ("Salir a ruta"), se selecciona el vendedor que lo lleva y se confirma el costo de envío, el cual se suma íntegro a la comisión de ese vendedor.
   - **Impresión Bluetooth térmica (ESC/POS)** (`lib/services/bluetooth_printer_service.dart`, `lib/services/work_list_printer.dart`): conexión directa a impresoras térmicas Bluetooth (**58 mm** o **80 mm**), guardado automático de la impresora, ticket de prueba, selección de día y rango de horario de entrega (hora inicial y hora final) para imprimir un ticket por cada rosca con número de pedido, tamaño, relleno, día y hora de entrega, cliente, costo y ubicación (con opción adicional de exportar en PDF).
   - Búsqueda por cliente, folio, teléfono, tamaño o relleno.
   - Cambio rápido de estado con un toque y hoja de detalle completa (cambio manual de estado, actualización de anticipo/liquidación y eliminación).
   - Actualización automática en vivo mediante **Supabase Realtime** cuando está conectado.
2. **Levantar pedido** (`lib/screens/nuevo_pedido_screen.dart`):
   - Permite agregar **múltiples roscas** por pedido eligiendo tamaño, tipo de relleno, cantidad y notas por rosca.
   - Valida en tiempo real la **disponibilidad de inventario** por tamaño (avisando si no hay stock o cuántas piezas quedan) y registra el **costo de compra** histórico de cada rosca.
   - Cálculo automático de precio (`precio_base` del tamaño + `precio_extra` del relleno) y ganancia estimada del pedido.
   - Registro de datos del cliente, modalidad (**Recoge en tienda** / **Envío a domicilio**), **ubicación para mapa** (link de Google Maps/WhatsApp o coordenadas), **foto de referencia de decoración** (galería o cámara), fecha y hora programada de entrega, anticipo (Efectivo/Transferencia), saldo pendiente y notas generales.
3. **Inventario, compras y ganancias** (`lib/screens/inventario_screen.dart`):
   - **Stock**: existencias disponibles por tamaño (compradas, vendidas, disponibles, costo promedio de compra y ganancia base por pieza) con acceso rápido para surtir.
   - **Compras**: registro rápido de lotes comprados a **Panaderia Yolis** eligiendo solo tamaño, cantidad y fecha (toma automáticamente el precio de compra configurado en cada tamaño).
   - **Insumos** (`lib/screens/gastos_insumos_screen.dart`): registro, edición, filtrado por categoría (`Ingredientes`, `Empaque`, `Operación`, `Otros`) y eliminación de gastos en insumos.
   - **Ganancias**: cálculo automático de **ganancia real de la venta** (descontando costo de roscas, comisiones a vendedores y gastos en insumos), balance neto vs inversión total, flujo de caja real, gastos por categoría y rentabilidad por tamaño.
4. **Vendedores** (`lib/screens/vendedores_screen.dart`):
   - Alta, edición, activación/pausa y eliminación de vendedores.
   - Resumen automático de pedidos, roscas vendidas, total vendido y **comisiones acumuladas** por cada vendedor, con vista detallada de sus ventas.
5. **Catálogo: Tamaños y Rellenos** (`lib/screens/catalogo_screen.dart`, `tamanos_screen.dart`, `rellenos_screen.dart`):
   - **Tamaños**: precio de venta base, **precio de compra**, **comisión de venta por rosca**, porciones y cantidad de muñecos.
   - **Rellenos**: sabores disponibles y su costo adicional.

## Configuración de la base de datos en Supabase

1. Crea un proyecto nuevo en [Supabase](https://supabase.com/).
2. Abre **SQL Editor** y ejecuta el contenido de `supabase/schema.sql` (o si ya tenías las tablas anteriores creadas, ejecuta las migraciones `supabase/migration_inventario.sql`, `supabase/migration_vendedores.sql`, `supabase/migration_en_ruta.sql`, `supabase/migration_insumos.sql`, `supabase/migration_metodos_pago.sql` y `supabase/migration_ubicacion_foto.sql`).
3. *(Opcional)* Ejecuta `supabase/seed.sql` para precargar tamaños y rellenos de ejemplo.
4. Ve a **Project Settings → API**, copia tu **Project URL** y tu **anon public key**, y colócalos en el archivo `.env` en la raíz del proyecto (puedes guiarte con `.env.example`):

```env
SUPABASE_URL=https://tu-proyecto.supabase.co
SUPABASE_ANON_KEY=tu-anon-key-aqui
```

5. Ejecuta la aplicación:

```bash
flutter pub get
flutter run
```

> Si ejecutas la app antes de configurar `.env`, verás una pantalla de bienvenida con la guía rápida y un botón para probar todos los módulos en **modo demo local**.
