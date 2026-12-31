import 'package:flutter_test/flutter_test.dart';
import 'package:zomato_clone/data/models/app_update.dart';

void main() {
  test('build number takes precedence over version string', () {
    expect(
      isNewerRelease(
        latestVersion: '1.0.0',
        latestBuild: 2,
        currentVersion: '1.1.0',
        currentBuild: 1,
      ),
      isTrue,
    );
    expect(
      isNewerRelease(
        latestVersion: '1.0.0',
        latestBuild: 1,
        currentVersion: '1.0.0',
        currentBuild: 1,
      ),
      isFalse,
    );
  });

  test('semantic version comparison handles numeric segments', () {
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('v1.2.0', '1.2.0'), 0);
    expect(compareVersions('1.0.0', '1.0.1'), lessThan(0));
  });

  test('update JSON accepts apk_url and build_number aliases', () {
    final update = AppUpdateInfo.fromJson({
      'version': '1.2.0',
      'build_number': '7',
      'apk_url': 'https://example.com/app.apk',
      'mandatory': true,
    });
    expect(update.buildNumber, 7);
    expect(update.downloadUrl, 'https://example.com/app.apk');
    expect(update.mandatory, isTrue);
    expect(update.hasDownloadUrl, isTrue);
  });
}
