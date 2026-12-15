import 'package:material_ui/material_ui.dart';

/// Editorial display title with subtle left-to-right monochrome text gradient.
class HeroHeading extends StatelessWidget {
  const HeroHeading({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = isDark
        ? const [Color(0xFFFFFFFF), Color(0xFF9B9B9B)]
        : const [Color(0xFF000000), Color(0xFF666666)];

    final textWidget = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: colors,
      ).createShader(bounds),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.headlineLarge,
      ),
    );

    if (trailing == null) return textWidget;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: textWidget),
        const SizedBox(width: 12),
        trailing!,
      ],
    );
  }
}
