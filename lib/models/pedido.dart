import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum EstadoPedido {
  enEspera('en_espera', 'En espera'),
  enPreparacion('en_preparacion', 'En preparación'),
  preparada('preparada', 'Preparada'),
  enRuta('en_ruta', 'En ruta'),
  entregada('entregada', 'Entregada');

  const EstadoPedido(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static EstadoPedido fromDb(String? value) {
    return EstadoPedido.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => EstadoPedido.enEspera,
    );
  }

  static List<EstadoPedido> estadosPara(TipoEntrega tipoEntrega) {
    if (tipoEntrega == TipoEntrega.domicilio) {
      return const [
        EstadoPedido.enEspera,
        EstadoPedido.enPreparacion,
        EstadoPedido.preparada,
        EstadoPedido.enRuta,
        EstadoPedido.entregada,
      ];
    }
    return const [
      EstadoPedido.enEspera,
      EstadoPedido.enPreparacion,
      EstadoPedido.preparada,
      EstadoPedido.entregada,
    ];
  }

  EstadoPedido? siguientePara(TipoEntrega tipoEntrega) {
    switch (this) {
      case EstadoPedido.enEspera:
        return EstadoPedido.enPreparacion;
      case EstadoPedido.enPreparacion:
        return EstadoPedido.preparada;
      case EstadoPedido.preparada:
        return tipoEntrega == TipoEntrega.domicilio
            ? EstadoPedido.enRuta
            : EstadoPedido.entregada;
      case EstadoPedido.enRuta:
        return EstadoPedido.entregada;
      case EstadoPedido.entregada:
        return null;
    }
  }

  String? accionSiguienteLabelPara(TipoEntrega tipoEntrega) {
    switch (this) {
      case EstadoPedido.enEspera:
        return 'Pasar a preparación';
      case EstadoPedido.enPreparacion:
        return 'Marcar preparada';
      case EstadoPedido.preparada:
        return tipoEntrega == TipoEntrega.domicilio
            ? 'Salir a ruta'
            : 'Marcar entregada';
      case EstadoPedido.enRuta:
        return 'Marcar entregada';
      case EstadoPedido.entregada:
        return null;
    }
  }

  EstadoPedido? get siguiente => siguientePara(TipoEntrega.recogeTienda);

  String? get accionSiguienteLabel =>
      accionSiguienteLabelPara(TipoEntrega.recogeTienda);

  Color get backgroundColor {
    switch (this) {
      case EstadoPedido.enEspera:
        return AppTheme.statusWaitingBg;
      case EstadoPedido.enPreparacion:
        return AppTheme.statusPreparingBg;
      case EstadoPedido.preparada:
        return AppTheme.statusReadyBg;
      case EstadoPedido.enRuta:
        return AppTheme.statusOnRouteBg;
      case EstadoPedido.entregada:
        return AppTheme.statusDeliveredBg;
    }
  }

  Color get foregroundColor {
    switch (this) {
      case EstadoPedido.enEspera:
        return AppTheme.statusWaitingFg;
      case EstadoPedido.enPreparacion:
        return AppTheme.statusPreparingFg;
      case EstadoPedido.preparada:
        return AppTheme.statusReadyFg;
      case EstadoPedido.enRuta:
        return AppTheme.statusOnRouteFg;
      case EstadoPedido.entregada:
        return AppTheme.statusDeliveredFg;
    }
  }

  IconData get icon {
    switch (this) {
      case EstadoPedido.enEspera:
        return Icons.hourglass_top_rounded;
      case EstadoPedido.enPreparacion:
        return Icons.bakery_dining_outlined;
      case EstadoPedido.preparada:
        return Icons.inventory_2_outlined;
      case EstadoPedido.enRuta:
        return Icons.delivery_dining_outlined;
      case EstadoPedido.entregada:
        return Icons.check_circle_outline;
    }
  }
}

enum TipoEntrega {
  recogeTienda('recoge_tienda', 'Recoge en tienda'),
  domicilio('domicilio', 'Envío a domicilio');

  const TipoEntrega(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static TipoEntrega fromDb(String? value) {
    return TipoEntrega.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TipoEntrega.recogeTienda,
    );
  }
}

enum MetodoPago {
  efectivo('efectivo', 'Efectivo'),
  transferencia('transferencia', 'Transferencia bancaria');

