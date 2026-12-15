/// Global protocol, network, and chunking constants for Movex.
abstract final class AppConstants {
  static const String appName = 'Movex';
  static const String appVersion = '1.0.0';
  static const String githubOwner = 'MakariosFared';
  static const String githubRepo = 'Movex';
  static const String githubReleasesUrl =
      'https://github.com/$githubOwner/$githubRepo/releases/latest';
  static const String githubLatestReleaseApi =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String protocolVersion = 'movex/1';
  static const int discoveryPort = 45845;
  static const int defaultHttpPort = 45846;

  /// Default chunk size (1 MB) used for small files and Web Portal uploads.
  static const int chunkSizeBytes = 1024 * 1024; // 1 MB
  static const int mediumChunkSizeBytes = 4 * 1024 * 1024; // 4 MB (>= 16 MB)
  static const int largeChunkSizeBytes = 8 * 1024 * 1024; // 8 MB (>= 100 MB)

  /// Number of concurrent pipelined HTTP chunk uploads per file transfer.
  static const int parallelChunkConcurrency = 4;

  /// Throttle intervals for UI progress updates and `.meta.json` checkpoints.
  static const Duration progressEmitInterval = Duration(milliseconds: 180);
  static const Duration metaFlushInterval = Duration(milliseconds: 500);

  static const Duration peerExpiryDuration = Duration(seconds: 12);
  static const Duration beaconInterval = Duration(seconds: 3);
  static const Duration maxTransferRetryWait = Duration(seconds: 2);
  static const int maxChunkRetries = 3;

  static const String stagingFolderName = '.movex_staging';
  static const String appChannelName = 'dev.movex/app_manager';
  static const String foregroundChannelName = 'dev.movex/foreground_service';

  /// Picks an adaptive chunk size to minimize HTTP round-trips on large files
  /// while keeping memory usage bounded and resume granularity practical.
  static int optimalChunkSizeForFile(int fileSize) {
    if (fileSize >= 100 * 1024 * 1024) return largeChunkSizeBytes;
    if (fileSize >= 16 * 1024 * 1024) return mediumChunkSizeBytes;
    return chunkSizeBytes;
  }
}
