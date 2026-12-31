import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/formatters.dart';
import 'work_list_printer.dart';

enum AnchoPapelTermico {
  mm58('58 mm', 32),
  mm80('80 mm', 48);

  const AnchoPapelTermico(this.label, this.charsPerLine);

  final String label;
  final int charsPerLine;

  static AnchoPapelTermico fromStorage(String? value) {
    return value == 'mm80'
        ? AnchoPapelTermico.mm80
        : AnchoPapelTermico.mm58;
  }

  String get storageValue =>
      this == AnchoPapelTermico.mm80 ? 'mm80' : 'mm58';
}

class SavedBluetoothPrinter {
  const SavedBluetoothPrinter({
    required this.name,
    required this.macAddress,
    required this.paperWidth,
  });

  final String name;
  final String macAddress;
  final AnchoPapelTermico paperWidth;
}

/// Generador puro de comandos ESC/POS para impresoras térmicas Bluetooth (58 mm / 80 mm).
class EscPosTicketBuilder {
  static const List<int> _cmdInit = [0x1B, 0x40]; // ESC @
  static const List<int> _cmdCodePageWpc1252 = [0x1B, 0x74, 0x10]; // ESC t 16
  static const List<int> _cmdAlignLeft = [0x1B, 0x61, 0x00];
  static const List<int> _cmdAlignCenter = [0x1B, 0x61, 0x01];
  static const List<int> _cmdBoldOn = [0x1B, 0x45, 0x01];
  static const List<int> _cmdBoldOff = [0x1B, 0x45, 0x00];
  static const List<int> _cmdSizeNormal = [0x1D, 0x21, 0x00];
  static const List<int> _cmdSizeDoubleHeight = [0x1D, 0x21, 0x01];
  static const List<int> _cmdCut = [0x1D, 0x56, 0x42, 0x00]; // GS V 66 0

  static List<int> _feed(int lines) => [0x1B, 0x64, lines.clamp(0, 10)];

  /// Codifica texto en CP1252 (WPC1252) preservando acentos y ñ en español.
  static List<int> encodeCp1252(String text) {
    final normalized = text
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '*')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('’', "'")
        .replaceAll('‘', "'");

