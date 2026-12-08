import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../routing/route_paths.dart';

/// Centralized logout (Task 15 Step 10) - the ONE place `AuthRepository.signOut()`
/// is called from the UI. Any screen that needs a sign-out affordance
/// (the dashboard, or a protected placeholder screen) uses this widget
/// instead of wiring its own `onPressed: () => ...signOut()`, so the
/// logout flow - `Firebase signOut() -> clear auth state -> return to the
/// public dashboard` - is implemented exactly once (Step 1: "do not
/// duplicate authentication logic").
///
/// Ending the Firebase session is ALL this does - it never touches the
/// Inaivu `User` row in Supabase (there is no client-side "delete my
/// account" action anywhere in this app, and there shouldn't be one
/// implied by signing out).
///
/// Explicitly navigates to [RoutePaths.dashboard] after signing out,
/// rather than relying solely on `app_router.dart`'s redirect logic - if
/// the user was on a protected route when they signed out, the redirect
/// logic alone would bounce them to `/sign-in?redirect=<that protected
/// route>`, which reads as "sign back in to get back to where you just
/// intentionally left" - not what "return to public dashboard" (Step 10)
/// means. An explicit navigation here avoids that ambiguity.
class SignOutButton extends ConsumerWidget {
  const SignOutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.logout),
      tooltip: 'Sign out',
      visualDensity: VisualDensity.compact,
      onPressed: () async {
        await ref.read(authRepositoryProvider).signOut();
        if (context.mounted) context.go(RoutePaths.dashboard);
      },
    );
  }
}
