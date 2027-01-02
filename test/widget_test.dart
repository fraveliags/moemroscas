import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:moemroscas/config/app_security.dart';
import 'package:moemroscas/main.dart';
import 'package:moemroscas/models/compra_inventario.dart';
import 'package:moemroscas/models/pedido.dart';
import 'package:moemroscas/models/tamano_rosca.dart';
import 'package:moemroscas/models/tipo_relleno.dart';
import 'package:moemroscas/models/vendedor.dart';
import 'package:moemroscas/screens/rellenos_screen.dart';
import 'package:moemroscas/screens/seguimiento_screen.dart';
import 'package:moemroscas/screens/tamanos_screen.dart';
import 'package:moemroscas/services/bluetooth_printer_service.dart';
import 'package:moemroscas/services/rosca_repository.dart';
import 'package:moemroscas/services/work_list_printer.dart';
import 'package:moemroscas/utils/map_launcher.dart';

void main() {
  testWidgets('Flujo completo: tamaños, rellenos, pedido y seguimiento', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = InMemoryRoscaRepository(seedInitialData: true);

    await tester.pumpWidget(MoemRoscasApp(repository: repo));
    await tester.pumpAndSettle();

    // 1. Pantalla inicial: Seguimiento muestra pedidos iniciales
    expect(find.text('Seguimiento'), findsWidgets);
    expect(find.text('María González'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Carlos Ramírez'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Carlos Ramírez'), findsOneWidget);

    // 2. Avanzar estado del primer pedido (En preparación -> Preparada -> Entregada)
    await tester.scrollUntilVisible(
      find.text('Marcar preparada'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Marcar preparada').first);
    await tester.pumpAndSettle();
    expect(find.text('Marcar entregada'), findsWidgets);

    await tester.tap(find.text('Marcar entregada').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Confirmar entrega'));
    await tester.pumpAndSettle();
    expect(find.text('Entregada'), findsWidgets);

    // Esperar a que desaparezca el SnackBar flotante
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // 3. Módulo de Catálogo -> desbloquear con clave -> Tamaños: agregar "Familiar Extra"
    await tester.tap(find.text('Catálogo'));
    await tester.pumpAndSettle();
    expect(find.text('Acceso restringido'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('catalogo_pin_field')),
      AppSecurity.adminPin,
    );
    await tester.tap(find.text('Desbloquear Catálogo'));
    await tester.pumpAndSettle();
    expect(find.text('Tamaños'), findsOneWidget);

    await tester.tap(find.text('Nuevo tamaño'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre del tamaño *'),
      'Familiar Extra',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Precio base (MXN) *'),
      '680',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Precio de compra (MXN) *'),
      '390',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Comisión por venta (MXN) *'),
      '50',
    );
    await tester.tap(find.text('Crear tamaño'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Familiar Extra'),
      250,
      scrollable: find.descendant(
        of: find.byType(TamanosScreen),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(find.text('Familiar Extra'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // 4. Módulo de Catálogo -> Rellenos: agregar nuevo relleno "Mazapán"
    await tester.tap(find.text('Rellenos'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuevo relleno'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre del relleno *'),
      'Mazapán',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Costo adicional (MXN) *'),
      '75',
    );
    await tester.tap(find.text('Crear relleno'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Mazapán'),
      250,
      scrollable: find.descendant(
        of: find.byType(RellenosScreen),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(find.text('Mazapán'), findsOneWidget);

    // 5. Módulo de Nuevo Pedido: armar rosca y registrar pedido
    await tester.tap(find.text('Pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Levantar Pedido'), findsOneWidget);

    // Agregar primera rosca al carrito
    final agregarBtn = find.text('Agregar rosca al pedido');
    await tester.ensureVisible(agregarBtn);
    await tester.pumpAndSettle();
    await tester.tap(agregarBtn);
    await tester.pumpAndSettle();
    expect(find.text('2. Roscas en el pedido (1)'), findsOneWidget);

    // Llenar nombre del cliente
    final nombreField = find.widgetWithText(
      TextFormField,
      'Nombre del cliente *',
    );
    await tester.ensureVisible(nombreField);
    await tester.pumpAndSettle();
    await tester.enterText(nombreField, 'Sofía Martínez');

    // Guardar pedido
    await tester.drag(
      find.byKey(const Key('nuevo_pedido_scroll')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('nuevo_pedido_scroll')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    final guardarBtn = find.textContaining('Registrar pedido');
    await tester.tap(guardarBtn);
    await tester.pumpAndSettle();

    // Debe regresar a Seguimiento y mostrar el nuevo pedido
    final segScrollable = find.descendant(
      of: find.byType(SeguimientoScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Sofía Martínez'),
      250,
      scrollable: segScrollable.first,
    );
    expect(find.text('Sofía Martínez'), findsOneWidget);
  });

  testWidgets(
    'Inventario: cargar compras, validar disponibilidad y calcular ganancias',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 350,
          precioCompra: 200,
          orden: 1,
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. En Pedido, sin compras cargadas permite levantar en backorder e informa el estado
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();
      expect(find.textContaining('backorder'), findsWidgets);
      expect(find.text('Agregar al pedido (Backorder)'), findsOneWidget);

      // 2. Ir a Inventario, desbloquear con clave y cargar compra de 5 roscas
      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Inventario y Ganancias'), findsOneWidget);
      expect(find.text('Acceso restringido'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Sin stock (0)'), findsOneWidget);

      await tester.tap(find.text('Cargar compra'));
      await tester.pumpAndSettle();
      expect(find.text('Panadería: Panaderia Yolis'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cantidad comprada *'),
        '5',
      );
      await tester.tap(find.text('Registrar compra'));
      await tester.pumpAndSettle();

      expect(find.text('Disponible (5)'), findsOneWidget);

      // 3. Verificar pestaña Compras (muestra Panaderia Yolis y $1,000.00)
      await tester.tap(find.text('Compras'));
      await tester.pumpAndSettle();
      expect(find.text('Inversión total en compras'), findsOneWidget);
      expect(find.textContaining('Panaderia Yolis'), findsOneWidget);
      expect(find.textContaining('\$1,000.00'), findsWidgets);

      // 4. Registrar un pedido de 2 roscas ($700 venta, $400 costo -> $300 ganancia)
      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Luis Pérez',
          tipoEntrega: TipoEntrega.recogeTienda,
          fechaEntrega: DateTime.now().add(const Duration(hours: 2)),
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: tamano.nombre,
              rellenoNombre: 'Sin relleno (Tradicional)',
              precioUnitario: 350,
              costoUnitario: 200,
              cantidad: 2,
              subtotal: 700,
              costoTotal: 400,
            ),
          ],
          anticipo: 700,
          pagado: true,
        ),
      );

      // 5. Verificar cálculo en ResumenFinanciero
      final resumen = await repo.fetchResumenInventario();
      expect(resumen.disponiblesParaTamano(tamano.id), 3);
      expect(resumen.inversionTotalCompras, 1000);
      expect(resumen.ventasTotales, 700);
      expect(resumen.costoRoscasVendidas, 400);
      expect(resumen.gananciaPorVentas, 300);
      expect(resumen.gananciaNetaVsInversion, -300);
      expect(resumen.valorInventarioActual, 600);

      // 6. Revisar vista de Ganancias en UI (ya está desbloqueado Inventario)
      await tester.tap(find.byTooltip('Actualizar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ganancias'));
      await tester.pumpAndSettle();
      expect(find.text('Ganancia real de la venta'), findsOneWidget);
      expect(find.text('\$300.00'), findsWidgets);
    },
  );

  testWidgets(
    'Vendedores: alta de vendedor y asignación automática de venta y comisión',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          comisionVenta: 30,
          orden: 1,
        ),
      );
      await repo.createCompra(
        CompraInventario(
          id: '',
          tamanoId: tamano.id,
          tamanoNombre: tamano.nombre,
          cantidad: 5,
          costoUnitario: 195,
          costoTotal: 975,
          fechaCompra: DateTime.now(),
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Dar de alta vendedor "Pedro Vargas" (desbloqueando Vendedores)
      await tester.tap(find.text('Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('vendedores_pin_field')),
        AppSecurity.adminPin,
      );
      await tester.tap(find.text('Desbloquear Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay vendedores registrados'), findsOneWidget);

      await tester.tap(find.text('Nuevo vendedor'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del vendedor *'),
        'Pedro Vargas',
      );
      await tester.tap(find.text('Crear vendedor'));
      await tester.pumpAndSettle();
      expect(find.text('Pedro Vargas'), findsOneWidget);

      // 2. Ir a Pedido, agregar 2 roscas Medianas (comisión $30 c/u = $60) y asignar a Pedro Vargas
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();

      // Incrementar cantidad a 2
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();

      final agregarBtn = find.text('Agregar rosca al pedido');
      await tester.ensureVisible(agregarBtn);
      await tester.pumpAndSettle();
      await tester.tap(agregarBtn);
      await tester.pumpAndSettle();

      // Seleccionar vendedor Pedro Vargas
      final vendedorChip = find.widgetWithText(ChoiceChip, 'Pedro Vargas');
      await tester.ensureVisible(vendedorChip);
      await tester.pumpAndSettle();
      await tester.tap(vendedorChip);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Comisión automática para Pedro Vargas: \$60.00'),
        findsOneWidget,
      );

      // Llenar cliente y guardar
      final nombreField = find.widgetWithText(
        TextFormField,
        'Nombre del cliente *',
      );
      await tester.ensureVisible(nombreField);
      await tester.pumpAndSettle();
      await tester.enterText(nombreField, 'Laura Gómez');

      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Registrar pedido'));
      await tester.pumpAndSettle();

      // 3. Verificar pedido asignado en Seguimiento y comisión en Vendedores
      expect(find.text('Laura Gómez'), findsOneWidget);
      expect(find.text('Pedro Vargas'), findsOneWidget);

      await tester.tap(find.text('Vendedores'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('vendedores_pin_field')),
        AppSecurity.adminPin,
      );
      await tester.tap(find.text('Desbloquear Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('\$60.00'), findsWidgets);
      expect(find.text('\$720.00'), findsWidgets);

      // 4. Verificar que la ganancia descuenta la comisión ($720 - $390 - $60 = $270)
      final resumen = await repo.fetchResumenInventario();
      expect(resumen.comisionesTotales, 60);
      expect(resumen.gananciaPorVentas, 270);
    },
  );

  testWidgets(
    'Seguimiento: estado En ruta asigna vendedor y suma costo de envío a su comisión',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          comisionVenta: 30,
          orden: 1,
        ),
      );
      await repo.createCompra(
        CompraInventario(
          id: '',
          tamanoId: tamano.id,
          tamanoNombre: tamano.nombre,
          cantidad: 5,
          costoUnitario: 195,
          costoTotal: 975,
          fechaCompra: DateTime.now(),
        ),
      );
      final ana = await repo.createVendedor(
        const Vendedor(id: '', nombre: 'Ana López'),
      );
      final diego = await repo.createVendedor(
        const Vendedor(id: '', nombre: 'Diego Morales'),
      );

      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Roberto Díaz',
          tipoEntrega: TipoEntrega.domicilio,
          direccionEntrega: 'Calle Hidalgo 120',
          fechaEntrega: DateTime.now().add(const Duration(hours: 3)),
          costoEnvio: 50,
          vendedorId: ana.id,
          vendedorNombre: ana.nombre,
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: tamano.nombre,
              rellenoNombre: 'Sin relleno (Tradicional)',
              precioUnitario: 360,
              costoUnitario: 195,
              comisionUnitaria: 30,
              cantidad: 1,
              subtotal: 360,
              costoTotal: 195,
              comisionTotal: 30,
            ),
          ],
          anticipo: 410,
          pagado: true,
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Pasar de En espera -> En preparación -> Preparada -> Salir a ruta
      await tester.tap(find.text('Pasar a preparación'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar preparada'));
      await tester.pumpAndSettle();
      expect(find.text('Salir a ruta'), findsOneWidget);

      // 2. Pulsar Salir a ruta y elegir a Diego Morales como repartidor
      await tester.tap(find.text('Salir a ruta'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Salir a ruta'), findsWidgets);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Diego Morales'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Se sumarán \$50.00 completos a la comisión de Diego Morales'),
        findsOneWidget,
      );

      await tester.tap(find.text('Confirmar salida a ruta'));
      await tester.pumpAndSettle();

      // 3. Debe mostrarse en estado En ruta con repartidor Diego Morales
      expect(find.text('Ruta: Diego Morales'), findsOneWidget);
      expect(find.text('Marcar entregada'), findsOneWidget);

      await tester.tap(find.text('Marcar entregada'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Confirmar entrega'));
      await tester.pumpAndSettle();

      // 4. Verificar comisiones separadas: Ana $30 (venta), Diego $50 (envío)
      final pedidos = await repo.fetchPedidos();
      final vendedores = await repo.fetchVendedores();
      final resumenVendedores = ResumenVendedor.calcular(
        vendedores: vendedores,
        pedidos: pedidos,
      );
      final rAna = resumenVendedores.firstWhere((r) => r.vendedor.id == ana.id);
      final rDiego =
          resumenVendedores.firstWhere((r) => r.vendedor.id == diego.id);

      expect(rAna.comisionVentas, 30);
      expect(rAna.comisionEnvios, 0);
      expect(rAna.totalComision, 30);

      expect(rDiego.comisionVentas, 0);
      expect(rDiego.comisionEnvios, 50);
      expect(rDiego.totalComision, 50);

      // 5. Ganancia neta: $410 (venta+envío) - $195 (compra) - $30 (venta) - $50 (envío) = $135
      final financiero = await repo.fetchResumenInventario();
      expect(financiero.ventasTotales, 410);
      expect(financiero.comisionesVentas, 30);
      expect(financiero.comisionesEnvios, 50);
      expect(financiero.gananciaPorVentas, 135);
      expect(financiero.porVendedor.length, 2);
      expect(financiero.porVendedor.first.vendedor.nombre, 'Diego Morales');
      expect(financiero.porVendedor.first.comisionEnvios, 50);
      expect(financiero.porVendedor.last.vendedor.nombre, 'Ana López');
      expect(financiero.porVendedor.last.comisionVentas, 30);

      // 6. Verificar el desglose de comisiones y envíos por vendedor en la pestaña Ganancias
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ganancias'));
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('Total a pagar a vendedores'),
        300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Comisiones y envíos por vendedor'), findsOneWidget);
      expect(find.text('Diego Morales'), findsOneWidget);
      expect(find.text('Ana López'), findsOneWidget);
      expect(find.text('Total a pagar a vendedores'), findsOneWidget);
      expect(find.text('\$80.00'), findsWidgets);
    },
  );

  testWidgets(
    'Insumos: registrar gastos en insumos y descontarlos de la ganancia real',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          orden: 1,
        ),
      );
      await repo.createCompra(
        CompraInventario(
          id: '',
          tamanoId: tamano.id,
          tamanoNombre: tamano.nombre,
          cantidad: 5,
          costoUnitario: 195,
          costoTotal: 975,
          fechaCompra: DateTime.now(),
        ),
      );
      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Elena Ruiz',
          tipoEntrega: TipoEntrega.recogeTienda,
          fechaEntrega: DateTime.now().add(const Duration(hours: 2)),
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: tamano.nombre,
              rellenoNombre: 'Sin relleno (Tradicional)',
              precioUnitario: 360,
              costoUnitario: 195,
              cantidad: 3,
              subtotal: 1080,
              costoTotal: 585,
            ),
          ],
          anticipo: 1080,
          pagado: true,
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Ir a Inventario, desbloquear, entrar a Insumos y registrar gasto de $195
      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Insumos'));
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay gastos en insumos'), findsOneWidget);

      await tester.tap(find.text('Nuevo gasto'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Concepto del gasto *'),
        'Nutella y cajas',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Monto gastado (MXN) *'),
        '195',
      );
      await tester.tap(find.text('Guardar gasto'));
      await tester.pumpAndSettle();

      expect(find.text('Nutella y cajas'), findsOneWidget);
      expect(find.text('\$195.00'), findsWidgets);

      // 2. Ir a Ganancias y verificar ganancia real: 1080 - 585 - 195 = 300
      await tester.tap(find.text('Ganancias'));
      await tester.pumpAndSettle();
      expect(find.text('Ganancia real de la venta'), findsOneWidget);
      expect(find.text('\$300.00'), findsWidgets);

      final resumen = await repo.fetchResumenInventario();
      expect(resumen.totalGastosInsumos, 195);
      expect(resumen.gananciaAntesDeInsumos, 495);
      expect(resumen.gananciaPorVentas, 300);
      expect(resumen.gananciaNetaVsInversion, -90);
    },
  );

  testWidgets(
    'Pagos: anticipo con transferencia y saldo en efectivo al entregar',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          orden: 1,
        ),
      );
      await repo.createCompra(
        CompraInventario(
          id: '',
          tamanoId: tamano.id,
          tamanoNombre: tamano.nombre,
          cantidad: 5,
          costoUnitario: 195,
          costoTotal: 975,
          fechaCompra: DateTime.now(),
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Levantar pedido con anticipo de $150 por Transferencia bancaria
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();

      final agregarBtn = find.text('Agregar rosca al pedido');
      await tester.ensureVisible(agregarBtn);
      await tester.pumpAndSettle();
      await tester.tap(agregarBtn);
      await tester.pumpAndSettle();

      final nombreField = find.widgetWithText(
        TextFormField,
        'Nombre del cliente *',
      );
      await tester.ensureVisible(nombreField);
      await tester.pumpAndSettle();
      await tester.enterText(nombreField, 'Jorge Castro');

      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();

      final anticipoField = find.widgetWithText(
        TextFormField,
        'Anticipo recibido (MXN)',
      );
      await tester.ensureVisible(anticipoField);
      await tester.pumpAndSettle();
      await tester.enterText(anticipoField, '150');
      await tester.pumpAndSettle();

      // Debe aparecer el selector de método de pago del anticipo
      expect(find.text('Método de pago del anticipo'), findsOneWidget);
      await tester.tap(find.text('Transferencia'));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Registrar pedido'));
      await tester.pumpAndSettle();

      // 2. En Seguimiento: avanzar En espera -> En preparación -> Preparada -> Entregada cobrando saldo en Efectivo
      expect(find.text('Jorge Castro'), findsOneWidget);
      expect(find.textContaining('Transferencia'), findsOneWidget);

      // Esperar a que desaparezca el SnackBar flotante de confirmación
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pasar a preparación'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Marcar preparada'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Marcar entregada'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo pagó el cliente al recibir? *'), findsOneWidget);
      expect(find.text('\$210.00'), findsWidgets);

      // Seleccionar Efectivo para el pago en entrega
      await tester.tap(find.text('Efectivo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar entrega (Efectivo)'));
      await tester.pumpAndSettle();

      // 3. Verificar montos por método de pago en el modelo y resumen financiero
      final pedidos = await repo.fetchPedidos();
      expect(pedidos.length, 1);
      final p = pedidos.first;
      expect(p.anticipo, 150);
      expect(p.metodoPagoAnticipo, MetodoPago.transferencia);
      expect(p.montoPagoEntrega, 210);
      expect(p.metodoPagoEntrega, MetodoPago.efectivo);
      expect(p.pagado, true);
      expect(p.saldoPendiente, 0);

      final resumen = await repo.fetchResumenInventario();
      expect(resumen.totalCobrado, 360);
      expect(resumen.cobradoTransferencia, 150);
      expect(resumen.cobradoEfectivo, 210);
    },
  );

  testWidgets(
    'Ubicación en mapa y foto de referencia de decoración en pedidos',
    (WidgetTester tester) async {
      // 1. Verificar construcción de URIs de mapas y extracción de coordenadas
      final parsedPlain = MapLauncher.tryParseCoordinates('19.4326, -99.1332');
      expect(parsedPlain?.latitude, closeTo(19.4326, 0.0001));
      expect(parsedPlain?.longitude, closeTo(-99.1332, 0.0001));

      final parsedFromGoogleUrl = MapLauncher.tryParseCoordinates(
        'https://www.google.com/maps/search/?api=1&query=19.401200,-99.168900',
      );
      expect(parsedFromGoogleUrl?.latitude, closeTo(19.4012, 0.0001));
      expect(parsedFromGoogleUrl?.longitude, closeTo(-99.1689, 0.0001));

      final directUris = MapLauncher.buildMapUris(
        ubicacionUrl: 'https://maps.app.goo.gl/ejemplo123',
        preferAndroidGeoScheme: true,
      );
      expect(directUris.first.toString(), 'https://maps.app.goo.gl/ejemplo123');

      final coordUris = MapLauncher.buildMapUris(
        ubicacionUrl: '19.4326, -99.1332',
        direccionEntrega: 'Av. Reforma 412',
        preferAndroidGeoScheme: true,
      );
      expect(coordUris.first.scheme, 'geo');
      expect(
        coordUris.last.toString(),
        'https://www.google.com/maps/search/?api=1&query=19.432600,-99.133200',
      );

      final addressUris = MapLauncher.buildMapUris(
        direccionEntrega: 'Av. Reforma 412, CDMX',
        preferAndroidGeoScheme: true,
      );
      expect(addressUris.first.scheme, 'geo');
      expect(addressUris.last.host, 'www.google.com');

      // Normalización de direcciones mexicanas y extracción de número exterior
      expect(
        MapLauncher.extractHouseNumber('Av. Universidad #812 Int. 4B, Col. Bosques'),
        '812',
      );
      expect(
        MapLauncher.extractHouseNumber('Calle Hidalgo No. 214-A, CP 20000'),
        '214-A',
      );
      expect(
        MapLauncher.normalizeMexicanAddressQuery(
          'Av. Universidad #812 Int. 3, Fracc. Bosques',
        ),
        'Avenida Universidad 812, Fraccionamiento Bosques',
      );
      expect(
        MapLauncher.stripHouseNumber('Calle Hidalgo 214, Centro', '214'),
        'Calle Hidalgo, Centro',
      );

      // 2. Probar subida de foto de referencia y visualización junto a "Abrir mapa"
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          orden: 1,
        ),
      );
      // PNG transparente válido de 1x1 píxel
      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      final fotoUrl = await repo.uploadFotoReferencia(
        bytes: pngBytes,
        fileName: 'decoracion.png',
      );

      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Valeria Soto',
          tipoEntrega: TipoEntrega.domicilio,
          direccionEntrega: 'Av. Insurgentes Sur 500',
          ubicacionUrl: '19.4012, -99.1689',
          fotoReferenciaUrl: fotoUrl,
          fechaEntrega: DateTime.now().add(const Duration(hours: 2)),
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: tamano.nombre,
              rellenoNombre: 'Sin relleno (Tradicional)',
              precioUnitario: 360,
              costoUnitario: 195,
              cantidad: 1,
              subtotal: 360,
              costoTotal: 195,
            ),
          ],
          anticipo: 0,
          pagado: false,
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text('Valeria Soto'), findsOneWidget);
      expect(find.text('Abrir mapa'), findsOneWidget);
      expect(find.text('Ver foto de rosca'), findsOneWidget);

      // Tocar "Ver foto de rosca" abre el visor ampliado
      await tester.tap(find.text('Ver foto de rosca'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Referencia #0001'), findsOneWidget);

      // Cerrar visor y abrir detalle del pedido
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Valeria Soto'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir en mapa / Cómo llegar'), findsOneWidget);
      expect(find.text('Abrir Google Maps'), findsOneWidget);
      expect(find.text('Foto de referencia de decoración'), findsOneWidget);

      // Cerrar detalle e ir a Pedido -> A domicilio para verificar el mapa embebido
      Navigator.of(tester.element(find.text('Abrir Google Maps'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();

      final domicilioBtn = find.text('A domicilio');
      await tester.ensureVisible(domicilioBtn);
      await tester.pumpAndSettle();
      await tester.tap(domicilioBtn);
      await tester.pumpAndSettle();

      expect(find.text('Abrir Google Maps'), findsOneWidget);
      expect(find.text('Ubicar domicilio'), findsOneWidget);
    },
  );

  testWidgets(
    'Impresión lista de trabajo: filtro por rango horario y generación de tickets PDF',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final tamano = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 195,
          orden: 1,
        ),
      );

      final now = DateTime.now();
      final entregaManana = DateTime(now.year, now.month, now.day, 10, 30);
      final entregaTarde = DateTime(now.year, now.month, now.day, 17, 0);

      // Pedido 1 (10:30 AM): 2 roscas Medianas de Nutella
      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Andrea Morales',
          tipoEntrega: TipoEntrega.domicilio,
          direccionEntrega: 'Av. Juárez 45',
          ubicacionUrl: 'https://maps.app.goo.gl/andrea',
          fechaEntrega: entregaManana,
          costoEnvio: 40,
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: 'Mediana',
              rellenoNombre: 'Nutella',
              precioUnitario: 450,
              cantidad: 2,
              subtotal: 900,
              notasItem: 'Sin ate verde',
            ),
          ],
          anticipo: 500,
          metodoPagoAnticipo: MetodoPago.transferencia,
          pagado: false,
        ),
      );

      // Pedido 2 (5:00 PM): 1 rosca Mediana tradicional
      await repo.createPedido(
        NuevoPedidoInput(
          clienteNombre: 'Marco Silva',
          tipoEntrega: TipoEntrega.recogeTienda,
          fechaEntrega: entregaTarde,
          items: [
            PedidoItem(
              tamanoId: tamano.id,
              tamanoNombre: 'Mediana',
              rellenoNombre: 'Sin relleno (Tradicional)',
              precioUnitario: 360,
              cantidad: 1,
              subtotal: 360,
            ),
          ],
          anticipo: 360,
          metodoPagoAnticipo: MetodoPago.efectivo,
          pagado: true,
        ),
      );

      final pedidos = await repo.fetchPedidos();

      // 1. Filtrar rango 8:00 AM - 2:00 PM: solo debe incluir pedido de 10:30 AM (2 tickets)
      final filtradosManana = WorkListPrinter.filterPedidos(
        pedidos: pedidos,
        fechaEntrega: DateTime(now.year, now.month, now.day),
        horaInicio: const TimeOfDay(hour: 8, minute: 0),
        horaFin: const TimeOfDay(hour: 14, minute: 0),
      );
      expect(filtradosManana.length, 1);
      expect(filtradosManana.first.clienteNombre, 'Andrea Morales');

      final ticketsManana =
          WorkListPrinter.expandToRoscaTickets(filtradosManana);
      expect(ticketsManana.length, 2);
      expect(ticketsManana[0].indiceEnPedido, 1);
      expect(ticketsManana[1].indiceEnPedido, 2);
      expect(ticketsManana[0].tamanoNombre, 'Mediana');
      expect(ticketsManana[0].rellenoNombre, 'Nutella');
      expect(ticketsManana[0].costoRosca, 450);
      expect(ticketsManana[0].ubicacionTexto, contains('Av. Juárez 45'));
      expect(
        ticketsManana[0].ubicacionTexto,
        contains('https://maps.app.goo.gl/andrea'),
      );

      expect(
        ticketsManana[0].googleMapsQrUrl,
        'https://maps.app.goo.gl/andrea',
      );
      expect(ticketsManana[0].direccionTextoParaTicket, 'Av. Juárez 45');

      // Pedido que recoge en tienda no debe generar QR
      final todosTickets = WorkListPrinter.expandToRoscaTickets(pedidos);
      final ticketTienda = todosTickets
          .firstWhere((t) => t.clienteNombre == 'Marco Silva');
      expect(ticketTienda.googleMapsQrUrl, isNull);

      // 2. Generar bytes ESC/POS para impresora Bluetooth (58mm y 80mm) y PDFs
      final escPos58 = EscPosTicketBuilder.buildRoscaTicket(
        ticketsManana.first,
        width: AnchoPapelTermico.mm58,
      );
      expect(escPos58.take(2).toList(), [0x1B, 0x40]); // ESC @ init
      final decoded58 = String.fromCharCodes(escPos58);
      expect(decoded58, contains('MOEM ROSCAS'));
      expect(decoded58, contains('PEDIDO #0001'));
      expect(decoded58, contains('TAMANO: MEDIANA'));
      expect(decoded58, contains('RELLENO: Nutella'));
      expect(decoded58, contains('Andrea Morales'));
      expect(decoded58, contains('450.00'));
      expect(decoded58, contains('Av. Ju'));
      expect(decoded58, isNot(contains('Mapa: https://')));
      expect(decoded58, contains('ESCANEA PARA GOOGLE MAPS'));
      // Comandos ESC/POS GS ( k para QR nativo + payload del link
      expect(decoded58, contains('\x1D(k'));
      expect(decoded58, contains('https://maps.app.goo.gl/andrea'));
      expect(escPos58.sublist(escPos58.length - 4), [0x1D, 0x56, 0x42, 0x00]); // cut

      // El ticket de tienda NO incluye sección ni comandos de QR
      final escPosTienda = EscPosTicketBuilder.buildRoscaTicket(
        ticketTienda,
        width: AnchoPapelTermico.mm58,
      );
      expect(
        String.fromCharCodes(escPosTienda),
        isNot(contains('ESCANEA PARA GOOGLE MAPS')),
      );

      final escPosTest = EscPosTicketBuilder.buildTestTicket(
        width: AnchoPapelTermico.mm80,
      );
      expect(String.fromCharCodes(escPosTest), contains('PRUEBA DE IMPRESORA BT'));

      final pdf80 = await WorkListPrinter.buildPdf(
        tickets: ticketsManana,
        formato: FormatoImpresion.ticket80mm,
        horaInicio: const TimeOfDay(hour: 8, minute: 0),
        horaFin: const TimeOfDay(hour: 14, minute: 0),
        fechaFiltro: entregaManana,
        allowNetworkFonts: false,
      );
      expect(pdf80.length, greaterThan(500));
      expect(String.fromCharCodes(pdf80.take(4)), '%PDF');

      final pdfCarta = await WorkListPrinter.buildPdf(
        tickets: WorkListPrinter.expandToRoscaTickets(pedidos),
        formato: FormatoImpresion.listaCarta,
        horaInicio: const TimeOfDay(hour: 0, minute: 0),
        horaFin: const TimeOfDay(hour: 23, minute: 59),
        fechaFiltro: entregaManana,
        allowNetworkFonts: false,
      );
      expect(pdfCarta.length, greaterThan(500));
      expect(String.fromCharCodes(pdfCarta.take(4)), '%PDF');

      // 3. Probar modal de impresión Bluetooth en UI y filtro por turno
      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Imprimir lista de trabajo'));
      await tester.pumpAndSettle();

      expect(find.text('Imprimir lista de trabajo'), findsOneWidget);
      expect(find.text('Impresora Bluetooth'), findsOneWidget);
      expect(find.text('58 mm'), findsOneWidget);
      expect(find.text('80 mm'), findsOneWidget);
      expect(find.text('2 pedido(s) · 3 rosca(s) a imprimir'), findsOneWidget);

      // Cambiar al rango 8:00 AM - 2:00 PM -> actualiza a 1 pedido · 2 roscas
      await tester.tap(find.text('8:00 AM - 2:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text('1 pedido(s) · 2 rosca(s) a imprimir'), findsOneWidget);
      expect(find.text('Imprimir (2)'), findsOneWidget);

      // Desmarcar un checkbox de la lista -> actualiza a 1 rosca a imprimir
      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(2));
      await tester.ensureVisible(checkboxes.first);
      await tester.pumpAndSettle();
      await tester.tap(checkboxes.first);
      await tester.pumpAndSettle();
      expect(find.text('1 pedido(s) · 1 rosca(s) a imprimir'), findsOneWidget);
      expect(find.text('Imprimir (1)'), findsOneWidget);

      // Cambiar al rango 2:00 PM - 9:00 PM -> actualiza a 1 pedido · 1 rosca
      await tester.tap(find.text('2:00 PM - 9:00 PM'));
      await tester.pumpAndSettle();
      expect(find.text('1 pedido(s) · 1 rosca(s) a imprimir'), findsOneWidget);
      expect(find.text('Imprimir (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'Inventario: protege todo el módulo con clave y bloquea al salir o pulsar candado',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: true);
      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();

      // Bloqueado inicialmente: no se ven pestañas ni botón de cargar compra
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Stock'), findsNothing);
      expect(find.text('Compras'), findsNothing);
      expect(find.text('Insumos'), findsNothing);
      expect(find.text('Ganancias'), findsNothing);
      expect(find.text('Cargar compra'), findsNothing);

      // Clave incorrecta
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        '0000',
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Clave incorrecta. Intenta de nuevo.'), findsOneWidget);
      expect(find.text('Stock'), findsNothing);

      // Clave correcta: desbloquea todas las pestañas de Inventario
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Stock'), findsOneWidget);
      expect(find.textContaining('Backorder'), findsWidgets);
      expect(find.text('Compras'), findsOneWidget);
      expect(find.text('Insumos'), findsOneWidget);
      expect(find.text('Ganancias'), findsOneWidget);
      expect(find.text('Cargar compra'), findsOneWidget);

      // Cambiar entre pestañas internas mantiene desbloqueado
      await tester.tap(find.text('Ganancias'));
      await tester.pumpAndSettle();
      expect(find.text('Ganancia real de la venta'), findsOneWidget);

      // Bloqueo manual con el candado en AppBar
      await tester.tap(find.byTooltip('Bloquear inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Stock'), findsNothing);

      // Volver a desbloquear y verificar bloqueo automático al salir del módulo
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Stock'), findsOneWidget);

      await tester.tap(find.text('Seguimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Stock'), findsNothing);
    },
  );

  testWidgets(
    'Rosca combinada: captura de dos rellenos, precio extra editable e impresión en tickets',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: true);
      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Ir a Pedido y activar Combinada (2 rellenos)
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();

      final combinadaChip = find.byKey(const Key('relleno_combinada_chip'));
      await tester.ensureVisible(combinadaChip);
      await tester.pumpAndSettle();
      await tester.tap(combinadaChip);
      await tester.pumpAndSettle();

      expect(find.text('Selecciona o captura los 2 rellenos'), findsOneWidget);
      expect(
        find.byKey(const Key('combinada_relleno_1_dropdown')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('combinada_relleno_2_dropdown')),
        findsOneWidget,
      );

      // Editar el precio extra combinado a $95
      final extraField = find.byKey(const Key('combinada_precio_extra_field'));
      await tester.ensureVisible(extraField);
      await tester.pumpAndSettle();
      await tester.enterText(extraField, '95');
      await tester.pumpAndSettle();

      // Agregar rosca combinada al pedido
      final agregarBtn = find.text('Agregar rosca al pedido');
      await tester.ensureVisible(agregarBtn);
      await tester.pumpAndSettle();
      await tester.tap(agregarBtn);
      await tester.pumpAndSettle();

      // Debe aparecer en el carrito con etiqueta Combinada: <R1> + <R2>
      expect(find.textContaining('Combinada:'), findsWidgets);

      // Llenar cliente y registrar pedido
      final nombreField = find.widgetWithText(
        TextFormField,
        'Nombre del cliente *',
      );
      await tester.ensureVisible(nombreField);
      await tester.pumpAndSettle();
      await tester.enterText(nombreField, 'Mariana Soto');

      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Registrar pedido'));
      await tester.pumpAndSettle();

      // 2. Verificar pedido guardado con dos rellenos y precio base + $95
      final pedidos = await repo.fetchPedidos();
      final pedido = pedidos.firstWhere(
        (p) => p.clienteNombre == 'Mariana Soto',
      );
      expect(pedido.items.length, 1);
      final item = pedido.items.first;
      expect(item.esCombinada, isTrue);
      expect(item.rellenosSeparados.length, 2);
      expect(item.rellenoNombre, startsWith('Combinada: '));
      expect(item.rellenoNombre, contains(' + '));
      // Primer tamaño seed (Individual) cuesta $65 + $95 extra combinado = $160
      expect(item.precioUnitario, 160);

      // 3. Verificar impresión Bluetooth ESC/POS y PDF con los dos rellenos
      final tickets = WorkListPrinter.expandToRoscaTickets([pedido]);
      expect(tickets.length, 1);
      final ticket = tickets.first;
      expect(ticket.esCombinada, isTrue);
      expect(ticket.rellenosSeparados.length, 2);

      final escPosText = String.fromCharCodes(
        EscPosTicketBuilder.buildRoscaTicket(
          ticket,
          width: AnchoPapelTermico.mm80,
        ),
      );
      expect(escPosText, contains('RELLENO: COMBINADA (2)'));
      expect(escPosText, contains('1) ${ticket.rellenosSeparados[0]}'));
      expect(escPosText, contains('2) ${ticket.rellenosSeparados[1]}'));

      final pdfTicket = await WorkListPrinter.buildPdf(
        tickets: tickets,
        formato: FormatoImpresion.ticket80mm,
        horaInicio: const TimeOfDay(hour: 0, minute: 0),
        horaFin: const TimeOfDay(hour: 23, minute: 59),
        allowNetworkFonts: false,
      );
      expect(pdfTicket.length, greaterThan(500));
      expect(String.fromCharCodes(pdfTicket.take(4)), '%PDF');

      final pdfCarta = await WorkListPrinter.buildPdf(
        tickets: tickets,
        formato: FormatoImpresion.listaCarta,
        horaInicio: const TimeOfDay(hour: 0, minute: 0),
        horaFin: const TimeOfDay(hour: 23, minute: 59),
        allowNetworkFonts: false,
      );
      expect(pdfCarta.length, greaterThan(500));
      expect(String.fromCharCodes(pdfCarta.take(4)), '%PDF');
    },
  );

  testWidgets(
    'Backorder: levantar pedidos sin stock, ver resumen de backorder y surtir compra',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: false);
      final mediana = await repo.createTamano(
        const TamanoRosca(
          id: '',
          nombre: 'Mediana',
          porciones: 10,
          cantidadMunecos: 5,
          precioBase: 360,
          precioCompra: 200,
          orden: 1,
        ),
      );
      await repo.createRelleno(
        const TipoRelleno(
          id: '',
          nombre: 'Nutella',
          precioExtra: 60,
        ),
      );

      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. Levantar pedido de 3 roscas Medianas SIN tener stock cargado
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();

      expect(find.text('Agregar al pedido (Backorder)'), findsOneWidget);

      // Subir cantidad a 3
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Agregar al pedido (Backorder)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agregar al pedido (Backorder)'));
      await tester.pumpAndSettle();

      // Esperar a que desaparezca el SnackBar flotante
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      final nombreField = find.widgetWithText(
        TextFormField,
        'Nombre del cliente *',
      );
      await tester.ensureVisible(nombreField);
      await tester.pumpAndSettle();
      await tester.enterText(nombreField, 'Carlos Méndez');

      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      final registrarBtn = find.textContaining('Registrar pedido');
      await tester.ensureVisible(registrarBtn);
      await tester.pumpAndSettle();
      await tester.tap(registrarBtn);
      await tester.pumpAndSettle();

      // 2. Verificar cálculo en ResumenFinanciero: 3 piezas en backorder, $600 inversión est.
      final resumenAntes = await repo.fetchResumenInventario();
      expect(resumenAntes.disponiblesParaTamano(mediana.id), -3);
      expect(resumenAntes.backorderParaTamano(mediana.id), 3);
      expect(resumenAntes.totalRoscasBackorder, 3);
      expect(resumenAntes.inversionEstimadaBackorder, 600);
      expect(resumenAntes.desgloseBackorderPorRelleno.length, 1);
      expect(
        resumenAntes.desgloseBackorderPorRelleno.first.cantidadVendida,
        3,
      );

      // 3. Entrar a Inventario -> Backorder y surtir las 3 piezas directamente
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inventario'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('inventario_pin_field')),
        AppSecurity.inventarioPin,
      );
      await tester.tap(find.text('Desbloquear Inventario'));
      await tester.pumpAndSettle();

      final backorderTab = find.descendant(
        of: find.byType(TabBar),
        matching: find.text('Backorder (3)'),
      );
      expect(backorderTab, findsOneWidget);
      await tester.tap(backorderTab);
      await tester.pumpAndSettle();

      expect(find.text('Resumen de Backorder'), findsOneWidget);
      expect(find.text('Faltan 3 pz'), findsOneWidget);
      expect(find.text('Surtir 3 pz'), findsOneWidget);

      // Al tocar "Surtir 3 pz", la cantidad ya viene prellenada con 3
      await tester.tap(find.text('Surtir 3 pz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrar compra'));
      await tester.pumpAndSettle();

      // El backorder queda completamente cubierto
      expect(find.text('Sin roscas en backorder'), findsOneWidget);
      final resumenDespues = await repo.fetchResumenInventario();
      expect(resumenDespues.totalRoscasBackorder, 0);
      expect(resumenDespues.disponiblesParaTamano(mediana.id), 0);
    },
  );

  testWidgets(
    'Seguridad: Vendedores y Catálogo piden clave y Pedidos oculta costo de compra y ganancia',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = InMemoryRoscaRepository(seedInitialData: true);
      await tester.pumpWidget(MoemRoscasApp(repository: repo));
      await tester.pumpAndSettle();

      // 1. En Nuevo Pedido NO se muestra costo de compra ni ganancia estimada
      await tester.tap(find.text('Pedido'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Costo compra:'), findsNothing);
      expect(find.textContaining('Ganancia est.'), findsNothing);
      expect(find.text('Ganancia estimada del pedido'), findsNothing);

      // Agregar una rosca y bajar hasta el resumen de pago: tampoco aparece Ganancia estimada
      final agregarBtn = find.text('Agregar rosca al pedido');
      await tester.ensureVisible(agregarBtn);
      await tester.pumpAndSettle();
      await tester.tap(agregarBtn);
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('nuevo_pedido_scroll')),
        const Offset(0, -1200),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ganancia estimada del pedido'), findsNothing);

      // 2. Vendedores bloqueado inicialmente, rechaza clave incorrecta, desbloquea y auto-bloquea al salir
      await tester.tap(find.text('Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Nuevo vendedor'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('vendedores_pin_field')),
        '9999',
      );
      await tester.tap(find.text('Desbloquear Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Clave incorrecta. Intenta de nuevo.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('vendedores_pin_field')),
        AppSecurity.adminPin,
      );
      await tester.tap(find.text('Desbloquear Vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo vendedor'), findsOneWidget);

      // Bloqueo manual con candado
      await tester.tap(find.byTooltip('Bloquear vendedores'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);

      // 3. Catálogo bloqueado inicialmente, desbloquea con clave y se bloquea al salir
      await tester.tap(find.text('Catálogo'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Tamaños'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('catalogo_pin_field')),
        AppSecurity.adminPin,
      );
      await tester.tap(find.text('Desbloquear Catálogo'));
      await tester.pumpAndSettle();
      expect(find.text('Tamaños'), findsOneWidget);
      expect(find.text('Rellenos'), findsOneWidget);

      // Al salir a Seguimiento y volver, Catálogo se bloquea automáticamente
      await tester.tap(find.text('Seguimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catálogo'));
      await tester.pumpAndSettle();
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(find.text('Tamaños'), findsNothing);
    },
  );
}
