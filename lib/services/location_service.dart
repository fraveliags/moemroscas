import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceLocationResult {
  const DeviceLocationResult({
    this.coords,
    this.errorMessage,
    this.permissionDeniedForever = false,
    this.serviceDisabled = false,
  });

  final LatLng? coords;
  final String? errorMessage;
  final bool permissionDeniedForever;
  final bool serviceDisabled;

  bool get isSuccess => coords != null;
}

class DeviceLocationService {
  static const String _prefLat = 'device_last_lat';
  static const String _prefLng = 'device_last_lng';
  static const String _prefCity = 'device_last_city';

  static LatLng? _memoryCoords;
  static String? _memoryCity;

  static LatLng? get cachedCoords => _memoryCoords;
  static String? get cachedCity => _memoryCity;

  static Future<LatLng?> loadSavedCoords() async {
    if (_memoryCoords != null) return _memoryCoords;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lat = prefs.getDouble(_prefLat);
      final lng = prefs.getDouble(_prefLng);
      _memoryCity = prefs.getString(_prefCity);
      if (lat != null && lng != null) {
        _memoryCoords = LatLng(lat, lng);
        return _memoryCoords;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveCityHint(String? city) async {
    final cleaned = city?.trim();
    if (cleaned == null || cleaned.isEmpty) return;
    _memoryCity = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefCity, cleaned);
    } catch (_) {}
  }

  static Future<void> _saveCoords(LatLng coords) async {
    _memoryCoords = coords;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefLat, coords.latitude);
      await prefs.setDouble(_prefLng, coords.longitude);
    } catch (_) {}
  }

  /// Obtiene la ubicación actual del dispositivo.
  /// Si [requestPermission] es false, solo usa la ubicación si ya existe permiso.
  static Future<DeviceLocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const DeviceLocationResult(
          serviceDisabled: true,
          errorMessage:
              'Activa los servicios de ubicación (GPS) del dispositivo para centrar el mapa donde estás.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const DeviceLocationResult(
          errorMessage:
              'Permiso de ubicación denegado. Actívalo para centrar el mapa en tu posición actual.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const DeviceLocationResult(
          permissionDeniedForever: true,
          errorMessage:
              'El permiso de ubicación está bloqueado en Ajustes. Habilítalo para usar tu ubicación actual.',
        );
      }

      // Intentar obtener posición precisa actual; si expira el timeout, caer a última conocida.
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
      } catch (_) {
        if (!kIsWeb) {
          position = await Geolocator.getLastKnownPosition();
        }
      }

      if (position == null) {
        return const DeviceLocationResult(
          errorMessage:
              'No se pudo obtener señal GPS en este momento. Intenta de nuevo en unos segundos.',
        );
      }

      final coords = LatLng(position.latitude, position.longitude);
      await _saveCoords(coords);
      return DeviceLocationResult(coords: coords);
    } catch (_) {
      // En tests o plataformas sin plugin nativo, degradar silenciosamente.
      return const DeviceLocationResult(
        errorMessage: 'Ubicación GPS no disponible en este dispositivo.',
      );
    }
  }

  static Future<void> openAppLocationSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {}
  }

  static Future<void> openDeviceLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {}
  }
}
