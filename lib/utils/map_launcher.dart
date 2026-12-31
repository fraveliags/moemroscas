import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common_widgets.dart';

class PlaceSuggestion {
  const PlaceSuggestion({
    required this.title,
    required this.subtitle,
    required this.fullAddress,
    required this.coords,
    this.city,
    this.distanceMeters,
    this.source = 'search',
    this.hasHouseNumber = false,
  });

  final String title;
  final String subtitle;
  final String fullAddress;
  final LatLng coords;
  final String? city;
  final double? distanceMeters;
  final String source;
  final bool hasHouseNumber;

  String? get formattedDistance {
    final m = distanceMeters;
    if (m == null) return null;
    if (m < 1000) return '${m.round()} m';
    final km = m / 1000;
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }
}

class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    required this.formattedAddress,
    this.city,
    this.state,
  });

  final String formattedAddress;
  final String? city;
  final String? state;
}

class MapLauncher {
  static const MethodChannel _nativeGeocoderChannel = MethodChannel(
    'moemroscas/native_geocoder',
  );

  static const Map<String, String> _httpHeaders = {
    'User-Agent': 'MoemRoscasApp/1.2 (soporte@moemroscas.app)',
    'Accept': 'application/json',
    'Accept-Language': 'es-MX,es;q=0.9',
  };

  static const Distance _distanceCalc = Distance();

