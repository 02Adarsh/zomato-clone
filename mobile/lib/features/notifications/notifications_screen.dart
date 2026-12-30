import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import '../../data/models/social.dart';
import '../../state/notification_provider.dart';

/// Notification centre — Zomato style: type filter chips, unread highlighting,
/// swipe-to-clear, tap to open the live tracking screen.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _filters = [
    ('all', 'All', '🔔'),
    ('order', 'Orders', '📦'),
    ('delivery', 'Delivery', '🛵'),
    ('offer', 'Offers', '🎁'),
    ('payment', 'Payments', '💳'),
    ('system', 'Other', '⚙️'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<NotificationProvider>();
      provider.startPolling();
      provider.load();
    });
  }

  Future<void> _open(AppNotification notification) async {
    final provider = context.read<NotificationProvider>();
    await provider.markRead(notification);
    if (!mounted) return;
    final orderId = notification.orderId;
    if (orderId != null) {
      context.push('/track/$orderId');
    } else if (notification.type == 'offer') {
      context.push('/offers');
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationProvider>();
    final list = provider.visible;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Notifications'),
            if (provider.unread > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${provider.unread}',
                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (provider.unread > 0)
            TextButton(
              onPressed: () => context.read<NotificationProvider>().markAllRead(),
              child: const Text('Mark all read', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
      body: Column(
        children: [
          _filterStrip(provider),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => context.read<NotificationProvider>().load(),
              child: list.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 80),
                        EmptyState(
                          emoji: '🔔',
                          title: 'No notifications here',
                          message: 'Order updates, offers and payment alerts will appear in this tab.',
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      children: _sections(list, provider),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterStrip(NotificationProvider provider) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: _filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (value, label, emoji) = _filters[index];
          final active = provider.filter == value;
          return GestureDetector(
            onTap: () => context.read<NotificationProvider>().setFilter(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: active ? AppColors.primary : const Color(0xFFE8E8E8),
                ),
              ),
              child: Text(
                '$emoji $label',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _sections(List<AppNotification> list, NotificationProvider provider) {
    final now = DateTime.now();
    final today = <AppNotification>[];
    final earlier = <AppNotification>[];
    for (final item in list) {
      final when = item.when;
      final isToday = when != null &&
          when.year == now.year &&
          when.month == now.month &&
          when.day == now.day;
      (isToday ? today : earlier).add(item);
    }
    final widgets = <Widget>[];
    if (today.isNotEmpty) {
      widgets.add(_label('Today'));
      widgets.addAll(today.map((n) => _row(n, provider)));
    }
    if (earlier.isNotEmpty) {
      widgets.add(_label('Earlier'));
      widgets.addAll(earlier.map((n) => _row(n, provider)));
    }
    return widgets;
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontSize: 10.5,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w900,
            color: AppColors.textTertiary,
          ),
        ),
      );

  Widget _row(AppNotification notification, NotificationProvider provider) {
    return Dismissible(
      key: ValueKey(notification.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 18),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 20),
      ),
      onDismissed: (_) async {
        final ok = await context.read<NotificationProvider>().remove(notification);
        if (!ok && mounted) {
          AppSnack.show(context, 'Could not clear this notification', error: true);
        }
      },
      child: GestureDetector(
        onTap: () => _open(notification),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: notification.isRead ? Colors.white : const Color(0xFFFFF6F3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: notification.isRead ? const Color(0xFFEFEFEF) : AppColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(notification.emoji, style: const TextStyle(fontSize: 17)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: notification.isRead ? FontWeight.w700 : FontWeight.w900,
                            ),
                          ),
                        ),
                        if (!notification.isRead)
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    if (notification.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        notification.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.32,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          _ago(notification.when),
                          style: const TextStyle(fontSize: 10, color: AppColors.textTertiary),
                        ),
                        if (notification.orderId != null) ...[
                          const SizedBox(width: 8),
                          const Text(
                            'Track order ›',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _ago(DateTime? when) {
    if (when == null) return '';
    final diff = DateTime.now().difference(when);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} d ago';
  }
}
