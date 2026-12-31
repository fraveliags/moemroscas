class TipoRelleno {
  const TipoRelleno({
    required this.id,
    required this.nombre,
    this.descripcion,
    required this.precioExtra,
    this.activo = true,
    this.createdAt,
  });

  final String id;
  final String nombre;
  final String? descripcion;
  final double precioExtra;
  final bool activo;
  final DateTime? createdAt;

  factory TipoRelleno.fromJson(Map<String, dynamic> json) {
    return TipoRelleno(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      descripcion: json['descripcion'] as String?,
      precioExtra: (json['precio_extra'] as num?)?.toDouble() ?? 0,
      activo: (json['activo'] as bool?) ?? true,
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
      'precio_extra': precioExtra,
      'activo': activo,
    };
  }

  TipoRelleno copyWith({
    String? id,
    String? nombre,
    String? descripcion,
    double? precioExtra,
    bool? activo,
    DateTime? createdAt,
  }) {
    return TipoRelleno(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      descripcion: descripcion ?? this.descripcion,
      precioExtra: precioExtra ?? this.precioExtra,
      activo: activo ?? this.activo,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
