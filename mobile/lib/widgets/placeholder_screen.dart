import 'package:flutter/material.dart';

import '../core/constants/app_spacing.dart';

/// Stand-in for a route whose real screen hasn't been built yet
/// (Task 14 is architecture-only - see the project's `IMPORTANT: DO NOT
/// implement complete screens yet`). Every protected/feature route below
/// renders this for now so `lib/routing/app_router.dart` has a real,
/// navigable destination to prove the routing/auth/mode wiring works,
/// without building the actual feature UI. [details], when provided, is
/// shown as-is - used during manual verification to display things like
/// the signed-in user's email or the current Worker/Business mode.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, this.details, this.appBarActions});

  final String title;
  final String? details;

  /// Optional `AppBar.actions` - e.g. a `SignOutButton` for a protected
  /// route. Passed in by the caller (`app_router.dart`) rather than
  /// imported here, so this generic widget stays feature-agnostic (see
  /// `lib/widgets/`'s role in `docs/flutter-architecture.md`).
  final List<Widget>? appBarActions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: appBarActions),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.construction_outlined, size: 40),
              const SizedBox(height: AppSpacing.md),
              Text('$title - coming soon', style: Theme.of(context).textTheme.titleMedium),
              if (details != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(details!, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
