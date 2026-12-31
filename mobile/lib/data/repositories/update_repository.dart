import '../../core/api/api_client.dart';
import '../models/app_update.dart';
import '../models/json_utils.dart';

class UpdateRepository {
  UpdateRepository({ApiClient? api}) : _api = api ?? ApiClient.instance;

  final ApiClient _api;

  Future<AppUpdateInfo> fetchRelease() async {
    final data = asMap(await _api.get('/app/version/'));
    return AppUpdateInfo.fromJson(data);
  }
}
