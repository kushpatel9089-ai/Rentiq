import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Result returned when detecting the user's current GPS city & locality.
class DetectedLocation {
  const DetectedLocation({
    required this.latitude,
    required this.longitude,
    required this.city,
    this.locality = '',
    this.state = '',
    this.displayAddress = '',
  });

  final double latitude;
  final double longitude;
  final String city;
  final String locality;
  final String state;
  final String displayAddress;

  /// Friendly compact subtitle shown under "Use current location".
  String get subtitleLabel {
    if (displayAddress.trim().isNotEmpty) return displayAddress.trim();
    final parts = [
      if (locality.trim().isNotEmpty) locality.trim(),
      if (city.trim().isNotEmpty) city.trim(),
      if (state.trim().isNotEmpty && state.trim() != city.trim()) state.trim(),
    ];
    return parts.join(', ');
  }
}

class LocationServiceException implements Exception {
  const LocationServiceException(this.message, {this.code = 'ERROR'});
  final String message;
  final String code;

  @override
  String toString() => message;
}

/// Zero-dependency current location detector using native Android
/// `LocationManager` + `Geocoder` with OpenStreetMap Nominatim HTTPS fallback.
abstract final class LocationService {
  static const MethodChannel _channel = MethodChannel('com.rentiq.rentiq/device');

  static Future<void> openAppSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('openAppSettings');
    } catch (_) {}
  }

  static Future<void> openLocationSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('openLocationSettings');
    } catch (_) {}
  }

  static Future<DetectedLocation> detectCurrentLocation() async {
    if (kIsWeb) {
      throw const LocationServiceException(
        'Automatic GPS detection is available in the Android app. Please search or pick your city below.',
        code: 'WEB_UNSUPPORTED',
      );
    }
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw const LocationServiceException(
        'Please search or pick your city from the list below.',
        code: 'PLATFORM_UNSUPPORTED',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getCurrentLocation',
      );
      if (raw == null) {
        throw const LocationServiceException(
          'Unable to detect your location. Please try again.',
          code: 'EMPTY_RESULT',
        );
      }

      final lat = (raw['latitude'] as num?)?.toDouble() ?? 0;
      final lon = (raw['longitude'] as num?)?.toDouble() ?? 0;
      var city = raw['city']?.toString().trim() ?? '';
      var locality = raw['locality']?.toString().trim() ?? '';
      var state = raw['state']?.toString().trim() ?? '';
      var displayAddress = raw['displayAddress']?.toString().trim() ?? '';

      // Fallback to free OpenStreetMap Nominatim reverse geocoding when Android
      // Geocoder is absent/offline or omits the city name.
      if (city.isEmpty && (lat != 0 || lon != 0)) {
        final fallback = await _reverseGeocodeNominatim(lat, lon);
        if (fallback != null) {
          city = fallback.city;
          if (locality.isEmpty) locality = fallback.locality;
          if (state.isEmpty) state = fallback.state;
          if (displayAddress.isEmpty) displayAddress = fallback.displayAddress;
        }
      }

      if (city.isEmpty) {
        throw const LocationServiceException(
          'Detected coordinates, but could not resolve a city name. Please select your city below.',
          code: 'NO_CITY',
        );
      }

      return DetectedLocation(
        latitude: lat,
        longitude: lon,
        city: normalizeIndianCityName(city),
        locality: locality,
        state: state,
        displayAddress: displayAddress,
      );
    } on PlatformException catch (e) {
      throw LocationServiceException(
        switch (e.code) {
          'PERMISSION_DENIED' =>
            'Location permission denied. Allow location access or pick a city below.',
          'PERMISSION_DENIED_FOREVER' =>
            'Location permission is disabled in Settings. Enable it or pick your city below.',
          'LOCATION_DISABLED' =>
            'Please turn on GPS / Location services and try again.',
          'TIMEOUT' =>
            'Location detection timed out. Please try again or pick your city manually.',
          _ => e.message ?? 'Could not detect your current location.',
        },
        code: e.code,
      );
    }
  }

  /// Normalizes common geocoder city aliases (e.g. "Bangalore" -> "Bengaluru").
  static String normalizeIndianCityName(String raw) {
    final cleaned = raw.trim();
    final lower = cleaned.toLowerCase();
    if (lower == 'bangalore' || lower == 'bengaluru urban') return 'Bengaluru';
    if (lower == 'bombay' || lower == 'greater mumbai') return 'Mumbai';
    if (lower == 'calcutta') return 'Kolkata';
    if (lower == 'madras') return 'Chennai';
    if (lower == 'gurgaon') return 'Gurugram';
    if (lower == 'new delhi' || lower == 'delhi') return 'Delhi NCR';
    if (lower == 'trivandrum') return 'Thiruvananthapuram';
    if (lower == 'cochin') return 'Kochi';
    return cleaned;
  }

  static Future<DetectedLocation?> _reverseGeocodeNominatim(
    double lat,
    double lon,
  ) async {
    try {
      final uri = Uri.https(
        'nominatim.openstreetmap.org',
        '/reverse',
        {
          'format': 'jsonv2',
          'lat': lat.toStringAsFixed(6),
          'lon': lon.toStringAsFixed(6),
          'zoom': '14',
          'addressdetails': '1',
        },
      );
      final resp = await http
          .get(
            uri,
            headers: const {
              'User-Agent': 'RentiqApp/1.0 (https://rentiq-app-8220f.web.app)',
            },
          )
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200 || resp.body.isEmpty) return null;
      final data = jsonDecode(resp.body);
      if (data is! Map<String, dynamic>) return null;
      final addr = (data['address'] as Map?)?.cast<String, dynamic>() ?? const {};
      final city = (addr['city'] ??
              addr['town'] ??
              addr['county'] ??
              addr['state_district'] ??
              addr['state'] ??
              '')
          .toString()
          .trim();
      final locality = (addr['suburb'] ??
              addr['neighbourhood'] ??
              addr['road'] ??
              addr['village'] ??
              '')
          .toString()
          .trim();
      final state = (addr['state'] ?? '').toString().trim();
      final country = (addr['country'] ?? 'India').toString().trim();
      final display = [locality, city, country]
          .where((p) => p.isNotEmpty)
          .toSet()
          .join(', ');
      return DetectedLocation(
        latitude: lat,
        longitude: lon,
        city: city,
        locality: locality,
        state: state,
        displayAddress: display,
      );
    } catch (_) {
      return null;
    }
  }
}
