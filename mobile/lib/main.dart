import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/providers.dart';
import 'core/theme/app_theme.dart';
import 'features/dashboard/splash_screen.dart';
import 'features/notifications/notification_registration_controller.dart';
import 'features/notifications/push_notification_listener.dart';
import 'firebase_options.dart';
import 'routing/app_router.dart';

/// Global - needed so [PushNotificationListener] can show a foreground
/// notification `SnackBar` (Step 12) from OUTSIDE any particular screen's
/// own `BuildContext`, since a push can arrive while literally any screen
/// is showing.
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Without this, Flutter's default web/desktop `ScrollBehavior` only
/// treats touch drags as scroll gestures - a mouse click-and-drag over
/// list content does nothing, and the only way to scroll with a mouse is
/// to grab the thin scrollbar thumb at the right edge (the "scroll only
/// works on the right side" bug). Adding `mouse`/`trackpad` here makes
/// click-and-drag (and trackpad swipes) scroll everywhere, matching
/// native browser/desktop behavior.
class _AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.load();

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (error) {
    // No Firebase project has been configured for this app yet (see
    // docs/flutter-development.md's "Firebase setup" section) - this is
    // expected until `flutterfire configure` (or manual platform config
    // files) has been run once for a real Firebase project. Surfacing a
    // clear message here beats a cryptic native crash with no pointer to
    // what to do about it. The app still starts - the public
    // dashboard/jobs routes work with no Firebase dependency at all; only
    // sign-in and anything behind it will fail until this is resolved.
    debugPrint(
      'Firebase.initializeApp() failed: $error\n'
      'This is expected if no Firebase project has been configured yet - '
      'see docs/flutter-development.md "Firebase setup". '
      'Public routes will still work; sign-in will not.',
    );
  }

  runApp(ProviderScope(overrides: [appConfigProvider.overrideWithValue(config)], child: const EgoApp()));
}

class EgoApp extends ConsumerWidget {
  const EgoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    // Activates device-token registration for the lifetime of the app
    // (Task 21 Steps 4-6) - watched here, at the root, so it starts
    // reacting to sign-in/sign-out from app launch, not from whichever
    // screen happens to be showing.
    ref.watch(notificationRegistrationControllerProvider);
    final isInitializing = ref.watch(authStateProvider).isInitializing;

    return MaterialApp.router(
      title: 'Inaivu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      scrollBehavior: _AppScrollBehavior(),
      routerConfig: router,
      scaffoldMessengerKey: scaffoldMessengerKey,
      builder: (context, child) {
        // The splash screen replaces the routed page for the brief
        // window before Firebase reports a definitive sign-in state -
        // see SplashScreen's doc comment. Still wrapped in
        // PushNotificationListener/the real MaterialApp (theming,
        // Directionality) rather than a separate app shell.
        return PushNotificationListener(
          scaffoldMessengerKey: scaffoldMessengerKey,
          // A cross-fade (not an instant swap) between the splash and the
          // real app - `switchInCurve`/`switchOutCurve` are asymmetric
          // (fade out faster than the incoming content fades+scales in)
          // so the handoff reads as one continuous motion rather than a
          // flicker. Each side needs a distinct `Key` for AnimatedSwitcher
          // to recognize this as a child change worth animating at all.
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (widget, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween(begin: 0.98, end: 1.0).animate(animation),
                child: widget,
              ),
            ),
            child: isInitializing
                ? const SplashScreen(key: ValueKey('splash'))
                : KeyedSubtree(key: const ValueKey('app'), child: child!),
          ),
        );
      },
    );
  }
}
