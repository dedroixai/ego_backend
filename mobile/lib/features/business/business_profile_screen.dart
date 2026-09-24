import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/business.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../../widgets/inaivu/profile_menu.dart';
import '../../widgets/profile_avatar_picker.dart';
import '../dashboard/app_mode.dart';
import '../dashboard/app_mode_controller.dart';
import '../dashboard/device_location_controller.dart';
import 'business_profile_form_controller.dart';
import 'business_profile_image_controller.dart';
import 'business_profile_status_controller.dart';
import 'my_jobs_controller.dart';

/// `/business/profile` - redesign screen 09 ("Set up your business", a
/// 2-step setup also used for editing) and the business's own profile
/// page. Same four states as the worker profile: loading, no profile (the
/// setup form), found (profile page), error+retry.
class BusinessProfileScreen extends ConsumerStatefulWidget {
  const BusinessProfileScreen({super.key, this.redirectPath});

  /// Where to go after a successful profile CREATE. Not used on an EDIT.
  final String? redirectPath;

  @override
  ConsumerState<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends ConsumerState<BusinessProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(businessProfileStatusProvider);
    final found = status.value is BusinessProfileFound && !_editing;

    Widget errorView(String message) => SafeArea(
      child: Center(
        child: ErrorState(message: message, onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh()),
      ),
    );

