/// Web: the app is served by Django itself, so the API is always same-origin.
Future<bool> probeHealth(String baseUrl) async => true;
