import 'package:material_ui/material_ui.dart';
import 'package:movex/core/theme/app_theme.dart';

/// Compact square-corner label tag replacing pill badges.
class SquareTag extends StatelessWidget {
  const SquareTag({
    super.key,
    required this.label,
    this.accentColor,
  });

  final String label;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final bg = accentColor != null
        ? accentColor!.withValues(alpha: 0.14)
        : AppTheme.interactiveOf(context);
    final fg = accentColor ?? Theme.of(context).textTheme.bodySmall?.color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }
}
