import CoreLocation
import Flutter
import MapKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeGeocoderPlugin") {
      NativeGeocoderPlugin.register(with: registrar)
    }
  }
}

/// Plugin nativo de búsqueda de direcciones y geocodificación inversa usando
/// Apple MapKit (MKLocalSearch) y CoreLocation (CLGeocoder), con soporte real
/// para números exteriores de casas, colonias y lugares en México.
final class NativeGeocoderPlugin: NSObject, FlutterPlugin {
  private var activeSearch: MKLocalSearch?
  private let geocoder = CLGeocoder()

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "moemroscas/native_geocoder",
      binaryMessenger: registrar.messenger()
    )
    let instance = NativeGeocoderPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "searchPlaces":
      handleSearchPlaces(call: call, result: result)
    case "reverseGeocode":
      handleReverseGeocode(call: call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleSearchPlaces(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let rawQuery = args["query"] as? String else {
      result([])
      return
    }
    let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    if query.isEmpty {
      result([])
      return
    }

    let lat = (args["lat"] as? NSNumber)?.doubleValue
    let lng = (args["lng"] as? NSNumber)?.doubleValue
    let limit = (args["limit"] as? NSNumber)?.intValue ?? 8

    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = query
    var circularRegion: CLRegion?

    if let lat = lat, let lng = lng {
      let center = CLLocationCoordinate2D(latitude: lat, longitude: lng)
      request.region = MKCoordinateRegion(
        center: center,
        latitudinalMeters: 35_000,
        longitudinalMeters: 35_000
      )
      circularRegion = CLCircularRegion(
        center: center,
        radius: 35_000,
        identifier: "search_proximity"
      )
    }

    activeSearch?.cancel()
    let search = MKLocalSearch(request: request)
    activeSearch = search

    search.start { [weak self] response, _ in
      guard let self = self else {
        result([])
        return
      }

      if let items = response?.mapItems, !items.isEmpty {
        let mapped = items.prefix(limit).compactMap { item in
          self.serializeMapItem(item)
        }
        if !mapped.isEmpty {
          result(mapped)
          return
        }
      }

      // Respaldo con CLGeocoder para domicilios muy específicos con número exterior
      self.geocoder.cancelGeocode()
      let locale = Locale(identifier: "es_MX")
      self.geocoder.geocodeAddressString(
        query,
        in: circularRegion,
        preferredLocale: locale
      ) { placemarks, _ in
        guard let placemarks = placemarks, !placemarks.isEmpty else {
          result([])
          return
        }
        let mapped = placemarks.prefix(limit).compactMap { pm in
          self.serializePlacemark(pm, placeName: nil)
        }
        result(mapped)
      }
    }
  }

  private func handleReverseGeocode(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let lat = (args["lat"] as? NSNumber)?.doubleValue,
          let lng = (args["lng"] as? NSNumber)?.doubleValue else {
      result(nil)
      return
    }

    let location = CLLocation(latitude: lat, longitude: lng)
    let reverseGeocoder = CLGeocoder()
    let locale = Locale(identifier: "es_MX")
    reverseGeocoder.reverseGeocodeLocation(location, preferredLocale: locale) { placemarks, _ in
      guard let pm = placemarks?.first else {
        result(nil)
        return
      }
      let serialized = self.serializePlacemark(pm, placeName: nil)
      result(serialized)
    }
  }

  private func serializeMapItem(_ item: MKMapItem) -> [String: Any]? {
    return serializePlacemark(item.placemark, placeName: item.name)
  }

  private func serializePlacemark(_ pm: CLPlacemark, placeName: String?) -> [String: Any]? {
    guard let loc = pm.location else { return nil }

    let street = (pm.thoroughfare ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let house = (pm.subThoroughfare ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let colonia = (pm.subLocality ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let city = (pm.locality ?? pm.subAdministrativeArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let state = (pm.administrativeArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let postalCode = (pm.postalCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let countryCode = (pm.isoCountryCode ?? "").uppercased()
    let rawName = (placeName ?? pm.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

    var streetLine = ""
    if !street.isEmpty && !house.isEmpty {
      streetLine = "\(street) \(house)"
    } else if !street.isEmpty {
      streetLine = street
    } else if !rawName.isEmpty {
      streetLine = rawName
    }

    let title: String
    if !rawName.isEmpty &&
       !streetLine.isEmpty &&
       rawName.lowercased() != streetLine.lowercased() &&
       rawName.lowercased() != street.lowercased() &&
       !rawName.lowercased().contains(streetLine.lowercased()) {
      title = "\(rawName) · \(streetLine)"
    } else if !streetLine.isEmpty {
      title = streetLine
    } else if !colonia.isEmpty {
      title = colonia
    } else if !city.isEmpty {
      title = city
    } else {
      return nil
    }

    var subParts: [String] = []
    if !colonia.isEmpty && colonia.lowercased() != title.lowercased() {
      subParts.append(colonia)
    }
    if !city.isEmpty && city.lowercased() != colonia.lowercased() && city.lowercased() != title.lowercased() {
      subParts.append(city)
    }
    if !state.isEmpty && state.lowercased() != city.lowercased() {
      subParts.append(state)
    }
    if !postalCode.isEmpty {
      subParts.append("CP \(postalCode)")
    }

    var fullParts: [String] = []
    if !streetLine.isEmpty {
      fullParts.append(streetLine)
    } else {
      fullParts.append(title)
    }
    if !colonia.isEmpty && !fullParts.contains(where: { $0.caseInsensitiveCompare(colonia) == .orderedSame }) {
      fullParts.append(colonia)
    }
    if !city.isEmpty && !fullParts.contains(where: { $0.caseInsensitiveCompare(city) == .orderedSame }) {
      fullParts.append(city)
    }
    if !state.isEmpty && !fullParts.contains(where: { $0.caseInsensitiveCompare(state) == .orderedSame }) {
      fullParts.append(state)
    }

    return [
      "title": title,
      "subtitle": subParts.isEmpty ? "México" : subParts.joined(separator: ", "),
      "fullAddress": fullParts.joined(separator: ", "),
      "lat": loc.coordinate.latitude,
      "lng": loc.coordinate.longitude,
      "city": city,
      "state": state,
      "countryCode": countryCode,
      "hasHouseNumber": !house.isEmpty,
    ]
  }
}
