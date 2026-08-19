import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../models/worker.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inputs/app_text_field.dart';
import '../../widgets/profile_avatar_picker.dart';
import '../auth/sign_out_button.dart';
import 'worker_profile_form_controller.dart';
import 'worker_profile_image_controller.dart';
import 'worker_profile_status_controller.dart';

/// `/worker/profile` (Task 20 prerequisite) - `/worker/profile` was still
/// a `PlaceholderScreen` (see `lib/routing/app_router.dart`'s history) -
/// Task 17 Step 14 deliberately deferred a real Worker Profile screen
/// ("Only provide the required flow, not a full profile feature") since
/// nothing needed one yet. Task 20's Step 7 ("Update the Worker Profile
/// UI... tap profile image") assumes one exists, so building it - as a
/// direct mirror of the already-established `BusinessProfileScreen`
/// (Task 18) - is this task's own necessary prerequisite, confirmed with
/// the user before starting. No new backend/repository logic was needed:
/// `WorkerRepository`/`WorkerApiService`/`WorkerProfileStatusController`
/// all already existed (Tasks 14/16), untouched here except for the new
/// `profileImageUrl` passthrough.
///
///   Widget -> WorkerProfileStatusController -> WorkerRepository
///   -> ApiClient -> GET /api/v1/workers/me -> FastAPI
///
/// Same four states as Business Profile: loading, no profile (a create
/// form - never auto-created), found (a read-only view + "Edit profile"),
/// error+retry.
class WorkerProfileScreen extends ConsumerStatefulWidget {
  const WorkerProfileScreen({super.key, this.redirectPath});

  /// Set when reached via `/worker/profile?redirect=...` (Task 17 Step
  /// 14's "No Worker Profile -> Worker Profile Setup -> Return to Job"
  /// plumbing) - navigated to after a successful profile CREATE, exactly
  /// like `SignInScreen`/`RegisterScreen` already do on successful
  /// sign-in. Not used on an EDIT (a profile already existed - there was
  /// nothing blocking the original action).
  final String? redirectPath;

  @override
  ConsumerState<WorkerProfileScreen> createState() => _WorkerProfileScreenState();
}

class _WorkerProfileScreenState extends ConsumerState<WorkerProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(workerProfileStatusProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Worker profile'), actions: const [SignOutButton()]),
      body: SafeArea(
        child: status.when(
          loading: () => const LoadingIndicator(message: 'Loading your worker profile...'),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is AppException ? error.message : 'Something went wrong. Please try again.',
              onRetry: () => ref.read(workerProfileStatusProvider.notifier).refresh(),
            ),
          ),
          data: (workerStatus) => switch (workerStatus) {
            WorkerProfileLoading() => const LoadingIndicator(),
            WorkerProfileMissing() => _WorkerProfileForm(redirectPath: widget.redirectPath),
            WorkerProfileError(:final exception) => Center(
              child: ErrorState(
                message: exception.message,
                onRetry: () => ref.read(workerProfileStatusProvider.notifier).refresh(),
              ),
            ),
            WorkerProfileFound(:final worker) => _editing
                ? _WorkerProfileForm(existing: worker, onCancel: () => setState(() => _editing = false))
                : _WorkerProfileView(worker: worker, onEdit: () => setState(() => _editing = true)),
          },
        ),
      ),
    );
  }
}

class _WorkerProfileView extends ConsumerWidget {
  const _WorkerProfileView({required this.worker, required this.onEdit});

  final Worker worker;
  final VoidCallback onEdit;

