import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/business.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inputs/app_text_field.dart';
import '../../widgets/profile_avatar_picker.dart';
import '../auth/sign_out_button.dart';
import 'business_profile_form_controller.dart';
import 'business_profile_image_controller.dart';
import 'business_profile_status_controller.dart';

/// `/business/profile` (Task 18 Steps 2-4) - retrieves the authenticated
/// Business profile via the existing `BusinessProfileStatusController`
/// (Task 16 - not duplicated here) and renders exactly one of four real
/// states (Step 3):
///
///   Widget -> BusinessProfileStatusController -> BusinessRepository
///   -> ApiClient -> GET /api/v1/businesses/me -> FastAPI
///
/// - Loading -> `LoadingIndicator`.
/// - No profile (`404`) -> a "Create Business Profile" form. A profile is
///   NEVER created automatically - Step 3's own instruction, and there is
///   no backend auto-creation behavior to defer to either
///   (`docs/user-role-architecture.md`: `POST /businesses/me` is the only
///   way one comes into existence, always an explicit user action).
/// - Existing profile -> a read-only view + "Edit profile", which swaps
///   in the same form pre-populated (Step 11's "pre-populate the form"
///   principle, reused here for consistency even though Step 11 itself is
///   about jobs).
/// - Error -> `ErrorState` with retry - never hidden (Task 17 Step 7's
///   principle, applied the same way here).
class BusinessProfileScreen extends ConsumerStatefulWidget {
  const BusinessProfileScreen({super.key, this.redirectPath});

  /// Set when reached via `/business/profile?redirect=...` - same
  /// "return to wherever this was needed for" plumbing as
  /// `WorkerProfileScreen.redirectPath` (see its doc comment), reused
  /// here for the registration/onboarding flow ("Hire people" -> create
  /// business profile -> continue on to KYC/dashboard).
  final String? redirectPath;

  @override
  ConsumerState<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends ConsumerState<BusinessProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(businessProfileStatusProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Business profile'), actions: const [SignOutButton()]),
      body: SafeArea(
        child: status.when(
          loading: () => const LoadingIndicator(message: 'Loading your business profile...'),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is AppException ? error.message : 'Something went wrong. Please try again.',
              onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh(),
            ),
          ),
          data: (businessStatus) => switch (businessStatus) {
            BusinessProfileLoading() => const LoadingIndicator(),
            BusinessProfileMissing() => _BusinessProfileForm(redirectPath: widget.redirectPath),
            BusinessProfileError(:final exception) => Center(
              child: ErrorState(
                message: exception.message,
                onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh(),
              ),
            ),
            BusinessProfileFound(:final business) => _editing
                ? _BusinessProfileForm(existing: business, onCancel: () => setState(() => _editing = false))
                : _BusinessProfileView(business: business, onEdit: () => setState(() => _editing = true)),
          },
        ),
      ),
    );
  }
}

class _BusinessProfileView extends ConsumerWidget {
  const _BusinessProfileView({required this.business, required this.onEdit});

  final Business business;
  final VoidCallback onEdit;

