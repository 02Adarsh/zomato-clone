import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/json_utils.dart';
import '../../state/auth_provider.dart';

/// Delivery partner (rider) app: the phone that actually streams GPS.
///
/// Every position it reads is POSTed to `/delivery/partners/location/`, which the
/// backend stores as an OrderTrackPoint — the customer's Track screen picks it up
/// on its next poll and animates the bike.
class RiderScreen extends StatefulWidget {
  const RiderScreen({super.key});

  @override
  State<RiderScreen> createState() => _RiderScreenState();
}

class _RiderScreenState extends State<RiderScreen> {
  final _api = ApiClient.instance;
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;

  StreamSubscription<Position>? _positionSub;
  Timer? _poll;

  bool _sharing = false;
  Position? _lastPosition;
  DateTime? _lastSentAt;
  String? _gpsError;
  int _sentCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final data = await _api.get('/orders/', query: {'page_size': 30});
      final results = asMap(data)['results'];
      final list = (results is List ? results : const [])
          .map((e) => asMap(e))
          .where((o) => !['delivered', 'cancelled', 'refunded'].contains('${o['status']}'))
          .toList();
      if (!mounted) return;
      setState(() {
        _orders = list;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _act(int orderId, String action, String label) async {
    try {
      await _api.post('/orders/$orderId/$action/');
      if (!mounted) return;
      AppSnack.show(context, label);
      await _load(silent: true);
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  /// Zomato/Swiggy style: the rider must type the customer's delivery OTP.
  Future<void> _askOtp(int orderId, Map<String, dynamic> order) async {
    final controller = TextEditingController();
    final otp = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delivery OTP'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ask the customer for the 4-digit OTP — ${order['delivery_name'] ?? ''}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(hintText: '••••', counterText: ''),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Verify & deliver'),
          ),
        ],
      ),
    );
    if (otp == null || otp.isEmpty || !mounted) return;
    setState(() => _loading = true);
    try {
      await _api.post('/orders/$orderId/verify_delivery_otp/', data: {'otp': otp});
      if (!mounted) return;
      AppSnack.show(context, 'Delivered · OTP verified ✅');
      await _load(silent: true);
    } catch (e) {
      if (mounted) {
        AppSnack.show(context, e.toString(), error: true);
        setState(() => _loading = false);
      }
    }
  }

  // ---------------------------------------------------------------- GPS part
  Future<void> _toggleSharing() async {
    if (_sharing) {
      await _positionSub?.cancel();
      _positionSub = null;
      setState(() => _sharing = false);
      return;
    }
    setState(() => _gpsError = null);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Location services are off — turn on GPS in your phone settings.';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw 'Location permission was denied — Settings → Apps → Zomato → Location → Allow.';
      }

      final settings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8, // metres
      );
      _positionSub = Geolocator.getPositionStream(locationSettings: settings)
          .listen(_onPosition, onError: (Object e) {
        if (mounted) setState(() => _gpsError = e.toString());
      });

      // Send the first fix immediately so the customer map is never empty.
      final first = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      await _onPosition(first);

      if (mounted) setState(() => _sharing = true);
    } catch (e) {
      if (mounted) setState(() => _gpsError = e.toString());
    }
  }

  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _onPosition(Position position) async {
    if (!mounted) return;
    setState(() => _lastPosition = position);
    // Throttle: at most one POST every 5 seconds.
    if (DateTime.now().difference(_lastPush).inSeconds < 5) return;
    _lastPush = DateTime.now();
    try {
      await _api.post('/delivery/partners/location/', data: {
        'latitude': position.latitude,
        'longitude': position.longitude,
      });
      if (!mounted) return;
      setState(() {
        _lastSentAt = DateTime.now();
        _sentCount++;
        _gpsError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _gpsError = 'Send failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Rider · Deliveries'),
            Text(auth.user?.name ?? 'Delivery partner',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ],
        ),
        actions: [
          IconButton(onPressed: () => _load(), icon: const Icon(Icons.refresh, size: 20)),
          IconButton(
            onPressed: () => context.read<AuthProvider>().logout(),
            icon: const Icon(Icons.logout, size: 20),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
          children: [
            _gpsCard(),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (_error != null)
              EmptyState(
                emoji: '⚠️',
                title: 'Could not load deliveries',
                message: _error!,
                actionLabel: 'Retry',
                onAction: _load,
              )
            else if (_orders.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: EmptyState(
                  emoji: '🛵',
                  title: 'No active deliveries',
                  message: 'It will appear here as soon as the restaurant marks the order ready.',
                ),
              )
            else
              for (final order in _orders) ...[
                _orderCard(order),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _gpsCard() {
    final pos = _lastPosition;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _sharing ? const Color(0xFFE9F7EF) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sharing ? const Color(0xFFB7E4C7) : AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_sharing ? Icons.gps_fixed : Icons.gps_off,
                  size: 18, color: _sharing ? AppColors.success : AppColors.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_sharing ? 'Live location sharing ON' : 'Share live location',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    Text(
                      _sharing
                          ? 'The customer can see your live bike location · $_sentCount updates sent'
                          : 'Turn this on so the customer can track your bike live',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _sharing,
                activeColor: AppColors.success,
                onChanged: (_) => _toggleSharing(),
              ),
            ],
          ),
          if (pos != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.divider),
              ),
              child: Row(
                children: [
                  const Icon(Icons.my_location, size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}'
                      '  ·  ±${pos.accuracy.toStringAsFixed(0)}m',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (_lastSentAt != null)
                    Text(
                      'sent ${_lastSentAt!.hour.toString().padLeft(2, '0')}:'
                      '${_lastSentAt!.minute.toString().padLeft(2, '0')}:'
                      '${_lastSentAt!.second.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 10, color: AppColors.textTertiary),
                    ),
                ],
              ),
            ),
          ],
          if (_gpsError != null) ...[
            const SizedBox(height: 8),
            Text(_gpsError!,
                style: const TextStyle(fontSize: 11, color: AppColors.primary, height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _orderCard(Map<String, dynamic> order) {
    final status = '${order['status']}';
    final items = order['items'] is List ? order['items'] as List : const [];
    final id = (order['id'] as num).toInt();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${order['order_number']}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('${order['status_label'] ?? status}',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${order['restaurant_name'] ?? ''} → ${order['delivery_name'] ?? 'Customer'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          Text('${items.length} items · ${Formatters.money(double.tryParse('${order['total'] ?? 0}') ?? 0)}'
              ' · ${'${order['payment_method'] ?? ''}'.toUpperCase()}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          const SizedBox(height: 10),
          Row(
            children: [
              if (status == 'ready' || status == 'accepted' || status == 'preparing')
                Expanded(
                  child: _btn('Picked up', () => _act(id, 'picked_up', 'Picked up')),
                ),
              if (status == 'picked_up') ...[
                Expanded(
                  child: _btn('Out for delivery',
                      () => _act(id, 'out_for_delivery', 'Out for delivery')),
                ),
              ],
              if (status == 'out_for_delivery')
                Expanded(
                  child: _btn('Mark delivered', () => _askOtp(id, order)),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.push('/track/$id'),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Map',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _btn(String label, VoidCallback onTap) {
    return SizedBox(
      height: 40,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: EdgeInsets.zero,
        ),
        child: Text(label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
      ),
    );
  }
}
