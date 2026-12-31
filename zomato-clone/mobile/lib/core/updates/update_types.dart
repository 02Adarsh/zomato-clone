class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UpdateDownloadResult {
  const UpdateDownloadResult({required this.success, required this.message});
  final bool success;
  final String message;
}