  Future<void> _pickAndUploadImage(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(businessProfileImageControllerProvider.notifier).pickAndUpload();
    if (!context.mounted) return;

    if (!ok) {
      final error = ref.read(businessProfileImageControllerProvider).error;
      ref.read(businessProfileImageControllerProvider.notifier).reset();
      if (error == null) return; // cancelled picker - silent no-op (Step 6)

      // `StorageException` (image pick/Storage upload) and `AppException`
      // (the follow-up backend PATCH) are two separate hierarchies (Step
      // 16) - both are already UI-safe messages, just from different
      // layers of the same pick -> upload -> save flow.
      final message = switch (error) {
        StorageException() => error.message,
        AppException() => error.message,
        _ => 'Something went wrong. Please try again.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Logo updated')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final imageState = ref.watch(businessProfileImageControllerProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: ProfileAvatarPicker(
              imageUrl: business.profileImageUrl,
              isLoading: imageState.isLoading,
              placeholderIcon: Icons.storefront,
              onTap: () => _pickAndUploadImage(context, ref),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(business.businessName ?? 'Business profile', style: textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.md),
          _ProfileRow(icon: Icons.storefront_outlined, label: AccountType.label(business.accountType)),
          const SizedBox(height: AppSpacing.sm),
          if (business.address != null) ...[
            _ProfileRow(icon: Icons.location_on_outlined, label: business.address!),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (business.verificationLevel != null) ...[
            _ProfileRow(icon: Icons.verified_outlined, label: business.verificationLevel!),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (business.rating != null) _ProfileRow(icon: Icons.star_outline, label: 'Rating: ${business.rating}'),
          // Never shown: Firebase UID, user_id, created_at, or any other
          // internal/ownership field (Step 4) - `Business`
          // (lib/models/business.dart) mirrors `HiringPartyResponse`
          // exactly and simply has no such field to accidentally render.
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

/// Shared create/edit form - `existing == null` means "create" (Step 3's
/// "Create Business Profile"); non-null means "edit" (Step 11's
/// pre-populate principle). Only `business_name`/`address` are editable
/// fields - see `BusinessProfileFormController`'s doc comment for why
/// `account_type` isn't a form field at all.
class _BusinessProfileForm extends ConsumerStatefulWidget {
  const _BusinessProfileForm({this.existing, this.onCancel, this.redirectPath});

  final Business? existing;
  final VoidCallback? onCancel;
  final String? redirectPath;

  @override
  ConsumerState<_BusinessProfileForm> createState() => _BusinessProfileFormState();
}

class _BusinessProfileFormState extends ConsumerState<_BusinessProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _businessNameController = TextEditingController(text: widget.existing?.businessName);
  late final _addressController = TextEditingController(text: widget.existing?.address);
  // Only asked once, at creation (see `AccountType`'s doc comment) - an
  // existing profile already has a real value, an edit never changes it.
  String? _accountType;

  @override
  void dispose() {
    _businessNameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (widget.existing == null && _accountType == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please choose an account type')));
      return;
    }

    // Captured BEFORE the await, not read again afterward - see
    // `WorkerProfileScreen._WorkerProfileForm._submit`'s identical
    // comment for why (a successful CREATE's own status-refresh can
    // dispose this State before the await returns, found via a real
    // onboarding-flow test where the post-create redirect to KYC was
    // silently never firing).
    final notifier = ref.read(businessProfileFormControllerProvider.notifier);
    final authRepository = ref.read(authRepositoryProvider);
    final router = GoRouter.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final businessName = _businessNameController.text.trim().isEmpty ? null : _businessNameController.text.trim();
    final address = _addressController.text.trim().isEmpty ? null : _addressController.text.trim();

    final Object? error;
    if (widget.existing == null) {
      error = await notifier.create(accountType: _accountType!, businessName: businessName, address: address);
    } else {
      error = await notifier.updateProfile(businessName: businessName, address: address);
    }

    if (error != null) {
      notifier.reset();

      // See `CreateJobScreen._submit`'s identical comment - same rare
      // stale-local-session case `ApplyButton` (Task 17 Step 16) handles.
      if (error is UnauthorizedException) {
        await authRepository.signOut();
        router.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(RoutePaths.businessProfile)}');
        return;
      }

      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      scaffoldMessenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    // Created (not edited) with somewhere to go next - the onboarding
    // flow's "Hire people" -> create profile -> continue to KYC/wherever
    // the original protected action wanted (same mechanism
    // `WorkerProfileScreen`'s identical block already established).
    if (widget.existing == null && widget.redirectPath != null) {
      router.go(widget.redirectPath!);
      return;
    }

    widget.onCancel?.call(); // editing -> back to the view
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(businessProfileFormControllerProvider);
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
              isEditing ? 'Edit business profile' : 'Create your business profile',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (!isEditing) ...[
              Text("What best describes you?", style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              _AccountTypeOption(
                icon: Icons.apartment_outlined,
                title: 'Company / Organization',
                subtitle: 'A registered business hiring staff',
                selected: _accountType == AccountType.company,
                enabled: !isLoading,
                onTap: () => setState(() => _accountType = AccountType.company),
              ),
              const SizedBox(height: AppSpacing.sm),
              _AccountTypeOption(
                icon: Icons.home_outlined,
                title: 'Individual / Household',
                subtitle: 'Hiring for personal or household work',
                selected: _accountType == AccountType.individual,
                enabled: !isLoading,
                onTap: () => setState(() => _accountType = AccountType.individual),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            AppTextField(
              label: 'Business name (optional)',
              controller: _businessNameController,
              enabled: !isLoading,
              validator: (value) =>
                  (value != null && value.length > 255) ? 'Business name must be 255 characters or fewer' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Address (optional)',
              controller: _addressController,
              enabled: !isLoading,
              validator: (value) =>
                  (value != null && value.length > 500) ? 'Address must be 500 characters or fewer' : null,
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

/// One selectable card in the create-form's "what best describes you?"
/// choice - see `AccountType`'s doc comment for why this exists (a real
/// product decision, not backend-enforced).
class _AccountTypeOption extends StatelessWidget {
  const _AccountTypeOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent.withValues(alpha: 0.08) : AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? AppColors.accent : AppColors.border, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? AppColors.accent : AppColors.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selected ? AppColors.accent : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