    final bytes = <int>[];
    for (final rune in normalized.runes) {
      if (rune >= 0x20 && rune <= 0x7E) {
        bytes.add(rune);
      } else if (rune == 0x0A) {
        bytes.add(0x0A);
      } else if (rune >= 0xA0 && rune <= 0xFF) {
        // Bloque Latin-1 coincide directamente con WPC1252 (áéíóúñÑ¿¡°·×)
        bytes.add(rune);
      } else {
        bytes.add(0x3F); // '?'
      }
    }
    return bytes;
  }

  static List<String> wrapText(String text, int maxWidth) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return const [''];
    final lines = <String>[];
    for (final paragraph in cleaned.split('\n')) {
      final words = paragraph.trim().split(RegExp(r'\s+'));
      var current = '';
      for (final word in words) {
        if (word.isEmpty) continue;
        if (word.length > maxWidth) {
          if (current.isNotEmpty) {
            lines.add(current);
            current = '';
          }
          var start = 0;
          while (start < word.length) {
            final end =
                (start + maxWidth < word.length) ? start + maxWidth : word.length;
            lines.add(word.substring(start, end));
            start = end;
          }
        } else if (current.isEmpty) {
          current = word;
        } else if (current.length + 1 + word.length <= maxWidth) {
          current = '$current $word';
        } else {
          lines.add(current);
          current = word;
        }
      }
      if (current.isNotEmpty) {
        lines.add(current);
      }
    }
    return lines.isEmpty ? const [''] : lines;
  }

  static String twoColumnLine(String left, String right, int width) {
    final space = width - left.length - right.length;
    if (space >= 1) {
      return '$left${' ' * space}$right';
    }
    final maxLeft = (width - right.length - 1).clamp(1, width);
    final clippedLeft =
        left.length > maxLeft ? left.substring(0, maxLeft) : left;
    return '$clippedLeft $right';
  }

  static void _addLine(List<int> out, String text) {
    out.addAll(encodeCp1252(text));
    out.add(0x0A);
  }

  static void _addWrapped(List<int> out, String text, int width) {
    for (final line in wrapText(text, width)) {
      _addLine(out, line);
    }
  }

  /// Genera comandos nativos ESC/POS (GS ( k) para imprimir un código QR.
  static List<int> buildQrCodeBytes(
    String data, {
    int moduleSize = 5,
    int errorCorrection = 0x31, // '1' = Nivel M (15%)
  }) {
    final payload = utf8.encode(data);
    final storeLen = payload.length + 3;
    final pL = storeLen & 0xFF;
    final pH = (storeLen >> 8) & 0xFF;
    final size = moduleSize.clamp(3, 8);

    return <int>[
      // 1. Seleccionar modelo QR 2 (Function 165)
      0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00,
      // 2. Tamaño de módulo (Function 167)
      0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, size,
      // 3. Nivel de corrección de errores (Function 169)
      0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, errorCorrection,
      // 4. Guardar datos en el área de símbolo (Function 180)
      0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30,
      ...payload,
      // 5. Imprimir el código QR almacenado (Function 181)
      0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30,
    ];
  }

  /// Genera el ticket ESC/POS completo para una rosca individual en lista de trabajo.
  static List<int> buildRoscaTicket(
    RoscaTrabajoTicket t, {
    AnchoPapelTermico width = AnchoPapelTermico.mm58,
  }) {
    final cols = width.charsPerLine;
    final sepDouble = '=' * cols;
    final sepSingle = '-' * cols;
    final out = <int>[];

    out.addAll(_cmdInit);
    out.addAll(_cmdCodePageWpc1252);

    // Encabezado
    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleHeight);
    _addLine(out, 'MOEM ROSCAS');
    out.addAll(_cmdSizeNormal);
    _addLine(out, 'LISTA DE TRABAJO');
    out.addAll(_cmdBoldOff);
    _addLine(out, sepDouble);

    // Pedido y número de rosca
    out.addAll(_cmdAlignLeft);
    out.addAll(_cmdBoldOn);
    _addLine(
      out,
      twoColumnLine(
        'PEDIDO ${t.folioLabel}',
        'Rosca ${t.indiceEnPedido}/${t.totalEnPedido}',
        cols,
      ),
    );
    _addWrapped(
      out,
      'ENTREGA: ${AppFormatters.dateTime(t.fechaEntrega)}',
      cols,
    );
    out.addAll(_cmdBoldOff);
    _addLine(out, sepSingle);

    // Detalle de la rosca (Tamaño y Relleno destacados)
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleHeight);
    _addWrapped(out, 'TAMANO: ${t.tamanoNombre.toUpperCase()}', cols);
    out.addAll(_cmdSizeNormal);
    if (t.esCombinada) {
      _addWrapped(
        out,
        'RELLENO: COMBINADA (${t.rellenosSeparados.length})',
        cols,
      );
      for (int i = 0; i < t.rellenosSeparados.length; i++) {
        _addWrapped(out, '  ${i + 1}) ${t.rellenosSeparados[i]}', cols);
      }
    } else {
      _addWrapped(out, 'RELLENO: ${t.rellenoNombre}', cols);
    }
    out.addAll(_cmdBoldOff);

    if (t.notasRosca != null && t.notasRosca!.trim().isNotEmpty) {
      out.addAll(_cmdBoldOn);
      _addWrapped(out, 'NOTA ROSCA: ${t.notasRosca!.trim()}', cols);
      out.addAll(_cmdBoldOff);
    }

    _addLine(out, sepSingle);

    // Cliente y ubicación
    out.addAll(_cmdBoldOn);
    _addWrapped(out, 'CLIENTE: ${t.clienteNombre}', cols);
    out.addAll(_cmdBoldOff);
    if (t.clienteTelefono != null && t.clienteTelefono!.trim().isNotEmpty) {
      _addWrapped(out, 'TEL: ${t.clienteTelefono!.trim()}', cols);
    }
    _addWrapped(out, 'ENTREGA: ${t.tipoEntrega.label}', cols);
    _addWrapped(out, 'UBICACION: ${t.direccionTextoParaTicket}', cols);

    if (t.vendedorNombre != null && t.vendedorNombre!.trim().isNotEmpty) {
      _addWrapped(out, 'VENDEDOR: ${t.vendedorNombre!.trim()}', cols);
    }
    if (t.notasPedido != null && t.notasPedido!.trim().isNotEmpty) {
      _addWrapped(out, 'NOTAS: ${t.notasPedido!.trim()}', cols);
    }

    _addLine(out, sepSingle);

    // Costos y estado de pago
    _addLine(
      out,
      twoColumnLine('Costo rosca:', AppFormatters.currency(t.costoRosca), cols),
    );
    if (t.costoEnvio > 0) {
      _addLine(
        out,
        twoColumnLine('Envio:', AppFormatters.currency(t.costoEnvio), cols),
      );
    }
    out.addAll(_cmdBoldOn);
    _addLine(
      out,
      twoColumnLine(
        'TOTAL PEDIDO:',
        AppFormatters.currency(t.totalPedido),
        cols,
      ),
    );
    out.addAll(_cmdAlignCenter);
    final pagoTexto = t.pagado || t.saldoPendiente == 0
        ? '** PAGADO COMPLETO **'
        : 'RESTA: ${AppFormatters.currency(t.saldoPendiente)}';
    _addLine(out, pagoTexto);
    out.addAll(_cmdBoldOff);

    // Código QR de Google Maps para pedidos a domicilio
    final qrUrl = t.googleMapsQrUrl;
    if (qrUrl != null && qrUrl.isNotEmpty) {
      _addLine(out, sepSingle);
      out.addAll(_cmdAlignCenter);
      out.addAll(_cmdBoldOn);
      _addLine(out, 'ESCANEA PARA GOOGLE MAPS');
      out.addAll(_cmdBoldOff);
      final qrModuleSize = width == AnchoPapelTermico.mm80
          ? (qrUrl.length > 110 ? 5 : 6)
          : (qrUrl.length > 110 ? 4 : 5);
      out.addAll(buildQrCodeBytes(qrUrl, moduleSize: qrModuleSize));
      out.add(0x0A);
    }

    out.addAll(_cmdAlignLeft);
    _addLine(out, sepDouble);

    out.addAll(_feed(3));
    out.addAll(_cmdCut);
    return out;
  }

  /// Ticket de prueba rápido para verificar la impresora Bluetooth.
  static List<int> buildTestTicket({
    AnchoPapelTermico width = AnchoPapelTermico.mm58,
  }) {
    final cols = width.charsPerLine;
    final out = <int>[];
    out.addAll(_cmdInit);
    out.addAll(_cmdCodePageWpc1252);
    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleHeight);
    _addLine(out, 'MOEM ROSCAS');
    out.addAll(_cmdSizeNormal);
    _addLine(out, 'PRUEBA DE IMPRESORA BT');
    out.addAll(_cmdBoldOff);
    _addLine(out, '=' * cols);
    _addLine(out, 'Papel: ${width.label} ($cols cols)');
    _addLine(out, AppFormatters.dateTime(DateTime.now()));
    _addLine(out, 'Acentos: áéíóú ñ Ñ ¡OK!');
    _addLine(out, '=' * cols);
    out.addAll(_feed(3));
    out.addAll(_cmdCut);
    return out;
  }
}

