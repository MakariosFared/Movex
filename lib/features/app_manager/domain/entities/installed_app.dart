import 'package:equatable/equatable.dart';

/// Represents an installed Android application (single APK or Split-APK bundle).
class InstalledApp extends Equatable {
  const InstalledApp({
    required this.packageName,
    required this.appName,
    required this.versionName,
    required this.versionCode,
    required this.isSystemApp,
    required this.baseApkPath,
    required this.splitApkPaths,
    required this.totalSizeBytes,
  });

  final String packageName;
  final String appName;
  final String versionName;
  final int versionCode;
  final bool isSystemApp;
  final String baseApkPath;
  final List<String> splitApkPaths;
  final int totalSizeBytes;

  bool get isSplitApk => splitApkPaths.isNotEmpty;

  String get exportFileName {
    final safeName = appName
        .replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.\u0600-\u06FF ]'), '_')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final cleanName = safeName.isEmpty ? packageName : safeName;
    final cleanVer = versionName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');
    final ext = isSplitApk ? 'apks' : 'apk';
    return '${cleanName}_v$cleanVer.$ext';
  }

  Map<String, dynamic> toApiJson() => {
        'packageName': packageName,
        'appName': appName,
        'versionName': versionName,
        'versionCode': versionCode,
        'isSystemApp': isSystemApp,
        'isSplitApk': isSplitApk,
        'totalSizeBytes': totalSizeBytes,
        'exportFileName': exportFileName,
      };

  factory InstalledApp.fromMap(Map<dynamic, dynamic> map) {
    final splits = (map['splitApkPaths'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    return InstalledApp(
      packageName: map['packageName'] as String? ?? '',
      appName: map['appName'] as String? ?? 'App',
      versionName: map['versionName'] as String? ?? '1.0',
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      isSystemApp: map['isSystemApp'] as bool? ?? false,
      baseApkPath: map['baseApkPath'] as String? ?? '',
      splitApkPaths: splits,
      totalSizeBytes: (map['totalSizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  factory InstalledApp.fromRemoteJson(Map<String, dynamic> json) {
    final isSplit = json['isSplitApk'] as bool? ?? false;
    return InstalledApp(
      packageName: json['packageName'] as String? ?? '',
      appName: json['appName'] as String? ?? 'App',
      versionName: json['versionName'] as String? ?? '1.0',
      versionCode: (json['versionCode'] as num?)?.toInt() ?? 0,
      isSystemApp: json['isSystemApp'] as bool? ?? false,
      baseApkPath: '',
      splitApkPaths: isSplit ? const ['split'] : const [],
      totalSizeBytes: (json['totalSizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        packageName,
        appName,
        versionName,
        versionCode,
        isSystemApp,
        baseApkPath,
        splitApkPaths,
        totalSizeBytes,
      ];
}
