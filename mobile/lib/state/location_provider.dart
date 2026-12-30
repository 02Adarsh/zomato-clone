import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../core/api/api_client.dart';
import '../data/models/json_utils.dart';

import '../core/api/token_storage.dart';
import '../core/config.dart';

/// Keeps the delivery city the feed is scored against.
///
/// On first launch (or when the user taps "Use current location") the phone's
/// real GPS fix is matched to the nearest supported city, so the app opens on
/// the right city automatically — exactly like Zomato does.
class LocationProvider extends ChangeNotifier {
  static const List<Map<String, dynamic>> cities = [
    {'name': 'Patna', 'state': 'Bihar', 'lat': 25.6093, 'lng': 85.1235},
    {'name': 'Delhi', 'state': 'Delhi NCR', 'lat': 28.7041, 'lng': 77.1025},
    {'name': 'Gurugram', 'state': 'Haryana', 'lat': 28.4595, 'lng': 77.0266},
    {'name': 'Noida', 'state': 'Uttar Pradesh', 'lat': 28.5355, 'lng': 77.3910},
    {'name': 'Mumbai', 'state': 'Maharashtra', 'lat': 19.0760, 'lng': 72.8777},
    {'name': 'Pune', 'state': 'Maharashtra', 'lat': 18.5204, 'lng': 73.8567},
    {'name': 'Aurangabad', 'state': 'Maharashtra', 'lat': 19.8762, 'lng': 75.3433},
    {'name': 'Bengaluru', 'state': 'Karnataka', 'lat': 12.9716, 'lng': 77.5946},
    {'name': 'Hyderabad', 'state': 'Telangana', 'lat': 17.3850, 'lng': 78.4867},
    {'name': 'Chennai', 'state': 'Tamil Nadu', 'lat': 13.0827, 'lng': 80.2707},
    {'name': 'Kolkata', 'state': 'West Bengal', 'lat': 22.5726, 'lng': 88.3639},
    {'name': 'Lucknow', 'state': 'Uttar Pradesh', 'lat': 26.8467, 'lng': 80.9462},
    {'name': 'Kanpur', 'state': 'Uttar Pradesh', 'lat': 26.4499, 'lng': 80.3319},
    {'name': 'Ahmedabad', 'state': 'Gujarat', 'lat': 23.0225, 'lng': 72.5714},
    {'name': 'Jaipur', 'state': 'Rajasthan', 'lat': 26.9124, 'lng': 75.7873},
    {'name': 'Chandigarh', 'state': 'Punjab', 'lat': 30.7333, 'lng': 76.7794},
  ];

  String city = 'Patna';
  double latitude = AppConfig.defaultLat;
  double longitude = AppConfig.defaultLng;
  bool detecting = false;
  String? label;
  /// Human readable place for the GPS fix (street / area, city).
  String? currentAddress;
  bool autoDetected = false;
  String? locationError;

  Future<void> load() async {
    city = await TokenStorage.instance.city();
    _applyCity(city);
    notifyListeners();
  }

  void _applyCity(String name) {
    final match = cities.firstWhere(
      (c) => c['name'] == name,
      orElse: () => cities.first,
    );
    city = match['name'] as String;
    latitude = (match['lat'] as num).toDouble();
    longitude = (match['lng'] as num).toDouble();
  }

  /// Human readable place for a GPS fix — the backend resolves the nearest
  /// known locality, so "Current location" shows your area instead of the
  /// saved address.
  Future<String?> _reverseGeocode(Position position) async {
    try {
      final data = asMap(await ApiClient.instance.get(
        '/geo/reverse/',
        query: {'lat': position.latitude, 'lng': position.longitude},
      ));
      final label = asString(data['label']).trim();
      return label.isEmpty ? null : label;
    } catch (_) {
      return null;
    }
  }

  Future<void> selectCity(Map<String, dynamic> cityMap) async {
    city = cityMap['name'] as String;
    latitude = (cityMap['lat'] as num).toDouble();
    longitude = (cityMap['lng'] as num).toDouble();
    label = null;
    currentAddress = null;
    autoDetected = false;
    await TokenStorage.instance.setCity(city);
    notifyListeners();
  }

  /// Nearest supported city for a GPS fix (haversine, km).
  static Map<String, dynamic> nearestCity(double lat, double lng) {
    var best = cities.first;
    var bestDistance = double.infinity;
    for (final candidate in cities) {
      final d = _distanceKm(lat, lng,
          (candidate['lat'] as num).toDouble(), (candidate['lng'] as num).toDouble());
      if (d < bestDistance) {
        bestDistance = d;
        best = candidate;
      }
    }
    return best;
  }

  static double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371.0;
    double rad(double deg) => deg * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLon / 2), 2);
    return 2 * earthRadius * math.asin(math.min(1.0, math.sqrt(a)));
  }

  /// Asks for permission, reads the GPS fix and auto-selects the nearest city.
  /// Returns true when a city was picked from the device location.
  Future<bool> useCurrentLocation({bool silent = false}) async {
    detecting = true;
    locationError = null;
    notifyListeners();
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        locationError = 'Turn on GPS to auto-detect your city';
        return false;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        locationError = 'Location permission denied';
        return false;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      ).timeout(const Duration(seconds: 12));
      final match = nearestCity(position.latitude, position.longitude);
      city = match['name'] as String;
      latitude = position.latitude;
      longitude = position.longitude;
      label = 'Current location';
      autoDetected = true;
      currentAddress = await _reverseGeocode(position);
      await TokenStorage.instance.setCity(city);
      return true;
    } catch (_) {
      locationError ??= 'Could not detect your location';
      return false;
    } finally {
      detecting = false;
      notifyListeners();
    }
  }

  /// Called once on startup: only auto-detects when the user never picked a
  /// city, so a deliberate choice is never overwritten.
  Future<void> autoDetectIfNeeded() async {
    final saved = await TokenStorage.instance.cityOrNull();
    if (saved != null && saved.isNotEmpty) return;
    await useCurrentLocation(silent: true);
  }

  /// Explicit "locate me" from the city sheet.
  Future<bool> locateAndSelect() => useCurrentLocation();
}
