import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/map_tiles.dart';
import '../../data/models/order.dart';

/// What the customer should see on the map right now (Zomato/Swiggy style).
enum TrackStage {
  cooking, // restaurant has the order, food being made
  packed, // ready, waiting for a rider
  onTheWay, // rider picked up, live GPS
  done, // delivered / cancelled
}

TrackStage stageFor(String status) {
  switch (status) {
    case 'ready':
      return TrackStage.packed;
    case 'picked_up':
    case 'out_for_delivery':
      return TrackStage.onTheWay;
    case 'delivered':
    case 'cancelled':
    case 'refunded':
      return TrackStage.done;
    default: // placed, accepted, preparing
      return TrackStage.cooking;
  }
}

/// Real map (OpenStreetMap, no API key) that changes with the order stage:
///
///  * cooking  → restaurant pulsing with a "khana ban raha is" animation,
///                no rider, no trail (rider location is private until pickup)
///  * packed   → restaurant shows a parcel, "rider assign ho raha is"
///  * onTheWay → rider 🛵 animates between GPS pings + breadcrumb trail
///  * done     → trail stays on screen with a green check
class LiveTrackingMap extends StatefulWidget {
  const LiveTrackingMap({super.key, required this.tracking, this.height = 250});

  final OrderTracking tracking;
  final double height;

  @override
  State<LiveTrackingMap> createState() => _LiveTrackingMapState();
}

