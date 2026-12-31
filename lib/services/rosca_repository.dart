import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/compra_inventario.dart';
import '../models/gasto_insumo.dart';
import '../models/pedido.dart';
import '../models/tamano_rosca.dart';
import '../models/tipo_relleno.dart';
import '../models/vendedor.dart';

abstract class RoscaRepository {
  bool get isDemoMode;

  // Tamaños de rosca
  Future<List<TamanoRosca>> fetchTamanos({bool onlyActive = false});
  Future<TamanoRosca> createTamano(TamanoRosca tamano);
  Future<TamanoRosca> updateTamano(TamanoRosca tamano);
  Future<void> deleteTamano(String id);

  // Tipos de relleno
  Future<List<TipoRelleno>> fetchRellenos({bool onlyActive = false});
  Future<TipoRelleno> createRelleno(TipoRelleno relleno);
  Future<TipoRelleno> updateRelleno(TipoRelleno relleno);
  Future<void> deleteRelleno(String id);

  // Pedidos y seguimiento
  Future<List<Pedido>> fetchPedidos({EstadoPedido? estado});
  Future<Pedido> createPedido(NuevoPedidoInput input);
  Future<Pedido> updateEstadoPedido(String pedidoId, EstadoPedido nuevoEstado);
  Future<Pedido> marcarPedidoEnRuta({
    required String pedidoId,
    required Vendedor repartidor,
    required double costoEnvio,
    required double nuevoTotal,
    required bool pagado,
  });
  Future<Pedido> marcarPedidoEntregado({
    required String pedidoId,
    required double montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
  });
  Future<Pedido> updatePagoPedido({
    required String pedidoId,
    required double anticipo,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
    double? montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
  });
  Future<String> uploadFotoReferencia({
    required Uint8List bytes,
    required String fileName,
  });
  Future<Pedido> updateFotoPedido({
    required String pedidoId,
    required String? fotoReferenciaUrl,
  });
  Future<void> deletePedido(String pedidoId);

  // Inventario, compras y ganancias
  Future<List<CompraInventario>> fetchCompras();
  Future<CompraInventario> createCompra(CompraInventario compra);
  Future<CompraInventario> updateCompra(CompraInventario compra);
  Future<void> deleteCompra(String id);
  Future<ResumenFinanciero> fetchResumenInventario();

  // Vendedores
  Future<List<Vendedor>> fetchVendedores({bool onlyActive = false});
  Future<Vendedor> createVendedor(Vendedor vendedor);
  Future<Vendedor> updateVendedor(Vendedor vendedor);
  Future<void> deleteVendedor(String id);

  // Gastos en insumos
  Future<List<GastoInsumo>> fetchGastosInsumos();
  Future<GastoInsumo> createGastoInsumo(GastoInsumo gasto);
  Future<GastoInsumo> updateGastoInsumo(GastoInsumo gasto);
  Future<void> deleteGastoInsumo(String id);
}

class SupabaseRoscaRepository implements RoscaRepository {
  SupabaseRoscaRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get isDemoMode => false;

