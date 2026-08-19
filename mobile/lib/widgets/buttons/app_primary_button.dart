import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Standard primary action button. Shows a spinner in place of its label
/// and disables itself while [isLoading] - every screen that submits a
/// form/action should use this instead of a bare `ElevatedButton`, so
/// loading state is handled consistently everywhere.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({super.key, required this.label, required this.onPressed, this.isLoading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      child: isLoading
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.background),
            )
          : Text(label),
    );
  }
}