class _LiveTrackingMapState extends State<LiveTrackingMap> with TickerProviderStateMixin {
  final MapController _map = MapController();
  late final AnimationController _anim;
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  LatLng? _from;
  LatLng? _to;
  LatLng? _rider;
  bool _fitted = false;
  TrackStage _stage = TrackStage.cooking;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..addListener(() {
        if (_from == null || _to == null) return;
        final t = Curves.easeInOut.transform(_anim.value);
        setState(() {
          _rider = LatLng(
            _from!.latitude + (_to!.latitude - _from!.latitude) * t,
            _from!.longitude + (_to!.longitude - _from!.longitude) * t,
          );
        });
      });
    _stage = stageFor(widget.tracking.status);
    _syncRider(animate: false);
  }

  @override
  void didUpdateWidget(covariant LiveTrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = stageFor(widget.tracking.status);
    if (next != _stage) {
      _stage = next;
      _fitted = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
    }
    _syncRider(animate: true);
  }

  @override
  void dispose() {
    _anim.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _syncRider({required bool animate}) {
    final rider = widget.tracking.rider;
    if (rider?.latitude == null || rider?.longitude == null) return;
    final next = LatLng(rider!.latitude!, rider.longitude!);
    if (!mounted || _stage != TrackStage.onTheWay) return;
    if (next.latitude == _rider?.latitude && next.longitude == _rider?.longitude) return;

    if (!animate || _rider == null) {
      setState(() {
        _rider = next;
        _from = next;
        _to = next;
      });
    } else {
      _from = _rider;
      _to = next;
      _anim.forward(from: 0);
    }

    if (!_fitted) {
      _fitted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
    }
  }

  LatLng? get _restaurant {
    final t = widget.tracking;
    if (t.restaurantLatitude == null || t.restaurantLongitude == null) return null;
    return LatLng(t.restaurantLatitude!, t.restaurantLongitude!);
  }

  LatLng? get _home {
    final t = widget.tracking;
    if (t.deliveryLatitude == null || t.deliveryLongitude == null) return null;
    return LatLng(t.deliveryLatitude!, t.deliveryLongitude!);
  }

  void _fitCamera() {
    final points = <LatLng>[
      if (_restaurant != null) _restaurant!,
      if (_home != null && _stage == TrackStage.onTheWay) _home!,
      if (_rider != null && _stage == TrackStage.onTheWay) _rider!,
    ];
    if (points.isEmpty) return;
    try {
      if (points.length == 1) {
        _map.move(points.first, 16.2);
      } else {
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(points),
            padding: const EdgeInsets.all(46),
            maxZoom: 16,
          ),
        );
      }
    } catch (_) {}
  }

  String _liveLabel() {
    final t = widget.tracking;
    if (_stage == TrackStage.cooking) return 'COOKING';
    if (_stage == TrackStage.packed) return 'PACKED';
    if (_stage == TrackStage.done) return 'DELIVERED';
    final at = t.rider?.updatedAt;
    if (at == null) return 'LIVE';
    final seconds = DateTime.now().difference(at).inSeconds;
    if (seconds <= 90) return seconds <= 2 ? 'LIVE · now' : 'LIVE · ${seconds}s ago';
    if (seconds < 3600) return 'LIVE · ${(seconds / 60).floor()}m ago';
    return 'LIVE';
  }

  @override
  Widget build(BuildContext context) {
    final trail = widget.tracking.trackPoints
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();
    final center = _rider ?? _restaurant ?? _home ?? const LatLng(25.6127, 85.1376);
    final showRider = _stage == TrackStage.onTheWay && _rider != null;

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 15.5,
                minZoom: 4,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.drag |
                      InteractiveFlag.pinchZoom |
                      InteractiveFlag.doubleTapZoom,
                ),
              ),
              children: [
                AppTileLayer(maxZoom: 19),
                if (showRider && trail.length > 1)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: trail,
                        strokeWidth: 4.5,
                        color: AppColors.primary.withValues(alpha: 0.85),
                        borderStrokeWidth: 1,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                if (showRider && _home != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [_rider!, _home!],
                        strokeWidth: 3,
                        color: const Color(0xFF3C4043).withValues(alpha: 0.45),
                        pattern: const StrokePattern.dotted(spacingFactor: 2.2),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_restaurant != null)
                      Marker(
                        point: _restaurant!,
                        width: 76,
                        height: 76,
                        child: _RestaurantPin(
                          stage: _stage,
                          pulse: _pulse,
                        ),
                      ),
                    if (_home != null && _stage != TrackStage.cooking)
                      Marker(
                        point: _home!,
                        width: 44,
                        height: 44,
                        child: const _Pin(emoji: '🏠', color: Color(0xFF2E7D32)),
                      ),
                    if (showRider)
                      Marker(
                        point: _rider!,
                        width: 50,
                        height: 50,
                        child: const _RiderMarker(),
                      ),
                  ],
                ),
              ],
            ),
            // stage badge
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 6)],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _BlinkingDot(active: _stage != TrackStage.done),
                    const SizedBox(width: 6),
                    Text(
                      _liveLabel(),
                      style: const TextStyle(
                          fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 0.6),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 10,
              top: 10,
              child: GestureDetector(
                onTap: _fitCamera,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 6)],
                  ),
                  child: const Icon(Icons.center_focus_strong,
                      size: 16, color: AppColors.textPrimary),
                ),
              ),
            ),
            // attribution — required by the tile providers
            Positioned(
              right: 4,
              bottom: 34,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                color: Colors.white.withValues(alpha: 0.72),
                child: const Text('© OpenStreetMap · CARTO',
                    style: TextStyle(fontSize: 7.5, color: Color(0xFF5F6368))),
              ),
            ),
            // stage strip at the bottom of the map
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                color: Colors.white.withValues(alpha: 0.94),
                child: Row(
                  children: [
                    Text(_stageEmoji(), style: const TextStyle(fontSize: 15)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _stageCaption(),
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _stageEmoji() {
    switch (_stage) {
      case TrackStage.cooking:
        return '🍳';
      case TrackStage.packed:
        return '🛍️';
      case TrackStage.onTheWay:
        return '🛵';
      case TrackStage.done:
        return '✅';
    }
  }

  String _stageCaption() {
    final t = widget.tracking;
    switch (_stage) {
      case TrackStage.cooking:
        if (t.status == 'placed') {
          return 'Order sent to the restaurant — cooking starts as soon as they accept';
        }
        if (t.status == 'accepted') {
          return '${t.restaurantName} accepted your order — the kitchen is warming up';
        }
        final eta = t.etaMinutes > 0 ? 'approx ${t.etaMinutes} min' : 'in a moment';
        return 'Your food is being prepared at ${t.restaurantName} · $eta';
      case TrackStage.packed:
        return 'Food packed — assigning a rider';
      case TrackStage.onTheWay:
        final rider = t.rider?.name ?? 'Rider';
        final eta = t.etaMinutes > 0 ? '${t.etaMinutes} min' : 'arriving now';
        return '$rider is on the way · $eta · live bike location';
      case TrackStage.done:
        return 'Order delivered — enjoy your food!';
    }
  }
}

/// Restaurant marker that animates while the kitchen is working.
class _RestaurantPin extends StatelessWidget {
  const _RestaurantPin({required this.stage, required this.pulse});

  final TrackStage stage;
  final AnimationController pulse;

  @override
  Widget build(BuildContext context) {
    final cooking = stage == TrackStage.cooking || stage == TrackStage.packed;
    final emoji = stage == TrackStage.packed ? '🛍️' : '🏪';

    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) {
        final t = pulse.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (cooking) ...[
              // two expanding rings = "kitchen is working" radar feel
              Container(
                width: 40 + 34 * t,
                height: 40 + 34 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: 0.18 * (1 - t)),
                ),
              ),
              Container(
                width: 40 + 22 * ((t + 0.5) % 1),
                height: 40 + 22 * ((t + 0.5) % 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFFC107).withValues(alpha: 0.16 * (1 - ((t + 0.5) % 1))),
                ),
              ),
            ],
            child!,
          ],
        );
      },
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFFFC107), width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6)],
        ),
        child: Center(child: Text(emoji, style: const TextStyle(fontSize: 19))),
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.emoji, required this.color});
  final String emoji;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6)],
      ),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 18))),
    );
  }
}

class _RiderMarker extends StatelessWidget {
  const _RiderMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
        ),
        Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x44E23744), blurRadius: 8)],
          ),
          child: const Center(child: Text('🛵', style: TextStyle(fontSize: 16))),
        ),
      ],
    );
  }
}

class _BlinkingDot extends StatefulWidget {
  const _BlinkingDot({required this.active});
  final bool active;

  @override
  State<_BlinkingDot> createState() => _BlinkingDotState();
}

class _BlinkingDotState extends State<_BlinkingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: widget.active
          ? Tween<double>(begin: 0.35, end: 1).animate(_c)
          : const AlwaysStoppedAnimation(0.5),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: widget.active ? AppColors.success : AppColors.textTertiary,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
