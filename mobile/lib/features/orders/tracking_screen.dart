import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../state/order_provider.dart';
import 'live_tracking_map.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  Timer? _poll;
  Order? _order;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    final provider = context.read<OrderProvider>();
    if (!silent) setState(() => _loading = true);
    await provider.loadTracking(widget.orderId);
    try {
      final order = await provider.orderDetail(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _loading = false;
      });
      if (!order.isActive) _poll?.cancel();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracking = context.watch<OrderProvider>().tracking;
    final order = _order;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Text(order != null ? '#${order.orderNumber}' : 'Track order'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _refresh(),
          ),
        ],
      ),
      body: _loading && tracking == null
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : tracking == null
              ? ErrorView(
                  message: context.read<OrderProvider>().error ?? 'Could not load tracking',
                  onRetry: _refresh,
                )
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: [
                      _statusCard(tracking, order),
                      const SizedBox(height: 10),
                      if (tracking.rider != null) ...[
                        _riderCard(tracking),
                        const SizedBox(height: 10),
                      ],
                      _mapPreview(tracking),
                      const SizedBox(height: 10),
                      _timelineCard(tracking),
                      const SizedBox(height: 10),
                      if (order != null) _billCard(order),
                      const SizedBox(height: 10),
                      if (tracking.otp.isNotEmpty && tracking.isActive)
                        _otpCard(tracking.otp),
                      const SizedBox(height: 14),
                      if (order != null && order.canCancel)
                        OutlinedButton.icon(
                          onPressed: () => _cancelOrder(order),
                          icon: const Icon(Icons.cancel_outlined, size: 18),
                          label: const Text('Cancel order'),
                        ),
                      if (order != null && !tracking.isActive) ...[
                        const SizedBox(height: 10),
                        AppButton(
                          label: 'Rate your experience',
                          icon: Icons.star_outline,
                          onPressed: () => _rateOrder(order),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await context.read<OrderProvider>().reorder(order.id);
                            if (!context.mounted) return;
                            context.push('/cart');
                          },
                          icon: const Icon(Icons.replay, size: 18),
                          label: const Text('Reorder'),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }

  /// Zomato-style headline for every stage of the order.
  String _stageHeading(OrderTracking tracking) {
    switch (tracking.status) {
      case 'placed':
        return 'Waiting for the restaurant';
      case 'accepted':
        return 'Order accepted';
      case 'preparing':
        return 'Your food is being prepared 🍳';
      case 'ready':
        return 'Packed — rider needed';
      case 'picked_up':
        return 'Picked up by the rider';
      case 'out_for_delivery':
        final eta = Formatters.eta(tracking.etaMinutes);
        return eta.toLowerCase().startsWith('arriving') ? eta : 'Arriving in $eta';
      case 'delivered':
        return 'Delivered';
      case 'cancelled':
        return 'Order cancelled';
      default:
        return tracking.statusLabel;
    }
  }

  String _stageSubline(OrderTracking tracking) {
    switch (tracking.status) {
      case 'placed':
        return 'Order sent to the restaurant — they will accept or reject it';
      case 'accepted':
        return 'Restaurant accepted — cooking will start shortly';
      case 'preparing':
        return tracking.etaMinutes > 0
            ? 'The kitchen is preparing your food — about ${tracking.etaMinutes} min'
            : 'The kitchen is preparing your food — almost ready';
      case 'ready':
        return 'Food packed, waiting for a rider';
      case 'picked_up':
      case 'out_for_delivery':
        return '${tracking.rider?.name ?? 'Rider'} is on the way to you · ${tracking.statusLabel}';
      case 'delivered':
        return 'Food delivered — ${tracking.statusLabel}';
      default:
        return tracking.statusLabel;
    }
  }

  Widget _statusCard(OrderTracking tracking, Order? order) {
    final heading = _stageHeading(tracking);
    final subline = _stageSubline(tracking);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: tracking.isActive ? AppColors.darkGradient : AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StageEmoji(status: tracking.status, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subline,
                      style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (tracking.progress / 100).clamp(0.03, 1.0),
              minHeight: 7,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation(Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${tracking.restaurantName}${order != null ? ' · ${Formatters.money(order.total)}' : ''}',
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _riderCard(OrderTracking tracking) {
    final rider = tracking.rider!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
            child: const Text('🛵', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rider.name,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  '${rider.vehicle.isNotEmpty ? rider.vehicle : 'Bike'} · ★ ${rider.rating.toStringAsFixed(1)}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => launchUrl(Uri.parse('tel:${rider.phone}')),
            icon: const Icon(Icons.call, size: 20, color: AppColors.success),
          ),
        ],
      ),
    );
  }

  Widget _mapPreview(OrderTracking tracking) {
    return LiveTrackingMap(tracking: tracking, height: 250);
  }

  Widget _rateCard(OrderTracking tracking) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Text('⭐', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order delivered — rate it now',
                    style: TextStyle(
                        color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900)),
                Text('Rate the restaurant and the rider in 2 minutes',
                    style: TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => context.push('/rate/${widget.orderId}', extra: {
              'restaurant': tracking.restaurantName,
              'rider': tracking.rider?.name ?? '',
            }),
            style: TextButton.styleFrom(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            child: const Text('Rate your order',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
          ),
        ],
      ),
    );
  }

  Widget _timelineCard(OrderTracking tracking) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Order journey',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...OrderTracking.steps.map((step) {
            final done = tracking.isStepDone(step['key']!);
            final current = tracking.isStepCurrent(step['key']!);
            final log = tracking.timeline.where((l) => l.status == step['key']).toList();
            final time = log.isNotEmpty ? Formatters.date(log.last.at) : '';
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: done || current ? AppColors.success : AppColors.divider,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        done ? Icons.check : (current ? Icons.circle : Icons.circle_outlined),
                        size: 11,
                        color: done || current ? Colors.white : AppColors.textTertiary,
                      ),
                    ),
                    if (step != OrderTracking.steps.last)
                      Container(
                        width: 2,
                        height: 26,
                        color: done ? AppColors.success : AppColors.divider,
                      ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step['label']!,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: current ? FontWeight.w800 : FontWeight.w500,
                            color: done || current ? AppColors.textPrimary : AppColors.textTertiary,
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(time,
                              style: const TextStyle(
                                  fontSize: 10, color: AppColors.textTertiary)),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _billCard(Order order) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Bill details',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
              const Spacer(),
              Pill(label: order.paymentLabel, color: AppColors.textSecondary),
            ],
          ),
          const SizedBox(height: 6),
          BillRow(label: 'Item total', value: order.subtotal),
          BillRow(label: 'Delivery fee', value: order.deliveryFee, free: order.deliveryFee == 0),
          BillRow(label: 'Packaging', value: order.packaging),
          BillRow(label: 'Taxes', value: order.tax),
          if (order.discount > 0)
            BillRow(label: 'Coupon discount', value: -order.discount),
          const Divider(height: 18),
          BillRow(label: 'Total paid', value: order.total, emphasize: true),
          if (order.instructions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Instructions: ${order.instructions}',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ],
          if (order.deliveryAddress.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Delivering to: ${order.deliveryAddress}',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
  }

  Widget _otpCard(String otp) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Delivery OTP',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                Text(
                  otp.split('').join(' '),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const Text('Share with the rider\nat handover',
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
        ],
      ),
    );
  }

  Future<void> _cancelOrder(Order order) async {
    final reasons = [
      'Ordered by mistake',
      'Delivery is taking too long',
      'Changed my mind',
      'Wrong items added',
      'Found a better offer',
    ];
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Why do you want to cancel?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            ...reasons.map(
              (r) => ListTile(
                title: Text(r, style: const TextStyle(fontSize: 13.5)),
                onTap: () => Navigator.pop(context, r),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    final ok = await context.read<OrderProvider>().cancel(order.id, reason);
    if (!mounted) return;
    if (ok) {
      AppSnack.show(context, 'Order cancelled. Refund credited to your wallet.');
      _refresh();
    } else {
      AppSnack.show(context, context.read<OrderProvider>().error ?? 'Could not cancel', error: true);
    }
  }

  Future<void> _rateOrder(Order order) async {
    int rating = 5;
    final controller = TextEditingController();
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rate ${order.restaurantName}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Row(
                children: List.generate(
                  5,
                  (index) => IconButton(
                    onPressed: () => setSheetState(() => rating = index + 1),
                    icon: Icon(
                      index < rating ? Icons.star : Icons.star_border,
                      color: AppColors.gold,
                      size: 30,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: controller,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Tell us more (optional)'),
              ),
              const SizedBox(height: 16),
              AppButton(
                label: 'Submit rating',
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          ),
        ),
      ),
    );
    if (submitted == true && mounted) {
      await context.read<OrderProvider>().submitReview(
            restaurantId: order.id,
            rating: rating,
            comment: controller.text.trim(),
            orderId: order.id,
          );
      if (!mounted) return;
      AppSnack.show(context, 'Thanks for the feedback! 💛');
    }
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.emoji, required this.label});

  final String emoji;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8)],
          ),
          child: Text(emoji, style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFE8EFE9)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 26) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final road = Paint()
      ..color = const Color(0xFFD6E3D9)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(0, size.height * 0.72), Offset(size.width, size.height * 0.42), road);
    canvas.drawLine(
        Offset(size.width * 0.32, 0), Offset(size.width * 0.52, size.height), road);
    final route = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(38, 44)
      ..quadraticBezierTo(size.width * 0.5, size.height * 0.25, size.width - 46, size.height - 48);
    canvas.drawPath(path, route);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


