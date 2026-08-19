import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../routing/route_paths.dart';
import '../auth/sign_out_button.dart';
import 'app_mode_controller.dart';

/// Clear logged-in/out indicator (Task 16 Step 11) - shown in the
/// dashboard's `AppBar`. Just a profile icon + sign-out when signed in;
/// the phone number used to also show here but was redundant with the
/// profile screen itself and crowded the AppBar (Task 16 Step 12).
class AuthIndicator extends ConsumerWidget {
  const AuthIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    if (!authState.isAuthenticated) {
      return TextButton(onPressed: () => context.go(RoutePaths.signIn), child: const Text('Sign in'));
    }

    final mode = ref.watch(appModeProvider);
    final profilePath = mode.isWorker ? RoutePaths.workerProfile : RoutePaths.businessProfile;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const CircleAvatar(radius: 14, child: Icon(Icons.person, size: 16)),
          tooltip: 'My profile',
          visualDensity: VisualDensity.compact,
          onPressed: () => context.push(profilePath),
        ),
        const SignOutButton(),
      ],
    );
  }
}
