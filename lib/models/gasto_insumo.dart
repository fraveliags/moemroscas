import 'package:flutter/material.dart';

class GastoInsumo {
  static const List<String> categorias = [
    'Ingredientes',
    'Empaque',
    'Operación',
    'Otros',
  ];

  const GastoInsumo({
    required this.id,
    required this.concepto,
    this.categoria = 'Ingredientes',
    required this.monto,
    required this.fechaGasto,
    this.notas,
    this.createdAt,
  });

  final String id;
  final String concepto;
  final String categoria;
  final double monto;
  final DateTime fechaGasto;
  final String? notas;
  final DateTime? createdAt;

  static IconData iconForCategoria(String categoria) {
    switch (categoria) {
      case 'Ingredientes':
        return Icons.egg_alt_outlined;
      case 'Empaque':
        return Icons.inventory_2_outlined;
      case 'Operación':
        return Icons.local_gas_station_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  factory GastoInsumo.fromJson(Map<String, dynamic> json) {
    return GastoInsumo(
      id: json['id'] as String,
      concepto: json['concepto'] as String? ?? 'Gasto',
      categoria: (json['categoria'] as String?)?.trim().isNotEmpty == true
          ? (json['categoria'] as String).trim()
          : 'Ingredientes',
      monto: (json['monto'] as num?)?.toDouble() ?? 0,
      fechaGasto: json['fecha_gasto'] != null
          ? DateTime.parse(json['fecha_gasto'].toString()).toLocal()
          : DateTime.now(),
      notas: json['notas'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toInsertJson() {
    return {
      'concepto': concepto.trim(),
      'categoria': categoria.trim().isEmpty ? 'Ingredientes' : categoria.trim(),
      'monto': monto,
      'fecha_gasto': fechaGasto.toUtc().toIso8601String(),
      'notas': notas?.trim().isEmpty == true ? null : notas?.trim(),
    };
  }

  GastoInsumo copyWith({
    String? id,
    String? concepto,
    String? categoria,
    double? monto,
    DateTime? fechaGasto,
    String? notas,
    DateTime? createdAt,
  }) {
    return GastoInsumo(
      id: id ?? this.id,
      concepto: concepto ?? this.concepto,
      categoria: categoria ?? this.categoria,
      monto: monto ?? this.monto,
      fechaGasto: fechaGasto ?? this.fechaGasto,
      notas: notas ?? this.notas,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
