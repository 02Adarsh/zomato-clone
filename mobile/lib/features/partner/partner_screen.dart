import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/json_utils.dart';
import '../../state/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Restaurant partner app: the orders side of Zomato Partner.
///
/// Wired to the real endpoints — `GET /orders/` (scoped to the logged-in
/// restaurant owner) and the status actions `accept|reject|preparing|ready|
/// out_for_delivery|delivered`.
class PartnerScreen extends StatefulWidget {
  const PartnerScreen({super.key});

  @override
  State<PartnerScreen> createState() => _PartnerScreenState();
}

class _OrderCardData {
  _OrderCardData(this.raw);
  final Map<String, dynamic> raw;

  int get id => (raw['id'] as num).toInt();
  String get code => '${raw['order_number'] ?? '#$id'}';
  String get status => '${raw['status'] ?? 'placed'}';
  String get statusLabel => '${raw['status_label'] ?? status}';
  String get customer => '${raw['delivery_name'] ?? 'Customer'}';
  String get phone => '${raw['delivery_phone'] ?? ''}';
  String get address => raw['delivery_address'] is Map
      ? '${(raw['delivery_address'] as Map)['line1'] ?? ''}'
      : '${raw['delivery_address'] ?? ''}';
  double get total => double.tryParse('${raw['total'] ?? 0}') ?? 0;
  bool get isPaid => '${raw['payment_status']}' == 'paid';
  String get paymentMethod => '${raw['payment_method'] ?? ''}'.toUpperCase();
  List<Map<String, dynamic>> get items {
    final list = raw['items'];
    if (list is! List) return const [];
    return list.map((e) => asMap(e)).toList();
  }

  String get placedAgo {
    final placed = DateTime.tryParse('${raw['placed_at'] ?? ''}');
    if (placed == null) return '';
    final mins = DateTime.now().difference(placed.toLocal()).inMinutes;
    if (mins <= 0) return 'just now';
    if (mins == 1) return '1 min ago';
    if (mins < 60) return '$mins min ago';
    return '${(mins / 60).floor()} h ago';
  }
}

class _PartnerScreenState extends State<PartnerScreen> {
  final _api = ApiClient.instance;

  List<_OrderCardData> _orders = [];
  Map<String, dynamic>? _restaurant;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _ticker;
  int _tab = 0;
  int _section = 0; // 0 = live orders, 1 = insights
  Map<String, dynamic>? _insights;

  static const _tabs = [
    ('New', ['placed']),
    ('Preparing', ['accepted', 'preparing']),
    ('Ready', ['ready', 'picked_up']),
    ('On the way', ['out_for_delivery']),
    ('Done', ['delivered', 'cancelled', 'refunded']),
  ];

