/// Release metadata returned by GET /api/v1/app/version/.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    this.notes = '',
    this.mandatory = false,
  });

  final String version;
  final int buildNumber;
  final String downloadUrl;
  final String notes;
  final bool mandatory;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawBuild =
        json['build_number'] ?? json['latest_build'] ?? json['build'] ?? 0;
    final rawUrl = json['apk_url'] ?? json['download_url'] ?? json['url'] ?? '';
    final rawMandatory = json['mandatory'];
    return AppUpdateInfo(
      version: '${json['version'] ?? json['latest_version'] ?? ''}'.trim(),
      buildNumber: int.tryParse('$rawBuild') ?? 0,
      downloadUrl: '$rawUrl'.trim(),
      notes: '${json['notes'] ?? ''}',
      mandatory:
          rawMandatory == true || '$rawMandatory'.toLowerCase() == 'true',
    );
  }

  bool get hasDownloadUrl => downloadUrl.isNotEmpty;
}

/// Compare semantic-ish version strings without losing numeric build ordering.
int compareVersions(String left, String right) {
  final a = left.trim().replaceFirst(RegExp(r'^[vV]'), '');
  final b = right.trim().replaceFirst(RegExp(r'^[vV]'), '');
  final aParts = a.split(RegExp(r'[.-]'));
  final bParts = b.split(RegExp(r'[.-]'));
  final count = aParts.length > bParts.length ? aParts.length : bParts.length;
  for (var i = 0; i < count; i++) {
    final aPart = i < aParts.length ? aParts[i] : '0';
    final bPart = i < bParts.length ? bParts[i] : '0';
    final aNumber = int.tryParse(aPart);
    final bNumber = int.tryParse(bPart);
    final comparison = aNumber != null && bNumber != null
        ? aNumber.compareTo(bNumber)
        : aPart.compareTo(bPart);
    if (comparison != 0) return comparison;
  }
  return 0;
}

bool isNewerRelease({
  required String latestVersion,
  required int latestBuild,
  required String currentVersion,
  required int currentBuild,
}) {
  if (latestBuild > 0 && currentBuild > 0) {
    if (latestBuild != currentBuild) return latestBuild > currentBuild;
  }
  return compareVersions(latestVersion, currentVersion) > 0;
}
