import 'package:flutter/foundation.dart';

import '../../data/models/app_update.dart';
import 'update_download_stub.dart'
    if (dart.library.io) 'update_download_io.dart' as platform;
import 'update_types.dart';

/// Downloads a user-approved release and hands it to the platform installer.
/// The conditional import keeps dart:io/install_plugin out of web builds.
class AppUpdateService {
  Future<UpdateDownloadResult> downloadAndInstall(
    AppUpdateInfo update, {
    void Function(double progress)? onProgress,
  }) async {
    final uri = Uri.tryParse(update.downloadUrl);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const UpdateDownloadException('The update URL is invalid.');
    }
    // Release builds must never download over cleartext HTTP. DEBUG may use a
    // local HTTP server for emulator/LAN testing.
    if (uri.scheme != 'https' && !(kDebugMode && uri.scheme == 'http')) {
      throw const UpdateDownloadException(
        'Updates must use a secure HTTPS download URL.',
      );
    }
    return platform.downloadAndInstall(uri, update, onProgress: onProgress);
  }
}
