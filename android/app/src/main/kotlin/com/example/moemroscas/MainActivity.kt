package com.example.moemroscas

import android.location.Address
import android.location.Geocoder
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "moemroscas/native_geocoder"
    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "searchPlaces" -> handleSearchPlaces(call, result)
                    "reverseGeocode" -> handleReverseGeocode(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleSearchPlaces(call: MethodCall, result: MethodChannel.Result) {
        if (!Geocoder.isPresent()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        val query = (call.argument<String>("query") ?: "").trim()
        if (query.isEmpty()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }
        val lat = call.argument<Double>("lat")
        val lng = call.argument<Double>("lng")
        val limit = call.argument<Int>("limit") ?: 8
        val geocoder = Geocoder(this, Locale("es", "MX"))

        val delta = 0.35
        val hasBounds = lat != null && lng != null
        val lowerLeftLat = if (hasBounds) (lat!! - delta).coerceAtLeast(-90.0) else 0.0
        val lowerLeftLng = if (hasBounds) (lng!! - delta).coerceAtLeast(-180.0) else 0.0
        val upperRightLat = if (hasBounds) (lat!! + delta).coerceAtMost(90.0) else 0.0
        val upperRightLng = if (hasBounds) (lng!! + delta).coerceAtMost(180.0) else 0.0

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val listener = Geocoder.GeocodeListener { addresses ->
                val mapped = addresses.mapNotNull { serializeAddress(it) }
                mainHandler.post { result.success(mapped) }
            }
            try {
                if (hasBounds) {
                    geocoder.getFromLocationName(
                        query, limit,
                        lowerLeftLat, lowerLeftLng, upperRightLat, upperRightLng,
                        listener
                    )
                } else {
                    geocoder.getFromLocationName(query, limit, listener)
                }
            } catch (_: Exception) {
                result.success(emptyList<Map<String, Any>>())
            }
        } else {
            executor.execute {
                val mapped = try {
                    @Suppress("DEPRECATION")
                    val list = if (hasBounds) {
                        geocoder.getFromLocationName(
                            query, limit,
                            lowerLeftLat, lowerLeftLng, upperRightLat, upperRightLng
                        )
                    } else {
                        geocoder.getFromLocationName(query, limit)
                    }
                    list?.mapNotNull { serializeAddress(it) } ?: emptyList()
                } catch (_: Exception) {
                    emptyList()
                }
                mainHandler.post { result.success(mapped) }
            }
        }
    }

    private fun handleReverseGeocode(call: MethodCall, result: MethodChannel.Result) {
        if (!Geocoder.isPresent()) {
            result.success(null)
            return
        }
        val lat = call.argument<Double>("lat")
        val lng = call.argument<Double>("lng")
        if (lat == null || lng == null) {
            result.success(null)
            return
        }
        val geocoder = Geocoder(this, Locale("es", "MX"))

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                geocoder.getFromLocation(lat, lng, 1) { addresses ->
                    val first = addresses.firstOrNull()?.let { serializeAddress(it) }
                    mainHandler.post { result.success(first) }
                }
            } catch (_: Exception) {
                result.success(null)
            }
        } else {
            executor.execute {
                val first = try {
                    @Suppress("DEPRECATION")
                    geocoder.getFromLocation(lat, lng, 1)?.firstOrNull()?.let { serializeAddress(it) }
                } catch (_: Exception) {
                    null
                }
                mainHandler.post { result.success(first) }
            }
        }
    }

    private fun serializeAddress(addr: Address): Map<String, Any>? {
        val street = (addr.thoroughfare ?: "").trim()
        val house = (addr.subThoroughfare ?: "").trim()
        val colonia = (addr.subLocality ?: "").trim()
        val city = (addr.locality ?: addr.subAdminArea ?: "").trim()
        val state = (addr.adminArea ?: "").trim()
        val postal = (addr.postalCode ?: "").trim()
        val countryCode = (addr.countryCode ?: "").uppercase()
        val line0 = (if (addr.maxAddressLineIndex >= 0) addr.getAddressLine(0) else null)?.trim() ?: ""

        val streetLine = when {
            street.isNotEmpty() && house.isNotEmpty() -> "$street $house"
            street.isNotEmpty() -> street
            line0.isNotEmpty() -> line0.substringBefore(",").trim()
            else -> ""
        }
        val title = streetLine.ifEmpty { colonia.ifEmpty { city } }
        if (title.isEmpty()) return null

        val subParts = mutableListOf<String>()
        if (colonia.isNotEmpty() && !colonia.equals(title, ignoreCase = true)) subParts.add(colonia)
        if (city.isNotEmpty() && !city.equals(colonia, ignoreCase = true)) subParts.add(city)
        if (state.isNotEmpty() && !state.equals(city, ignoreCase = true)) subParts.add(state)
        if (postal.isNotEmpty()) subParts.add("CP $postal")

        val fullParts = mutableListOf<String>()
        fullParts.add(title)
        if (colonia.isNotEmpty() && fullParts.none { it.equals(colonia, ignoreCase = true) }) fullParts.add(colonia)
        if (city.isNotEmpty() && fullParts.none { it.equals(city, ignoreCase = true) }) fullParts.add(city)
        if (state.isNotEmpty() && fullParts.none { it.equals(state, ignoreCase = true) }) fullParts.add(state)

        return mapOf(
            "title" to title,
            "subtitle" to if (subParts.isEmpty()) "México" else subParts.joinToString(", "),
            "fullAddress" to fullParts.joinToString(", "),
            "lat" to addr.latitude,
            "lng" to addr.longitude,
            "city" to city,
            "state" to state,
            "countryCode" to countryCode,
            "hasHouseNumber" to house.isNotEmpty()
        )
    }
}
