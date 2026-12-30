import '../../core/api/api_client.dart';
import '../models/json_utils.dart';
import '../models/social.dart';

class NotificationRepository {
  final ApiClient _api = ApiClient.instance;

  Future<List<AppNotification>> list({String? type}) async {
    final data = asMap(await _api.get(
      '/notifications/',
      query: {'page_size': 50, if (type != null && type != 'all') 'type': type},
    ));
    return parseList(data['results'], AppNotification.fromJson);
  }

  Future<int> unreadCount() async {
    final data = asMap(await _api.get('/notifications/unread_count/'));
    return asInt(data['unread']);
  }

  Future<void> markRead(int id) async {
    await _api.post('/notifications/$id/read/');
  }

  Future<void> markAllRead() async {
    await _api.post('/notifications/read_all/');
  }

  Future<void> remove(int id) async {
    await _api.delete('/notifications/$id/');
  }

  /// Registers the FCM token (no-op safe when Firebase isn't configured).
  Future<void> registerToken(String token) async {
    await _api.post('/auth/me/fcm-token/', data: {'fcm_token': token});
  }
}
