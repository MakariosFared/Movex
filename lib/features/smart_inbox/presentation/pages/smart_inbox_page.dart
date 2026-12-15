import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movex/core/l10n/app_strings.dart';
import 'package:movex/core/l10n/locale_cubit.dart';
import 'package:movex/core/theme/app_theme.dart';
import 'package:movex/core/widgets/empty_state_view.dart';
import 'package:movex/core/widgets/hero_heading.dart';
import 'package:movex/core/widgets/shimmer_placeholder.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_category.dart';
import 'package:movex/features/smart_inbox/domain/entities/inbox_item.dart';
import 'package:movex/features/smart_inbox/presentation/cubit/inbox_cubit.dart';
import 'package:movex/core/theme/movex_icons.dart';

class SmartInboxPage extends StatelessWidget {
  const SmartInboxPage({
    super.key,
    required this.isDesktop,
    required this.onOpenSettings,
  });

  final bool isDesktop;
  final VoidCallback onOpenSettings;

  IconData _categoryIcon(InboxCategory cat) {
    switch (cat) {
      case InboxCategory.pictures:
        return MovexIcons.photo;
      case InboxCategory.videos:
        return MovexIcons.video;
      case InboxCategory.apks:
        return MovexIcons.android;
      case InboxCategory.documents:
        return MovexIcons.document;
      case InboxCategory.audio:
        return MovexIcons.audio;
      case InboxCategory.archives:
        return MovexIcons.archive;
      case InboxCategory.other:
        return MovexIcons.file;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(context.watch<LocaleCubit>().state);
    final state = context.watch<InboxCubit>().state;
    final accent = AppTheme.accentOf(context);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => context.read<InboxCubit>().refresh(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            isDesktop ? 28 : 20,
            isDesktop ? 24 : 14,
            isDesktop ? 28 : 20,
            28,
          ),
          children: [
            HeroHeading(
              title: s.inboxTitle,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => context.read<InboxCubit>().refresh(),
                    tooltip: s.refresh,
                    icon: Icon(MovexIcons.refresh, size: 20),
                  ),
                  if (!isDesktop)
                    IconButton(
                      onPressed: onOpenSettings,
                      tooltip: s.settings,
                      icon: Icon(MovexIcons.settings, size: 22),
                    ),
                ],
              ),
            ),
            if (state.baseFolderPath.isNotEmpty) ...[
              const SizedBox(height: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  state.baseFolderPath,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.autoSortLabel,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                fontSize: 14,
                              ),
                        ),
                        Text(
                          'Pictures · Videos · APKs · Documents',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: state.autoSort,
                    onChanged: (v) => context.read<InboxCubit>().setAutoSort(v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _CategoryFilterChip(
                    label: '${s.allCategories} (${state.items.length})',
                    selected: state.selectedCategory == null,
                    onTap: () =>
                        context.read<InboxCubit>().selectCategory(null),
                  ),
                  const SizedBox(width: 8),
                  for (final cat in InboxCategory.values) ...[
                    _CategoryFilterChip(
                      label:
                          '${s.isArabic ? cat.labelAr : cat.labelEn} (${state.items.where((i) => i.category == cat).length})',
                      selected: state.selectedCategory == cat,
                      onTap: () =>
                          context.read<InboxCubit>().selectCategory(cat),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (state.isLoading) ...[
              const ShimmerPlaceholder(height: 64),
              const SizedBox(height: 8),
              const ShimmerPlaceholder(height: 64),
            ] else if (state.errorMessage != null)
              EmptyStateView(
                icon: MovexIcons.warning,
                title: s.inboxTitle,
                subtitle: state.errorMessage!,
                accentColor: AppTheme.roseDanger,
                actionLabel: s.retry,
                onAction: () => context.read<InboxCubit>().refresh(),
              )
            else if (state.filteredItems.isEmpty)
              EmptyStateView(
                icon: MovexIcons.inbox,
                title: s.noInboxTitle,
                subtitle: s.noInboxSubtitle,
                actionLabel: s.refresh,
                onAction: () => context.read<InboxCubit>().refresh(),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < state.filteredItems.length; i++) ...[
                    _InboxItemRow(
                      item: state.filteredItems[i],
                      icon: _categoryIcon(state.filteredItems[i].category),
                      categoryLabel: s.isArabic
                          ? state.filteredItems[i].category.labelAr
                          : state.filteredItems[i].category.labelEn,
                      accent: accent,
                      strings: s,
                      onOpen: () => context
                          .read<InboxCubit>()
                          .openItem(state.filteredItems[i]),
                      onDelete: () => _confirmDelete(
                        context,
                        state.filteredItems[i],
                        s,
                      ),
                    ),
                    if (i < state.filteredItems.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 66,
                        color: AppTheme.hairlineOf(context),
                      ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    InboxItem item,
    AppStrings s,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.confirmDeleteTitle),
        content: Text('${item.name}\n\n${s.confirmDeleteBody}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.roseDanger,
              foregroundColor: Colors.white,
            ),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<InboxCubit>().deleteItem(item);
    }
  }
}

class _CategoryFilterChip extends StatelessWidget {
  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: AppTheme.easeOutExpo,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.interactiveOf(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).textTheme.bodyMedium?.color,
              ),
        ),
      ),
    );
  }
}

class _InboxItemRow extends StatelessWidget {
  const _InboxItemRow({
    required this.item,
    required this.icon,
    required this.categoryLabel,
    required this.accent,
    required this.strings,
    required this.onOpen,
    required this.onDelete,
  });

  final InboxItem item;
  final IconData icon;
  final String categoryLabel;
  final Color accent;
  final AppStrings strings;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                size: 20,
                color: item.isApk ? accent : null,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${AppStrings.formatBytes(item.sizeBytes)} · $categoryLabel',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onOpen,
              tooltip: item.isApk ? strings.installApk : strings.open,
              icon: Icon(
                item.isApk
                    ? MovexIcons.download
                    : MovexIcons.openExternal,
                size: 19,
              ),
            ),
            IconButton(
              onPressed: onDelete,
              tooltip: strings.delete,
              color: AppTheme.roseDanger,
              icon: Icon(MovexIcons.trash, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}
