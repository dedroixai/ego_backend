import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// The redesign's primary CTA - an ink-black pill with the label on the
/// left and a red circle carrying an arrow (or [trailingIcon]) on the
/// right ("Send code", "Continue", "Apply now", "Review & post"...).
/// Still an `ElevatedButton` underneath so it keeps the theme's
/// disabled/pressed states.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.trailingIcon = Icons.arrow_forward,
    this.showTrailing = true,
    this.backgroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData trailingIcon;
  final bool showTrailing;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final enabled = !isLoading && onPressed != null;
    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: backgroundColor,
        minimumSize: const Size(double.infinity, 58),
        padding: EdgeInsets.fromLTRB(24, 6, showTrailing ? 7 : 24, 6),
      ),
      child: isLoading
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.background),
            )
          : Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: showTrailing ? TextAlign.start : TextAlign.center,
                  ),
                ),
                if (showTrailing)
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: enabled ? AppColors.accent : AppColors.textTertiary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(trailingIcon, color: Colors.white, size: 20),
                  ),
              ],
            ),
    );
  }
}
