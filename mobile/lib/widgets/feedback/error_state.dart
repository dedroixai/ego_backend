import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Standard "something went wrong" state. Takes a plain [message] string
/// (pass `AppException.message` - never a raw exception's `toString()` or
/// a stack trace - see `lib/core/errors/app_exception.dart`'s doc comment
/// on why every `AppException.message` is already UI-safe).
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