  const MetodoPago(this.dbValue, this.label);

  final String dbValue;
  final String label;

  String get shortLabel =>
      this == MetodoPago.efectivo ? 'Efectivo' : 'Transferencia';

  IconData get icon => this == MetodoPago.efectivo
      ? Icons.payments_outlined
      : Icons.account_balance_outlined;

  static MetodoPago? fromDb(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    for (final m in MetodoPago.values) {
      if (m.dbValue == value) return m;
    }
    return null;
  }
}

class PedidoItem {
  const PedidoItem({
    this.id,
    this.pedidoId,
    this.tamanoId,
    this.rellenoId,
    required this.tamanoNombre,
    required this.rellenoNombre,
    required this.precioUnitario,
    this.costoUnitario = 0,
    this.comisionUnitaria = 0,
    required this.cantidad,
    required this.subtotal,
    double? costoTotal,
    double? comisionTotal,
    this.notasItem,
  })  : costoTotal = costoTotal ?? (costoUnitario * cantidad),
        comisionTotal = comisionTotal ?? (comisionUnitaria * cantidad);

  final String? id;
  final String? pedidoId;
  final String? tamanoId;
  final String? rellenoId;
  final String tamanoNombre;
  final String rellenoNombre;
  final double precioUnitario;
  final double costoUnitario;
  final double comisionUnitaria;
  final int cantidad;
  final double subtotal;
  final double costoTotal;
  final double comisionTotal;
  final String? notasItem;

  static const String combinadaPrefix = 'Combinada: ';

  static String buildCombinadaLabel(String relleno1, String relleno2) {
    return '$combinadaPrefix${relleno1.trim()} + ${relleno2.trim()}';
  }

