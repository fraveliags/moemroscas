import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceLocationResult {
  const DeviceLocationResult({
    this.coords,
    this.errorMessage,
  });

  final LatLng? coords;
  final String? errorMessage;

  bool get hasCoords => coords != null;
}

class DeviceLocationService {
  DeviceLocationService._();

  static const _kLatKey = 'device_last_lat';
  static const _kLngKey = 'device_last_lng';
  static const _kCityKey = 'device_last_city';

  static LatLng? _cachedCoords;
  static String? _cachedCity;

  static LatLng? get cachedCoords => _cachedCoords;
  static String? get cachedCity => _cachedCity;

  /// Carga las últimas coordenadas y ciudad guardadas en el dispositivo.
  static Future<LatLng?> loadSavedCoords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final city = prefs.getString(_kCityKey);
      if (city != null && city.trim().isNotEmpty) {
        _cachedCity = city.trim();
      }

      final lat = prefs.getDouble(_kLatKey);
      final lng = prefs.getDouble(_kLngKey);
      if (lat != null && lng != null) {
        _cachedCoords = LatLng(lat, lng);
      }
    } catch (_) {
      // Ignorar errores de almacenamiento (por ejemplo en pruebas unitarias).
    }
    return _cachedCoords;
  }

  /// Guarda las coordenadas más recientes en memoria y en SharedPreferences.
  static Future<void> saveCoords(LatLng coords) async {
    _cachedCoords = coords;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kLatKey, coords.latitude);
      await prefs.setDouble(_kLngKey, coords.longitude);
    } catch (_) {
      // Ignorar errores de almacenamiento.
    }
  }

  /// Guarda el nombre de la ciudad detectada para priorizar búsquedas locales.
  static Future<void> saveCityHint(String? city) async {
    final trimmed = city?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    _cachedCity = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCityKey, trimmed);
    } catch (_) {
      // Ignorar errores de almacenamiento.
    }
  }

  /// Obtiene la ubicación actual del dispositivo mediante GPS/red.
  static Future<DeviceLocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        final fallback = _cachedCoords ?? await loadSavedCoords();
        return DeviceLocationResult(
          coords: fallback,
          errorMessage:
              'Activa el GPS / ubicación del dispositivo para detectar tu posición actual.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!requestPermission) {
          final fallback = _cachedCoords ?? await loadSavedCoords();
          return DeviceLocationResult(
            coords: fallback,
            errorMessage: 'Permiso de ubicación pendiente.',
          );
        }
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          final fallback = _cachedCoords ?? await loadSavedCoords();
          return DeviceLocationResult(
            coords: fallback,
            errorMessage:
                'Permiso de ubicación denegado. Puedes seleccionar el punto manualmente en el mapa.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        final fallback = _cachedCoords ?? await loadSavedCoords();
        return DeviceLocationResult(
          coords: fallback,
          errorMessage:
              'El permiso de ubicación está bloqueado. Actívalo en los ajustes del teléfono.',
        );
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } on TimeoutException {
        position = await Geolocator.getLastKnownPosition();
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }

      if (position != null) {
        final coords = LatLng(position.latitude, position.longitude);
        await saveCoords(coords);
        return DeviceLocationResult(coords: coords);
      }

      final fallback = _cachedCoords ?? await loadSavedCoords();
      return DeviceLocationResult(
        coords: fallback,
        errorMessage:
            'No se pudo obtener una señal de ubicación precisa en este momento.',
      );
    } on MissingPluginException {
      final fallback = _cachedCoords ?? await loadSavedCoords();
      return DeviceLocationResult(
        coords: fallback,
        errorMessage: 'Servicio de ubicación no disponible en este entorno.',
      );
    } on PlatformException catch (e) {
      final fallback = _cachedCoords ?? await loadSavedCoords();
      return DeviceLocationResult(
        coords: fallback,
        errorMessage:
            e.message ?? 'No se pudo obtener la ubicación del dispositivo.',
      );
    } catch (_) {
      final fallback = _cachedCoords ?? await loadSavedCoords();
      return DeviceLocationResult(
        coords: fallback,
        errorMessage: 'No se pudo obtener la ubicación actual.',
      );
    }
  }
}
