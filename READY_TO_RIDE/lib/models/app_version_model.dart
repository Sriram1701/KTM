import 'package:flutter/foundation.dart';

/// Semantic version representation with build number support.
/// Examples: "1.0.0", "1.0.0+1", "1.2.3+45".
@immutable
class AppSemanticVersion implements Comparable<AppSemanticVersion> {
  final int major;
  final int minor;
  final int patch;
  final int buildNumber;
  final String raw;

  const AppSemanticVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber = 0,
    required this.raw,
  });

  /// Parses a version string such as "1.0.0+1" or "2.1.0".
  factory AppSemanticVersion.parse(String versionStr) {
    final clean = versionStr.trim();
    if (clean.isEmpty) {
      return const AppSemanticVersion(major: 1, minor: 0, patch: 0, buildNumber: 1, raw: '1.0.0+1');
    }

    int build = 0;
    String semVerPart = clean;
    if (clean.contains('+')) {
      final parts = clean.split('+');
      semVerPart = parts[0];
      build = int.tryParse(parts[1]) ?? 0;
    }

    final segments = semVerPart.split('.');
    final major = segments.isNotEmpty ? (int.tryParse(segments[0]) ?? 1) : 1;
    final minor = segments.length > 1 ? (int.tryParse(segments[1]) ?? 0) : 0;
    final patch = segments.length > 2 ? (int.tryParse(segments[2]) ?? 0) : 0;

    return AppSemanticVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: build,
      raw: clean,
    );
  }

  @override
  int compareTo(AppSemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return buildNumber.compareTo(other.buildNumber);
  }

  bool isLessThan(AppSemanticVersion other) => compareTo(other) < 0;
  bool isAtLeast(AppSemanticVersion other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSemanticVersion &&
          runtimeType == other.runtimeType &&
          major == other.major &&
          minor == other.minor &&
          patch == other.patch &&
          buildNumber == other.buildNumber;

  @override
  int get hashCode => Object.hash(major, minor, patch, buildNumber);

  @override
  String toString() => buildNumber > 0 ? '$major.$minor.$patch+$buildNumber' : '$major.$minor.$patch';
}

/// Status of the application update verification.
enum AppUpdateStatus {
  /// The installed version satisfies minimum policy and matches or exceeds latest release.
  upToDate,

  /// The installed version satisfies minimum policy, but a newer optional release exists.
  optionalUpdateAvailable,

  /// The installed version is below the minimum supported version. Access to main features is blocked.
  mandatoryUpdateRequired,

  /// Network offline or remote check failed. App safely fails open to avoid locking the rider.
  checkFailed,
}

/// Detected installation source.
enum InstallationSource {
  googlePlay,
  sideload,
  unknown,
}

extension InstallationSourceExt on InstallationSource {
  String get displayName {
    switch (this) {
      case InstallationSource.googlePlay:
        return 'Google Play Store';
      case InstallationSource.sideload:
        return 'Manual / Sideload Install';
      case InstallationSource.unknown:
        return 'Standard Android Install';
    }
  }

  bool get isPlayStore => this == InstallationSource.googlePlay;
}

/// Configurable Version Policy set by the release owner.
class AppVersionPolicy {
  final String minimumSupportedVersion;
  final int minimumSupportedBuildNumber;
  final String latestVersion;
  final int latestBuildNumber;
  final bool isMandatory;
  final String releaseNotes;
  final String playStoreUrl;
  final String fallbackWebUrl;
  final String? directDownloadUrl;
  final String? remoteConfigEndpoint;
  final DateTime? lastChecked;

  const AppVersionPolicy({
    this.minimumSupportedVersion = '1.0.0',
    this.minimumSupportedBuildNumber = 1,
    this.latestVersion = '1.0.0',
    this.latestBuildNumber = 1,
    this.isMandatory = false,
    this.releaseNotes = 'Performance enhancements, navigation optimizations, and KTM TFT stability improvements.',
    this.playStoreUrl = 'market://details?id=com.readytonavigate.app',
    this.fallbackWebUrl = 'https://play.google.com/store/apps/details?id=com.readytonavigate.app',
    this.directDownloadUrl,
    this.remoteConfigEndpoint,
    this.lastChecked,
  });

  AppSemanticVersion get minimumVersion =>
      AppSemanticVersion.parse('$minimumSupportedVersion+$minimumSupportedBuildNumber');

  AppSemanticVersion get targetVersion =>
      AppSemanticVersion.parse('$latestVersion+$latestBuildNumber');

  factory AppVersionPolicy.fromJson(Map<String, dynamic> json) {
    return AppVersionPolicy(
      minimumSupportedVersion: json['minimumSupportedVersion'] as String? ?? '1.0.0',
      minimumSupportedBuildNumber: json['minimumSupportedBuildNumber'] as int? ?? 1,
      latestVersion: json['latestVersion'] as String? ?? '1.0.0',
      latestBuildNumber: json['latestBuildNumber'] as int? ?? 1,
      isMandatory: json['isMandatory'] as bool? ?? false,
      releaseNotes: json['releaseNotes'] as String? ??
          'Performance enhancements, navigation optimizations, and KTM TFT stability improvements.',
      playStoreUrl: json['playStoreUrl'] as String? ?? 'market://details?id=com.readytonavigate.app',
      fallbackWebUrl: json['fallbackWebUrl'] as String? ??
          'https://play.google.com/store/apps/details?id=com.readytonavigate.app',
      directDownloadUrl: json['directDownloadUrl'] as String?,
      remoteConfigEndpoint: json['remoteConfigEndpoint'] as String?,
      lastChecked: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'minimumSupportedVersion': minimumSupportedVersion,
    'minimumSupportedBuildNumber': minimumSupportedBuildNumber,
    'latestVersion': latestVersion,
    'latestBuildNumber': latestBuildNumber,
    'isMandatory': isMandatory,
    'releaseNotes': releaseNotes,
    'playStoreUrl': playStoreUrl,
    'fallbackWebUrl': fallbackWebUrl,
    'directDownloadUrl': directDownloadUrl,
    'remoteConfigEndpoint': remoteConfigEndpoint,
    'lastChecked': lastChecked?.toIso8601String(),
  };

  AppVersionPolicy copyWith({
    String? minimumSupportedVersion,
    int? minimumSupportedBuildNumber,
    String? latestVersion,
    int? latestBuildNumber,
    bool? isMandatory,
    String? releaseNotes,
    String? playStoreUrl,
    String? fallbackWebUrl,
    String? directDownloadUrl,
    String? remoteConfigEndpoint,
    DateTime? lastChecked,
  }) {
    return AppVersionPolicy(
      minimumSupportedVersion: minimumSupportedVersion ?? this.minimumSupportedVersion,
      minimumSupportedBuildNumber: minimumSupportedBuildNumber ?? this.minimumSupportedBuildNumber,
      latestVersion: latestVersion ?? this.latestVersion,
      latestBuildNumber: latestBuildNumber ?? this.latestBuildNumber,
      isMandatory: isMandatory ?? this.isMandatory,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      playStoreUrl: playStoreUrl ?? this.playStoreUrl,
      fallbackWebUrl: fallbackWebUrl ?? this.fallbackWebUrl,
      directDownloadUrl: directDownloadUrl ?? this.directDownloadUrl,
      remoteConfigEndpoint: remoteConfigEndpoint ?? this.remoteConfigEndpoint,
      lastChecked: lastChecked ?? this.lastChecked,
    );
  }
}
