/// Compression presets for Gallery Pull + Smart Compress.
enum CompressMode {
  original('original'),
  balanced('balanced'),
  compact('compact');

  const CompressMode(this.apiValue);

  final String apiValue;

  static CompressMode fromApiValue(String? value) {
    switch (value) {
      case 'balanced':
        return CompressMode.balanced;
      case 'compact':
        return CompressMode.compact;
      default:
        return CompressMode.original;
    }
  }
}
