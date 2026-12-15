import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:movex/features/app_manager/data/apk_manager_service.dart';
import 'package:movex/features/smart_inbox/data/smart_inbox_router.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_category.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_item.dart';
import 'package:open_filex/open_filex.dart';

class InboxState extends Equatable {
  const InboxState({
    this.items = const [],
    this.selectedCategory,
    this.autoSort = true,
    this.baseFolderPath = '',
    this.isLoading = true,
    this.errorMessage,
  });

  final List<InboxItem> items;
  final InboxCategory? selectedCategory;
  final bool autoSort;
  final String baseFolderPath;
  final bool isLoading;
  final String? errorMessage;

  List<InboxItem> get filteredItems {
    if (selectedCategory == null) return items;
    return items.where((i) => i.category == selectedCategory).toList();
  }

  InboxState copyWith({
    List<InboxItem>? items,
    InboxCategory? selectedCategory,
    bool clearCategory = false,
    bool? autoSort,
    String? baseFolderPath,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return InboxState(
      items: items ?? this.items,
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      autoSort: autoSort ?? this.autoSort,
      baseFolderPath: baseFolderPath ?? this.baseFolderPath,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        items,
        selectedCategory,
        autoSort,
        baseFolderPath,
        isLoading,
        errorMessage,
      ];
}

class InboxCubit extends Cubit<InboxState> {
  InboxCubit({
    required SmartInboxRouter router,
    required this._apkManager,
  })  : _router = router,
        super(InboxState(autoSort: router.autoSort));

  final SmartInboxRouter _router;
  final ApkManagerService _apkManager;

  Future<void> refresh() async {
    emit(state.copyWith(isLoading: true, clearError: true));
    try {
      final baseDir = await _router.getBaseDirectory();
      final items = await _router.scanInbox(baseDir);
      if (isClosed) return;
      emit(
        state.copyWith(
          items: items,
          baseFolderPath: baseDir.path,
          autoSort: _router.autoSort,
          isLoading: false,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, errorMessage: e.toString()));
    }
  }

  void selectCategory(InboxCategory? category) {
    emit(
      state.copyWith(
        selectedCategory: category,
        clearCategory: category == null,
      ),
    );
  }

  Future<void> setAutoSort(bool value) async {
    await _router.setAutoSort(value);
    if (!isClosed) emit(state.copyWith(autoSort: value));
  }

  Future<void> setBaseFolder(String path) async {
    await _router.setBaseDirectory(path);
    await refresh();
  }

  Future<void> openItem(InboxItem item) async {
    if (item.isApk && _apkManager.isSupportedPlatform) {
      await _apkManager.installApk(item.path);
      return;
    }
    await OpenFilex.open(item.path);
  }

  Future<void> deleteItem(InboxItem item) async {
    final f = File(item.path);
    if (await f.exists()) {
      await f.delete();
    }
    await refresh();
  }
}
