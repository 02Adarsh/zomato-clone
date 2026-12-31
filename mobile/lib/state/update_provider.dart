import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/api/api_exception.dart';
import '../core/config.dart';
import '../core/updates/update_service.dart';
import '../core/updates/update_types.dart';
import '../data/models/app_update.dart';
import '../data/repositories/update_repository.dart';

class UpdateProvider extends ChangeNotifier {
  UpdateProvider(this._repository, {AppUpdateService? service})
      : _service = service ?? AppUpdateService();

  final UpdateRepository _repository;
  final AppUpdateService _service;

  AppUpdateInfo? availableUpdate;
  bool checking = false;
  bool installing = false;
  double downloadProgress = 0;
  String? error;
  String? message;
  String currentVersion = AppConfig.appVersion;
  int currentBuildNumber = AppConfig.appBuildNumber;
  bool _versionLoaded = false;

  Future<void> _loadInstalledVersion() async {
    if (_versionLoaded) return;
    _versionLoaded = true;
    if (kIsWeb) return; // web uses the same pubspec version as a fallback
    try {
      final info = await PackageInfo.fromPlatform();
      currentVersion = info.version;
      currentBuildNumber =
          int.tryParse(info.buildNumber) ?? AppConfig.appBuildNumber;
    } catch (_) {
      // Keep the compile-time fallback if a platform plugin is unavailable.
    }
  }

  Future<void> checkForUpdates({bool force = false}) async {
    if (checking || (!force && availableUpdate != null)) return;
    await _loadInstalledVersion();
    checking = true;
    error = null;
    message = null;
    notifyListeners();
    try {
      final release = await _repository.fetchRelease();
      final newer = isNewerRelease(
        latestVersion: release.version,
        latestBuild: release.buildNumber,
        currentVersion: currentVersion,
        currentBuild: currentBuildNumber,
      );
      availableUpdate = newer && release.hasDownloadUrl ? release : null;
      if (newer && !release.hasDownloadUrl) {
        error =
            'A newer release is available, but its download URL is not configured.';
      }
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not check for updates. Please try again.';
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  Future<void> installUpdate() async {
    final update = availableUpdate;
    if (update == null || installing) return;
    installing = true;
    downloadProgress = 0;
    error = null;
    message = null;
    notifyListeners();
    try {
      final result = await _service.downloadAndInstall(
        update,
        onProgress: (value) {
          downloadProgress = value;
          notifyListeners();
        },
      );
      message = result.message;
      if (!result.success) error = result.message;
    } on UpdateDownloadException catch (e) {
      error = e.message;
    } catch (_) {
      error =
          'The update could not be downloaded or installed. Please try again.';
    } finally {
      installing = false;
      notifyListeners();
    }
  }

  void dismissUpdate() {
    availableUpdate = null;
    message = null;
    error = null;
    notifyListeners();
  }
}
