class TamanoRosca {
  const TamanoRosca({
    required this.id,
    required this.nombre,
    this.descripcion,
    required this.porciones,
    required this.cantidadMunecos,
    required this.precioBase,
    this.precioCompra = 0,
    this.comisionVenta = 0,
    this.activo = true,
    this.orden = 0,
    this.createdAt,
  });

  final String id;
  final String nombre;
  final String? descripcion;
  final int porciones;
  final int cantidadMunecos;
  final double precioBase;
  final double precioCompra;
  final double comisionVenta;
  final bool activo;
  final int orden;
  final DateTime? createdAt;

  double get gananciaBase => precioBase - precioCompra;
  double get gananciaConComision => precioBase - precioCompra - comisionVenta;

  factory TamanoRosca.fromJson(Map<String, dynamic> json) {
    return TamanoRosca(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      descripcion: json['descripcion'] as String?,
      porciones: (json['porciones'] as num?)?.toInt() ?? 8,
      cantidadMunecos: (json['cantidad_munecos'] as num?)?.toInt() ?? 4,
      precioBase: (json['precio_base'] as num?)?.toDouble() ?? 0,
      precioCompra: (json['precio_compra'] as num?)?.toDouble() ?? 0,
      comisionVenta: (json['comision_venta'] as num?)?.toDouble() ?? 0,
      activo: (json['activo'] as bool?) ?? true,
      orden: (json['orden'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'nombre': nombre.trim(),
      'descripcion': descripcion?.trim().isEmpty == true
          ? null
          : descripcion?.trim(),
      'porciones': porciones,
      'cantidad_munecos': cantidadMunecos,
      'precio_base': precioBase,
      'precio_compra': precioCompra,
      'comision_venta': comisionVenta,
      'activo': activo,
      'orden': orden,
    };
  }

  TamanoRosca copyWith({
    String? id,
    String? nombre,
    String? descripcion,
    int? porciones,
    int? cantidadMunecos,
    double? precioBase,
    double? precioCompra,
    double? comisionVenta,
    bool? activo,
    int? orden,
    DateTime? createdAt,
  }) {
    return TamanoRosca(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      descripcion: descripcion ?? this.descripcion,
      porciones: porciones ?? this.porciones,
      cantidadMunecos: cantidadMunecos ?? this.cantidadMunecos,
      precioBase: precioBase ?? this.precioBase,
      precioCompra: precioCompra ?? this.precioCompra,
      comisionVenta: comisionVenta ?? this.comisionVenta,
      activo: activo ?? this.activo,
      orden: orden ?? this.orden,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
