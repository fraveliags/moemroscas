import 'pedido.dart';

class Vendedor {
  const Vendedor({
    required this.id,
    required this.nombre,
    this.telefono,
    this.activo = true,
    this.notas,
    this.createdAt,
  });

  final String id;
  final String nombre;
  final String? telefono;
  final bool activo;
  final String? notas;
  final DateTime? createdAt;

  factory Vendedor.fromJson(Map<String, dynamic> json) {
    return Vendedor(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      telefono: json['telefono'] as String?,
      activo: (json['activo'] as bool?) ?? true,
      notas: json['notas'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'nombre': nombre.trim(),
      'telefono': telefono?.trim().isEmpty == true ? null : telefono?.trim(),
      'activo': activo,
      'notas': notas?.trim().isEmpty == true ? null : notas?.trim(),
    };
  }

  Vendedor copyWith({
    String? id,
    String? nombre,
    String? telefono,
    bool? activo,
    String? notas,
    DateTime? createdAt,
  }) {
    return Vendedor(
      id: id ?? this.id,
      nombre: nombre ?? this.nombre,
      telefono: telefono ?? this.telefono,
      activo: activo ?? this.activo,
      notas: notas ?? this.notas,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class ResumenVendedor {
  const ResumenVendedor({
    required this.vendedor,
    required this.pedidos,
    required this.envios,
  });

  final Vendedor vendedor;
  final List<Pedido> pedidos;
  final List<Pedido> envios;

  int get totalPedidos => pedidos.length;

  int get totalEnvios => envios.length;

  int get totalRoscas =>
      pedidos.fold<int>(0, (sum, p) => sum + p.totalRoscas);

  double get totalVentas =>
      pedidos.fold<double>(0, (sum, p) => sum + p.total);

  double get comisionVentas =>
      pedidos.fold<double>(0, (sum, p) => sum + p.comisionTotal);

  double get comisionEnvios =>
      envios.fold<double>(0, (sum, p) => sum + p.comisionEnvio);

  double get totalComision => comisionVentas + comisionEnvios;

  static bool _matchesSeller(String? id, String? name, Vendedor v) {
    if (id != null && id == v.id) return true;
    if (id == null &&
        name != null &&
        name.trim().toLowerCase() == v.nombre.trim().toLowerCase()) {
      return true;
    }
    return false;
  }

  static List<ResumenVendedor> calcular({
    required List<Vendedor> vendedores,
    required List<Pedido> pedidos,
  }) {
    return vendedores.map((v) {
      final propios = pedidos
          .where((p) => _matchesSeller(p.vendedorId, p.vendedorNombre, v))
          .toList();
      final envios = pedidos
          .where((p) => _matchesSeller(p.repartidorId, p.repartidorNombre, v))
          .toList();
      return ResumenVendedor(
        vendedor: v,
        pedidos: propios,
        envios: envios,
      );
    }).toList();
  }
}