  Future<void> _pickAndUploadImage(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(workerProfileImageControllerProvider.notifier).pickAndUpload();
    if (!context.mounted) return;

    if (!ok) {
      final error = ref.read(workerProfileImageControllerProvider).error;
      ref.read(workerProfileImageControllerProvider.notifier).reset();
      if (error == null) return; // cancelled picker - silent no-op (Step 6)

      final message = switch (error) {
        StorageException() => error.message,
        AppException() => error.message,
        _ => 'Something went wrong. Please try again.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile photo updated')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final imageState = ref.watch(workerProfileImageControllerProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: ProfileAvatarPicker(
              imageUrl: worker.profileImageUrl,
              isLoading: imageState.isLoading,
              onTap: () => _pickAndUploadImage(context, ref),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(worker.name, style: textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.md),
          if (worker.skills.isNotEmpty) ...[
            _ProfileRow(icon: Icons.build_outlined, label: worker.skills.join(', ')),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (worker.serviceLocations.isNotEmpty) ...[
            _ProfileRow(icon: Icons.location_on_outlined, label: worker.serviceLocations.join(', ')),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (worker.experience != null) ...[
            _ProfileRow(icon: Icons.work_history_outlined, label: '${worker.experience} years experience'),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (worker.expectedWage != null) ...[
            _ProfileRow(icon: Icons.payments_outlined, label: 'Expected wage: ₹${worker.expectedWage}'),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (worker.availability != null) ...[
            _ProfileRow(icon: Icons.schedule_outlined, label: worker.availability!),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (worker.rating != null) _ProfileRow(icon: Icons.star_outline, label: 'Rating: ${worker.rating}'),
          // Never shown: Firebase UID, user_id, bank_details (write-only
          // server-side - `Worker` has no field to even hold it after a
          // fetch, see lib/models/worker.dart), or any other
          // internal/sensitive field.
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(label: 'Edit profile', onPressed: onEdit),
        ],
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    );
  }
}

/// Shared create/edit form - `existing == null` means "create"; non-null
/// means "edit" (same pre-populate principle as Business Profile's form).
/// `skills`/`serviceLocations` are comma-separated text input parsed to a
/// list - `WorkerCreate`/`WorkerUpdate` (backend/app/schemas/worker.py)
/// take a real list, not a delimited string; this is purely an input
/// convenience, parsed before submission. `bank_details` is deliberately
/// NOT a field here - same sensitive-field exclusion `BusinessProfileScreen`
/// applies (nothing sensitive belongs in a general profile form).
class _WorkerProfileForm extends ConsumerStatefulWidget {
  const _WorkerProfileForm({this.existing, this.onCancel, this.redirectPath});

  final Worker? existing;
  final VoidCallback? onCancel;
  final String? redirectPath;

  @override
  ConsumerState<_WorkerProfileForm> createState() => _WorkerProfileFormState();
}

class _WorkerProfileFormState extends ConsumerState<_WorkerProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.existing?.name);
  late final _skillsController = TextEditingController(text: widget.existing?.skills.join(', '));
  late final _serviceLocationsController = TextEditingController(
    text: widget.existing?.serviceLocations.join(', '),
  );
  late final _experienceController = TextEditingController(text: widget.existing?.experience?.toString());
  late final _expectedWageController = TextEditingController(text: widget.existing?.expectedWage);
  late final _availabilityController = TextEditingController(text: widget.existing?.availability);

  @override
  void dispose() {
    _nameController.dispose();
    _skillsController.dispose();
    _serviceLocationsController.dispose();
    _experienceController.dispose();
    _expectedWageController.dispose();
    _availabilityController.dispose();
    super.dispose();
  }

  List<String> _parseList(String text) {
    return text
        .split(',')
        .map((entry) => entry.trim())
        .where((entry) => entry.isNotEmpty)
        .toList();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Captured BEFORE the await, not read again afterward - on a
    // successful CREATE, `notifier.create()` itself refreshes
    // `workerProfileStatusProvider` (see its doc comment), and THAT
    // triggers `WorkerProfileScreen` to rebuild and swap this very form
    // out for the read-only view (`WorkerProfileMissing` -> `WorkerProfileFound`
    // takes a different switch branch) - synchronously enough, in
    // practice, that this State can already be disposed by the time
    // `await` returns control here. `context`/`ref` would no longer be
    // safe to use at that point; `router`/`scaffoldMessenger`/`notifier`/
    // `authRepository` are plain objects that stay valid regardless
    // (found via a real onboarding-flow test where the post-create
    // redirect to KYC was silently never happening).
    final notifier = ref.read(workerProfileFormControllerProvider.notifier);
    final authRepository = ref.read(authRepositoryProvider);
    final router = GoRouter.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final name = _nameController.text.trim();
    final skills = _parseList(_skillsController.text);
    final serviceLocations = _parseList(_serviceLocationsController.text);
    final experienceText = _experienceController.text.trim();
    final expectedWageText = _expectedWageController.text.trim();
    final availability = _availabilityController.text.trim().isEmpty ? null : _availabilityController.text.trim();

    final Object? error;
    if (widget.existing == null) {
      error = await notifier.create(
        name: name,
        skills: skills,
        serviceLocations: serviceLocations,
        experience: experienceText.isEmpty ? null : int.tryParse(experienceText),
        expectedWage: expectedWageText.isEmpty ? null : expectedWageText,
        availability: availability,
      );
    } else {
      error = await notifier.updateProfile(
        name: name,
        skills: skills,
        serviceLocations: serviceLocations,
        experience: experienceText.isEmpty ? null : int.tryParse(experienceText),
        expectedWage: expectedWageText.isEmpty ? null : expectedWageText,
        availability: availability,
      );
    }

    if (error != null) {
      notifier.reset();

      // Same stale-local-session fix applied consistently across every
      // profile/action controller since Task 18 (see
      // `CreateJobScreen._submit`'s identical comment).
      if (error is UnauthorizedException) {
        await authRepository.signOut();
        router.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(RoutePaths.workerProfile)}');
        return;
      }

      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      scaffoldMessenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    // Create succeeded and a `redirect` was carried through from
    // `/worker/profile?redirect=...` (Task 17's "return to the job" flow,
    // e.g. from `ApplyButton`, or the onboarding flow's "continue to
    // KYC") - go there now, the same way `SignInScreen`/`RegisterScreen`
    // do on success. Never applies on an EDIT (`widget.existing != null`)
    // - nothing was blocking the original action in that case.
    if (widget.existing == null && widget.redirectPath != null) {
      router.go(widget.redirectPath!);
      return;
    }

    widget.onCancel?.call(); // editing -> back to the view
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(workerProfileFormControllerProvider);
    final isLoading = formState.isLoading;
    final isEditing = widget.existing != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isEditing ? 'Edit worker profile' : 'Create your worker profile',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              label: 'Name',
              controller: _nameController,
              enabled: !isLoading,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return 'Name is required';
                if (text.length > 255) return 'Name must be 255 characters or fewer';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Skills (comma-separated)',
              controller: _skillsController,
              enabled: !isLoading,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Service locations (comma-separated)',
              controller: _serviceLocationsController,
              enabled: !isLoading,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Years of experience (optional)',
              controller: _experienceController,
              enabled: !isLoading,
              keyboardType: TextInputType.number,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return null;
                final parsed = int.tryParse(text);
                if (parsed == null || parsed < 0) return 'Enter a valid number of years';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Expected wage (optional)',
              controller: _expectedWageController,
              enabled: !isLoading,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return null;
                final parsed = num.tryParse(text);
                if (parsed == null || parsed < 0) return 'Enter a valid wage';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Availability (optional)',
              controller: _availabilityController,
              enabled: !isLoading,
              validator: (value) =>
                  (value != null && value.length > 30) ? 'Availability must be 30 characters or fewer' : null,
            ),
            const SizedBox(height: AppSpacing.lg),
            AppPrimaryButton(
              label: isEditing ? 'Save changes' : 'Create profile',
              isLoading: isLoading,
              onPressed: _submit,
            ),
            if (widget.onCancel != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(onPressed: isLoading ? null : widget.onCancel, child: const Text('Cancel')),
            ],
          ],
        ),
      ),
    );
  }
}
