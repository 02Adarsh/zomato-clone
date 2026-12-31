import 'package:url_launcher/url_launcher.dart';

import '../../data/models/app_update.dart';
import 'update_types.dart';

/// Web fallback: direct APK installation is an Android-only operation.
Future<UpdateDownloadResult> downloadAndInstall(
  Uri uri,
  AppUpdateInfo update, {
  void Function(double progress)? onProgress,
}) async {
  final launched = await launchUrl(uri, webOnlyWindowName: '_blank');
  if (!launched) {
    throw const UpdateDownloadException('Could not open the update download.');
  }
  return const UpdateDownloadResult(
    success: true,
    message:
        'Update download opened in your browser. Install the APK when it finishes.',
  );
}
