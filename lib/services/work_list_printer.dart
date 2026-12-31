import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/pedido.dart';
import '../utils/formatters.dart';
import '../utils/map_launcher.dart';

enum FormatoImpresion {
  ticket80mm('Ticket 80 mm'),
  listaCarta('Lista Carta');

  const FormatoImpresion(this.label);
  final String label;
}

class RoscaTrabajoTicket {
  const RoscaTrabajoTicket({
    required this.pedidoId,
    required this.folioLabel,
    required this.indiceEnPedido,
    required this.totalEnPedido,
    required this.tamanoNombre,
    required this.rellenoNombre,
    this.notasRosca,
    required this.fechaEntrega,
    required this.clienteNombre,
    this.clienteTelefono,
    required this.costoRosca,
    required this.totalPedido,
    required this.costoEnvio,
    required this.saldoPendiente,
    required this.pagado,
    required this.tipoEntrega,
    this.direccionEntrega,
    this.ubicacionUrl,
    this.notasPedido,
    this.vendedorNombre,
    required this.estado,
  });

  final String pedidoId;
  final String folioLabel;
  final int indiceEnPedido;
  final int totalEnPedido;
  final String tamanoNombre;
  final String rellenoNombre;
  final String? notasRosca;
  final DateTime fechaEntrega;
  final String clienteNombre;
  final String? clienteTelefono;
  final double costoRosca;
  final double totalPedido;
  final double costoEnvio;
  final double saldoPendiente;
  final bool pagado;
  final TipoEntrega tipoEntrega;
  final String? direccionEntrega;
  final String? ubicacionUrl;
  final String? notasPedido;
  final String? vendedorNombre;
  final EstadoPedido estado;

  String get ticketKey => '$pedidoId#$indiceEnPedido';

  List<String> get rellenosSeparados => PedidoItem.parseRellenos(rellenoNombre);

  bool get esCombinada => rellenosSeparados.length >= 2;

  /// URL lista para codificarse como código QR y abrir Google Maps en el celular.
  /// Devuelve `null` para pedidos que recogen en tienda o sin datos de ubicación.
  String? get googleMapsQrUrl {
    if (tipoEntrega != TipoEntrega.domicilio) return null;

    final rawUrl = ubicacionUrl?.trim() ?? '';
    if (rawUrl.isNotEmpty) {
      final lower = rawUrl.toLowerCase();
      if (lower.startsWith('http://') || lower.startsWith('https://')) {
        return rawUrl;
      }
      final parsed = MapLauncher.tryParseCoordinates(rawUrl);
      if (parsed != null) {
        return MapLauncher.googleMapsUrlForCoords(parsed);
      }
    }

    final rawAddr = direccionEntrega?.trim() ?? '';
    if (rawAddr.isNotEmpty) {
      final parsed = MapLauncher.tryParseCoordinates(rawAddr);
      if (parsed != null) {
        return MapLauncher.googleMapsUrlForCoords(parsed);
      }
      return 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(rawAddr)}';
    }

    return null;
  }

  /// Dirección legible para imprimir en el ticket sin pegar la URL cruda del mapa.
  String get direccionTextoParaTicket {
    if (tipoEntrega == TipoEntrega.recogeTienda) {
      return 'Recoge en tienda';
    }
    final rawAddr = direccionEntrega?.trim() ?? '';
    if (rawAddr.isNotEmpty) {
      return rawAddr;
    }
    if (googleMapsQrUrl != null) {
      return 'Envío a domicilio (escanea el QR)';
    }
    return 'Envío a domicilio (sin dirección)';
  }

  String get ubicacionTexto {
    if (tipoEntrega == TipoEntrega.recogeTienda) {
      return 'Recoge en tienda';
    }
    final parts = <String>[];
    if (direccionEntrega != null && direccionEntrega!.trim().isNotEmpty) {
      parts.add(direccionEntrega!.trim());
    }
    if (ubicacionUrl != null && ubicacionUrl!.trim().isNotEmpty) {
      parts.add('Mapa: ${ubicacionUrl!.trim()}');
    }
    if (parts.isEmpty) {
      return 'Envío a domicilio (sin dirección)';
    }
    return parts.join(' | ');
  }
}

