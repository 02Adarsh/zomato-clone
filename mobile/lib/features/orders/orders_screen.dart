import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_image.dart';
import '../../core/widgets/cart_bar.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../core/widgets/zomato_nav.dart';
import '../../state/order_provider.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _tab = 'delivery';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<OrderProvider>().loadAll());
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrderProvider>();
    final all = [...provider.active, ...provider.history];
    final orders = _tab == 'delivery'
        ? all.where((o) => o.isActive).toList()
        : all.where((o) => !o.isActive).toList();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Your orders')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => context.read<OrderProvider>().loadAll(),
        child: provider.loading && all.isEmpty
            ? const LoadingList(itemCount: 4)
            : orders.isEmpty
                ? EmptyState(
                    emoji: '🧾',
                    title: _tab == 'delivery' ? 'No live orders' : 'No past orders yet',
                    message: _tab == 'delivery'
                        ? 'Food you order right now will show up here.'
                        : 'Delivered and cancelled orders will show up here.',
                    actionLabel: 'Order food',
                    onAction: () => context.go('/home'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    itemCount: orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _orderCard(orders[index]),
                  ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ZomatoCartChip(),
          const ZomatoNavBar(active: 'history'),
        ],
      ),
    );
  }

  Widget _tabPill(String key, String label) {
    final selected = _tab == key;
    return GestureDetector(
      onTap: () => setState(() => _tab = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? AppColors.textPrimary : AppColors.textSecondary,
            )),
      ),
    );
  }

  /// Zomato history card: restaurant header + 3-dot menu, dashed item line,
  /// "Order placed on ..." / status row, grey "Currently not delivering" CTA.
  Widget _orderCard(Order order) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDEDED)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppImage(
                  url: order.restaurantImage,
                  width: 44,
                  height: 44,
                  borderRadius: 8,
                  label: order.restaurantName,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(order.restaurantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        'Aurangabad Locality, Bihar, Aurangabad',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 3),
                      GestureDetector(
                        onTap: () => context.push('/restaurant/${order.restaurantSlug}'),
                        child: Row(
                          children: const [
                            Text('View menu',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary)),
                            Icon(Icons.arrow_right, size: 16, color: AppColors.primary),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (value) => _menuAction(value, order),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'share',
                      child: Row(
                        children: [
                          Icon(Icons.share_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Share restaurant', style: TextStyle(fontSize: 13.5)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'details',
                      child: Row(
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Order details', style: TextStyle(fontSize: 13.5)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, size: 18),
                          SizedBox(width: 10),
                          Text('Delete this order', style: TextStyle(fontSize: 13.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    order.items.map((i) => '${i.quantity} x ${i.name}').join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Divider(height: 1, color: Color(0xFFF0F0F0)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order placed on ${Formatters.date(order.placedAt)}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order.isCancelled ? 'Cancelled' : order.statusLabel,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Text(
                  Formatters.money(order.total),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Divider(height: 1, color: Color(0xFFF0F0F0)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (order.isActive)
                  _primaryCta(
                    icon: Icons.delivery_dining,
                    label: 'Track order',
                    onTap: () => context.push('/track/${order.id}'),
                  )
                else if (order.isCancelled)
                  Container(
                    height: 38,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFEFEF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('Currently not delivering',
                        style: TextStyle(fontSize: 12.5, color: Color(0xFF8A8A8A))),
                  )
                else
                  _primaryCta(
                    icon: Icons.refresh,
                    label: 'Reorder',
                    onTap: () async {
                      await context.read<OrderProvider>().reorder(order.id);
                      if (!context.mounted) return;
                      context.push('/cart');
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _primaryCta({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
          ],
        ),
      ),
    );
  }

  void _menuAction(String value, Order order) {
    switch (value) {
      case 'share':
        AppSnack.show(context, 'Restaurant link copied — share ${order.restaurantName}');
        break;
      case 'details':
        context.push('/track/${order.id}');
        break;
      case 'delete':
        showDialog(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Delete this order?'),
            content: const Text('It will be removed from your order history.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(dialogContext);
                  final ok = await context.read<OrderProvider>().deleteOrder(order.id);
                  if (!mounted) return;
                  AppSnack.show(context, ok ? 'Order deleted' : 'Could not delete this order',
                      error: !ok);
                },
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        break;
    }
  }
}
