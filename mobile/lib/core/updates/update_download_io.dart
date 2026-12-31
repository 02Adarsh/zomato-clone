import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:install_plugin/install_plugin.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/app_update.dart';
import 'update_types.dart';

Future<UpdateDownloadResult> downloadAndInstall(
  Uri uri,
  AppUpdateInfo update, {
  void Function(double progress)? onProgress,
}) async {
  // APK installation is Android-specific. Other platforms get a safe external
  // link instead of trying to invoke an Android method channel.
  if (!Platform.isAndroid) {
    final launched = await launchUrl(uri);
    if (!launched) {
      throw const UpdateDownloadException(
          'Could not open the update download.');
    }
    return const UpdateDownloadResult(
      success: true,
      message:
          'Update download opened. Follow the platform install instructions.',
    );
  }

  final directory = await getTemporaryDirectory();
  final file =
      File('${directory.path}/zomato-update-${update.buildNumber}.apk');
  if (file.existsSync()) file.deleteSync();

  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
      followRedirects: true,
    ),
  );
  try {
    await dio.download(
      uri.toString(),
      file.path,
      onReceiveProgress: (received, total) {
        if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
      },
    );
  } on DioException catch (error) {
    if (file.existsSync()) file.deleteSync();
    throw UpdateDownloadException(
      error.response?.statusCode != null
          ? 'Download failed (HTTP ${error.response?.statusCode}). Please try again.'
          : 'Could not download the update. Check your connection and try again.',
    );
  }
  if (!file.existsSync() || file.lengthSync() == 0) {
    throw const UpdateDownloadException(
        'The downloaded APK is empty or incomplete.');
  }
  onProgress?.call(1.0);

  try {
    final result = await InstallPlugin.installApk(file.path);
    if (result is Map && result['isSuccess'] == true) {
      return const UpdateDownloadResult(
        success: true,
        message: 'APK download complete. Confirm installation in Android.',
      );
    }
    final message = result is Map
        ? '${result['errorMessage'] ?? 'Android could not install the APK.'}'
        : 'Android could not install the APK.';
    throw UpdateDownloadException(
      '$message Allow “Install unknown apps” for Zomato if Android asks.',
    );
  } on PlatformException catch (error) {
    throw UpdateDownloadException(
      'APK installer unavailable: ${error.message ?? error.code}',
    );
  }
}
