import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/models/social.dart';
import '../../state/notification_provider.dart';
import '../theme/app_colors.dart';

/// Zomato/Swiggy-style in-app push banner.
///
/// Sits above every route (MaterialApp.builder), polls notifications every
/// 15 seconds and slides a tappable card from the top whenever a new order
/// update arrives. Tapping opens the live tracking screen.
class PushBannerHost extends StatefulWidget {
  const PushBannerHost({super.key, required this.child});

  final Widget child;

  @override
  State<PushBannerHost> createState() => _PushBannerHostState();
}

class _PushBannerHostState extends State<PushBannerHost> {
  AppNotification? _current;
  Timer? _hide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  void _boot() {
    if (!mounted || _started) return;
    final provider = context.read<NotificationProvider>();
    provider.startPolling();
    provider.addListener(_onProviderChange);
    _started = true;
  }

  void _onProviderChange() {
    if (!mounted) return;
    final provider = context.read<NotificationProvider>();
    final incoming = provider.consumeFresh();
    if (incoming.isEmpty) return;
    setState(() => _current = incoming.first);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _current = null);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    if (_started) {
      // Provider lives in the tree above us; guard against late callbacks.
      try {
        context.read<NotificationProvider>().removeListener(_onProviderChange);
      } catch (_) {}
    }
    super.dispose();
  }

  void _open(AppNotification notification) {
    final provider = context.read<NotificationProvider>();
    provider.markRead(notification);
    setState(() => _current = null);
    final orderId = notification.orderId;
    if (orderId != null) {
      context.push('/track/$orderId');
    } else {
      context.push('/notifications');
    }
  }

  @override
  Widget build(BuildContext context) {
    final notification = _current;
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 10,
          right: 10,
          child: IgnorePointer(
            ignoring: notification == null,
            child: AnimatedSlide(
              offset: notification == null ? const Offset(0, -1.4) : Offset.zero,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: notification == null ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: notification == null
                    ? const SizedBox.shrink()
                    : _banner(notification),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _banner(AppNotification notification) {
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onTap: () => _open(notification),
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) < 0) setState(() => _current = null);
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(notification.emoji, style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      notification.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      notification.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.3),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 16, color: AppColors.textTertiary),
                onPressed: () => setState(() => _current = null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}