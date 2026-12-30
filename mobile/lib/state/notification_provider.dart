import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/social.dart';
import '../data/repositories/notification_repository.dart';

/// In-app notification centre + light-weight "push" pipeline.
///
/// Backend writes a Notification row (and fires real FCM when
/// FCM_SERVER_KEY is set) on every order stage change. The app polls the
/// unread list every [pollInterval] so the user still gets a Zomato-style
/// banner instantly on a phone without Firebase configured.
class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._repo);

  final NotificationRepository _repo;

  List<AppNotification> items = [];
  int unread = 0;
  bool loading = false;
  String filter = 'all';

  /// Notifications that arrived after the last poll — the overlay banner
  /// consumes these so the same push never shows twice.
  final List<AppNotification> fresh = [];

  Timer? _timer;
  bool _busy = false;
  static const pollInterval = Duration(seconds: 15);

  void startPolling() {
    if (_timer != null) return;
    _timer = Timer.periodic(pollInterval, (_) => poll());
    poll();
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }

  Future<void> load({String? type}) async {
    if (type != null) filter = type;
    loading = true;
    notifyListeners();
    try {
      items = await _repo.list(type: filter);
      unread = items.where((e) => !e.isRead).length;
    } catch (_) {
      items = [];
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Silent refresh — used by the 15s ticker and after order actions.
  Future<void> poll() async {
    if (_busy) return;
    _busy = true;
    try {
      final previous = items.where((e) => !e.isRead).map((e) => e.id).toSet();
      final latest = await _repo.list(type: filter);
      final incoming = latest.where((e) => !e.isRead && !previous.contains(e.id)).toList();
      items = latest;
      unread = latest.where((e) => !e.isRead).length;
      // Never banner-spam on the very first load of a session (previous empty
      // AND this is the initial fetch) — only truly new pushes.
      if (previous.isNotEmpty && incoming.isNotEmpty) {
        fresh
          ..clear()
          ..addAll(incoming.take(2));
      }
      notifyListeners();
    } catch (_) {
      // offline / logged out — keep the last known list
    } finally {
      _busy = false;
    }
  }

  List<AppNotification> consumeFresh() {
    if (fresh.isEmpty) return const [];
    final copy = List<AppNotification>.from(fresh);
    fresh.clear();
    return copy;
  }

  List<AppNotification> get visible => filter == 'all'
      ? items
      : items.where((e) => e.type == filter).toList();

  int get unreadInFilter => visible.where((e) => !e.isRead).length;

  Future<void> setFilter(String value) async {
    if (filter == value) return;
    filter = value;
    await load(type: value);
  }

  Future<void> refreshUnread() async {
    try {
      unread = await _repo.unreadCount();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> markRead(AppNotification notification) async {
    if (notification.isRead) return;
    try {
      await _repo.markRead(notification.id);
      unread = unread > 0 ? unread - 1 : 0;
      await load();
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    try {
      await _repo.markAllRead();
      await load();
    } catch (_) {}
  }

  Future<bool> remove(AppNotification notification) async {
    try {
      await _repo.remove(notification.id);
      items = items.where((e) => e.id != notification.id).toList();
      unread = items.where((e) => !e.isRead).length;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> registerPushToken(String token) async {
    if (token.isEmpty) return;
    try {
      await _repo.registerToken(token);
    } catch (_) {}
  }
}