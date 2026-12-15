import 'package:equatable/equatable.dart';

/// Represents a photo or video item exposed by [GalleryScannerService].
class MediaItem extends Equatable {
  const MediaItem({
    required this.id,
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.mimeType,
    required this.isVideo,
  });

  final String id;
  final String name;
  final String path;
  final int sizeBytes;
  final DateTime modifiedAt;
  final String mimeType;
  final bool isVideo;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sizeBytes': sizeBytes,
        'modifiedAt': modifiedAt.toIso8601String(),
        'mimeType': mimeType,
        'isVideo': isVideo,
      };

  factory MediaItem.fromRemoteJson(Map<String, dynamic> json) {
    return MediaItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'image.jpg',
      path: '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      modifiedAt: DateTime.tryParse(json['modifiedAt'] as String? ?? '') ??
          DateTime.now(),
      mimeType: json['mimeType'] as String? ?? 'image/jpeg',
      isVideo: json['isVideo'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [id, name, path, sizeBytes, modifiedAt, mimeType, isVideo];
}
