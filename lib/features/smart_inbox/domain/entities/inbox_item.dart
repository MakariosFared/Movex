import 'package:equatable/equatable.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_category.dart';

/// Represents a received file stored in Movex Smart Inbox.
class InboxItem extends Equatable {
  const InboxItem({
    required this.name,
    required this.path,
    required this.category,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String name;
  final String path;
  final InboxCategory category;
  final int sizeBytes;
  final DateTime modifiedAt;

  bool get isApk =>
      name.toLowerCase().endsWith('.apk') ||
      name.toLowerCase().endsWith('.apks');

  @override
  List<Object?> get props => [name, path, category, sizeBytes, modifiedAt];
}
