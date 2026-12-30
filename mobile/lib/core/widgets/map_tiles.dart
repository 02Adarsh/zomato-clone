import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Map tiles with an automatic fallback cisn.
///
/// Free raster providers keep changing their rules (OSM blocks datacenter IPs,
/// CARTO started watermarking without a key), so if a provider starts failing we
/// silently switch to the next one instead of showing a grey box.
///
/// Order: OpenStreetMap → OSM France → OpenTopoMap.
/// Want a commercial look later? Drop in a MapTiler / Thunderforest key by
/// adding `?key=YOUR_KEY` to the urlTemplate of a new provider below.
class AppTileLayer extends StatefulWidget {
  const AppTileLayer({super.key, this.maxZoom = 19});

  final double maxZoom;

  @override
  State<AppTileLayer> createState() => _AppTileLayerState();
}

class _AppTileLayerState extends State<AppTileLayer> {
  static const _providers = [
    (
      url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      subdomains: <String>[],
      label: 'OpenStreetMap',
    ),
    (
      url: 'https://{s}.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png',
      subdomains: <String>['a', 'b', 'c'],
      label: 'OSM France',
    ),
    (
      url: 'https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png',
      subdomains: <String>['a', 'b', 'c'],
      label: 'OpenTopoMap',
    ),
  ];

  int _index = 0;
  int _errors = 0;

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    _errors++;
    // three failures in a row means this provider is blocked for us
    if (_errors >= 3 && _index < _providers.length - 1) {
      if (!mounted) return;
      setState(() {
        _index++;
        _errors = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = _providers[_index];
    return TileLayer(
      // ignore: deprecated_member_use_from_same_package
      key: ValueKey('tiles-$_index'),
      urlTemplate: provider.url,
      subdomains: provider.subdomains,
      userAgentPackageName: 'com.zomatoclone.zomato_clone',
      maxZoom: widget.maxZoom,
      errorTileCallback: _onTileError,
      tileProvider: NetworkTileProvider(),
    );
  }
}