class BluetoothPrinterService {
  static const String _prefName = 'bt_printer_name';
  static const String _prefMac = 'bt_printer_mac';
  static const String _prefWidth = 'bt_printer_width';

  static bool get isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows;
  }

  static Future<bool> ensurePermissions() async {
    if (!isSupportedPlatform) return false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final statuses = await [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
      ].request();
      final connectOk = statuses[Permission.bluetoothConnect]?.isGranted == true ||
          statuses[Permission.bluetoothConnect]?.isLimited == true;
      final scanOk = statuses[Permission.bluetoothScan]?.isGranted == true ||
          statuses[Permission.bluetoothScan]?.isLimited == true;
      // En Android <= 11 estos permisos pueden devolverse como granted automáticamente
      return connectOk || scanOk;
    }
    return true;
  }

  static Future<bool> isBluetoothEnabled() async {
    if (!isSupportedPlatform) return false;
    try {
      return await PrintBluetoothThermal.bluetoothEnabled;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isConnected() async {
    if (!isSupportedPlatform) return false;
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  static Future<List<BluetoothInfo>> getPairedDevices() async {
    if (!isSupportedPlatform) return const [];
    final ok = await ensurePermissions();
    if (!ok) {
      throw StateError(
        'Otorga permisos de Bluetooth para ver las impresoras vinculadas.',
      );
    }
    final enabled = await isBluetoothEnabled();
    if (!enabled) {
      throw StateError(
        'Enciende el Bluetooth de tu dispositivo para buscar impresoras.',
      );
    }
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<SavedBluetoothPrinter?> loadSavedPrinter() async {
    final prefs = await SharedPreferences.getInstance();
    final mac = prefs.getString(_prefMac);
    if (mac == null || mac.isEmpty) return null;
    final name = prefs.getString(_prefName) ?? 'Impresora Bluetooth';
    final width = AnchoPapelTermico.fromStorage(prefs.getString(_prefWidth));
    return SavedBluetoothPrinter(
      name: name,
      macAddress: mac,
      paperWidth: width,
    );
  }

  static Future<AnchoPapelTermico> loadPaperWidth() async {
    final prefs = await SharedPreferences.getInstance();
    return AnchoPapelTermico.fromStorage(prefs.getString(_prefWidth));
  }

  static Future<void> savePaperWidth(AnchoPapelTermico width) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefWidth, width.storageValue);
  }

  static Future<bool> connect({
    required String macAddress,
    required String name,
    AnchoPapelTermico? paperWidth,
  }) async {
    if (!isSupportedPlatform) return false;
    final ok = await ensurePermissions();
    if (!ok) return false;

    final connected = await PrintBluetoothThermal.connect(
      macPrinterAddress: macAddress,
    );
    if (connected) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefMac, macAddress);
      await prefs.setString(_prefName, name);
      if (paperWidth != null) {
        await prefs.setString(_prefWidth, paperWidth.storageValue);
      }
    }
    return connected;
  }

  static Future<void> disconnect() async {
    if (!isSupportedPlatform) return;
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {}
  }

  /// Asegura conexión con la impresora actual o intenta reconectar a la guardada.
  static Future<bool> ensureConnected() async {
    if (!isSupportedPlatform) return false;
    if (await isConnected()) return true;
    final saved = await loadSavedPrinter();
    if (saved == null) return false;
    return connect(
      macAddress: saved.macAddress,
      name: saved.name,
      paperWidth: saved.paperWidth,
    );
  }

  static Future<void> printTest({
    required AnchoPapelTermico paperWidth,
  }) async {
    final connected = await ensureConnected();
    if (!connected) {
      throw StateError(
        'No hay ninguna impresora Bluetooth conectada. Selecciona una primero.',
      );
    }
    final bytes = EscPosTicketBuilder.buildTestTicket(width: paperWidth);
    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    if (!ok) {
      throw StateError('No se pudo enviar la prueba a la impresora Bluetooth.');
    }
  }

  static Future<void> printTickets(
    List<RoscaTrabajoTicket> tickets, {
    required AnchoPapelTermico paperWidth,
  }) async {
    if (tickets.isEmpty) return;
    final connected = await ensureConnected();
    if (!connected) {
      throw StateError(
        'No hay ninguna impresora Bluetooth conectada. Selecciona una primero.',
      );
    }

    for (int i = 0; i < tickets.length; i++) {
      final bytes = EscPosTicketBuilder.buildRoscaTicket(
        tickets[i],
        width: paperWidth,
      );
      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        throw StateError(
          'Error al imprimir el ticket ${i + 1} de ${tickets.length}. Verifica la conexión Bluetooth.',
        );
      }
      // Pausa breve entre tickets para no saturar el buffer de la impresora térmica
      if (i + 1 < tickets.length) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
  }
}
