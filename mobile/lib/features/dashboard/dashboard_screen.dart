import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../applications/my_applications_controller.dart';
import '../business/business_profile_status_controller.dart';
import '../business/my_jobs_controller.dart';
import '../business/nearby_workers_provider.dart';
import '../jobs/job_list_controller.dart';
import '../jobs/nearby_jobs_provider.dart';
import '../notifications/notifications_controller.dart';
import '../worker/worker_profile_status_controller.dart';
import 'app_mode.dart';
import 'app_mode_controller.dart';
import 'business_home.dart';
import 'dashboard_location_title.dart';
import 'mode_switch.dart';
import 'worker_home.dart';

/// `/dashboard` - the home screen, reachable with NO sign-in required.
/// Four variants from the redesign, picked by sign-in state x [AppMode]:
///
///   guest    + worker   -> 03 "Find the right work near you"
///   guest    + business -> 04 "Hire verified workers today"
///   signedIn + worker   -> 10 greeting, shift card, job tabs
///   signedIn + business -> 15 greeting, stats, post-a-job, your jobs
///
/// The Find work / Hire workers switch sits under the header on every
/// variant; the floating nav follows the mode.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _refresh(WidgetRef ref, AppMode mode, bool isSignedIn) async {
    if (mode.isWorker) {
      ref.invalidate(nearbyJobsProvider);
      await Future.wait([
        ref.read(jobListProvider.notifier).refresh(),
        if (isSignedIn) ref.read(myApplicationsProvider.notifier).refresh(),
      ]);
    } else {
      ref.invalidate(nearbyWorkersProvider);
      if (isSignedIn) await ref.read(myJobsProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final isSignedIn = ref.watch(authStateProvider).isAuthenticated;

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _refresh(ref, mode, isSignedIn),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ModeTransition(
                      mode: mode,
                      child: KeyedSubtree(
                        key: ValueKey(('header', isSignedIn, isSignedIn ? mode : null)),
                        child: !isSignedIn
                            ? const _GuestHeader()
                            : mode.isWorker
                            ? const _WorkerHeader()
                            : const _BusinessHeader(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const ModeSwitch(),
                    const SizedBox(height: 22),
                    _ModeTransition(
                      mode: mode,
                      child: KeyedSubtree(
                        key: ValueKey(('content', isSignedIn, mode)),
                        child: switch ((isSignedIn, mode)) {
                          (false, AppMode.worker) => const GuestWorkerHome(),
                          (false, AppMode.business) => const GuestBusinessHome(),
                          (true, AppMode.worker) => const SignedInWorkerHome(),
                          (true, AppMode.business) => const SignedInBusinessHome(),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const InaivuBottomNav(current: NavTab.home),
    );
  }
}

/// Cross-fades the home content when switching Find work <-> Hire
/// workers, sliding it in from the side of the tab that was tapped (Hire
/// workers is on the right, so its content arrives from the right). Only
/// the outgoing child fades - it's laid out on top of the incoming one
/// (top-aligned) so the page height never jumps mid-animation.
class _ModeTransition extends StatelessWidget {
  const _ModeTransition({required this.mode, required this.child});

  final AppMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fromRight = mode.isBusiness;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      reverseDuration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final incoming = child.key == this.child.key;
        final offset = Tween<Offset>(
          begin: Offset((incoming == fromRight) ? 0.08 : -0.08, 0),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: child,
    );
  }
}

class _GuestHeader extends StatelessWidget {
  const _GuestHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Flexible(child: DashboardLocationTitle()),
        const SizedBox(width: 12),
        Material(
          color: AppColors.primary,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => context.go(RoutePaths.signIn),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Text(
                'Sign in',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NotificationBell extends ConsumerWidget {
  const _NotificationBell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(notificationsProvider).value?.any((n) => !n.isRead) ?? false;
    return CircleIconButton(
      icon: Icons.notifications_none_rounded,
      tooltip: 'Notifications',
      showDot: unread,
      onTap: () => context.push(RoutePaths.notifications),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.avatar, required this.overline, required this.title});

  final Widget avatar;
  final String overline;
  final Widget title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        avatar,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                overline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 2),
              title,
            ],
          ),
        ),
        const SizedBox(width: 12),
        const _NotificationBell(),
      ],
    );
  }
}

class _WorkerHeader extends ConsumerWidget {
  const _WorkerHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(workerProfileStatusProvider).value;
    final worker = status is WorkerProfileFound ? status.worker : null;
    final firstName = worker?.name.trim().split(RegExp(r'\s+')).first;

    return _Greeting(
      avatar: GestureDetector(
        onTap: () => context.go(RoutePaths.workerProfile),
        child: InitialsAvatar(name: worker?.name ?? 'You', imageUrl: worker?.profileImageUrl, size: 48),
      ),
      overline: firstName == null ? 'Hi there 👋' : 'Hi $firstName 👋',
      title: const DashboardLocationTitle(pill: false),
    );
  }
}

class _BusinessHeader extends ConsumerWidget {
  const _BusinessHeader();

  static String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(businessProfileStatusProvider).value;
    final business = status is BusinessProfileFound ? status.business : null;
    final name = business?.businessName ?? 'Your business';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Same shared location as the Find work header (and the guest
        // header before sign-in) - one detected location, shown at the
        // top everywhere, never a second independent one for Hire.
        const DashboardLocationTitle(),
        const SizedBox(height: 14),
        _Greeting(
          avatar: GestureDetector(
            onTap: () => context.go(RoutePaths.businessProfile),
            child: InitialsAvatar(
              name: name,
              imageUrl: business?.profileImageUrl,
              size: 48,
              square: true,
              color: AppColors.accent,
            ),
          ),
          overline: _greeting(),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
