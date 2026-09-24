import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/buttons/app_secondary_button.dart';
import '../dashboard/dashboard_location_title.dart';
import '../dashboard/device_location_controller.dart';
import '../jobs/job_list_controller.dart';

/// Screen 07 - "See jobs close to home". Shown after OTP when no location
/// has been resolved yet (see `SignInScreen._goToDestination`). "Allow
/// location" asks the OS via [DeviceLocationController.retry]; "Enter
/// area manually" opens the same location picker the home header uses.
/// Either way (or "Skip") continues to [redirectPath].
class LocationPermissionScreen extends ConsumerWidget {
  const LocationPermissionScreen({super.key, this.redirectPath});

  final String? redirectPath;

  void _continue(BuildContext context) => context.go(redirectPath ?? RoutePaths.dashboard);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(deviceLocationControllerProvider);
    final isLocating = location.isLoading;
    final openJobs = ref.watch(jobListProvider).value?.length;

    ref.listen(deviceLocationControllerProvider, (previous, next) {
      if (previous?.isLoading == true && next.value != null) _continue(context);
    });

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 5,
                        decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(3)),
                      ),
                      const SizedBox(width: 6),
                      for (var i = 0; i < 2; i++) ...[
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(color: AppColors.border, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                      ],
                      const Spacer(),
                      TextButton(
                        onPressed: () => _continue(context),
                        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(32)),
                      child: Stack(
                        children: [
                          const Center(child: _PulsingPin()),
                          if (openJobs != null)
                            Positioned(
                              left: 20,
                              bottom: 20,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '$openJobs ${openJobs == 1 ? 'job' : 'jobs'} open now',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text('See jobs close to home', style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    'We use your location only to show nearby work and travel distance.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary, height: 1.45),
                  ),
                  const SizedBox(height: 24),
                  AppPrimaryButton(
                    label: 'Allow location',
                    isLoading: isLocating,
                    onPressed: () async {
                      await ref.read(deviceLocationControllerProvider.notifier).retry();
                      if (!context.mounted) return;
                      if (ref.read(deviceLocationControllerProvider).value == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Couldn't get your location. Enter your area instead.")),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  AppSecondaryButton(
                    label: 'Enter area manually',
                    onPressed: () async {
                      await showLocationPicker(context);
                      if (!context.mounted) return;
                      if (ref.read(deviceLocationControllerProvider).value != null) _continue(context);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsingPin extends StatefulWidget {
  const _PulsingPin();

  @override
  State<_PulsingPin> createState() => _PulsingPinState();
}

class _PulsingPinState extends State<_PulsingPin> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 240,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => CustomPaint(painter: _RingsPainter(_controller.value), child: child),
        child: Center(
          child: Container(
            width: 146,
            height: 146,
            decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Center(
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(Icons.location_on_outlined, color: Colors.white, size: 36),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = AppColors.accent.withValues(alpha: 0.35);
    // Dashed outer ring.
    const dashes = 48;
    for (var i = 0; i < dashes; i++) {
      final start = (i / dashes) * 6.2832 + t * 0.6;
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, 0.07, false, paint);
    }
    // Expanding pulse.
    final pulse = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.accent.withValues(alpha: 0.25 * (1 - t));
    canvas.drawCircle(center, 40 + (radius - 40) * t, pulse);
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) => oldDelegate.t != t;
}
