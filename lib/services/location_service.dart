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

}

class DeviceLocationService {



  static Future<LatLng?> loadSavedCoords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (lat != null && lng != null) {
      }
  }

    try {
      final prefs = await SharedPreferences.getInstance();
  }

    try {
      final prefs = await SharedPreferences.getInstance();
  }

  static Future<DeviceLocationResult> getCurrentLocation({
    bool requestPermission = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
          errorMessage:
        );
      }

      var permission = await Geolocator.checkPermission();
        permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
          errorMessage:
        );
      }

      if (permission == LocationPermission.deniedForever) {
          errorMessage:
        );
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
      } catch (_) {
          position = await Geolocator.getLastKnownPosition();
        }

      final coords = LatLng(position.latitude, position.longitude);
      return DeviceLocationResult(coords: coords);
    } catch (_) {
      );
    }
  }
}