  // ---------------------------------------------------------------------------
  // TAMAÑOS DE ROSCA
  // ---------------------------------------------------------------------------
  @override
  Future<List<TamanoRosca>> fetchTamanos({bool onlyActive = false}) async {
    var query = _client.from('tamanos_rosca').select();
    if (onlyActive) {
      query = query.eq('activo', true);
    }
    final rows = await query
        .order('orden', ascending: true)
        .order('precio_base', ascending: true);
    return (rows as List<dynamic>)
        .map((e) => TamanoRosca.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<TamanoRosca> createTamano(TamanoRosca tamano) async {
    final row = await _client
        .from('tamanos_rosca')
        .insert(tamano.toInsertJson())
        .select()
        .single();
    return TamanoRosca.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<TamanoRosca> updateTamano(TamanoRosca tamano) async {
    final row = await _client
        .from('tamanos_rosca')
        .update(tamano.toInsertJson())
        .eq('id', tamano.id)
        .select()
        .single();
    return TamanoRosca.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteTamano(String id) async {
    await _client.from('tamanos_rosca').delete().eq('id', id);
  }

  // ---------------------------------------------------------------------------
  // TIPOS DE RELLENO
  // ---------------------------------------------------------------------------
  @override
  Future<List<TipoRelleno>> fetchRellenos({bool onlyActive = false}) async {
    var query = _client.from('tipos_relleno').select();
    if (onlyActive) {
      query = query.eq('activo', true);
    }
    final rows = await query
        .order('precio_extra', ascending: true)
        .order('nombre', ascending: true);
    return (rows as List<dynamic>)
        .map((e) => TipoRelleno.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<TipoRelleno> createRelleno(TipoRelleno relleno) async {
    final row = await _client
        .from('tipos_relleno')
        .insert(relleno.toInsertJson())
        .select()
        .single();
    return TipoRelleno.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<TipoRelleno> updateRelleno(TipoRelleno relleno) async {
    final row = await _client
        .from('tipos_relleno')
        .update(relleno.toInsertJson())
        .eq('id', relleno.id)
        .select()
        .single();
    return TipoRelleno.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteRelleno(String id) async {
    await _client.from('tipos_relleno').delete().eq('id', id);
  }

  // ---------------------------------------------------------------------------
  // PEDIDOS Y SEGUIMIENTO
  // ---------------------------------------------------------------------------
  @override
  Future<List<Pedido>> fetchPedidos({EstadoPedido? estado}) async {
    var query = _client.from('pedidos').select('*, pedido_items(*)');
    if (estado != null) {
      query = query.eq('estado', estado.dbValue);
    }
    final rows = await query
        .order('fecha_entrega', ascending: true)
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .map((e) => Pedido.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<Pedido> createPedido(NuevoPedidoInput input) async {
    final pedidoRow = await _client
        .from('pedidos')
        .insert(input.toPedidoInsertJson())
        .select()
        .single();

    final pedidoId = pedidoRow['id'] as String;
    final itemsPayload = input.items
        .map((item) => item.toInsertJson(pedidoId))
        .toList();

    await _client.from('pedido_items').insert(itemsPayload);

    final fullPedido = await _client
        .from('pedidos')
        .select('*, pedido_items(*)')
        .eq('id', pedidoId)
        .single();

    return Pedido.fromJson(Map<String, dynamic>.from(fullPedido));
  }

  @override
  Future<Pedido> updateEstadoPedido(
    String pedidoId,
    EstadoPedido nuevoEstado,
  ) async {
    final row = await _client
        .from('pedidos')
        .update({'estado': nuevoEstado.dbValue})
        .eq('id', pedidoId)
        .select('*, pedido_items(*)')
        .single();
    return Pedido.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<Pedido> marcarPedidoEnRuta({
    required String pedidoId,
    required Vendedor repartidor,
    required double costoEnvio,
    required double nuevoTotal,
    required bool pagado,
  }) async {
    final row = await _client
        .from('pedidos')
        .update({
          'estado': EstadoPedido.enRuta.dbValue,
          'repartidor_id': repartidor.id,
          'repartidor_nombre': repartidor.nombre,
          'costo_envio': costoEnvio,
          'total': nuevoTotal,
          'pagado': pagado,
        })
        .eq('id', pedidoId)
        .select('*, pedido_items(*)')
        .single();
    return Pedido.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<Pedido> marcarPedidoEntregado({
    required String pedidoId,
    required double montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
  }) async {
    final payload = <String, dynamic>{
      'estado': EstadoPedido.entregada.dbValue,
      'monto_pago_entrega': montoPagoEntrega,
      'metodo_pago_entrega': metodoPagoEntrega?.dbValue,
      'pagado': pagado,
    };
    if (metodoPagoAnticipo != null) {
      payload['metodo_pago_anticipo'] = metodoPagoAnticipo.dbValue;
    }
    final row = await _client
        .from('pedidos')
        .update(payload)
        .eq('id', pedidoId)
        .select('*, pedido_items(*)')
        .single();
    return Pedido.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<Pedido> updatePagoPedido({
    required String pedidoId,
    required double anticipo,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
    double? montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
  }) async {
    final payload = <String, dynamic>{
      'anticipo': anticipo,
      'pagado': pagado,
      'metodo_pago_anticipo':
          anticipo > 0 ? metodoPagoAnticipo?.dbValue : null,
    };
    if (montoPagoEntrega != null) {
      payload['monto_pago_entrega'] = montoPagoEntrega;
    }
    if (metodoPagoEntrega != null) {
      payload['metodo_pago_entrega'] = metodoPagoEntrega.dbValue;
    }
    final row = await _client
        .from('pedidos')
        .update(payload)
        .eq('id', pedidoId)
        .select('*, pedido_items(*)')
        .single();
    return Pedido.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<String> uploadFotoReferencia({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final lower = fileName.toLowerCase();
    final String ext;
    final String contentType;
    if (lower.endsWith('.png')) {
      ext = 'png';
      contentType = 'image/png';
    } else if (lower.endsWith('.webp')) {
      ext = 'webp';
      contentType = 'image/webp';
    } else {
      ext = 'jpg';
      contentType = 'image/jpeg';
    }

    final storagePath =
        'pedidos/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from('pedidos-fotos').uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: true,
          ),
        );
    return _client.storage.from('pedidos-fotos').getPublicUrl(storagePath);
  }

  @override
  Future<Pedido> updateFotoPedido({
    required String pedidoId,
    required String? fotoReferenciaUrl,
  }) async {
    final row = await _client
        .from('pedidos')
        .update({'foto_referencia_url': fotoReferenciaUrl})
        .eq('id', pedidoId)
        .select('*, pedido_items(*)')
        .single();
    return Pedido.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deletePedido(String pedidoId) async {
    await _client.from('pedidos').delete().eq('id', pedidoId);
  }

  // ---------------------------------------------------------------------------
  // INVENTARIO, COMPRAS Y GANANCIAS
  // ---------------------------------------------------------------------------
  @override
  Future<List<CompraInventario>> fetchCompras() async {
    final rows = await _client
        .from('compras_inventario')
        .select()
        .order('fecha_compra', ascending: false)
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .map(
          (e) => CompraInventario.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
  }

  @override
  Future<CompraInventario> createCompra(CompraInventario compra) async {
    final row = await _client
        .from('compras_inventario')
        .insert(compra.toInsertJson())
        .select()
        .single();
    return CompraInventario.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<CompraInventario> updateCompra(CompraInventario compra) async {
    final row = await _client
        .from('compras_inventario')
        .update(compra.toInsertJson())
        .eq('id', compra.id)
        .select()
        .single();
    return CompraInventario.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteCompra(String id) async {
    await _client.from('compras_inventario').delete().eq('id', id);
  }

  @override
  Future<ResumenFinanciero> fetchResumenInventario() async {
    final results = await Future.wait([
      fetchTamanos(),
      fetchCompras(),
      fetchPedidos(),
      fetchGastosInsumos(),
      fetchVendedores(),
    ]);
    return ResumenFinanciero.calcular(
      tamanos: results[0] as List<TamanoRosca>,
      compras: results[1] as List<CompraInventario>,
      pedidos: results[2] as List<Pedido>,
      gastosInsumos: results[3] as List<GastoInsumo>,
      vendedores: results[4] as List<Vendedor>,
    );
  }

  // ---------------------------------------------------------------------------
  // VENDEDORES
  // ---------------------------------------------------------------------------
  @override
  Future<List<Vendedor>> fetchVendedores({bool onlyActive = false}) async {
    var query = _client.from('vendedores').select();
    if (onlyActive) {
      query = query.eq('activo', true);
    }
    final rows = await query.order('nombre', ascending: true);
    return (rows as List<dynamic>)
        .map((e) => Vendedor.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<Vendedor> createVendedor(Vendedor vendedor) async {
    final row = await _client
        .from('vendedores')
        .insert(vendedor.toInsertJson())
        .select()
        .single();
    return Vendedor.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<Vendedor> updateVendedor(Vendedor vendedor) async {
    final row = await _client
        .from('vendedores')
        .update(vendedor.toInsertJson())
        .eq('id', vendedor.id)
        .select()
        .single();
    return Vendedor.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteVendedor(String id) async {
    await _client.from('vendedores').delete().eq('id', id);
  }

  // ---------------------------------------------------------------------------
  // GASTOS EN INSUMOS
  // ---------------------------------------------------------------------------
  @override
  Future<List<GastoInsumo>> fetchGastosInsumos() async {
    final rows = await _client
        .from('gastos_insumos')
        .select()
        .order('fecha_gasto', ascending: false)
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .map((e) => GastoInsumo.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<GastoInsumo> createGastoInsumo(GastoInsumo gasto) async {
    final row = await _client
        .from('gastos_insumos')
        .insert(gasto.toInsertJson())
        .select()
        .single();
    return GastoInsumo.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<GastoInsumo> updateGastoInsumo(GastoInsumo gasto) async {
    final row = await _client
        .from('gastos_insumos')
        .update(gasto.toInsertJson())
        .eq('id', gasto.id)
        .select()
        .single();
    return GastoInsumo.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteGastoInsumo(String id) async {
    await _client.from('gastos_insumos').delete().eq('id', id);
  }
}

/// Repositorio en memoria útil para probar la app en modo demo local
/// antes de conectar Supabase, así como para pruebas automatizadas.
class InMemoryRoscaRepository implements RoscaRepository {
  InMemoryRoscaRepository({bool seedInitialData = true}) {
    if (seedInitialData) {
      _seed();
    }
  }

  final List<TamanoRosca> _tamanos = [];
  final List<TipoRelleno> _rellenos = [];
  final List<Pedido> _pedidos = [];
  final List<CompraInventario> _compras = [];
  final List<Vendedor> _vendedores = [];
  final List<GastoInsumo> _gastosInsumos = [];
  int _idCounter = 100;
  int _folioCounter = 1;

  @override
  bool get isDemoMode => true;

  String _nextId(String prefix) => '$prefix-${++_idCounter}';

  void _seed() {
    _tamanos.addAll(const [
      TamanoRosca(
        id: 'tam-1',
        nombre: 'Individual',
        descripcion: 'Rosca personal ideal para antojo o regalo',
        porciones: 1,
        cantidadMunecos: 1,
        precioBase: 65,
        precioCompra: 35,
        comisionVenta: 5,
        orden: 1,
      ),
      TamanoRosca(
        id: 'tam-2',
        nombre: 'Chica',
        descripcion: 'Ideal para reuniones pequeñas o parejas',
        porciones: 6,
        cantidadMunecos: 3,
        precioBase: 240,
        precioCompra: 130,
        comisionVenta: 20,
        orden: 2,
      ),
      TamanoRosca(
        id: 'tam-3',
        nombre: 'Mediana',
        descripcion: 'Tamaño clásico familiar',
        porciones: 10,
        cantidadMunecos: 5,
        precioBase: 360,
        precioCompra: 195,
        comisionVenta: 30,
        orden: 3,
      ),
      TamanoRosca(
        id: 'tam-4',
        nombre: 'Grande',
        descripcion: 'Perfecta para fiestas y oficinas',
        porciones: 16,
        cantidadMunecos: 8,
        precioBase: 520,
        precioCompra: 290,
        comisionVenta: 45,
        orden: 4,
      ),
    ]);

    _rellenos.addAll(const [
      TipoRelleno(
        id: 'rel-1',
        nombre: 'Sin relleno (Tradicional)',
        descripcion: 'Receta clásica de naranja y mantequilla con costra de azúcar',
        precioExtra: 0,
      ),
      TipoRelleno(
        id: 'rel-2',
        nombre: 'Nutella',
        descripcion: 'Crema de avellana con cacao',
        precioExtra: 90,
      ),
      TipoRelleno(
        id: 'rel-3',
        nombre: 'Queso crema con zarzamora',
        descripcion: 'Queso crema suave con mermelada artesanal',
        precioExtra: 85,
      ),
      TipoRelleno(
        id: 'rel-4',
        nombre: 'Cajeta con nuez',
        descripcion: 'Cajeta envinada con nuez tostada',
        precioExtra: 80,
      ),
    ]);

    final now = DateTime.now();
    _vendedores.addAll([
      Vendedor(
        id: 'vend-1',
        nombre: 'Ana López',
        telefono: '55 2109 4411',
        notas: 'Zona centro',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      Vendedor(
        id: 'vend-2',
        nombre: 'Diego Morales',
        telefono: '55 7712 8830',
        notas: 'Redes sociales y oficinas',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ]);

    _gastosInsumos.addAll([
      GastoInsumo(
        id: 'gasto-1',
        concepto: 'Nutella cubeta 3 kg',
        categoria: 'Ingredientes',
        monto: 520,
        fechaGasto: now.subtract(const Duration(days: 1)),
        notas: 'Para rellenos',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      GastoInsumo(
        id: 'gasto-2',
        concepto: 'Cajas y etiquetas',
        categoria: 'Empaque',
        monto: 240,
        fechaGasto: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
    _compras.addAll([
      CompraInventario(
        id: 'comp-1',
        tamanoId: 'tam-1',
        tamanoNombre: 'Individual',
        cantidad: 15,
        costoUnitario: 35,
        costoTotal: 525,
        proveedor: CompraInventario.defaultProveedor,
        fechaCompra: now.subtract(const Duration(days: 1)),
        notas: 'Lote inicial',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      CompraInventario(
        id: 'comp-2',
        tamanoId: 'tam-2',
        tamanoNombre: 'Chica',
        cantidad: 10,
        costoUnitario: 130,
        costoTotal: 1300,
        proveedor: CompraInventario.defaultProveedor,
        fechaCompra: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      CompraInventario(
        id: 'comp-3',
        tamanoId: 'tam-3',
        tamanoNombre: 'Mediana',
        cantidad: 8,
        costoUnitario: 195,
        costoTotal: 1560,
        proveedor: CompraInventario.defaultProveedor,
        fechaCompra: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      CompraInventario(
        id: 'comp-4',
        tamanoId: 'tam-4',
        tamanoNombre: 'Grande',
        cantidad: 6,
        costoUnitario: 290,
        costoTotal: 1740,
        proveedor: CompraInventario.defaultProveedor,
        fechaCompra: now.subtract(const Duration(days: 1)),
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    _pedidos.addAll([
      Pedido(
        id: 'ped-1',
        folio: _folioCounter++,
        clienteNombre: 'María González',
        clienteTelefono: '55 4123 8890',
        tipoEntrega: TipoEntrega.recogeTienda,
        fechaEntrega: DateTime(now.year, now.month, now.day, 17, 0),
        estado: EstadoPedido.enPreparacion,
        total: 450,
        anticipo: 200,
        metodoPagoAnticipo: MetodoPago.transferencia,
        pagado: false,
        notas: 'Llevar caja con moño si es posible',
        createdAt: now.subtract(const Duration(hours: 3)),
        items: const [
          PedidoItem(
            id: 'item-1',
            pedidoId: 'ped-1',
            tamanoId: 'tam-3',
            rellenoId: 'rel-2',
            tamanoNombre: 'Mediana',
            rellenoNombre: 'Nutella',
            precioUnitario: 450,
            costoUnitario: 195,
            cantidad: 1,
            subtotal: 450,
            costoTotal: 195,
            notasItem: 'Sin ate verde',
          ),
        ],
      ),
      Pedido(
        id: 'ped-2',
        folio: _folioCounter++,
        clienteNombre: 'Carlos Ramírez',
        clienteTelefono: '55 9821 3344',
        tipoEntrega: TipoEntrega.domicilio,
        direccionEntrega: 'Av. Reforma 412, Depto 3B',
        fechaEntrega: DateTime(now.year, now.month, now.day, 19, 30),
        estado: EstadoPedido.preparada,
        total: 760,
        anticipo: 760,
        metodoPagoAnticipo: MetodoPago.efectivo,
        pagado: true,
        createdAt: now.subtract(const Duration(hours: 5)),
        items: const [
          PedidoItem(
            id: 'item-2',
            pedidoId: 'ped-2',
            tamanoId: 'tam-4',
            rellenoId: 'rel-1',
            tamanoNombre: 'Grande',
            rellenoNombre: 'Sin relleno (Tradicional)',
            precioUnitario: 520,
            costoUnitario: 290,
            cantidad: 1,
            subtotal: 520,
            costoTotal: 290,
          ),
          PedidoItem(
            id: 'item-3',
            pedidoId: 'ped-2',
            tamanoId: 'tam-2',
            rellenoId: 'rel-1',
            tamanoNombre: 'Chica',
            rellenoNombre: 'Sin relleno (Tradicional)',
            precioUnitario: 240,
            costoUnitario: 130,
            cantidad: 1,
            subtotal: 240,
            costoTotal: 130,
            notasItem: '2 muñecos extra',
          ),
        ],
      ),
    ]);
  }

  @override
  Future<List<TamanoRosca>> fetchTamanos({bool onlyActive = false}) async {
    final list = onlyActive
        ? _tamanos.where((t) => t.activo).toList()
        : List<TamanoRosca>.from(_tamanos);
    list.sort((a, b) {
      final orderCmp = a.orden.compareTo(b.orden);
      return orderCmp != 0 ? orderCmp : a.precioBase.compareTo(b.precioBase);
    });
    return list;
  }

  @override
  Future<TamanoRosca> createTamano(TamanoRosca tamano) async {
    final created = tamano.copyWith(
      id: _nextId('tam'),
      createdAt: DateTime.now(),
    );
    _tamanos.add(created);
    return created;
  }

  @override
  Future<TamanoRosca> updateTamano(TamanoRosca tamano) async {
    final idx = _tamanos.indexWhere((t) => t.id == tamano.id);
    if (idx != -1) {
      _tamanos[idx] = tamano;
    }
    return tamano;
  }

  @override
  Future<void> deleteTamano(String id) async {
    _tamanos.removeWhere((t) => t.id == id);
  }

  @override
  Future<List<TipoRelleno>> fetchRellenos({bool onlyActive = false}) async {
    final list = onlyActive
        ? _rellenos.where((r) => r.activo).toList()
        : List<TipoRelleno>.from(_rellenos);
    list.sort((a, b) {
      final priceCmp = a.precioExtra.compareTo(b.precioExtra);
      return priceCmp != 0 ? priceCmp : a.nombre.compareTo(b.nombre);
    });
    return list;
  }

  @override
  Future<TipoRelleno> createRelleno(TipoRelleno relleno) async {
    final created = relleno.copyWith(
      id: _nextId('rel'),
      createdAt: DateTime.now(),
    );
    _rellenos.add(created);
    return created;
  }

  @override
  Future<TipoRelleno> updateRelleno(TipoRelleno relleno) async {
    final idx = _rellenos.indexWhere((r) => r.id == relleno.id);
    if (idx != -1) {
      _rellenos[idx] = relleno;
    }
    return relleno;
  }

  @override
  Future<void> deleteRelleno(String id) async {
    _rellenos.removeWhere((r) => r.id == id);
  }

  @override
  Future<List<Pedido>> fetchPedidos({EstadoPedido? estado}) async {
    final list = estado == null
        ? List<Pedido>.from(_pedidos)
        : _pedidos.where((p) => p.estado == estado).toList();
    list.sort((a, b) => a.fechaEntrega.compareTo(b.fechaEntrega));
    return list;
  }

  @override
  Future<Pedido> createPedido(NuevoPedidoInput input) async {
    final pedidoId = _nextId('ped');
    final total = input.total;
    final anticipo = input.pagado ? total : input.anticipo;
    final pedido = Pedido(
      id: pedidoId,
      folio: _folioCounter++,
      clienteNombre: input.clienteNombre.trim(),
      clienteTelefono: input.clienteTelefono?.trim().isEmpty == true
          ? null
          : input.clienteTelefono?.trim(),
      tipoEntrega: input.tipoEntrega,
      direccionEntrega: input.tipoEntrega == TipoEntrega.domicilio &&
              input.direccionEntrega?.trim().isNotEmpty == true
          ? input.direccionEntrega!.trim()
          : null,
      ubicacionUrl: input.tipoEntrega == TipoEntrega.domicilio &&
              input.ubicacionUrl?.trim().isNotEmpty == true
          ? input.ubicacionUrl!.trim()
          : null,
      fotoReferenciaUrl: input.fotoReferenciaUrl?.trim().isEmpty == true
          ? null
          : input.fotoReferenciaUrl?.trim(),
      fechaEntrega: input.fechaEntrega,
      estado: EstadoPedido.enEspera,
      total: total,
      costoEnvio: input.costoEnvioEfectivo,
      anticipo: anticipo,
      metodoPagoAnticipo: anticipo > 0 ? input.metodoPagoAnticipo : null,
      pagado: input.pagado || anticipo >= total,
      vendedorId: input.vendedorId,
      vendedorNombre: input.vendedorNombre?.trim().isEmpty == true
          ? null
          : input.vendedorNombre?.trim(),
      comisionTotal: input.comisionTotal,
      notas: input.notas?.trim().isEmpty == true ? null : input.notas?.trim(),
      createdAt: DateTime.now(),
      items: input.items
          .map(
            (item) => item.copyWith(
              id: _nextId('item'),
              pedidoId: pedidoId,
            ),
          )
          .toList(),
    );
    _pedidos.add(pedido);
    return pedido;
  }

  @override
  Future<Pedido> updateEstadoPedido(
    String pedidoId,
    EstadoPedido nuevoEstado,
  ) async {
    final idx = _pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) {
      throw StateError('Pedido no encontrado');
    }
    final updated = _pedidos[idx].copyWith(estado: nuevoEstado);
    _pedidos[idx] = updated;
    return updated;
  }

  @override
  Future<Pedido> marcarPedidoEnRuta({
    required String pedidoId,
    required Vendedor repartidor,
    required double costoEnvio,
    required double nuevoTotal,
    required bool pagado,
  }) async {
    final idx = _pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) {
      throw StateError('Pedido no encontrado');
    }
    final updated = _pedidos[idx].copyWith(
      estado: EstadoPedido.enRuta,
      repartidorId: repartidor.id,
      repartidorNombre: repartidor.nombre,
      costoEnvio: costoEnvio,
      total: nuevoTotal,
      pagado: pagado,
    );
    _pedidos[idx] = updated;
    return updated;
  }

  @override
  Future<Pedido> marcarPedidoEntregado({
    required String pedidoId,
    required double montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
  }) async {
    final idx = _pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) {
      throw StateError('Pedido no encontrado');
    }
    final current = _pedidos[idx];
    final updated = current.copyWith(
      estado: EstadoPedido.entregada,
      montoPagoEntrega: montoPagoEntrega,
      metodoPagoEntrega: metodoPagoEntrega,
      pagado: pagado,
      metodoPagoAnticipo: metodoPagoAnticipo ?? current.metodoPagoAnticipo,
    );
    _pedidos[idx] = updated;
    return updated;
  }

  @override
  Future<Pedido> updatePagoPedido({
    required String pedidoId,
    required double anticipo,
    required bool pagado,
    MetodoPago? metodoPagoAnticipo,
    double? montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
  }) async {
    final idx = _pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) {
      throw StateError('Pedido no encontrado');
    }
    final current = _pedidos[idx];
    final updated = current.copyWith(
      anticipo: anticipo,
      pagado: pagado,
      metodoPagoAnticipo:
          anticipo > 0 ? (metodoPagoAnticipo ?? current.metodoPagoAnticipo) : null,
      montoPagoEntrega: montoPagoEntrega ?? current.montoPagoEntrega,
      metodoPagoEntrega: metodoPagoEntrega ?? current.metodoPagoEntrega,
    );
    _pedidos[idx] = updated;
    return updated;
  }

  @override
  Future<String> uploadFotoReferencia({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final lower = fileName.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  @override
  Future<Pedido> updateFotoPedido({
    required String pedidoId,
    required String? fotoReferenciaUrl,
  }) async {
    final idx = _pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) {
      throw StateError('Pedido no encontrado');
    }
    final current = _pedidos[idx];
    final updated = Pedido(
      id: current.id,
      folio: current.folio,
      clienteNombre: current.clienteNombre,
      clienteTelefono: current.clienteTelefono,
      tipoEntrega: current.tipoEntrega,
      direccionEntrega: current.direccionEntrega,
      ubicacionUrl: current.ubicacionUrl,
      fotoReferenciaUrl: fotoReferenciaUrl,
      fechaEntrega: current.fechaEntrega,
      estado: current.estado,
      total: current.total,
      costoEnvio: current.costoEnvio,
      anticipo: current.anticipo,
      metodoPagoAnticipo: current.metodoPagoAnticipo,
      montoPagoEntrega: current.montoPagoEntrega,
      metodoPagoEntrega: current.metodoPagoEntrega,
      pagado: current.pagado,
      vendedorId: current.vendedorId,
      vendedorNombre: current.vendedorNombre,
      comisionTotal: current.comisionTotal,
      repartidorId: current.repartidorId,
      repartidorNombre: current.repartidorNombre,
      notas: current.notas,
      createdAt: current.createdAt,
      items: current.items,
    );
    _pedidos[idx] = updated;
    return updated;
  }

  @override
  Future<void> deletePedido(String pedidoId) async {
    _pedidos.removeWhere((p) => p.id == pedidoId);
  }

  @override
  Future<List<CompraInventario>> fetchCompras() async {
    final list = List<CompraInventario>.from(_compras);
    list.sort((a, b) => b.fechaCompra.compareTo(a.fechaCompra));
    return list;
  }

  @override
  Future<CompraInventario> createCompra(CompraInventario compra) async {
    final created = compra.copyWith(
      id: _nextId('comp'),
      createdAt: DateTime.now(),
    );
    _compras.add(created);
    return created;
  }

  @override
  Future<CompraInventario> updateCompra(CompraInventario compra) async {
    final idx = _compras.indexWhere((c) => c.id == compra.id);
    if (idx != -1) {
      _compras[idx] = compra;
    }
    return compra;
  }

  @override
  Future<void> deleteCompra(String id) async {
    _compras.removeWhere((c) => c.id == id);
  }

  @override
  Future<ResumenFinanciero> fetchResumenInventario() async {
    final results = await Future.wait([
      fetchTamanos(),
      fetchCompras(),
      fetchPedidos(),
      fetchGastosInsumos(),
      fetchVendedores(),
    ]);
    return ResumenFinanciero.calcular(
      tamanos: results[0] as List<TamanoRosca>,
      compras: results[1] as List<CompraInventario>,
      pedidos: results[2] as List<Pedido>,
      gastosInsumos: results[3] as List<GastoInsumo>,
      vendedores: results[4] as List<Vendedor>,
    );
  }

  @override
  Future<List<Vendedor>> fetchVendedores({bool onlyActive = false}) async {
    final list = onlyActive
        ? _vendedores.where((v) => v.activo).toList()
        : List<Vendedor>.from(_vendedores);
    list.sort(
      (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    );
    return list;
  }

  @override
  Future<Vendedor> createVendedor(Vendedor vendedor) async {
    final created = vendedor.copyWith(
      id: _nextId('vend'),
      createdAt: DateTime.now(),
    );
    _vendedores.add(created);
    return created;
  }

  @override
  Future<Vendedor> updateVendedor(Vendedor vendedor) async {
    final idx = _vendedores.indexWhere((v) => v.id == vendedor.id);
    if (idx != -1) {
      _vendedores[idx] = vendedor;
    }
    return vendedor;
  }

  @override
  Future<void> deleteVendedor(String id) async {
    _vendedores.removeWhere((v) => v.id == id);
  }

  @override
  Future<List<GastoInsumo>> fetchGastosInsumos() async {
    final list = List<GastoInsumo>.from(_gastosInsumos);
    list.sort((a, b) => b.fechaGasto.compareTo(a.fechaGasto));
    return list;
  }

  @override
  Future<GastoInsumo> createGastoInsumo(GastoInsumo gasto) async {
    final created = gasto.copyWith(
      id: _nextId('gasto'),
      createdAt: DateTime.now(),
    );
    _gastosInsumos.add(created);
    return created;
  }

  @override
  Future<GastoInsumo> updateGastoInsumo(GastoInsumo gasto) async {
    final idx = _gastosInsumos.indexWhere((g) => g.id == gasto.id);
    if (idx != -1) {
      _gastosInsumos[idx] = gasto;
    }
    return gasto;
  }

  @override
  Future<void> deleteGastoInsumo(String id) async {
    _gastosInsumos.removeWhere((g) => g.id == id);
  }
}