  static List<String> parseRellenos(String rellenoNombre) {
    final trimmed = rellenoNombre.trim();
    if (!trimmed.toLowerCase().startsWith('combinada:')) {
      return [trimmed];
    }
    final body = trimmed.substring('combinada:'.length).trim();
    final parts = body
        .split(RegExp(r'\s*\+\s*'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.length >= 2 ? parts : [trimmed];
  }

  bool get esCombinada => parseRellenos(rellenoNombre).length >= 2;

  List<String> get rellenosSeparados => parseRellenos(rellenoNombre);

  double get gananciaEstimada => subtotal - costoTotal - comisionTotal;

  factory PedidoItem.fromJson(Map<String, dynamic> json) {
    final cantidad = (json['cantidad'] as num?)?.toInt() ?? 1;
    final costoUnitario = (json['costo_unitario'] as num?)?.toDouble() ?? 0;
    final costoTotal = (json['costo_total'] as num?)?.toDouble() ??
        (costoUnitario * cantidad);
    final comisionUnitaria =
        (json['comision_unitaria'] as num?)?.toDouble() ?? 0;
    final comisionTotal = (json['comision_total'] as num?)?.toDouble() ??
        (comisionUnitaria * cantidad);
    return PedidoItem(
      id: json['id'] as String?,
      pedidoId: json['pedido_id'] as String?,
      tamanoId: json['tamano_id'] as String?,
      rellenoId: json['relleno_id'] as String?,
      tamanoNombre: json['tamano_nombre'] as String? ?? 'Rosca',
      rellenoNombre:
          json['relleno_nombre'] as String? ?? 'Sin relleno (Tradicional)',
      precioUnitario: (json['precio_unitario'] as num?)?.toDouble() ?? 0,
      costoUnitario: costoUnitario,
      comisionUnitaria: comisionUnitaria,
      cantidad: cantidad,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0,
      costoTotal: costoTotal,
      comisionTotal: comisionTotal,
      notasItem: json['notas_item'] as String?,
    );
  }

  Map<String, dynamic> toInsertJson(String pedidoId) {
    return {
      'pedido_id': pedidoId,
      'tamano_id': tamanoId,
      'relleno_id': rellenoId,
      'tamano_nombre': tamanoNombre,
      'relleno_nombre': rellenoNombre,
      'precio_unitario': precioUnitario,
      'costo_unitario': costoUnitario,
      'comision_unitaria': comisionUnitaria,
      'cantidad': cantidad,
      'subtotal': subtotal,
      'costo_total': costoTotal,
      'comision_total': comisionTotal,
      'notas_item': notasItem?.trim().isEmpty == true
          ? null
          : notasItem?.trim(),
    };
  }

  PedidoItem copyWith({
    String? id,
    String? pedidoId,
    String? tamanoId,
    String? rellenoId,
    String? tamanoNombre,
    String? rellenoNombre,
    double? precioUnitario,
    double? costoUnitario,
    double? comisionUnitaria,
    int? cantidad,
    double? subtotal,
    double? costoTotal,
    double? comisionTotal,
    String? notasItem,
  }) {
    final nextCostoUnitario = costoUnitario ?? this.costoUnitario;
    final nextComisionUnitaria = comisionUnitaria ?? this.comisionUnitaria;
    final nextCantidad = cantidad ?? this.cantidad;
    return PedidoItem(
      id: id ?? this.id,
      pedidoId: pedidoId ?? this.pedidoId,
      tamanoId: tamanoId ?? this.tamanoId,
      rellenoId: rellenoId ?? this.rellenoId,
      tamanoNombre: tamanoNombre ?? this.tamanoNombre,
      rellenoNombre: rellenoNombre ?? this.rellenoNombre,
      precioUnitario: precioUnitario ?? this.precioUnitario,
      costoUnitario: nextCostoUnitario,
      comisionUnitaria: nextComisionUnitaria,
      cantidad: nextCantidad,
      subtotal: subtotal ?? this.subtotal,
      costoTotal: costoTotal ?? (nextCostoUnitario * nextCantidad),
      comisionTotal: comisionTotal ?? (nextComisionUnitaria * nextCantidad),
      notasItem: notasItem ?? this.notasItem,
    );
  }
}

class Pedido {
  const Pedido({
    required this.id,
    this.folio,
    required this.clienteNombre,
    this.clienteTelefono,
    required this.tipoEntrega,
    this.direccionEntrega,
    this.ubicacionUrl,
    this.fotoReferenciaUrl,
    required this.fechaEntrega,
    required this.estado,
    required this.total,
    this.costoEnvio = 0,
    required this.anticipo,
    this.metodoPagoAnticipo,
    this.montoPagoEntrega = 0,
    this.metodoPagoEntrega,
    required this.pagado,
    this.vendedorId,
    this.vendedorNombre,
    this.comisionTotal = 0,
    this.repartidorId,
    this.repartidorNombre,
    this.notas,
    this.createdAt,
    this.items = const [],
  });

  final String id;
  final int? folio;
  final String clienteNombre;
  final String? clienteTelefono;
  final TipoEntrega tipoEntrega;
  final String? direccionEntrega;
  final String? ubicacionUrl;
  final String? fotoReferenciaUrl;
  final DateTime fechaEntrega;
  final EstadoPedido estado;
  final double total;
  final double costoEnvio;
  final double anticipo;
  final MetodoPago? metodoPagoAnticipo;
  final double montoPagoEntrega;
  final MetodoPago? metodoPagoEntrega;
  final bool pagado;
  final String? vendedorId;
  final String? vendedorNombre;
  final double comisionTotal;
  final String? repartidorId;
  final String? repartidorNombre;
  final String? notas;
  final DateTime? createdAt;
  final List<PedidoItem> items;

  double get totalCobrado {
    final suma = anticipo + montoPagoEntrega;
    if (pagado && suma < total) return total;
    return suma > total ? total : suma;
  }

  bool get tieneUbicacionParaMapa =>
      (ubicacionUrl?.trim().isNotEmpty == true) ||
      (direccionEntrega?.trim().isNotEmpty == true);

  double get saldoPendiente {
    if (pagado) return 0;
    final restante = total - anticipo - montoPagoEntrega;
    return restante < 0 ? 0 : restante;
  }

  double get cobradoEfectivo {
    double sum = 0;
    if (anticipo > 0 && metodoPagoAnticipo == MetodoPago.efectivo) {
      sum += anticipo;
    }
    if (montoPagoEntrega > 0 && metodoPagoEntrega == MetodoPago.efectivo) {
      sum += montoPagoEntrega;
    }
    return sum;
  }

  double get cobradoTransferencia {
    double sum = 0;
    if (anticipo > 0 && metodoPagoAnticipo == MetodoPago.transferencia) {
      sum += anticipo;
    }
    if (montoPagoEntrega > 0 && metodoPagoEntrega == MetodoPago.transferencia) {
      sum += montoPagoEntrega;
    }
    return sum;
  }

  double get subtotalRoscas =>
      items.fold<double>(0, (sum, item) => sum + item.subtotal);

  int get totalRoscas =>
      items.fold<int>(0, (sum, item) => sum + item.cantidad);

  double get costoTotal =>
      items.fold<double>(0, (sum, item) => sum + item.costoTotal);

  /// Comisión de envío asignada al vendedor que lleva el pedido en ruta.
  double get comisionEnvio =>
      (repartidorId != null || repartidorNombre != null) ? costoEnvio : 0;

  double get totalComisionesPedido => comisionTotal + comisionEnvio;

  double get gananciaEstimada => total - costoTotal - totalComisionesPedido;

  String get folioLabel =>
      folio != null ? '#${folio.toString().padLeft(4, '0')}' : '#----';

  factory Pedido.fromJson(Map<String, dynamic> json) {
    final rawItems = json['pedido_items'] as List<dynamic>? ?? const [];
    final items = rawItems
        .map((e) => PedidoItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final comisionFromItems =
        items.fold<double>(0, (sum, i) => sum + i.comisionTotal);
    return Pedido(
      id: json['id'] as String,
      folio: (json['folio'] as num?)?.toInt(),
      clienteNombre: json['cliente_nombre'] as String? ?? 'Sin nombre',
      clienteTelefono: json['cliente_telefono'] as String?,
      tipoEntrega: TipoEntrega.fromDb(json['tipo_entrega'] as String?),
      direccionEntrega: json['direccion_entrega'] as String?,
      ubicacionUrl: json['ubicacion_url'] as String?,
      fotoReferenciaUrl: json['foto_referencia_url'] as String?,
      fechaEntrega: DateTime.parse(json['fecha_entrega'].toString()).toLocal(),
      estado: EstadoPedido.fromDb(json['estado'] as String?),
      total: (json['total'] as num?)?.toDouble() ?? 0,
      costoEnvio: (json['costo_envio'] as num?)?.toDouble() ?? 0,
      anticipo: (json['anticipo'] as num?)?.toDouble() ?? 0,
      metodoPagoAnticipo:
          MetodoPago.fromDb(json['metodo_pago_anticipo'] as String?),
      montoPagoEntrega: (json['monto_pago_entrega'] as num?)?.toDouble() ?? 0,
      metodoPagoEntrega:
          MetodoPago.fromDb(json['metodo_pago_entrega'] as String?),
      pagado: (json['pagado'] as bool?) ?? false,
      vendedorId: json['vendedor_id'] as String?,
      vendedorNombre: json['vendedor_nombre'] as String?,
      comisionTotal:
          (json['comision_total'] as num?)?.toDouble() ?? comisionFromItems,
      repartidorId: json['repartidor_id'] as String?,
      repartidorNombre: json['repartidor_nombre'] as String?,
      notas: json['notas'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
      items: items,
    );
  }

  Pedido copyWith({
    String? id,
    int? folio,
    String? clienteNombre,
    String? clienteTelefono,
    TipoEntrega? tipoEntrega,
    String? direccionEntrega,
    String? ubicacionUrl,
    String? fotoReferenciaUrl,
    DateTime? fechaEntrega,
    EstadoPedido? estado,
    double? total,
    double? costoEnvio,
    double? anticipo,
    MetodoPago? metodoPagoAnticipo,
    double? montoPagoEntrega,
    MetodoPago? metodoPagoEntrega,
    bool? pagado,
    String? vendedorId,
    String? vendedorNombre,
    double? comisionTotal,
    String? repartidorId,
    String? repartidorNombre,
    String? notas,
    DateTime? createdAt,
    List<PedidoItem>? items,
  }) {
    return Pedido(
      id: id ?? this.id,
      folio: folio ?? this.folio,
      clienteNombre: clienteNombre ?? this.clienteNombre,
      clienteTelefono: clienteTelefono ?? this.clienteTelefono,
      tipoEntrega: tipoEntrega ?? this.tipoEntrega,
      direccionEntrega: direccionEntrega ?? this.direccionEntrega,
      ubicacionUrl: ubicacionUrl ?? this.ubicacionUrl,
      fotoReferenciaUrl: fotoReferenciaUrl ?? this.fotoReferenciaUrl,
      fechaEntrega: fechaEntrega ?? this.fechaEntrega,
      estado: estado ?? this.estado,
      total: total ?? this.total,
      costoEnvio: costoEnvio ?? this.costoEnvio,
      anticipo: anticipo ?? this.anticipo,
      metodoPagoAnticipo: metodoPagoAnticipo ?? this.metodoPagoAnticipo,
      montoPagoEntrega: montoPagoEntrega ?? this.montoPagoEntrega,
      metodoPagoEntrega: metodoPagoEntrega ?? this.metodoPagoEntrega,
      pagado: pagado ?? this.pagado,
      vendedorId: vendedorId ?? this.vendedorId,
      vendedorNombre: vendedorNombre ?? this.vendedorNombre,
      comisionTotal: comisionTotal ?? this.comisionTotal,
      repartidorId: repartidorId ?? this.repartidorId,
      repartidorNombre: repartidorNombre ?? this.repartidorNombre,
      notas: notas ?? this.notas,
      createdAt: createdAt ?? this.createdAt,
      items: items ?? this.items,
    );
  }
}

class NuevoPedidoInput {
  const NuevoPedidoInput({
    required this.clienteNombre,
    this.clienteTelefono,
    required this.tipoEntrega,
    this.direccionEntrega,
    this.ubicacionUrl,
    this.fotoReferenciaUrl,
    required this.fechaEntrega,
    required this.items,
    this.costoEnvio = 0,
    required this.anticipo,
    this.metodoPagoAnticipo,
    required this.pagado,
    this.vendedorId,
    this.vendedorNombre,
    this.notas,
  });

  final String clienteNombre;
  final String? clienteTelefono;
  final TipoEntrega tipoEntrega;
  final String? direccionEntrega;
  final String? ubicacionUrl;
  final String? fotoReferenciaUrl;
  final DateTime fechaEntrega;
  final List<PedidoItem> items;
  final double costoEnvio;
  final double anticipo;
  final MetodoPago? metodoPagoAnticipo;
  final bool pagado;
  final String? vendedorId;
  final String? vendedorNombre;
  final String? notas;

  double get subtotalRoscas =>
      items.fold<double>(0, (sum, item) => sum + item.subtotal);

  double get costoEnvioEfectivo =>
      tipoEntrega == TipoEntrega.domicilio ? costoEnvio : 0;

  double get total => subtotalRoscas + costoEnvioEfectivo;

  double get comisionTotal => vendedorId == null && vendedorNombre == null
      ? 0
      : items.fold<double>(0, (sum, item) => sum + item.comisionTotal);

  Map<String, dynamic> toPedidoInsertJson() {
    final totalCalculado = total;
    final anticipoFinal = pagado ? totalCalculado : anticipo;
    return {
      'cliente_nombre': clienteNombre.trim(),
      'cliente_telefono': clienteTelefono?.trim().isEmpty == true
          ? null
          : clienteTelefono?.trim(),
      'tipo_entrega': tipoEntrega.dbValue,
      'direccion_entrega': tipoEntrega == TipoEntrega.domicilio &&
              direccionEntrega?.trim().isNotEmpty == true
          ? direccionEntrega!.trim()
          : null,
      'ubicacion_url': tipoEntrega == TipoEntrega.domicilio &&
              ubicacionUrl?.trim().isNotEmpty == true
          ? ubicacionUrl!.trim()
          : null,
      'foto_referencia_url': fotoReferenciaUrl?.trim().isEmpty == true
          ? null
          : fotoReferenciaUrl?.trim(),
      'fecha_entrega': fechaEntrega.toUtc().toIso8601String(),
      'estado': EstadoPedido.enEspera.dbValue,
      'total': totalCalculado,
      'costo_envio': costoEnvioEfectivo,
      'anticipo': anticipoFinal,
      'metodo_pago_anticipo':
          anticipoFinal > 0 ? metodoPagoAnticipo?.dbValue : null,
      'monto_pago_entrega': 0,
      'metodo_pago_entrega': null,
      'pagado': pagado || anticipoFinal >= totalCalculado,
      'vendedor_id': vendedorId,
      'vendedor_nombre':
          vendedorNombre?.trim().isEmpty == true ? null : vendedorNombre?.trim(),
      'comision_total': comisionTotal,
      'notas': notas?.trim().isEmpty == true ? null : notas?.trim(),
    };
  }
}
