import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';

/// Standard content card - consistent padding/border/radius (from
/// `CardTheme` in `app_theme.dart`) wherever a future screen needs to
/// group content (a job summary, a profile section, etc.).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(AppSpacing.md)});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final card = Card(
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return card;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(20), child: card);
  }
}
