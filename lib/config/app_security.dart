import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Configuración de claves de acceso para secciones protegidas de la app.
class AppSecurity {
  AppSecurity._();

  /// Clave fija por defecto para entrar al módulo de "Inventario y Ganancias"
  /// (Stock, Compras, Insumos y Ganancias).
  /// Cambia este valor (o define INVENTARIO_PIN en .env / --dart-define)
  /// para personalizar el código de acceso en Android y iOS.
  static const String defaultInventarioPin = 'Venegas1975@';

  static const String _envInventarioPin = String.fromEnvironment(
    'INVENTARIO_PIN',
  );
  static const String _envGananciasPin = String.fromEnvironment(
    'GANANCIAS_PIN',
  );

  /// Devuelve la clave vigente para acceder al módulo de Inventario y Ganancias.
  static String get inventarioPin {
    if (_envInventarioPin.trim().isNotEmpty) return _envInventarioPin.trim();
    if (_envGananciasPin.trim().isNotEmpty) return _envGananciasPin.trim();
    try {
      final fromInventario =
          (dotenv.maybeGet('INVENTARIO_PIN') ?? '').trim();
      if (fromInventario.isNotEmpty) return fromInventario;
      final fromGanancias = (dotenv.maybeGet('GANANCIAS_PIN') ?? '').trim();
      if (fromGanancias.isNotEmpty) return fromGanancias;
    } catch (_) {
      // En pruebas o si .env no se cargó, usar la clave fija por defecto.
    }
    return defaultInventarioPin;
  }

  /// True si la clave actual está compuesta solo por dígitos (muestra teclado numérico).
  static bool get isNumericPin => RegExp(r'^\d+$').hasMatch(inventarioPin);

  /// Valida si la clave ingresada coincide con la clave configurada.
  static bool validateInventarioPin(String input) {
    return input.trim() == inventarioPin;
  }
}
