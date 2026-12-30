import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/map_tiles.dart';
import '../../core/widgets/common.dart';

/// Result of the map picker: coordinates plus the human-readable address.
class PickedPlace {
  const PickedPlace({required this.lat, required this.lng, required this.address, this.area = ''});
  final double lat;
  final double lng;
  final String address;
  final String area;
}

/// Zomato-style "drag the map, pin stays in the middle" location picker.
/// Uses OpenStreetMap tiles so it works without any Google API key.
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({
    super.key,
    this.initialLat,
    this.initialLng,
    this.initialAddress = '',
  });

  final double? initialLat;
  final double? initialLng;
  final String initialAddress;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final MapController _map = MapController();
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 8),
    headers: {'User-Agent': 'zomato-clone-demo/1.0'},
  ));

  late LatLng _center;
  String _address = '';
  String _area = '';
  bool _resolving = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _center = LatLng(
      widget.initialLat ?? AppConfig.defaultLat,
      widget.initialLng ?? AppConfig.defaultLng,
    );
    _address = widget.initialAddress;
    _reverseGeocode();
  }

  Future<void> _reverseGeocode() async {
    setState(() => _resolving = true);
    try {
      final res = await _dio.get(
        'https://nominatim.openstreetmap.org/reverse',
        queryParameters: {
          'format': 'jsonv2',
          'lat': _center.latitude,
          'lon': _center.longitude,
          'zoom': 18,
          'addressdetails': 1,
        },
      );
      final data = res.data as Map;
      final display = '${data['display_name'] ?? ''}';
      final addr = data['address'];
      final area = addr is Map
          ? [
              addr['road'] ?? addr['suburb'] ?? addr['neighbourhood'],
              addr['city'] ?? addr['town'] ?? addr['state_district'],
            ].where((e) => e != null).join(', ')
          : '';
      if (!mounted) return;
      setState(() {
        _address = display;
        _area = area;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _address = 'Lat ${_center.latitude.toStringAsFixed(5)}, '
            'Lng ${_center.longitude.toStringAsFixed(5)}';
      });
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Turn on location services';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw 'Location permission denied';
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      _center = LatLng(pos.latitude, pos.longitude);
      _map.move(_center, 17);
      await _reverseGeocode();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('Select delivery location'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppColors.primary)),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 16,
              minZoom: 4,
              maxZoom: 19,
              onPositionChanged: (position, hasGesture) {
                setState(() => _center = position.center);
              },
              onMapEvent: (event) {
                if (event is MapEventMoveEnd || event is MapEventFlingAnimationEnd) {
                  _reverseGeocode();
                }
              },
            ),
            children: [
              AppTileLayer(maxZoom: 19),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors',
                      onTap: () {}),
                ],
              ),
            ],
          ),
          // Fixed centre pin (the map moves underneath it, like Zomato)
          IgnorePointer(
            child: Align(
              alignment: const Alignment(0, -0.22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('Deliver here',
                        style: TextStyle(
                            color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                  ),
                  const Icon(Icons.location_on, size: 40, color: AppColors.primary),
                ],
              ),
            ),
          ),
          Positioned(
            right: 14,
            bottom: 220,
            child: FloatingActionButton.small(
              heroTag: 'my-location',
              backgroundColor: Colors.white,
              onPressed: _locating ? null : _useMyLocation,
              child: _locating
                  ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, color: AppColors.primary, size: 20),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 18)],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Your delivery address',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.place, size: 16, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _resolving
                              ? const Text('Finding address…',
                                  style: TextStyle(
                                      fontSize: 13, color: AppColors.textSecondary))
                              : Text(
                                  _area.isNotEmpty ? _area : _address,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13.5, fontWeight: FontWeight.w700),
                                ),
                        ),
                      ],
                    ),
                    if (_address.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 22),
                        child: Text(_address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11, color: AppColors.textTertiary, height: 1.35)),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _map.move(_center, 17),
                            icon: const Icon(Icons.center_focus_strong, size: 16),
                            label: const Text('Recentre'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.divider),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: AppButton(
                            label: 'Confirm location',
                            onPressed: _resolving
                                ? null
                                : () => Navigator.pop(
                                      context,
                                      PickedPlace(
                                        lat: _center.latitude,
                                        lng: _center.longitude,
                                        address: _address,
                                        area: _area,
                                      ),
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
