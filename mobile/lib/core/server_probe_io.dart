import 'dart:io' show HttpClient;

/// Native platforms: hit /health/ with short timeouts.
Future<bool> probeHealth(String baseUrl) async {
  HttpClient? client;
  try {
    final health = baseUrl.replaceAll(RegExp(r'/api/v1$'), '/api/v1/health/');
    client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    final request = await client.getUrl(Uri.parse(health)).timeout(const Duration(seconds: 2));
    final response = await request.close().timeout(const Duration(seconds: 2));
    await response.drain<void>();
    return response.statusCode == 200 ||
        response.statusCode == 301 ||
        response.statusCode == 302;
  } catch (_) {
    return false;
  } finally {
    client?.close(force: true);
  }
}