class WorkListPrinter {
  static String _pdfSafe(String text, {required bool hasUnicodeFont}) {
    final normalized = text
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '*')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('’', "'")
        .replaceAll('‘', "'");
    if (hasUnicodeFont) return normalized;

    // Respaldo ASCII limpio si no hay fuente Unicode disponible (p. ej. sin red)
    const replacements = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
      'Á': 'A',
      'É': 'E',
      'Í': 'I',
      'Ó': 'O',
      'Ú': 'U',
      'Ü': 'U',
      'Ñ': 'N',
      '¿': '',
      '¡': '',
      '·': '-',
    };
    final buffer = StringBuffer();
    for (final rune in normalized.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(replacements[ch] ?? (rune <= 127 ? ch : ''));
    }
    return buffer.toString();
  }

  static String formatTimeOfDay(TimeOfDay time) {
    final period = time.hour >= 12 ? 'PM' : 'AM';
    final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  /// Filtra pedidos por fecha opcional, rango de horario [horaInicio..horaFin]
  /// (inclusive) y opcionalmente excluye pedidos ya entregados.
  static List<Pedido> filterPedidos({
    required List<Pedido> pedidos,
    DateTime? fechaEntrega,
    required TimeOfDay horaInicio,
    required TimeOfDay horaFin,
    bool soloPendientes = true,
  }) {
    final inicioMin = horaInicio.hour * 60 + horaInicio.minute;
    final finMin = horaFin.hour * 60 + horaFin.minute;

    final filtered = pedidos.where((p) {
      if (soloPendientes && p.estado == EstadoPedido.entregada) {
        return false;
      }
      final local = p.fechaEntrega.toLocal();
      if (fechaEntrega != null) {
        if (local.year != fechaEntrega.year ||
            local.month != fechaEntrega.month ||
            local.day != fechaEntrega.day) {
          return false;
        }
      }
      final pedidoMin = local.hour * 60 + local.minute;
      if (inicioMin <= finMin) {
        return pedidoMin >= inicioMin && pedidoMin <= finMin;
      }
      // Soporte por si el rango cruza medianoche
      return pedidoMin >= inicioMin || pedidoMin <= finMin;
    }).toList();

    filtered.sort((a, b) => a.fechaEntrega.compareTo(b.fechaEntrega));
    return filtered;
  }

  /// Expande cada pedido e ítem (por cantidad) en tickets individuales por rosca.
  static List<RoscaTrabajoTicket> expandToRoscaTickets(List<Pedido> pedidos) {
    final tickets = <RoscaTrabajoTicket>[];

    for (final pedido in pedidos) {
      final totalEnPedido = pedido.totalRoscas;
      int currentIndex = 0;

      for (final item in pedido.items) {
        for (int q = 0; q < item.cantidad; q++) {
          currentIndex++;
          tickets.add(
            RoscaTrabajoTicket(
              pedidoId: pedido.id,
              folioLabel: pedido.folioLabel,
              indiceEnPedido: currentIndex,
              totalEnPedido: totalEnPedido,
              tamanoNombre: item.tamanoNombre,
              rellenoNombre: item.rellenoNombre,
              notasRosca: item.notasItem,
              fechaEntrega: pedido.fechaEntrega,
              clienteNombre: pedido.clienteNombre,
              clienteTelefono: pedido.clienteTelefono,
              costoRosca: item.precioUnitario,
              totalPedido: pedido.total,
              costoEnvio: pedido.costoEnvio,
              saldoPendiente: pedido.saldoPendiente,
              pagado: pedido.pagado,
              tipoEntrega: pedido.tipoEntrega,
              direccionEntrega: pedido.direccionEntrega,
              ubicacionUrl: pedido.ubicacionUrl,
              notasPedido: pedido.notas,
              vendedorNombre: pedido.vendedorNombre,
              estado: pedido.estado,
            ),
          );
        }
      }
    }

    return tickets;
  }

  /// Resumen de cantidad de roscas por tamaño dentro de la lista filtrada.
  static Map<String, int> countByTamano(List<RoscaTrabajoTicket> tickets) {
    final counts = <String, int>{};
    for (final t in tickets) {
      counts[t.tamanoNombre] = (counts[t.tamanoNombre] ?? 0) + 1;
    }
    return counts;
  }

  static Future<Uint8List> buildPdf({
    required List<RoscaTrabajoTicket> tickets,
    required FormatoImpresion formato,
    required TimeOfDay horaInicio,
    required TimeOfDay horaFin,
    DateTime? fechaFiltro,
    bool allowNetworkFonts = true,
  }) async {
    pw.ThemeData? theme;
    bool hasUnicodeFont = false;

    if (allowNetworkFonts) {
      try {
        final regular = await PdfGoogleFonts.robotoRegular();
        final bold = await PdfGoogleFonts.robotoBold();
        final italic = await PdfGoogleFonts.robotoItalic();
        theme = pw.ThemeData.withFont(
          base: regular,
          bold: bold,
          italic: italic,
          boldItalic: bold,
        );
        hasUnicodeFont = true;
      } catch (_) {
        // Sin red o en entorno de pruebas: usar fuente estándar con respaldo limpio
      }
    }

    String safe(String s) => _pdfSafe(s, hasUnicodeFont: hasUnicodeFont);

    final doc = pw.Document(
      title: 'Moem Roscas - Lista de trabajo',
      author: 'Moem Roscas',
      theme: theme,
    );

    if (formato == FormatoImpresion.ticket80mm) {
      for (final ticket in tickets) {
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.roll80,
            margin: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            build: (_) => _buildTicket80mm(ticket, safe),
          ),
        );
      }
    } else {
      final resumenTamanos = countByTamano(tickets);
      final fechaLabel = fechaFiltro != null
          ? AppFormatters.shortDate(fechaFiltro)
          : 'Todas las fechas';
      final rangoLabel =
          '${formatTimeOfDay(horaInicio)} - ${formatTimeOfDay(horaFin)}';

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.letter,
          margin: const pw.EdgeInsets.all(24),
          header: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'MOEM ROSCAS - LISTA DE TRABAJO',
                        style: pw.TextStyle(
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        safe(
                          'Entrega: $fechaLabel  |  Horario: $rangoLabel  |  Total: ${tickets.length} rosca(s)',
                        ),
                        style: const pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                  pw.Text(
                    'Pag. ${context.pageNumber}/${context.pagesCount}',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              if (resumenTamanos.isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey200,
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Text(
                    safe(
                      'Resumen por tamaño: ${resumenTamanos.entries.map((e) => '${e.key}: ${e.value}').join('  |  ')}',
                    ),
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
              pw.SizedBox(height: 10),
            ],
          ),
          build: (_) => [
            for (final ticket in tickets) ...[
              _buildCartaCard(ticket, safe),
              pw.SizedBox(height: 10),
            ],
          ],
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildTicket80mm(
    RoscaTrabajoTicket t,
    String Function(String) safe,
  ) {
    final pagoLabel = t.pagado || t.saldoPendiente == 0
        ? 'PAGADO COMPLETO'
        : 'SALDO PENDIENTE: ${AppFormatters.currency(t.saldoPendiente)}';

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text(
          'MOEM ROSCAS',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          safe('TICKET DE PRODUCCIÓN Y ENTREGA'),
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
        ),
        pw.Divider(thickness: 1, height: 10),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              safe('PEDIDO ${t.folioLabel}'),
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'Rosca ${t.indiceEnPedido} de ${t.totalEnPedido}',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Container(
          padding: const pw.EdgeInsets.all(5),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(width: 1),
            borderRadius: pw.BorderRadius.circular(3),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                safe('ENTREGA: ${AppFormatters.dateTime(t.fechaEntrega)}'),
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                safe('TAMAÑO: ${t.tamanoNombre.toUpperCase()}'),
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              if (t.esCombinada) ...[
                pw.Text(
                  safe('RELLENO: COMBINADA (${t.rellenosSeparados.length})'),
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                for (int i = 0; i < t.rellenosSeparados.length; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(left: 6, top: 1),
                    child: pw.Text(
                      safe('${i + 1}) ${t.rellenosSeparados[i]}'),
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
              ] else
                pw.Text(
                  safe('RELLENO: ${t.rellenoNombre}'),
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              if (t.notasRosca != null && t.notasRosca!.trim().isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  safe('NOTA ROSCA: ${t.notasRosca!}'),
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontStyle: pw.FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        _ticketInfoLine('CLIENTE', t.clienteNombre, safe, boldValue: true),
        if (t.clienteTelefono != null && t.clienteTelefono!.trim().isNotEmpty)
          _ticketInfoLine('TELÉFONO', t.clienteTelefono!, safe),
        _ticketInfoLine('MODALIDAD', t.tipoEntrega.label, safe),
        _ticketInfoLine('UBICACIÓN', t.direccionTextoParaTicket, safe),
        if (t.vendedorNombre != null && t.vendedorNombre!.trim().isNotEmpty)
          _ticketInfoLine('VENDEDOR', t.vendedorNombre!, safe),
        if (t.notasPedido != null && t.notasPedido!.trim().isNotEmpty)
          _ticketInfoLine('NOTAS PEDIDO', t.notasPedido!, safe),
        pw.Divider(thickness: 0.7, height: 10),
        _ticketPriceLine('Costo rosca:', AppFormatters.currency(t.costoRosca), safe),
        if (t.costoEnvio > 0)
          _ticketPriceLine(
            'Envío pedido:',
            AppFormatters.currency(t.costoEnvio),
            safe,
          ),
        _ticketPriceLine(
          'Total pedido:',
          AppFormatters.currency(t.totalPedido),
          safe,
          bold: true,
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          safe(pagoLabel),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
        if (t.googleMapsQrUrl != null) ...[
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.Column(
              children: [
                pw.Text(
                  safe('ESCANEA PARA GOOGLE MAPS'),
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: t.googleMapsQrUrl!,
                  width: 96,
                  height: 96,
                ),
              ],
            ),
          ),
        ],
        pw.SizedBox(height: 6),
        pw.Text(
          '- - - - - - - - - - - - - - - - - - - - -',
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
    );
  }

  static pw.Widget _buildCartaCard(
    RoscaTrabajoTicket t,
    String Function(String) safe,
  ) {
    final pagoLabel = t.pagado || t.saldoPendiente == 0
        ? 'Pagado completo'
        : 'Saldo pendiente: ${AppFormatters.currency(t.saldoPendiente)}';

    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey700, width: 1),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // Barra superior de la ficha
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const pw.BoxDecoration(
              color: PdfColors.grey200,
              borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(5)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  safe(
                    'PEDIDO ${t.folioLabel}  (Rosca ${t.indiceEnPedido} de ${t.totalEnPedido})',
                  ),
                  style: pw.TextStyle(
                    fontSize: 10.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  safe('Entrega: ${AppFormatters.dateTime(t.fechaEntrega)}'),
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          // Cuerpo de la ficha
          pw.Padding(
            padding: const pw.EdgeInsets.all(10),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      flex: 3,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (t.esCombinada) ...[
                            pw.Text(
                              safe(
                                'TAMAÑO: ${t.tamanoNombre.toUpperCase()}   |   RELLENO: COMBINADA (${t.rellenosSeparados.length})',
                              ),
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Text(
                              safe(
                                t.rellenosSeparados
                                    .asMap()
                                    .entries
                                    .map((e) => 'Relleno ${e.key + 1}: ${e.value}')
                                    .join('   |   '),
                              ),
                              style: pw.TextStyle(
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ] else
                            pw.Text(
                              safe(
                                'TAMAÑO: ${t.tamanoNombre.toUpperCase()}   |   RELLENO: ${t.rellenoNombre}',
                              ),
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          if (t.notasRosca != null &&
                              t.notasRosca!.trim().isNotEmpty) ...[
                            pw.SizedBox(height: 3),
                            pw.Text(
                              safe('Nota rosca: ${t.notasRosca!}'),
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                fontStyle: pw.FontStyle.italic,
                              ),
                            ),
                          ],
                          pw.SizedBox(height: 5),
                          pw.Text(
                            safe(
                              'Cliente: ${t.clienteNombre}${t.clienteTelefono != null && t.clienteTelefono!.trim().isNotEmpty ? '  (${t.clienteTelefono!})' : ''}',
                            ),
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            safe('Ubicación: ${t.direccionTextoParaTicket}'),
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                          if (t.notasPedido != null &&
                              t.notasPedido!.trim().isNotEmpty) ...[
                            pw.SizedBox(height: 2),
                            pw.Text(
                              safe('Notas pedido: ${t.notasPedido!}'),
                              style: const pw.TextStyle(
                                fontSize: 8.5,
                                color: PdfColors.grey800,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 12),
                    pw.Container(
                      width: 145,
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey400),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                        children: [
                          _ticketPriceLine(
                            'Costo rosca:',
                            AppFormatters.currency(t.costoRosca),
                            safe,
                            fontSize: 8.5,
                          ),
                          if (t.costoEnvio > 0)
                            _ticketPriceLine(
                              'Envío:',
                              AppFormatters.currency(t.costoEnvio),
                              safe,
                              fontSize: 8.5,
                            ),
                          _ticketPriceLine(
                            'Total pedido:',
                            AppFormatters.currency(t.totalPedido),
                            safe,
                            bold: true,
                            fontSize: 9,
                          ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            safe(pagoLabel),
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (t.googleMapsQrUrl != null) ...[
                      pw.SizedBox(width: 10),
                      pw.Column(
                        children: [
                          pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: t.googleMapsQrUrl!,
                            width: 62,
                            height: 62,
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Google Maps',
                            style: const pw.TextStyle(
                              fontSize: 7,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _ticketInfoLine(
    String label,
    String value,
    String Function(String) safe, {
    bool boldValue = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2.5),
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(
              text: safe('$label: '),
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.TextSpan(
              text: safe(value),
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight:
                    boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _ticketPriceLine(
    String label,
    String value,
    String Function(String) safe, {
    bool bold = false,
    double fontSize = 8.5,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          safe(label),
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.Text(
          safe(value),
          style: pw.TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      ],
    );
  }

  static Future<void> printTickets({
    required List<RoscaTrabajoTicket> tickets,
    required FormatoImpresion formato,
    required TimeOfDay horaInicio,
    required TimeOfDay horaFin,
    DateTime? fechaFiltro,
  }) async {
    await Printing.layoutPdf(
      name: 'moem_roscas_lista_trabajo.pdf',
      onLayout: (_) => buildPdf(
        tickets: tickets,
        formato: formato,
        horaInicio: horaInicio,
        horaFin: horaFin,
        fechaFiltro: fechaFiltro,
      ),
    );
  }

  static Future<void> shareTickets({
    required List<RoscaTrabajoTicket> tickets,
    required FormatoImpresion formato,
    required TimeOfDay horaInicio,
    required TimeOfDay horaFin,
    DateTime? fechaFiltro,
  }) async {
    final bytes = await buildPdf(
      tickets: tickets,
      formato: formato,
      horaInicio: horaInicio,
      horaFin: horaFin,
      fechaFiltro: fechaFiltro,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'moem_roscas_lista_trabajo.pdf',
    );
  }
}
