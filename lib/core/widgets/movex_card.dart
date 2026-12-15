import 'package:material_ui/material_ui.dart';
import 'package:movex/core/theme/app_theme.dart';

/// Recessed flat surface container with zero default border chrome.
class MovexCard extends StatelessWidget {
  const MovexCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlighted = false,
    this.borderRadius = 16,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlighted;
  final double borderRadius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accentOf(context);
    final bgColor = color ?? AppTheme.surfaceOf(context);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(borderRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: Container(
          padding: padding,
          decoration: highlighted
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(borderRadius),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                )
              : null,
          child: child,
        ),
      ),
    );
  }
}