    return Scaffold(
      extendBody: found,
      body: status.when(
        loading: () => const SafeArea(child: LoadingIndicator(message: 'Loading your business profile...')),
        error: (error, _) =>
            errorView(error is AppException ? error.message : 'Something went wrong. Please try again.'),
        data: (businessStatus) => switch (businessStatus) {
          BusinessProfileLoading() => const SafeArea(child: LoadingIndicator()),
          BusinessProfileMissing() => _BusinessSetupForm(redirectPath: widget.redirectPath),
          BusinessProfileError(:final exception) => errorView(exception.message),
          BusinessProfileFound(:final business) =>
            _editing
                ? _BusinessSetupForm(existing: business, onDone: () => setState(() => _editing = false))
                : _BusinessProfileView(business: business, onEdit: () => setState(() => _editing = true)),
        },
      ),
      bottomNavigationBar: found ? const InaivuBottomNav(current: NavTab.profile) : null,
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
      if (error == null) return; // cancelled picker - silent no-op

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
    final imageState = ref.watch(businessProfileImageControllerProvider);
    final jobs = ref.watch(myJobsProvider).value;
    final rating = double.tryParse(business.rating ?? '');
    final name = business.businessName ?? 'Your business';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
        children: [
          Row(
            children: [
              ProfileAvatarPicker(
                name: name,
                imageUrl: business.profileImageUrl,
                isLoading: imageState.isLoading,
                size: 84,
                square: true,
                color: AppColors.accent,
                onTap: () => _pickAndUploadImage(context, ref),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 4),
                    Text(
                      AccountType.label(business.accountType),
                      style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    StatusPill(
                      label: business.verifiedBadge ? 'Verified business' : 'Not verified yet',
                      tone: business.verifiedBadge ? PillTone.soft : PillTone.neutral,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          DarkStatsRow(
            stats: [
              (jobs == null ? '—' : '${jobs.where((job) => job.isOpen).length}', 'Active jobs'),
              (jobs == null ? '—' : '${jobs.length}', 'Jobs posted'),
              (rating != null && rating > 0 ? '${rating.toStringAsFixed(1)}★' : '—', 'Rating'),
            ],
          ),
          const SizedBox(height: 16),
          AccentCallout(
            title: 'Switch to finding work',
            subtitle: 'Use the same account to find jobs',
            icon: Icons.swap_horiz_rounded,
            onTap: () {
              ref.read(appModeProvider.notifier).setMode(AppMode.worker);
              context.go(RoutePaths.dashboard);
            },
          ),
          const SizedBox(height: 16),
          ProfileMenu(
            items: [
              ProfileMenuItem(icon: Icons.storefront_outlined, label: 'Business details', onTap: onEdit),
              ProfileMenuItem(
                icon: Icons.location_on_outlined,
                label: 'Work address',
                value: business.address == null ? 'Add' : shortPlace(business.address!),
                onTap: onEdit,
              ),
              ProfileMenuItem(
                icon: Icons.work_outline_rounded,
                label: 'My jobs',
                value: jobs == null ? null : '${jobs.length}',
                onTap: () => context.go(RoutePaths.businessJobs),
              ),
              ProfileMenuItem(
                icon: Icons.verified_user_outlined,
                label: 'Verification',
                value: business.verificationLevel,
                onTap: () => context.push(RoutePaths.kyc),
              ),
              ProfileMenuItem(
                icon: Icons.notifications_none_rounded,
                label: 'Notifications',
                onTap: () => context.push(RoutePaths.notifications),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const LogOutLink(),
        ],
      ),
    );
  }
}

/// Screen 09 - 2-step business setup, shared by create and edit. Step 1:
/// business name + work address. Step 2 (create only): account type,
/// which the backend requires.
class _BusinessSetupForm extends ConsumerStatefulWidget {
  const _BusinessSetupForm({this.existing, this.onDone, this.redirectPath});

  final Business? existing;
  final VoidCallback? onDone;
  final String? redirectPath;

  @override
  ConsumerState<_BusinessSetupForm> createState() => _BusinessSetupFormState();
}

class _BusinessSetupFormState extends ConsumerState<_BusinessSetupForm> {
  final _formKey = GlobalKey<FormState>();
  late final _businessNameController = TextEditingController(text: widget.existing?.businessName);
  late final TextEditingController _addressController;
  String? _accountType;
  int _step = 1;

  bool get _isEditing => widget.existing != null;
  int get _totalSteps => _isEditing ? 1 : 2;

  @override
  void initState() {
    super.initState();
    // Eager, not a lazy `late` initializer - `dispose` must never be the
    // first thing to touch `ref`.
    _addressController = TextEditingController(
      text: widget.existing?.address ?? ref.read(deviceLocationControllerProvider).value,
    );
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  void _back() {
    if (_step == 2) {
      setState(() => _step = 1);
    } else if (widget.onDone != null) {
      widget.onDone!();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(RoutePaths.dashboard);
    }
  }

  void _continue() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isEditing) {
      _submit();
    } else {
      setState(() => _step = 2);
    }
  }

  Future<void> _submit() async {
    if (!_isEditing && _accountType == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please choose an account type')));
      return;
    }

    final notifier = ref.read(businessProfileFormControllerProvider.notifier);
    final authRepository = ref.read(authRepositoryProvider);
    final router = GoRouter.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final businessName = _businessNameController.text.trim().isEmpty ? null : _businessNameController.text.trim();
    final address = _addressController.text.trim().isEmpty ? null : _addressController.text.trim();

    final Object? error;
    if (!_isEditing) {
      error = await notifier.create(accountType: _accountType!, businessName: businessName, address: address);
    } else {
      error = await notifier.updateProfile(businessName: businessName, address: address);
    }

    if (error != null) {
      notifier.reset();
      if (error is UnauthorizedException) {
        await authRepository.signOut();
        router.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(RoutePaths.businessProfile)}');
        return;
      }
      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      scaffoldMessenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    if (!_isEditing && widget.redirectPath != null) {
      router.go(widget.redirectPath!);
      return;
    }
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(businessProfileFormControllerProvider).isLoading;
    final onLastStep = _step == _totalSteps;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: StepHeader(step: _step, total: _totalSteps, onBack: isLoading ? null : _back),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: _step == 1 ? _buildDetails(isLoading) : _buildAccountType(isLoading),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: AppPrimaryButton(
              label: _isEditing ? 'Save changes' : (onLastStep ? 'Create profile' : 'Continue'),
              isLoading: isLoading,
              onPressed: _step == 1 ? _continue : _submit,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetails(bool isLoading) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isEditing ? 'Edit your business' : 'Set up your business',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 22),
          const FieldLabel('Business name', optional: true),
          TextFormField(
            key: const Key('business-name-field'),
            controller: _businessNameController,
            enabled: !isLoading,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(hintText: 'e.g. Sharma Builders'),
            validator: (value) =>
                (value != null && value.length > 255) ? 'Business name must be 255 characters or fewer' : null,
          ),
          const SizedBox(height: 22),
          const FieldLabel('Work address', optional: true),
          TextFormField(
            key: const Key('business-address-field'),
            controller: _addressController,
            enabled: !isLoading,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'Search area or street',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Icon(Icons.location_on_outlined, color: AppColors.accent),
              ),
            ),
            validator: (value) =>
                (value != null && value.length > 500) ? 'Address must be 500 characters or fewer' : null,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountType(bool isLoading) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('How are you hiring?', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text('This helps workers know who they will work for.', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 22),
        _AccountTypeOption(
          icon: Icons.apartment_outlined,
          title: 'Company / Organization',
          subtitle: 'A registered business hiring staff',
          selected: _accountType == AccountType.company,
          onTap: isLoading ? null : () => setState(() => _accountType = AccountType.company),
        ),
        const SizedBox(height: 12),
        _AccountTypeOption(
          icon: Icons.home_outlined,
          title: 'Individual / Household',
          subtitle: 'Hiring for personal or household work',
          selected: _accountType == AccountType.individual,
          onTap: isLoading ? null : () => setState(() => _accountType = AccountType.individual),
        ),
      ],
    );
  }
}

class _AccountTypeOption extends StatelessWidget {
  const _AccountTypeOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : AppColors.textPrimary;
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: selected ? BorderSide.none : const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: selected ? AppColors.accent : AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: selected ? Colors.white : AppColors.accentDeep),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: foreground),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: selected ? Colors.white70 : AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                color: selected ? AppColors.accent : AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