/// Stage icon that actually animates — the pan wobbles while the kitchen is
/// cooking, the bag bounces when packed, the scooter shakes while riding.
class StageEmoji extends StatefulWidget {
  const StageEmoji({super.key, required this.status, this.size = 24});

  final String status;
  final double size;

  @override
  State<StageEmoji> createState() => _StageEmojiState();
}

class _StageEmojiState extends State<StageEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (_animates) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant StageEmoji oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_animates && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!_animates && _c.isAnimating) {
      _c.stop();
      _c.value = 0.5;
    }
  }

  bool get _animates =>
      ['placed', 'accepted', 'preparing', 'ready', 'picked_up', 'out_for_delivery']
          .contains(widget.status);

  String get _emoji {
    switch (widget.status) {
      case 'placed':
        return '🧾';
      case 'accepted':
        return '✅';
      case 'preparing':
        return '🍳';
      case 'ready':
        return '🛍️';
      case 'picked_up':
      case 'out_for_delivery':
        return '🛵';
      case 'delivered':
        return '🎉';
      default:
        return '❌';
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        // cooking: gentle rotate, delivery: small vertical bob
        final angle = ['placed', 'accepted', 'preparing'].contains(widget.status)
            ? (t - 0.5) * 0.35
            : 0.0;
        final dy = ['ready', 'picked_up', 'out_for_delivery'].contains(widget.status)
            ? (t - 0.5) * -5
            : 0.0;
        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform.rotate(angle: angle, child: child),
        );
      },
      child: Text(_emoji, style: TextStyle(fontSize: widget.size)),
    );
  }
}
