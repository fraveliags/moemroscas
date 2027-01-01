import 'gasto_insumo.dart';
import 'pedido.dart';
import 'tamano_rosca.dart';
import 'vendedor.dart';

class CompraInventario {
  static const String defaultProveedor = 'Panaderia Yolis';

  const CompraInventario({
    required this.id,
    this.tamanoId,
    required this.tamanoNombre,
    required this.cantidad,
    required this.costoUnitario,
    required this.costoTotal,
    this.proveedor = defaultProveedor,
    required this.fechaCompra,
    this.notas,
    this.createdAt,
  });

  final String id;
  final String? tamanoId;
  final String tamanoNombre;
  final int cantidad;
  final double costoUnitario;
  final double costoTotal;
  final String? proveedor;
  final DateTime fechaCompra;
  final String? notas;
  final DateTime? createdAt;

  factory CompraInventario.fromJson(Map<String, dynamic> json) {
    final cantidad = (json['cantidad'] as num?)?.toInt() ?? 0;
    final costoUnitario = (json['costo_unitario'] as num?)?.toDouble() ?? 0;
    final costoTotal = (json['costo_total'] as num?)?.toDouble() ??
        (cantidad * costoUnitario);

    return CompraInventario(
      id: json['id'] as String,
      tamanoId: json['tamano_id'] as String?,
      tamanoNombre: json['tamano_nombre'] as String? ?? 'Rosca',
      cantidad: cantidad,
      costoUnitario: costoUnitario,
      costoTotal: costoTotal,
      proveedor: (json['proveedor'] as String?)?.trim().isNotEmpty == true
          ? (json['proveedor'] as String).trim()
          : defaultProveedor,
      fechaCompra: json['fecha_compra'] != null
          ? DateTime.parse(json['fecha_compra'].toString()).toLocal()
          : DateTime.now(),
      notas: json['notas'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'tamano_id': tamanoId,
      'tamano_nombre': tamanoNombre.trim(),
      'cantidad': cantidad,
      'costo_unitario': costoUnitario,
      'costo_total': cantidad * costoUnitario,
      'proveedor': proveedor?.trim().isEmpty != false
          ? defaultProveedor
          : proveedor!.trim(),
      'fecha_compra': fechaCompra.toUtc().toIso8601String(),
      'notas': notas?.trim().isEmpty == true ? null : notas?.trim(),
    };
  }

  CompraInventario copyWith({
    String? id,
    String? tamanoId,
    String? tamanoNombre,
    int? cantidad,
    double? costoUnitario,
    double? costoTotal,
    String? proveedor,
    DateTime? fechaCompra,
    String? notas,
    DateTime? createdAt,
  }) {
    final nextCantidad = cantidad ?? this.cantidad;
    final nextCostoUnitario = costoUnitario ?? this.costoUnitario;
    return CompraInventario(
      id: id ?? this.id,
      tamanoId: tamanoId ?? this.tamanoId,
      tamanoNombre: tamanoNombre ?? this.tamanoNombre,
      cantidad: nextCantidad,
      costoUnitario: nextCostoUnitario,
      costoTotal: costoTotal ?? (nextCantidad * nextCostoUnitario),
      proveedor: proveedor ?? this.proveedor,
      fechaCompra: fechaCompra ?? this.fechaCompra,
      notas: notas ?? this.notas,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class ResumenInventarioTamano {
  const ResumenInventarioTamano({
    required this.tamano,
    required this.compradas,
    required this.vendidas,
    required this.inversionCompras,
    required this.ultimoCostoCompra,
    required this.ingresosVentas,
    required this.costoVendido,
    this.comisionesVendidas = 0,
  });

  final TamanoRosca tamano;
  final int compradas;
  final int vendidas;
  final double inversionCompras;
  final double ultimoCostoCompra;
  final double ingresosVentas;
  final double costoVendido;
  final double comisionesVendidas;

  int get disponibles => compradas - vendidas;
  int get disponiblesNoNegativos => disponibles < 0 ? 0 : disponibles;
  int get backorder => disponibles < 0 ? -disponibles : 0;
  bool get enBackorder => backorder > 0;
  bool get tieneStock => disponibles > 0;
  bool get stockBajo => disponibles > 0 && disponibles <= 3;

  double get costoPromedioCompra => compradas > 0 && inversionCompras > 0
      ? inversionCompras / compradas
      : tamano.precioCompra;

  double get inversionEstimadaBackorder => backorder * costoPromedioCompra;

  double get gananciaVentas =>
      ingresosVentas - costoVendido - comisionesVendidas;

  double get margenUnitarioEstimado =>
      tamano.precioBase - costoPromedioCompra;

  double get valorStockRestante =>
      disponibles > 0 ? disponibles * costoPromedioCompra : 0;

  double get margenPorcentaje =>
      ingresosVentas > 0 ? (gananciaVentas / ingresosVentas) * 100 : 0;
}

class ResumenBackorderRelleno {
  const ResumenBackorderRelleno({
    required this.tamanoId,
    required this.tamanoNombre,
    required this.rellenoNombre,
    required this.cantidadVendida,
    required this.pedidosCount,
  });

  final String tamanoId;
  final String tamanoNombre;
  final String rellenoNombre;
  final int cantidadVendida;
  final int pedidosCount;
}

class ResumenFinanciero {
  const ResumenFinanciero({
    required this.porTamano,
    this.porVendedor = const [],
    required this.compras,
    required this.pedidos,
    this.gastosInsumos = const [],
    required this.ventasTotales,
    required this.costoRoscasVendidas,
    required this.comisionesVentas,
    required this.comisionesEnvios,
    this.totalGastosInsumos = 0,
    required this.inversionTotalCompras,
    required this.totalCobrado,
    this.cobradoEfectivo = 0,
    this.cobradoTransferencia = 0,
    required this.saldoPorCobrar,
  });

  final List<ResumenInventarioTamano> porTamano;
  final List<ResumenVendedor> porVendedor;
  final List<CompraInventario> compras;
  final List<Pedido> pedidos;
  final List<GastoInsumo> gastosInsumos;
  final double ventasTotales;
  final double costoRoscasVendidas;
  final double comisionesVentas;
  final double comisionesEnvios;
  final double totalGastosInsumos;
  final double inversionTotalCompras;
  final double totalCobrado;
  final double cobradoEfectivo;
  final double cobradoTransferencia;
  final double saldoPorCobrar;

  double get comisionesTotales => comisionesVentas + comisionesEnvios;

  double get inversionTotalGeneral =>
      inversionTotalCompras + totalGastosInsumos;

  int get totalRoscasCompradas =>
      compras.fold<int>(0, (sum, c) => sum + c.cantidad);

  int get totalRoscasVendidas =>
      pedidos.fold<int>(0, (sum, p) => sum + p.totalRoscas);

  int get totalRoscasDisponibles =>
      porTamano.fold<int>(0, (sum, r) => sum + r.disponiblesNoNegativos);

  int get totalRoscasBackorder =>
      porTamano.fold<int>(0, (sum, r) => sum + r.backorder);

  bool get tieneBackorder => totalRoscasBackorder > 0;

  List<ResumenInventarioTamano> get tamanosEnBackorder =>
      porTamano.where((r) => r.enBackorder).toList();

  double get inversionEstimadaBackorder =>
      porTamano.fold<double>(0, (sum, r) => sum + r.inversionEstimadaBackorder);

  int backorderParaTamano(String tamanoId) =>
      resumenParaTamano(tamanoId)?.backorder ?? 0;

  /// Desglose por tamaño y relleno de las roscas vendidas en tamaños que
  /// actualmente presentan backorder (para planeación de compra y producción).
  List<ResumenBackorderRelleno> get desgloseBackorderPorRelleno {
    final backorderIds = {
      for (final r in tamanosEnBackorder) r.tamano.id,
    };
    if (backorderIds.isEmpty) return const [];

    final qtyMap = <String, int>{};
    final pedidosSetMap = <String, Set<String>>{};
    final metaMap = <String, ({String tamanoId, String tamanoNombre, String rellenoNombre})>{};

    for (final pedido in pedidos) {
      for (final item in pedido.items) {
        final tId = item.tamanoId;
        if (tId == null || !backorderIds.contains(tId)) continue;
        final relleno = item.rellenoNombre.trim().isEmpty
            ? 'Sin relleno (Tradicional)'
            : item.rellenoNombre.trim();
        final key = '$tId||${relleno.toLowerCase()}';
        qtyMap[key] = (qtyMap[key] ?? 0) + item.cantidad;
        pedidosSetMap.putIfAbsent(key, () => <String>{}).add(pedido.id);
        metaMap.putIfAbsent(
          key,
          () => (
            tamanoId: tId,
            tamanoNombre: item.tamanoNombre,
            rellenoNombre: relleno,
          ),
        );
      }
    }

    final list = metaMap.entries.map((entry) {
      final key = entry.key;
      final meta = entry.value;
      return ResumenBackorderRelleno(
        tamanoId: meta.tamanoId,
        tamanoNombre: meta.tamanoNombre,
        rellenoNombre: meta.rellenoNombre,
        cantidadVendida: qtyMap[key] ?? 0,
        pedidosCount: pedidosSetMap[key]?.length ?? 0,
      );
    }).toList();

    list.sort((a, b) {
      final cmpTam = a.tamanoNombre.compareTo(b.tamanoNombre);
      if (cmpTam != 0) return cmpTam;
      return b.cantidadVendida.compareTo(a.cantidadVendida);
    });
    return list;
  }

  /// Margen sobre ventas antes de descontar gastos en insumos.
  double get gananciaAntesDeInsumos =>
      ventasTotales - costoRoscasVendidas - comisionesTotales;

  /// Ganancia real de la venta (Ventas - Costo roscas vendidas - Comisiones - Insumos).
  double get gananciaPorVentas =>
      ventasTotales -
      costoRoscasVendidas -
      comisionesTotales -
      totalGastosInsumos;

  /// Balance neto frente a toda la inversión en roscas, insumos y comisiones.
  double get gananciaNetaVsInversion =>
      ventasTotales -
      inversionTotalCompras -
      totalGastosInsumos -
      comisionesTotales;

  /// Flujo real de efectivo (Dinero cobrado - Compras - Insumos - Comisiones).
  double get flujoCajaReal =>
      totalCobrado -
      inversionTotalCompras -
      totalGastosInsumos -
      comisionesTotales;

  /// Valor del inventario que aún queda disponible al costo promedio de compra.
  double get valorInventarioActual =>
      porTamano.fold<double>(0, (sum, r) => sum + r.valorStockRestante);

  double get margenPromedioPorcentaje =>
      ventasTotales > 0 ? (gananciaPorVentas / ventasTotales) * 100 : 0;

  ResumenInventarioTamano? resumenParaTamano(String tamanoId) {
    for (final item in porTamano) {
      if (item.tamano.id == tamanoId) return item;
    }
    return null;
  }

  int disponiblesParaTamano(String tamanoId) =>
      resumenParaTamano(tamanoId)?.disponibles ?? 0;

  double costoPromedioParaTamano(String tamanoId) =>
      resumenParaTamano(tamanoId)?.costoPromedioCompra ?? 0;

  static ResumenFinanciero calcular({
    required List<TamanoRosca> tamanos,
    required List<CompraInventario> compras,
    required List<Pedido> pedidos,
    List<GastoInsumo> gastosInsumos = const [],
    List<Vendedor> vendedores = const [],
  }) {
    // 1. Acumular compras por tamaño (por ID y como respaldo por nombre)
    final comprasQtyById = <String, int>{};
    final comprasCostById = <String, double>{};
    final ultimoCostoById = <String, double>{};
    final ultimaFechaById = <String, DateTime>{};

    final comprasQtyByName = <String, int>{};
    final comprasCostByName = <String, double>{};

    double inversionTotal = 0;

    for (final c in compras) {
      inversionTotal += c.costoTotal;
      final id = c.tamanoId;
      if (id != null && id.isNotEmpty) {
        comprasQtyById[id] = (comprasQtyById[id] ?? 0) + c.cantidad;
        comprasCostById[id] = (comprasCostById[id] ?? 0) + c.costoTotal;
        final prevDate = ultimaFechaById[id];
        if (prevDate == null || c.fechaCompra.isAfter(prevDate)) {
          ultimaFechaById[id] = c.fechaCompra;
          ultimoCostoById[id] = c.costoUnitario;
        }
      }
      final nameKey = c.tamanoNombre.trim().toLowerCase();
      comprasQtyByName[nameKey] = (comprasQtyByName[nameKey] ?? 0) + c.cantidad;
      comprasCostByName[nameKey] =
          (comprasCostByName[nameKey] ?? 0) + c.costoTotal;
    }

    final tamanoCostoById = {
      for (final t in tamanos) t.id: t.precioCompra,
    };
    final tamanoCostoByName = {
      for (final t in tamanos) t.nombre.trim().toLowerCase(): t.precioCompra,
    };

    double avgCostFor(String? tamanoId, String tamanoNombre) {
      if (tamanoId != null && (comprasQtyById[tamanoId] ?? 0) > 0) {
        final avg = (comprasCostById[tamanoId] ?? 0) / comprasQtyById[tamanoId]!;
        if (avg > 0) return avg;
      }
      final nameKey = tamanoNombre.trim().toLowerCase();
      if ((comprasQtyByName[nameKey] ?? 0) > 0) {
        final avg = (comprasCostByName[nameKey] ?? 0) / comprasQtyByName[nameKey]!;
        if (avg > 0) return avg;
      }
      if (tamanoId != null && (tamanoCostoById[tamanoId] ?? 0) > 0) {
        return tamanoCostoById[tamanoId]!;
      }
      return tamanoCostoByName[nameKey] ?? 0;
    }

    // 2. Acumular ventas, costo de lo vendido y comisiones por tamaño
    final vendidasById = <String, int>{};
    final ingresosById = <String, double>{};
    final costoVendidoById = <String, double>{};
    final comisionesById = <String, double>{};

    double ventasTotales = 0;
    double costoTotalVendido = 0;
    double comisionesVentas = 0;
    double comisionesEnvios = 0;
    double totalCobrado = 0;
    double cobradoEfectivo = 0;
    double cobradoTransferencia = 0;
    double saldoPorCobrar = 0;

    for (final pedido in pedidos) {
      ventasTotales += pedido.total;
      comisionesVentas += pedido.comisionTotal;
      comisionesEnvios += pedido.comisionEnvio;
      totalCobrado += pedido.totalCobrado;
      cobradoEfectivo += pedido.cobradoEfectivo;
      cobradoTransferencia += pedido.cobradoTransferencia;
      saldoPorCobrar += pedido.saldoPendiente;

      for (final item in pedido.items) {
        final effectiveCost = item.costoTotal > 0
            ? item.costoTotal
            : (item.costoUnitario > 0
                ? item.costoUnitario * item.cantidad
                : avgCostFor(item.tamanoId, item.tamanoNombre) * item.cantidad);
        costoTotalVendido += effectiveCost;

        final id = item.tamanoId;
        if (id != null && id.isNotEmpty) {
          vendidasById[id] = (vendidasById[id] ?? 0) + item.cantidad;
          ingresosById[id] = (ingresosById[id] ?? 0) + item.subtotal;
          costoVendidoById[id] = (costoVendidoById[id] ?? 0) + effectiveCost;
          comisionesById[id] = (comisionesById[id] ?? 0) + item.comisionTotal;
        }
      }
    }

    final porTamano = tamanos.map((t) {
      final compradas = comprasQtyById[t.id] ?? 0;
      final inversion = comprasCostById[t.id] ?? 0;
      return ResumenInventarioTamano(
        tamano: t,
        compradas: compradas,
        vendidas: vendidasById[t.id] ?? 0,
        inversionCompras: inversion,
        ultimoCostoCompra: t.precioCompra > 0
            ? t.precioCompra
            : (ultimoCostoById[t.id] ??
                (compradas > 0 ? inversion / compradas : 0)),
        ingresosVentas: ingresosById[t.id] ?? 0,
        costoVendido: costoVendidoById[t.id] ?? 0,
        comisionesVendidas: comisionesById[t.id] ?? 0,
      );
    }).toList();

    final totalInsumos =
        gastosInsumos.fold<double>(0, (sum, g) => sum + g.monto);

    // 3. Desglose de comisiones y envíos por vendedor (incluye respaldo por nombre si el vendedor fue eliminado)
    final allVendedores = List<Vendedor>.from(vendedores);
    void ensureSellerListed(String? id, String? nombre) {
      final cleanName = nombre?.trim() ?? '';
      if ((id == null || id.isEmpty) && cleanName.isEmpty) return;
      final exists = allVendedores.any((v) {
        if (id != null && id.isNotEmpty && v.id == id) return true;
        if (cleanName.isNotEmpty &&
            v.nombre.trim().toLowerCase() == cleanName.toLowerCase()) {
          return true;
        }
        return false;
      });
      if (!exists) {
        allVendedores.add(
          Vendedor(
            id: (id != null && id.isNotEmpty)
                ? id
                : 'ext_${cleanName.toLowerCase()}',
            nombre: cleanName.isNotEmpty ? cleanName : 'Vendedor sin nombre',
            activo: false,
          ),
        );
      }
    }

    for (final pedido in pedidos) {
      if (pedido.comisionTotal > 0 ||
          pedido.vendedorId != null ||
          (pedido.vendedorNombre?.trim().isNotEmpty == true)) {
        ensureSellerListed(pedido.vendedorId, pedido.vendedorNombre);
      }
      if (pedido.comisionEnvio > 0 ||
          pedido.repartidorId != null ||
          (pedido.repartidorNombre?.trim().isNotEmpty == true)) {
        ensureSellerListed(pedido.repartidorId, pedido.repartidorNombre);
      }
    }

    final porVendedor = ResumenVendedor.calcular(
      vendedores: allVendedores,
      pedidos: pedidos,
    )
        .where(
          (r) =>
              r.totalComision > 0 || r.totalPedidos > 0 || r.totalEnvios > 0,
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.totalComision.compareTo(a.totalComision);
        if (cmp != 0) return cmp;
        return a.vendedor.nombre
            .toLowerCase()
            .compareTo(b.vendedor.nombre.toLowerCase());
      });

    return ResumenFinanciero(
      porTamano: porTamano,
      porVendedor: porVendedor,
      compras: compras,
      pedidos: pedidos,
      gastosInsumos: gastosInsumos,
      ventasTotales: ventasTotales,
      costoRoscasVendidas: costoTotalVendido,
      comisionesVentas: comisionesVentas,
      comisionesEnvios: comisionesEnvios,
      totalGastosInsumos: totalInsumos,
      inversionTotalCompras: inversionTotal,
      totalCobrado: totalCobrado,
      cobradoEfectivo: cobradoEfectivo,
      cobradoTransferencia: cobradoTransferencia,
      saldoPorCobrar: saldoPorCobrar,
    );
  }
}
