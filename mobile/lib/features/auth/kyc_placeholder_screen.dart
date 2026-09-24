import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';

/// KYC verification step, placed after profile creation in the
/// onboarding flow (see `route_paths.dart`'s onboarding block) - added on
/// explicit product request as a placeholder ("give proper next button,
/// should be included later"), NOT a working verification flow. There is
/// no backend endpoint for it yet either (`KYC`/`KYCService`/`KYCRepository`
/// exist on the backend - backend/app/models/kyc.py - but nothing wires
/// them to a route, same "model exists, nothing built on top of it yet"
/// gap `Message` had before this task added its endpoints). Tapping
/// "Next" does NOT call the backend or change `User.kyc_status` at all -
/// it only continues the local navigation flow, exactly as asked.
class KycPlaceholderScreen extends StatelessWidget {
  const KycPlaceholderScreen({super.key, this.redirectPath});

  final String? redirectPath;

  @override
  Widget build(BuildContext context) {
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
                  const Spacer(flex: 2),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                      child: const Icon(Icons.verified_user_outlined, size: 44, color: AppColors.accent),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Identity verification', style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    "We'll ask you to verify your identity (KYC) soon to build trust on Inaivu. "
                    "This isn't required yet - you can continue and complete it later.",
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary, height: 1.45),
                  ),
                  const Spacer(flex: 3),
                  AppPrimaryButton(label: 'Next', onPressed: () => context.go(redirectPath ?? RoutePaths.dashboard)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
