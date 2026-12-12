import 'package:flutter/material.dart';

import '../../core/app_palette.dart';
import 'glass_card.dart';

/// A round glass button with one icon, for top bars.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: 44,
        child: GlassCard(
          onTap: onPressed,
          semanticLabel: tooltip,
          radius: 22,
          padding: EdgeInsets.zero,
          child: Center(child: Icon(icon, size: 21, color: palette.text)),
        ),
      ),
    );
  }
}