  @override
  void initState() {
    super.initState();
    _load();
    // Live-ish: refresh every 20 seconds like the partner tablet app.
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final data = await _api.get('/orders/', query: {'page_size': 50});
      final results = asMap(data)['results'];
      final list = (results is List ? results : const [])
          .map((e) => _OrderCardData(asMap(e)))
          .toList();
      Map<String, dynamic>? restaurant;
      try {
        restaurant = asMap(await _api.get('/restaurants/my_restaurant/'));
      } catch (_) {
        restaurant = null;
      }
      Map<String, dynamic>? insights;
      try {
        insights = asMap(await _api.get('/orders/partner_summary/'));
      } catch (_) {
        insights = _insights;
      }
      if (!mounted) return;
      setState(() {
        _orders = list;
        _insights = insights;
        _restaurant = restaurant;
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

  Future<void> _act(_OrderCardData order, String action, String label) async {
    setState(() => _busy = true);
    try {
      await _api.post('/orders/${order.id}/$action/');
      if (!mounted) return;
      AppSnack.show(context, '$label · ${order.code}');
      await _load(silent: true);
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Zomato-style rider picker: shows free riders first, then assigns.
  Future<void> _assignRider(_OrderCardData order) async {
    setState(() => _busy = true);
    List<Map<String, dynamic>> riders = [];
    try {
      final data = await _api.get('/delivery/partners/available_riders/');
      riders = (data is List ? data : const []).map((e) => asMap(e)).toList();
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (riders.isEmpty) {
      AppSnack.show(context, 'No delivery partner is available right now', error: true);
      return;
    }

    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            const Text('Assign a rider',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${order.code} · ${order.items.length} items',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: riders.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final rider = riders[index];
                  final free = rider['is_available'] == true;
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: free
                          ? const Color(0xFFE9F7EF)
                          : AppColors.canvas,
                      child: Text('🛵', style: const TextStyle(fontSize: 16)),
                    ),
                    title: Text('${rider['name']}',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${rider['vehicle_type']} ${rider['vehicle_number'] ?? ''}'
                      ' · ⭐ ${rider['rating']} · ${rider['total_deliveries']} deliveries'
                      '${free ? '' : ' · busy'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: free
                        ? const Icon(Icons.chevron_right, size: 18)
                        : const Text('busy',
                            style: TextStyle(fontSize: 10, color: AppColors.textTertiary)),
                    onTap: () => Navigator.pop(sheetContext, rider),
                    onLongPress: () => _call('${rider['phone'] ?? ''}'),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final data = asMap(await _api.post(
        '/orders/${order.id}/assign_rider_for_restaurant/',
        data: {'rider': chosen['id']},
      ));
      if (!mounted) return;
      final assigned = data['assigned_rider'];
      AppSnack.show(
        context,
        assigned is Map
            ? 'Rider assigned: ${assigned['name']} · ${assigned['phone']}'
            : 'Rider assigned',
      );
      await _load(silent: true);
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleOpen() async {
    final slug = _restaurant?['slug'];
    if (slug == null) return;
    try {
      // Backend exposes this action for PATCH only.
      final data = asMap(await _api.patch('/restaurants/$slug/toggle_open/'));
      setState(() => _restaurant = {
        ...(_restaurant ?? const <String, dynamic>{}),
        'is_open': data['is_open'],
      });
      if (mounted) AppSnack.show(context, 'Store is now ${data['is_open'] == true ? 'open' : 'closed'}');
    } catch (e) {
      if (mounted) AppSnack.show(context, e.toString(), error: true);
    }
  }

  List<_OrderCardData> get _visible {
    final statuses = _tabs[_tab].$2;
    return _orders.where((o) => statuses.contains(o.status)).toList();
  }

  int _countFor(int index) {
    final statuses = _tabs[index].$2;
    return _orders.where((o) => statuses.contains(o.status)).length;
  }

  @override
  Widget build(BuildContext context) {
    final isOpen = _restaurant?['is_open'] == true;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Partner · Orders'),
            Text(
              '${_restaurant?['name'] ?? auth.user?.name ?? 'My restaurant'}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh, size: 20),
          ),
          IconButton(
            tooltip: 'Log out',
            onPressed: () => context.read<AuthProvider>().logout(),
            icon: const Icon(Icons.logout, size: 20),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _load(),
        child: Column(
          children: [
            _storeStrip(isOpen),
            _sectionSwitch(),
            if (_section == 0) _tabBar(),
            Expanded(
              child: _section == 1 ? _insightsView() : _ordersView(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ordersView() {
    return _loading
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _error != null
                  ? EmptyState(
                      emoji: '⚠️',
                      title: 'Could not load orders',
                      message: _error!,
                      actionLabel: 'Retry',
                      onAction: _load,
                    )
                  : _visible.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 60),
                            EmptyState(
                              emoji: _tab == 0 ? '🔔' : '📦',
                              title: _tab == 0 ? 'No new orders' : 'Nothing here',
                              message: _tab == 0
                                  ? 'New orders appear here the moment a customer places one.'
                                  : 'Orders you move to this stage will show up here.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                          itemCount: _visible.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) => _orderCard(_visible[index]),
                        );
  }

  Widget _sectionSwitch() {
    final options = [('Live orders', '🧾'), ('Insights', '📊')];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: List.generate(options.length, (index) {
          final selected = _section == index;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _section = index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${options[index].$2} ${options[index].$1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ---------------------------------------------------------------- insights
  Widget _insightsView() {
    final data = _insights;
    if (data == null) {
      return ListView(
        children: const [
          SizedBox(height: 60),
          EmptyState(
            emoji: '📊',
            title: 'Insights not loaded',
            message: 'Pull down to refresh your restaurant dashboard.',
          ),
        ],
      );
    }
    final today = asMap(data['today']);
    final week = asMap(data['week']);
    final month = asMap(data['month']);
    final ratings = asMap(data['ratings']);
    final hourly = (data['hourly'] is List ? data['hourly'] as List : const [])
        .map((e) => asMap(e))
        .toList();
    final topItems = (data['top_items'] is List ? data['top_items'] as List : const [])
        .map((e) => asMap(e))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        _kpiGrid(today, week, month),
        const SizedBox(height: 12),
        _card(
          title: 'Today · orders by hour',
          subtitle: hourly.isEmpty
              ? 'No orders yet today — the graph fills up as they come in.'
              : '₹${_num(today['revenue'])} collected · AOV ₹${_num(today['avg_order_value'])}',
          child: _hourChart(hourly),
        ),
        const SizedBox(height: 12),
        _card(
          title: 'Top selling items · 30 days',
          subtitle: topItems.isEmpty ? 'No sales recorded yet.' : 'By quantity sold',
          child: Column(
            children: [
              for (var i = 0; i < topItems.length; i++)
                _topItemRow(i, topItems[i], (topItems.first['qty'] as num?)?.toDouble() ?? 1),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          title: 'Ratings & delivery',
          subtitle: '${asInt(ratings['count'])} verified reviews',
          child: Row(
            children: [
              _miniStat('⭐ ${_num(ratings['average'])}', 'Food rating'),
              _miniStat('🛵 ${_num(ratings['delivery_average'])}', 'Delivery rating'),
              _miniStat('⏱ ${_num(data['avg_delivery_minutes'])}', 'Avg ETA (min)'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          title: 'Right now',
          subtitle: 'Live queue across all stages',
          child: Row(
            children: [
              _miniStat('${asInt(data['pending_orders'])}', 'In kitchen queue'),
              _miniStat('${asInt(today['delivered'])}', 'Delivered today'),
              _miniStat('${asInt(today['cancelled'])}', 'Cancelled today'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiGrid(Map<String, dynamic> today, Map<String, dynamic> week, Map<String, dynamic> month) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                "Today's earnings",
                '₹${_num(today['revenue'])}',
                '${asInt(today['orders'])} orders · AOV ₹${_num(today['avg_order_value'])}',
                AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                'This week',
                '₹${_num(week['revenue'])}',
                '${asInt(week['orders'])} orders in 7 days',
                const Color(0xFF1F8A70),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                '30 days',
                '₹${_num(month['revenue'])}',
                '${asInt(month['orders'])} orders this month',
                const Color(0xFF6C4AB6),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                'Fulfilment rate',
                '${_acceptRate()}%',
                '${asInt(today['delivered'])} delivered today',
                const Color(0xFFE8A317),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _acceptRate() {
    final done = _orders.where((o) => o.status == 'delivered').length;
    final lost = _orders.where((o) => o.status == 'cancelled').length;
    if (done + lost == 0) return '—';
    return ((done / (done + lost)) * 100).round().toString();
  }

  Widget _kpiCard(String label, String value, String hint, Color accent) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: accent)),
          const SizedBox(height: 3),
          Text(hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppColors.textTertiary)),
        ],
      ),
    );
  }

  Widget _card({required String title, String? subtitle, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
          ],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _hourChart(List<Map<String, dynamic>> hourly) {
    final totals = <int, double>{};
    for (final row in hourly) {
      totals[asInt(row['hour'])] = (totals[asInt(row['hour'])] ?? 0) + asDouble(row['revenue']);
    }
    final peak = totals.values.fold<double>(0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var hour = 10; hour <= 23; hour++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                      height: peak == 0 ? 3 : 6 + (84 * (totals[hour] ?? 0) / peak),
                      decoration: BoxDecoration(
                        color: (totals[hour] ?? 0) == 0
                            ? const Color(0xFFEDEDED)
                            : AppColors.primary.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('$hour',
                        style: const TextStyle(fontSize: 7.5, color: AppColors.textTertiary)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _topItemRow(int index, Map<String, dynamic> item, double maxQty) {
    final qty = asDouble(item['qty'], 1);
    final fraction = (qty / (maxQty == 0 ? 1 : maxQty)).clamp(0.08, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('${index + 1}.', style: const TextStyle(fontSize: 11, color: AppColors.textTertiary)),
              const SizedBox(width: 5),
              Expanded(
                child: Text('${item['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ),
              Text('${qty.toInt()} sold · ₹${_num(item['revenue'])}',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction.toDouble(),
              minHeight: 5,
              backgroundColor: const Color(0xFFF1F1F1),
              valueColor: AlwaysStoppedAnimation(
                AppColors.primary.withValues(alpha: 0.65),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  String _num(Object? value) {
    final parsed = value is num ? value.toDouble() : double.tryParse('${value ?? ''}') ?? 0;
    if (parsed >= 100000) return '${(parsed / 100000).toStringAsFixed(1)}L';
    if (parsed >= 1000) return '${(parsed / 1000).toStringAsFixed(1)}k';
    return parsed == parsed.roundToDouble()
        ? parsed.toStringAsFixed(0)
        : parsed.toStringAsFixed(1);
  }

  Widget _storeStrip(bool isOpen) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isOpen ? const Color(0xFFE9F7EF) : const Color(0xFFFDECEA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isOpen ? const Color(0xFFB7E4C7) : const Color(0xFFF5C2BD)),
      ),
      child: Row(
        children: [
          Icon(isOpen ? Icons.storefront : Icons.store_mall_directory_outlined,
              size: 18, color: isOpen ? AppColors.success : AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isOpen ? 'Accepting orders' : 'Store closed',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isOpen ? AppColors.success : AppColors.primary)),
                Text('${_orders.where((o) => o.status == 'placed').length} waiting right now',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Switch(
            value: isOpen,
            activeColor: AppColors.success,
            onChanged: (_) => _toggleOpen(),
          ),
        ],
      ),
    );
  }

  Widget _tabBar() {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: _tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final selected = index == _tab;
          final count = _countFor(index);
          return GestureDetector(
            onTap: () => setState(() => _tab = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: selected ? AppColors.primary : AppColors.divider),
              ),
              child: Text(
                count > 0 ? '${_tabs[index].$1} · $count' : _tabs[index].$1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _orderCard(_OrderCardData order) {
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.code,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                    Text('${order.placedAgo} · ${order.paymentMethod}'
                            '${order.isPaid ? ' · PAID' : ''}',
                        style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(order.statusLabel,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: item['is_veg'] == true
                              ? AppColors.success
                              : AppColors.primary,
                          width: 1.2),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text('${item['quantity'] ?? 1}',
                        style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        '${item['name'] ?? ''}'
                        '${(item['variant_name'] ?? '') != '' ? ' · ${item['variant_name']}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                  Text(
                      Formatters.money(double.tryParse(
                              '${item['total'] ?? item['line_total'] ?? item['unit_price'] ?? 0}') ??
                          0),
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
          const Divider(height: 16),
          Row(
            children: [
              const Icon(Icons.person_outline, size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text('${order.customer} · ${order.address}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ),
              Text(Formatters.money(order.total),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 12),
          _actions(order),
        ],
      ),
    );
  }

  Widget _actions(_OrderCardData order) {
    final buttons = <Widget>[];
    switch (order.status) {
      case 'placed':
        buttons.add(_button('Reject', () => _act(order, 'reject', 'Order rejected'),
            outlined: true, danger: true));
        buttons.add(_button('Accept order', () => _act(order, 'accept', 'Order accepted')));
        break;
      case 'accepted':
        buttons.add(_button('Start preparing', () => _act(order, 'preparing', 'Preparing')));
        break;
      case 'preparing':
        buttons.add(_button('Mark ready', () => _act(order, 'ready', 'Ready for pickup')));
        break;
      case 'ready':
        buttons.add(_button('Assign rider',
            () => _assignRider(order), outlined: true));
        buttons.add(_button('Hand over to rider',
            () => _act(order, 'out_for_delivery', 'Out for delivery')));
        break;
      case 'picked_up':
        buttons.add(_button('Out for delivery',
            () => _act(order, 'out_for_delivery', 'Out for delivery')));
        break;
      case 'out_for_delivery':
        buttons.add(_button('Mark delivered', () => _act(order, 'delivered', 'Delivered')));
        break;
      default:
        buttons.add(const SizedBox.shrink());
    }
    if (order.phone.isNotEmpty) {
      buttons.insert(
        0,
        _button('Call', () => _call(order.phone), outlined: true),
      );
    }
    return Row(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: buttons[i]),
        ],
      ],
    );
  }

  /// Opens the phone dialer with the customer's number pre-filled.
  Future<void> _call(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) {
      if (mounted) AppSnack.show(context, 'No phone number on this order', error: true);
      return;
    }
    final uri = Uri(scheme: 'tel', path: cleaned);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) AppSnack.show(context, 'Could not open the dialer', error: true);
    } catch (_) {
      if (mounted) AppSnack.show(context, 'Could not open the dialer', error: true);
    }
  }

  Widget _button(String label, VoidCallback onTap,
      {bool outlined = false, bool danger = false}) {
    final color = danger ? const Color(0xFFB42318) : AppColors.primary;
    final child = Text(label,
        style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w800, color: outlined ? color : Colors.white));
    return SizedBox(
      height: 40,
      child: outlined
          ? OutlinedButton(
              onPressed: _busy ? null : onTap,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: color),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: EdgeInsets.zero,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: _busy ? null : onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: EdgeInsets.zero,
              ),
              child: child,
            ),
    );
  }
}