  static final RegExp _plainCoordsRegex = RegExp(
    r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$',
  );
  static final RegExp _embeddedCoordsRegex = RegExp(
    r'(?:[?&](?:q|query|ll|destination)=|@|geo:)(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
  );
  static final RegExp _google3d4dRegex = RegExp(
    r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)',
  );
  static final RegExp _houseNumberRegex = RegExp(
    r'(?:^|[\s,#])(?:no\.?|num\.?|núm\.?|#)?\s*(\d{1,5}(?:[a-zA-Z]|-[a-zA-Z0-9]{1,3})?)(?=$|[\s,])',
    caseSensitive: false,
  );
  static final RegExp _interiorRegex = RegExp(
    r'\b(?:int\.?|interior|depto\.?|dep\.?|dpto\.?|piso|local|loc\.?|edif\.?|edificio)\s*[a-zA-Z0-9-]+\b',
    caseSensitive: false,
  );

  /// Extrae un posible número exterior de una dirección mexicana (p. ej. "214", "405-B").
  static String? extractHouseNumber(String input) {
    final withoutInterior = input.replaceAll(_interiorRegex, ' ');
    final matches = _houseNumberRegex.allMatches(withoutInterior);
    for (final m in matches) {
      final token = m.group(1)?.trim();
      if (token == null || token.isEmpty) continue;
      // Ignorar códigos postales mexicanos de 5 dígitos si vienen precedidos de CP
      final prefix = withoutInterior
          .substring(0, m.start)
          .toLowerCase()
          .trimRight();
      if (prefix.endsWith('cp') || prefix.endsWith('c.p.') || prefix.endsWith('c.p')) {
        continue;
      }
      return token;
    }
    return null;
  }

  /// Normaliza abreviaturas y formato de domicilios en México para mejorar coincidencias.
  static String normalizeMexicanAddressQuery(String raw) {
    var q = raw.trim();
    // Eliminar datos de interior/depto que confunden a los geocodificadores
    q = q.replaceAll(_interiorRegex, ' ');
    // Limpiar #, No., Núm. antes del número exterior
    q = q.replaceAll(
      RegExp(r'(?:#|\b(?:no|num|núm)\.?\s*)(?=\d)', caseSensitive: false),
      ' ',
    );
    // Expandir abreviaturas comunes de vialidades y colonias
    q = q.replaceAll(RegExp(r'\bav\.?\s+', caseSensitive: false), 'Avenida ');
    q = q.replaceAll(
      RegExp(r'\bblvd\.?\s+', caseSensitive: false),
      'Boulevard ',
    );
    q = q.replaceAll(
      RegExp(r'\bprol\.?\s+', caseSensitive: false),
      'Prolongación ',
    );
    q = q.replaceAll(RegExp(r'\bcalz\.?\s+', caseSensitive: false), 'Calzada ');
    q = q.replaceAll(RegExp(r'\bpriv\.?\s+', caseSensitive: false), 'Privada ');
    q = q.replaceAll(RegExp(r'\bcol\.?\s+', caseSensitive: false), 'Colonia ');
    q = q.replaceAll(
      RegExp(r'\bfracc\.?\s+', caseSensitive: false),
      'Fraccionamiento ',
    );
    q = q.replaceAll(RegExp(r'^c\.\s+', caseSensitive: false), 'Calle ');
    q = q.replaceAll(RegExp(r'\s+,'), ',');
    q = q.replaceAll(RegExp(r'\s+'), ' ').trim();
    return q;
  }

  /// Quita el número exterior de una dirección para buscar la calle cuando no existe
  /// el número exacto en el mapa.
  static String stripHouseNumber(String query, String houseNumber) {
    final escaped = RegExp.escape(houseNumber);
    final stripped = query.replaceFirst(
      RegExp('(?:\\s+|#)$escaped(?=\\b|,|\\s|\$)', caseSensitive: false),
      '',
    );
    return stripped
        .replaceAll(RegExp(r'\s*,\s*,+'), ', ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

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

  /// Indica si el texto parece ser un enlace acortado de Google Maps (ej. WhatsApp).
  static bool isShortGoogleMapsUrl(String? input) {
    final raw = (input ?? '').trim().toLowerCase();
    return raw.startsWith('https://maps.app.goo.gl/') ||
        raw.startsWith('http://maps.app.goo.gl/') ||
        raw.startsWith('https://goo.gl/maps/') ||
        raw.startsWith('http://goo.gl/maps/');
  }

  /// Resuelve enlaces acortados de Google Maps siguiendo redirecciones para extraer coordenadas.
  static Future<LatLng?> resolveShortMapUrl(String url) async {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null) return null;
    try {
      final client = http.Client();
      try {
        Uri current = parsed;
        for (int i = 0; i < 5; i++) {
          final direct = tryParseCoordinates(current.toString());
          if (direct != null) return direct;

          final request = http.Request('GET', current)
            ..followRedirects = false
            ..headers.addAll(_httpHeaders);
          final response = await client
              .send(request)
              .timeout(const Duration(seconds: 6));
          final locationHeader = response.headers['location'];
          if (locationHeader == null || locationHeader.isEmpty) {
            break;
          }
          final nextUri = current.resolve(locationHeader);
          final fromHeader = tryParseCoordinates(nextUri.toString());
          if (fromHeader != null) return fromHeader;
          current = nextUri;
        }
      } finally {
        client.close();
      }
    } catch (_) {}
    return null;
  }

  /// Genera un enlace directo de Google Maps para las coordenadas dadas.
  static String googleMapsUrlForCoords(LatLng coords) {
    final lat = coords.latitude.toStringAsFixed(6);
    final lng = coords.longitude.toStringAsFixed(6);
    return 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
  }

  /// Busca múltiples sugerencias de direcciones/lugares combinando:
  /// 1. Motor nativo del dispositivo (Apple MapKit en iOS/iPad, Google Geocoder en Android)
  ///    con soporte real para números exteriores de casas y colonias en México.
  /// 2. Photon (Komoot) + Nominatim (OpenStreetMap) con normalización mexicana y sesgo local.
  /// 3. Respaldo inteligente por calle preservando el número exterior si el mapa no lo tiene.
  static Future<List<PlaceSuggestion>> searchPlaces(
    String rawQuery, {
    LatLng? proximity,
    String? cityHint,
    int limit = 7,
  }) async {
    final query = rawQuery.trim();
    if (query.length < 3) return const [];

    // 1. Coordenadas directas o link de Google Maps con coords
    final directCoords = tryParseCoordinates(query);
    if (directCoords != null) {
      final rev = await reverseGeocode(directCoords);
      return [
        PlaceSuggestion(
          title: rev?.formattedAddress ??
              '${directCoords.latitude.toStringAsFixed(5)}, ${directCoords.longitude.toStringAsFixed(5)}',
          subtitle: 'Coordenadas detectadas',
          fullAddress: rev?.formattedAddress ?? query,
          coords: directCoords,
          city: rev?.city,
          distanceMeters: proximity != null
              ? _distanceCalc.as(LengthUnit.Meter, proximity, directCoords)
              : null,
          source: 'coords',
          hasHouseNumber: true,
        ),
      ];
    }

    // 2. Link acortado de Google Maps (ej. enviado por WhatsApp)
    if (isShortGoogleMapsUrl(query)) {
      final resolved = await resolveShortMapUrl(query);
      if (resolved != null) {
        final rev = await reverseGeocode(resolved);
        return [
          PlaceSuggestion(
            title: rev?.formattedAddress ?? 'Ubicación de Google Maps',
            subtitle:
                '${resolved.latitude.toStringAsFixed(5)}, ${resolved.longitude.toStringAsFixed(5)}',
            fullAddress: rev?.formattedAddress ?? query,
            coords: resolved,
            city: rev?.city,
            distanceMeters: proximity != null
                ? _distanceCalc.as(LengthUnit.Meter, proximity, resolved)
                : null,
            source: 'gmaps',
            hasHouseNumber: true,
          ),
        ];
      }
      return const [];
    }

    final normalizedQuery = normalizeMexicanAddressQuery(query);
    final houseNumber = extractHouseNumber(query);
    final normalizedCity = cityHint?.trim();
    final hasCityInQuery = normalizedCity != null &&
        normalizedCity.isNotEmpty &&
        normalizedQuery.toLowerCase().contains(normalizedCity.toLowerCase());
    final queryWithCity = (!hasCityInQuery &&
            normalizedCity != null &&
            normalizedCity.isNotEmpty)
        ? '$normalizedQuery, $normalizedCity'
        : null;

    // 3. Consultar motor nativo (Apple Maps / Android Geocoder) + Photon + Nominatim en paralelo.
    //    Si el usuario incluyó número de casa y conocemos su ciudad, también consultamos
    //    el motor nativo con la ciudad para máxima precisión en numeración exacta.
    final futures = <Future<List<PlaceSuggestion>>>[
      _searchNative(
        normalizedQuery,
        proximity: proximity,
        limit: limit,
      ),
      if (queryWithCity != null && houseNumber != null)
        _searchNative(
          queryWithCity,
          proximity: proximity,
          limit: limit,
        ),
      _searchPhoton(normalizedQuery, proximity: proximity),
      _searchNominatim(normalizedQuery, proximity: proximity),
    ];

    final results = await Future.wait(futures);
    var combined = <PlaceSuggestion>[
      for (final batch in results) ...batch,
    ];

    // 4. Si tenemos ciudad y aún no hay coincidencias cercanas (< 40 km),
    //    lanzar una búsqueda contextual con la ciudad en todos los motores.
    final hasNearby = proximity != null &&
        combined.any(
          (p) => p.distanceMeters != null && p.distanceMeters! <= 40000,
        );
    if (!hasNearby && queryWithCity != null) {
      final extra = await Future.wait([
        if (houseNumber == null)
          _searchNative(queryWithCity, proximity: proximity, limit: limit),
        _searchPhoton(queryWithCity, proximity: proximity),
        _searchNominatim(queryWithCity, proximity: proximity),
      ]);
      combined = [
        for (final batch in extra) ...batch,
        ...combined,
      ];
    }

    // 5. Respaldo para casas con número exacto: si el usuario escribió número exterior
    //    pero ningún motor devolvió coincidencias cercanas con número (típico cuando la
    //    calle sí existe pero esa numeración no está en el mapa), buscar la calle sola
    //    y conservar el número que escribió el usuario para que pueda fijar el pin ahí.
    final hasGoodMatch = combined.any(
      (p) =>
          p.hasHouseNumber &&
          (proximity == null ||
              (p.distanceMeters != null && p.distanceMeters! <= 40000)),
    );
    if (houseNumber != null && !hasGoodMatch) {
      final streetOnly = stripHouseNumber(normalizedQuery, houseNumber);
      if (streetOnly.length >= 3 &&
          streetOnly.toLowerCase() != normalizedQuery.toLowerCase()) {
        final streetQuery = queryWithCity != null
            ? '$streetOnly, $normalizedCity'
            : streetOnly;
        final streetResults = await Future.wait([
          _searchNative(streetQuery, proximity: proximity, limit: 4),
          _searchPhoton(streetQuery, proximity: proximity),
          _searchNominatim(streetQuery, proximity: proximity),
        ]);
        final streetMatches = <PlaceSuggestion>[
          for (final batch in streetResults) ...batch,
        ].map((item) {
          // Conservar el número exterior escrito por el usuario en el texto sugerido
          final alreadyHasNum = item.title
              .toLowerCase()
              .contains(houseNumber.toLowerCase());
          if (alreadyHasNum) return item;
          final updatedTitle = '${item.title} $houseNumber';
          final updatedFull = item.fullAddress.startsWith(item.title)
              ? item.fullAddress.replaceFirst(item.title, updatedTitle)
              : '$updatedTitle, ${item.subtitle}';
          return PlaceSuggestion(
            title: updatedTitle,
            subtitle: '${item.subtitle} · Aprox. en calle (ajusta pin si falta)',
            fullAddress: updatedFull,
            coords: item.coords,
            city: item.city,
            distanceMeters: item.distanceMeters,
            source: item.source,
            hasHouseNumber: false,
          );
        });
        combined = [...combined, ...streetMatches];
      }
    }

    if (combined.isEmpty) return const [];

    // 6. Deduplicar y ordenar priorizando cercanía, número exacto y motor nativo
    final deduped = _deduplicateAndRank(
      combined,
      proximity: proximity,
      preferHouseNumber: houseNumber != null,
    );
    return deduped.take(limit).toList();
  }

  /// Geocodifica una dirección de texto devolviendo el mejor punto encontrado.
  static Future<LatLng?> geocodeAddress(
    String address, {
    LatLng? proximity,
    String? cityHint,
  }) async {
    final query = address.trim();
    if (query.isEmpty) return null;

    final parsed = tryParseCoordinates(query);
    if (parsed != null) return parsed;

    if (isShortGoogleMapsUrl(query)) {
      return resolveShortMapUrl(query);
    }

    final suggestions = await searchPlaces(
      query,
      proximity: proximity,
      cityHint: cityHint,
      limit: 3,
    );
    if (suggestions.isNotEmpty) {
      return suggestions.first.coords;
    }
    return null;
  }

  /// Convierte unas coordenadas en una dirección legible en español (México).
  /// Intenta primero el geocodificador nativo (Apple/Android) y cae a Nominatim.
  static Future<ReverseGeocodeResult?> reverseGeocode(LatLng coords) async {
    final native = await _reverseGeocodeNative(coords);
    if (native != null && native.formattedAddress.isNotEmpty) {
      return native;
    }

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': coords.latitude.toStringAsFixed(6),
        'lon': coords.longitude.toStringAsFixed(6),
        'addressdetails': '1',
        'zoom': '18',
        'accept-language': 'es',
      });
      final response = await http
          .get(uri, headers: _httpHeaders)
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      final address = decoded['address'];
      if (address is Map<String, dynamic>) {
        final formatted = _formatNominatimAddress(
          address,
          fallback: decoded['display_name']?.toString(),
        );
        final city = _extractCity(address);
        final state = address['state']?.toString().trim();
        if (formatted.isNotEmpty) {
          return ReverseGeocodeResult(
            formattedAddress: formatted,
            city: city,
            state: state,
          );
        }
      }

      final displayName = decoded['display_name']?.toString().trim() ?? '';
      if (displayName.isEmpty) return null;
      return ReverseGeocodeResult(formattedAddress: displayName);
    } catch (_) {
      return null;
    }
  }

  static Future<List<PlaceSuggestion>> _searchNative(
    String query, {
    LatLng? proximity,
    int limit = 8,
  }) async {
    if (kIsWeb) return const [];
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return const [];
    }
    try {
      final rawList = await _nativeGeocoderChannel
          .invokeMethod<List<dynamic>>('searchPlaces', {
            'query': query,
            if (proximity != null) 'lat': proximity.latitude,
            if (proximity != null) 'lng': proximity.longitude,
            'limit': limit,
          })
          .timeout(const Duration(seconds: 6));
      if (rawList == null || rawList.isEmpty) return const [];

      final out = <PlaceSuggestion>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final lat = (raw['lat'] as num?)?.toDouble();
        final lng = (raw['lng'] as num?)?.toDouble();
        final title = (raw['title']?.toString() ?? '').trim();
        if (lat == null || lng == null || title.isEmpty) continue;

        final coords = LatLng(lat, lng);
        final dist = proximity != null
            ? _distanceCalc.as(LengthUnit.Meter, proximity, coords)
            : null;
        final countryCode =
            (raw['countryCode']?.toString() ?? '').toUpperCase();
        if (countryCode.isNotEmpty &&
            countryCode != 'MX' &&
            (dist == null || dist > 150000)) {
          continue;
        }

        final subtitle = (raw['subtitle']?.toString() ?? '').trim();
        final fullAddress = (raw['fullAddress']?.toString() ?? '').trim();
        final city = (raw['city']?.toString() ?? '').trim();
        final hasHouseNumber = raw['hasHouseNumber'] == true;

        out.add(
          PlaceSuggestion(
            title: title,
            subtitle: subtitle.isNotEmpty ? subtitle : 'México',
            fullAddress: fullAddress.isNotEmpty ? fullAddress : title,
            coords: coords,
            city: city.isNotEmpty ? city : null,
            distanceMeters: dist,
            source: 'native',
            hasHouseNumber: hasHouseNumber,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<ReverseGeocodeResult?> _reverseGeocodeNative(
    LatLng coords,
  ) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final raw = await _nativeGeocoderChannel
          .invokeMethod<Map<dynamic, dynamic>>('reverseGeocode', {
            'lat': coords.latitude,
            'lng': coords.longitude,
          })
          .timeout(const Duration(seconds: 5));
      if (raw == null) return null;
      final full = (raw['fullAddress']?.toString() ?? '').trim();
      if (full.isEmpty) return null;
      final city = (raw['city']?.toString() ?? '').trim();
      final state = (raw['state']?.toString() ?? '').trim();
      return ReverseGeocodeResult(
        formattedAddress: full,
        city: city.isNotEmpty ? city : null,
        state: state.isNotEmpty ? state : null,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<PlaceSuggestion>> _searchPhoton(
    String query, {
    LatLng? proximity,
  }) async {
    try {
      final params = <String, String>{
        'q': query,
        'limit': '8',
      };
      if (proximity != null) {
        params['lat'] = proximity.latitude.toStringAsFixed(5);
        params['lon'] = proximity.longitude.toStringAsFixed(5);
        params['location_bias_scale'] = '0.4';
      } else {
        // Bounding box aproximado de México
        params['bbox'] = '-118.4,14.5,-86.7,32.7';
      }

      final uri = Uri.https('photon.komoot.io', '/api/', params);
      final response = await http
          .get(uri, headers: _httpHeaders)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return const [];

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final features = decoded['features'];
      if (features is! List) return const [];

      final out = <PlaceSuggestion>[];
      for (final raw in features) {
        if (raw is! Map<String, dynamic>) continue;
        final geometry = raw['geometry'];
        final props = raw['properties'];
        if (geometry is! Map<String, dynamic> ||
            props is! Map<String, dynamic>) {
          continue;
        }
        final coordsList = geometry['coordinates'];
        if (coordsList is! List || coordsList.length < 2) continue;
        final lon = (coordsList[0] as num?)?.toDouble();
        final lat = (coordsList[1] as num?)?.toDouble();
        if (lat == null || lon == null) continue;

        final countryCode =
            (props['countrycode']?.toString() ?? '').toUpperCase();
        final coords = LatLng(lat, lon);
        final dist = proximity != null
            ? _distanceCalc.as(LengthUnit.Meter, proximity, coords)
            : null;
        if (countryCode.isNotEmpty &&
            countryCode != 'MX' &&
            (dist == null || dist > 150000)) {
          continue;
        }

        final name = props['name']?.toString().trim() ?? '';
        final street = props['street']?.toString().trim() ?? '';
        final houseNumber = props['housenumber']?.toString().trim() ?? '';
        final district = (props['district'] ?? props['locality'])
                ?.toString()
                .trim() ??
            '';
        final city = (props['city'] ?? props['county'])?.toString().trim() ?? '';
        final state = props['state']?.toString().trim() ?? '';
        final postcode = props['postcode']?.toString().trim() ?? '';

        String streetLine = '';
        if (street.isNotEmpty && houseNumber.isNotEmpty) {
          streetLine = '$street $houseNumber';
        } else if (street.isNotEmpty) {
          streetLine = street;
        } else if (name.isNotEmpty && houseNumber.isNotEmpty) {
          streetLine = '$name $houseNumber';
        } else if (name.isNotEmpty) {
          streetLine = name;
        }

        final titleParts = <String>[];
        if (name.isNotEmpty &&
            street.isNotEmpty &&
            name.toLowerCase() != street.toLowerCase()) {
          titleParts.add(name);
          titleParts.add(streetLine);
        } else if (streetLine.isNotEmpty) {
          titleParts.add(streetLine);
        } else if (district.isNotEmpty) {
          titleParts.add(district);
        } else if (city.isNotEmpty) {
          titleParts.add(city);
        }

        final title = titleParts.join(' · ').trim();
        if (title.isEmpty) continue;

        final subParts = <String>[
          if (district.isNotEmpty &&
              district.toLowerCase() != title.toLowerCase())
            district,
          if (city.isNotEmpty && city.toLowerCase() != district.toLowerCase())
            city,
          if (state.isNotEmpty && state.toLowerCase() != city.toLowerCase())
            state,
          if (postcode.isNotEmpty) 'CP $postcode',
        ];
        final subtitle = subParts.join(', ');
        final fullParts = <String>[
          if (streetLine.isNotEmpty) streetLine else title,
          if (district.isNotEmpty &&
              district.toLowerCase() != streetLine.toLowerCase())
            district,
          if (city.isNotEmpty && city.toLowerCase() != district.toLowerCase())
            city,
          if (state.isNotEmpty && state.toLowerCase() != city.toLowerCase())
            state,
        ];

        out.add(
          PlaceSuggestion(
            title: title,
            subtitle: subtitle.isNotEmpty ? subtitle : 'México',
            fullAddress: fullParts.join(', '),
            coords: coords,
            city: city.isNotEmpty ? city : null,
            distanceMeters: dist,
            source: 'photon',
            hasHouseNumber: houseNumber.isNotEmpty,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<PlaceSuggestion>> _searchNominatim(
    String query, {
    LatLng? proximity,
  }) async {
    try {
      final params = <String, String>{
        'format': 'jsonv2',
        'addressdetails': '1',
        'limit': '6',
        'countrycodes': 'mx',
        'accept-language': 'es',
        'q': query,
      };
      if (proximity != null) {
        const delta = 0.35;
        final minLon = (proximity.longitude - delta).toStringAsFixed(5);
        final maxLon = (proximity.longitude + delta).toStringAsFixed(5);
        final minLat = (proximity.latitude - delta).toStringAsFixed(5);
        final maxLat = (proximity.latitude + delta).toStringAsFixed(5);
        params['viewbox'] = '$minLon,$maxLat,$maxLon,$minLat';
      }

      final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
      final response = await http
          .get(uri, headers: _httpHeaders)
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return const [];

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];

      final out = <PlaceSuggestion>[];
      for (final raw in decoded) {
        if (raw is! Map<String, dynamic>) continue;
        final lat = double.tryParse(raw['lat']?.toString() ?? '');
        final lon = double.tryParse(raw['lon']?.toString() ?? '');
        if (lat == null || lon == null) continue;

        final coords = LatLng(lat, lon);
        final dist = proximity != null
            ? _distanceCalc.as(LengthUnit.Meter, proximity, coords)
            : null;
        final address = raw['address'] is Map<String, dynamic>
            ? raw['address'] as Map<String, dynamic>
            : const <String, dynamic>{};
        final displayName = raw['display_name']?.toString().trim() ?? '';
        final name = raw['name']?.toString().trim() ?? '';

        final road = (address['road'] ??
                    address['pedestrian'] ??
                    address['residential'] ??
                    address['footway'] ??
                    '')
                .toString()
                .trim();
        final house = (address['house_number'] ?? '').toString().trim();
        final colonia = (address['neighbourhood'] ??
                    address['suburb'] ??
                    address['quarter'] ??
                    address['residential'] ??
                    '')
                .toString()
                .trim();
        final city = _extractCity(address) ?? '';
        final state = (address['state'] ?? '').toString().trim();
        final postcode = (address['postcode'] ?? '').toString().trim();

        String streetLine = '';
        if (road.isNotEmpty && house.isNotEmpty) {
          streetLine = '$road $house';
        } else if (road.isNotEmpty) {
          streetLine = road;
        }

        final title = name.isNotEmpty &&
                streetLine.isNotEmpty &&
                name.toLowerCase() != road.toLowerCase()
            ? '$name · $streetLine'
            : (streetLine.isNotEmpty
                ? streetLine
                : (name.isNotEmpty
                    ? name
                    : displayName.split(',').first.trim()));
        if (title.isEmpty) continue;

        final subParts = <String>[
          if (colonia.isNotEmpty &&
              colonia.toLowerCase() != title.toLowerCase())
            colonia,
          if (city.isNotEmpty && city.toLowerCase() != colonia.toLowerCase())
            city,
          if (state.isNotEmpty && state.toLowerCase() != city.toLowerCase())
            state,
          if (postcode.isNotEmpty) 'CP $postcode',
        ];
        final formattedFull = _formatNominatimAddress(
          address,
          fallback: displayName,
        );

        out.add(
          PlaceSuggestion(
            title: title,
            subtitle: subParts.isNotEmpty ? subParts.join(', ') : displayName,
            fullAddress: formattedFull.isNotEmpty ? formattedFull : title,
            coords: coords,
            city: city.isNotEmpty ? city : null,
            distanceMeters: dist,
            source: 'nominatim',
            hasHouseNumber: house.isNotEmpty,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static List<PlaceSuggestion> _deduplicateAndRank(
    List<PlaceSuggestion> items, {
    LatLng? proximity,
    bool preferHouseNumber = false,
  }) {
    int qualityScore(PlaceSuggestion p) {
      var score = 0;
      if (p.hasHouseNumber) score += 4;
      if (p.source == 'native') score += 3;
      if (p.source == 'nominatim') score += 1;
      return score;
    }

    final deduped = <PlaceSuggestion>[];
    for (final item in items) {
      final existingIdx = deduped.indexWhere((other) {
        final meters = _distanceCalc.as(
          LengthUnit.Meter,
          other.coords,
          item.coords,
        );
        return meters < 20;
      });
      if (existingIdx == -1) {
        deduped.add(item);
      } else {
        final current = deduped[existingIdx];
        final itemScore = qualityScore(item);
        final currentScore = qualityScore(current);
        if (itemScore > currentScore ||
            (itemScore == currentScore &&
                item.fullAddress.length > current.fullAddress.length)) {
          deduped[existingIdx] = item;
        }
      }
    }

    int proximityBucket(PlaceSuggestion p) {
      if (proximity == null) return 0;
      final d = p.distanceMeters ?? double.infinity;
      if (d <= 30000) return 0; // misma ciudad / zona cercana
      if (d <= 120000) return 1; // región cercana
      return 2; // resto del país
    }

    deduped.sort((a, b) {
      final ba = proximityBucket(a);
      final bb = proximityBucket(b);
      if (ba != bb) return ba.compareTo(bb);

      if (preferHouseNumber && a.hasHouseNumber != b.hasHouseNumber) {
        return a.hasHouseNumber ? -1 : 1;
      }

      final aNative = a.source == 'native';
      final bNative = b.source == 'native';
      if (aNative != bNative) {
        return aNative ? -1 : 1;
      }

      final da = a.distanceMeters ?? double.infinity;
      final db = b.distanceMeters ?? double.infinity;
      return da.compareTo(db);
    });

    return deduped;
  }

  static String? _extractCity(Map<String, dynamic> address) {
    for (final key in const [
      'city',
      'town',
      'village',
      'municipality',
      'county',
    ]) {
      final v = address[key]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  static String _formatNominatimAddress(
    Map<String, dynamic> address, {
    String? fallback,
  }) {
    final road = (address['road'] ??
                address['pedestrian'] ??
                address['footway'] ??
                '')
            .toString()
            .trim();
    final house = (address['house_number'] ?? '').toString().trim();
    final colonia = (address['neighbourhood'] ??
                address['suburb'] ??
                address['quarter'] ??
                address['residential'] ??
                '')
            .toString()
            .trim();
    final city = _extractCity(address) ?? '';
    final state = (address['state'] ?? '').toString().trim();

    final parts = <String>[];
    if (road.isNotEmpty && house.isNotEmpty) {
      parts.add('$road $house');
    } else if (road.isNotEmpty) {
      parts.add(road);
    }
    if (colonia.isNotEmpty &&
        !parts.any((p) => p.toLowerCase() == colonia.toLowerCase())) {
      parts.add(colonia);
    }
    if (city.isNotEmpty &&
        !parts.any((p) => p.toLowerCase() == city.toLowerCase())) {
      parts.add(city);
    }
    if (state.isNotEmpty &&
        !parts.any((p) => p.toLowerCase() == state.toLowerCase())) {
      parts.add(state);
    }

    if (parts.isNotEmpty) return parts.join(', ');
    return (fallback ?? '').trim();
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
      } catch (_) {}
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
