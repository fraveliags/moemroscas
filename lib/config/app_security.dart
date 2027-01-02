import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Configuración de claves de acceso para secciones protegidas de la app
/// (Inventario, Vendedores y Catálogo).
class AppSecurity {
  AppSecurity._();

  /// Clave fija por defecto para entrar a Inventario, Vendedores y Catálogo.
  /// Cambia este valor (o define ADMIN_PIN / INVENTARIO_PIN en .env / --dart-define)
  /// para personalizar el código de acceso en Android y iOS.
  static const String defaultAdminPin = 'Venegas1975@';

  static const String defaultInventarioPin = defaultAdminPin;

  static const String _envAdminPin = String.fromEnvironment('ADMIN_PIN');
  static const String _envInventarioPin = String.fromEnvironment(
    'INVENTARIO_PIN',
  );
  static const String _envGananciasPin = String.fromEnvironment(
    'GANANCIAS_PIN',
  );

  /// Devuelve la clave vigente de administrador.
  static String get adminPin {
    if (_envAdminPin.trim().isNotEmpty) return _envAdminPin.trim();
    if (_envInventarioPin.trim().isNotEmpty) return _envInventarioPin.trim();
    if (_envGananciasPin.trim().isNotEmpty) return _envGananciasPin.trim();
    try {
      final fromAdmin = (dotenv.maybeGet('ADMIN_PIN') ?? '').trim();
      if (fromAdmin.isNotEmpty) return fromAdmin;
      final fromInventario = (dotenv.maybeGet('INVENTARIO_PIN') ?? '').trim();
      if (fromInventario.isNotEmpty) return fromInventario;
      final fromGanancias = (dotenv.maybeGet('GANANCIAS_PIN') ?? '').trim();
      if (fromGanancias.isNotEmpty) return fromGanancias;
    } catch (_) {
      // En pruebas o si .env no se cargó, usar la clave fija por defecto.
    }
    return defaultAdminPin;
  }

  /// Alias retrocompatible para la clave de inventario.
  static String get inventarioPin => adminPin;

  /// True si la clave actual está compuesta solo por dígitos (muestra teclado numérico).
  static bool get isNumericPin => RegExp(r'^\d+$').hasMatch(adminPin);

  /// Valida si la clave ingresada coincide con la clave de administrador.
  static bool validateAdminPin(String input) {
    return input.trim() == adminPin;
  }

  /// Alias retrocompatible.
  static bool validateInventarioPin(String input) => validateAdminPin(input);
}
