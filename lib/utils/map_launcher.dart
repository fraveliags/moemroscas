import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common_widgets.dart';

class MapLauncher {
  static final RegExp _plainCoordsRegex = RegExp(
    r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$',
  );
  static final RegExp _embeddedCoordsRegex = RegExp(
    r'(?:[?&](?:q|query|ll)=|@|geo:)(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
  );
  static final RegExp _google3d4dRegex = RegExp(
    r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)',
  );

  /// Intenta extraer coordenadas lat/lng de un texto (coordenadas directas,
  /// link de Google Maps o URI `geo:`).
  static LatLng? tryParseCoordinates(String? input) {
    final raw = (input ?? '').trim();
    if (raw.isEmpty) return null;

    RegExpMatch? match = _plainCoordsRegex.firstMatch(raw);
    match ??= _google3d4dRegex.firstMatch(raw);
    match ??= _embeddedCoordsRegex.firstMatch(raw);
    if (match == null) return null;

    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return LatLng(lat, lng);
  }

  /// Genera un enlace directo de Google Maps para las coordenadas dadas.
  static String googleMapsUrlForCoords(LatLng coords) {
    final lat = coords.latitude.toStringAsFixed(6);
    final lng = coords.longitude.toStringAsFixed(6);
    return 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
  }

  /// Geocodifica una dirección de texto usando OpenStreetMap Nominatim (sin API key).
  static Future<LatLng?> geocodeAddress(String address) async {
    final query = address.trim();
    if (query.isEmpty) return null;

    // Si el usuario escribió coordenadas directamente, devolverlas al instante.
    final parsed = tryParseCoordinates(query);
    if (parsed != null) return parsed;

    Future<LatLng?> queryNominatim(Uri uri) async {
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent': 'MoemRoscasApp/1.0 (contact@moemroscas.local)',
              'Accept-Language': 'es',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is List && decoded.isNotEmpty) {
        final first = decoded.first as Map<String, dynamic>;
        final lat = double.tryParse(first['lat']?.toString() ?? '');
        final lon = double.tryParse(first['lon']?.toString() ?? '');
        if (lat != null && lon != null) {
          return LatLng(lat, lon);
        }
      }
      return null;
    }

    try {
      // Priorizar resultados en México; si no encuentra, buscar globalmente.
      final mxUri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'json',
        'limit': '1',
        'countrycodes': 'mx',
        'q': query,
      });
      final mxResult = await queryNominatim(mxUri);
      if (mxResult != null) return mxResult;

      final globalUri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'json',
        'limit': '1',
        'q': query,
      });
      return await queryNominatim(globalUri);
    } catch (_) {
      return null;
    }
  }

  /// Construye la lista ordenada de URIs para abrir la ubicación en Google Maps
  /// o en la app de mapas instalada.
  static List<Uri> buildMapUris({
    String? ubicacionUrl,
    String? direccionEntrega,
    LatLng? coords,
    bool preferAndroidGeoScheme = false,
  }) {
    final rawLocation = (ubicacionUrl ?? '').trim();
    final rawAddress = (direccionEntrega ?? '').trim();

    if (rawLocation.isNotEmpty) {
      final lower = rawLocation.toLowerCase();
      if (lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('geo:') ||
          lower.startsWith('waze://')) {
        final parsed = Uri.tryParse(rawLocation);
        if (parsed != null) {
          return [parsed];
        }
      }
    }

    final resolvedCoords = coords ?? tryParseCoordinates(rawLocation);
    if (resolvedCoords != null) {
      final lat = resolvedCoords.latitude.toStringAsFixed(6);
      final lng = resolvedCoords.longitude.toStringAsFixed(6);
      // Enlace oficial de Google Maps (abre Google Maps directo en Android/iOS)
      final googleUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
      );
      if (preferAndroidGeoScheme) {
        final label = rawAddress.isNotEmpty ? rawAddress : '$lat,$lng';
        final geoUri = Uri.parse(
          'geo:$lat,$lng?q=$lat,$lng(${Uri.encodeComponent(label)})',
        );
        return [geoUri, googleUri];
      }
      return [googleUri];
    }

    final query = rawLocation.isNotEmpty ? rawLocation : rawAddress;
    if (query.isEmpty) return const [];

    final encoded = Uri.encodeComponent(query);
    final googleUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$encoded',
    );
    if (preferAndroidGeoScheme) {
      final geoUri = Uri.parse('geo:0,0?q=$encoded');
      return [geoUri, googleUri];
    }
    return [googleUri];
  }

  static Future<void> openLocation(
    BuildContext context, {
    String? ubicacionUrl,
    String? direccionEntrega,
    LatLng? coords,
  }) async {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final uris = buildMapUris(
      ubicacionUrl: ubicacionUrl,
      direccionEntrega: direccionEntrega,
      coords: coords,
      preferAndroidGeoScheme: isAndroid,
    );

    if (uris.isEmpty) {
      showAppSnackBar(
        context,
        'Escribe el domicilio o selecciona un punto en el mapa primero',
        isError: true,
      );
      return;
    }

    for (final uri in uris) {
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (launched) return;
      } catch (_) {
        // Intentar siguiente URI o fallback
      }
    }

    try {
      final launched = await launchUrl(
        uris.last,
        mode: LaunchMode.platformDefault,
      );
      if (launched) return;
    } catch (_) {}

    if (context.mounted) {
      showAppSnackBar(
        context,
        'No se pudo abrir Google Maps',
        isError: true,
      );
    }
  }
}
