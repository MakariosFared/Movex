import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

class PortalSharedFile extends Equatable {
  const PortalSharedFile({
    required this.id,
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.mimeType,
  });

  final String id;
  final String name;
  final String path;
  final int sizeBytes;
  final String mimeType;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sizeBytes': sizeBytes,
        'mimeType': mimeType,
      };

  @override
  List<Object?> get props => [id, name, path, sizeBytes, mimeType];
}

/// Manages files explicitly shared on the Zero-Install Web Portal for browser download.
class PortalShareRegistry {
  final Map<String, PortalSharedFile> _items = {};
  final _controller = StreamController<List<PortalSharedFile>>.broadcast();

  Stream<List<PortalSharedFile>> get stream => _controller.stream;
  List<PortalSharedFile> get items => _items.values.toList(growable: false);

  Future<void> addFiles(List<File> files) async {
    for (final file in files) {
      if (!await file.exists()) continue;
      final stat = await file.stat();
      final id = base64UrlEncode(utf8.encode(file.path));
      _items[id] = PortalSharedFile(
        id: id,
        name: p.basename(file.path),
        path: file.path,
        sizeBytes: stat.size,
        mimeType: lookupMimeType(file.path) ?? 'application/octet-stream',
      );
    }
    _emit();
  }

  void removeFile(String id) {
    if (_items.remove(id) != null) {
      _emit();
    }
  }

  void clear() {
    if (_items.isNotEmpty) {
      _items.clear();
      _emit();
    }
  }

  PortalSharedFile? findById(String id) => _items[id];

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(items);
    }
  }

  Future<void> dispose() async {
    await _controller.close();
  }
}
