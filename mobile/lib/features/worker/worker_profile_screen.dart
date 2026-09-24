import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/worker.dart';
import '../../routing/route_paths.dart';
import '../../services/storage/storage_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_bottom_nav.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../../widgets/inaivu/profile_menu.dart';
import '../../widgets/profile_avatar_picker.dart';
import '../applications/my_applications_controller.dart';
import '../dashboard/app_mode.dart';
import '../dashboard/app_mode_controller.dart';
import '../dashboard/device_location_controller.dart';
import 'worker_profile_form_controller.dart';
import 'worker_profile_image_controller.dart';
import 'worker_profile_status_controller.dart';

/// `/worker/profile` - redesign screens 08 ("Tell us about you", the
/// 2-step setup, also used for editing) and 14 ("My profile").
///
///   Widget -> WorkerProfileStatusController -> WorkerRepository
///   -> ApiClient -> GET /api/v1/workers/me -> FastAPI
///
/// Four states: loading, no profile (the setup form - never
/// auto-created), found (My profile + "Skills & experience" to edit),
/// error+retry.
class WorkerProfileScreen extends ConsumerStatefulWidget {
  const WorkerProfileScreen({super.key, this.redirectPath});

  /// Where to go after a successful profile CREATE (e.g. back to the job
  /// being applied to, or the onboarding flow's KYC step). Not used on an
  /// EDIT.
  final String? redirectPath;

  @override
  ConsumerState<WorkerProfileScreen> createState() => _WorkerProfileScreenState();
}

class _WorkerProfileScreenState extends ConsumerState<WorkerProfileScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(workerProfileStatusProvider);
    final found = status.value is WorkerProfileFound && !_editing;

    Widget errorView(String message) => SafeArea(
      child: Center(
        child: ErrorState(message: message, onRetry: () => ref.read(workerProfileStatusProvider.notifier).refresh()),
      ),
    );

    return Scaffold(
      extendBody: found,
      body: status.when(
        loading: () => const SafeArea(child: LoadingIndicator(message: 'Loading your worker profile...')),
        error: (error, _) =>
            errorView(error is AppException ? error.message : 'Something went wrong. Please try again.'),
        data: (workerStatus) => switch (workerStatus) {
          WorkerProfileLoading() => const SafeArea(child: LoadingIndicator()),
          WorkerProfileMissing() => _WorkerSetupForm(redirectPath: widget.redirectPath),
          WorkerProfileError(:final exception) => errorView(exception.message),
          WorkerProfileFound(:final worker) =>
            _editing
                ? _WorkerSetupForm(existing: worker, onDone: () => setState(() => _editing = false))
                : _WorkerProfileView(worker: worker, onEdit: () => setState(() => _editing = true)),
        },
      ),
      bottomNavigationBar: found ? const InaivuBottomNav(current: NavTab.profile) : null,
    );
  }
}

/// Screen 14 - "My profile".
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
      if (error == null) return; // cancelled picker - silent no-op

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
    final imageState = ref.watch(workerProfileImageControllerProvider);
    final rating = double.tryParse(worker.rating ?? '');
    final hiredCount = ref.watch(myApplicationsProvider).value?.where((a) => a.status == 'accepted').length;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProfileAvatarPicker(
                name: worker.name,
                imageUrl: worker.profileImageUrl,
                isLoading: imageState.isLoading,
                size: 84,
                onTap: () => _pickAndUploadImage(context, ref),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(worker.name, style: Theme.of(context).textTheme.headlineMedium),
                    if (worker.skills.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        worker.skills.take(3).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 8),
                    StatusPill(
                      label: worker.verifiedBadge ? 'Verified' : 'Not verified yet',
                      tone: worker.verifiedBadge ? PillTone.soft : PillTone.neutral,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          DarkStatsRow(
            stats: [
              (hiredCount == null ? '—' : '$hiredCount', 'Times hired'),
              (rating != null && rating > 0 ? '${rating.toStringAsFixed(1)}★' : '—', 'Rating'),
              (worker.expectedWage != null ? formatRupees(worker.expectedWage) : '—', 'Expected / day'),
            ],
          ),
          const SizedBox(height: 16),
          AccentCallout(
            title: 'Switch to hiring',
            subtitle: 'Use the same account to hire workers',
            icon: Icons.swap_horiz_rounded,
            onTap: () {
              ref.read(appModeProvider.notifier).setMode(AppMode.business);
              context.go(RoutePaths.dashboard);
            },
          ),
          const SizedBox(height: 16),
          ProfileMenu(
            items: [
              ProfileMenuItem(
                icon: Icons.bolt_outlined,
                label: 'Skills & experience',
                value: worker.experience == null ? null : '${worker.experience} yrs',
                onTap: onEdit,
              ),
              ProfileMenuItem(
                icon: Icons.location_on_outlined,
                label: 'Work areas',
                value: worker.serviceLocations.isEmpty ? 'Add' : worker.serviceLocations.first,
                onTap: onEdit,
              ),
              ProfileMenuItem(
                icon: Icons.verified_user_outlined,
                label: 'Verification',
                value: worker.verifiedBadge ? 'Verified' : null,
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

const _trades = ['Electrician', 'Plumber', 'Driver', 'Painter', 'Cook', 'Carpenter', 'Helper'];
const _availabilityOptions = ['Full-time', 'Part-time', 'Weekends', 'Anytime'];

/// Screen 08 - 2-step worker setup, shared by create (`existing == null`)
/// and edit. Step 1: photo, name, trades, experience. Step 2: work areas,
/// expected daily pay, availability. `bank_details` is deliberately never
/// asked for here.
class _WorkerSetupForm extends ConsumerStatefulWidget {
  const _WorkerSetupForm({this.existing, this.onDone, this.redirectPath});

  final Worker? existing;
  final VoidCallback? onDone;
  final String? redirectPath;

  @override
  ConsumerState<_WorkerSetupForm> createState() => _WorkerSetupFormState();
}

class _WorkerSetupFormState extends ConsumerState<_WorkerSetupForm> {
  final _stepOneKey = GlobalKey<FormState>();
  final _stepTwoKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.existing?.name);
  late final TextEditingController _areasController;
  late final _wageController = TextEditingController(
    text: widget.existing?.expectedWage == null
        ? null
        : double.tryParse(widget.existing!.expectedWage!)?.round().toString(),
  );
  late final Set<String> _skills = {...?widget.existing?.skills};
  late String? _availability = widget.existing?.availability;
  late int? _experience = widget.existing?.experience;
  int _step = 1;

  // Photo picked during CREATE - uploaded straight to Storage, then its
  // URL goes into the create call (there's no profile to PATCH yet).
  String? _newPhotoUrl;
  bool _uploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    // Eager, not a lazy `late` initializer - `dispose` must never be the
    // first thing to touch `ref`.
    _areasController = TextEditingController(
      text:
          widget.existing?.serviceLocations.join(', ') ??
          ref.read(deviceLocationControllerProvider).value?.split(',').first.trim(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _areasController.dispose();
    _wageController.dispose();
    super.dispose();
  }

  int get _experienceIndex {
    final years = _experience;
    if (years == null) return -1;
    if (years < 1) return 0;
    if (years < 3) return 1;
    return 2;
  }

  List<String> _parseList(String text) =>
      text.split(',').map((entry) => entry.trim()).where((entry) => entry.isNotEmpty).toList();

  Future<void> _pickPhoto() async {
    if (widget.existing != null) {
      final ok = await ref.read(workerProfileImageControllerProvider.notifier).pickAndUpload();
      if (!mounted) return;
      final error = ref.read(workerProfileImageControllerProvider).error;
      if (!ok) ref.read(workerProfileImageControllerProvider.notifier).reset();
      if (!ok && error != null) {
        final message = switch (error) {
          StorageException() => error.message,
          AppException() => error.message,
          _ => 'Something went wrong. Please try again.',
        };
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
      return;
    }

    final firebaseUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (firebaseUid == null) return;
    final storage = ref.read(storageServiceProvider);
    try {
      final XFile? file = await storage.pickProfileImage();
      if (file == null) return;
      setState(() => _uploadingPhoto = true);
      final url = await storage.uploadProfileImage(
        firebaseUid: firebaseUid,
        owner: ProfileImageOwner.worker,
        file: file,
      );
      if (mounted) setState(() => _newPhotoUrl = url);
    } on StorageException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _addOtherSkill() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add your work'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Welder'),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(controller.text), child: const Text('Add')),
        ],
      ),
    );
    controller.dispose();
    final skill = value?.trim() ?? '';
    if (skill.isNotEmpty && skill.length <= 100) setState(() => _skills.add(skill));
  }

  void _next() {
    if (!(_stepOneKey.currentState?.validate() ?? false)) return;
    setState(() => _step = 2);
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

  Future<void> _submit() async {
    if (!(_stepTwoKey.currentState?.validate() ?? false)) return;

    // Captured BEFORE the await - a successful CREATE refreshes
    // `workerProfileStatusProvider`, which can dispose this form before
    // `await` returns (see the old form's identical comment / the
    // onboarding-flow test that caught it).
    final notifier = ref.read(workerProfileFormControllerProvider.notifier);
    final authRepository = ref.read(authRepositoryProvider);
    final router = GoRouter.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    final name = _nameController.text.trim();
    final skills = _skills.toList();
    final areas = _parseList(_areasController.text);
    final wage = _wageController.text.trim().isEmpty ? null : _wageController.text.trim();

    final Object? error;
    if (widget.existing == null) {
      error = await notifier.create(
        name: name,
        skills: skills,
        serviceLocations: areas,
        experience: _experience,
        expectedWage: wage,
        availability: _availability,
        profileImageUrl: _newPhotoUrl,
      );
    } else {
      error = await notifier.updateProfile(
        name: name,
        skills: skills,
        serviceLocations: areas,
        experience: _experience,
        expectedWage: wage,
        availability: _availability,
      );
    }

    if (error != null) {
      notifier.reset();
      if (error is UnauthorizedException) {
        await authRepository.signOut();
        router.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(RoutePaths.workerProfile)}');
        return;
      }
      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      scaffoldMessenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    if (widget.existing == null && widget.redirectPath != null) {
      router.go(widget.redirectPath!);
      return;
    }
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(workerProfileFormControllerProvider).isLoading;
    final isEditing = widget.existing != null;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: StepHeader(step: _step, total: 2, onBack: isLoading ? null : _back),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: _step == 1 ? _buildStepOne(isEditing, isLoading) : _buildStepTwo(isLoading),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: _step == 1
                ? AppPrimaryButton(label: 'Continue', onPressed: isLoading ? null : _next)
                : AppPrimaryButton(
                    label: isEditing ? 'Save changes' : 'Create profile',
                    isLoading: isLoading,
                    onPressed: _uploadingPhoto ? null : _submit,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepOne(bool isEditing, bool isLoading) {
    final imageState = ref.watch(workerProfileImageControllerProvider);
    // Editing reads the live profile (a photo change refreshes it);
    // creating shows the photo just uploaded for the new profile.
    final status = ref.watch(workerProfileStatusProvider).value;
    final photoUrl = isEditing
        ? (status is WorkerProfileFound ? status.worker.profileImageUrl : widget.existing?.profileImageUrl)
        : _newPhotoUrl;

    return Form(
      key: _stepOneKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(isEditing ? 'Edit your profile' : 'Tell us about you', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 20),
          Row(
            children: [
              ProfileAvatarPicker(
                imageUrl: photoUrl,
                isLoading: _uploadingPhoto || imageState.isLoading,
                size: 80,
                placeholderIcon: Icons.add_a_photo_outlined,
                onTap: _pickPhoto,
              ),
              const SizedBox(width: 18),
              const Expanded(
                child: Text(
                  'A clear photo helps employers trust and hire you.',
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const FieldLabel('Full name'),
          TextFormField(
            key: const Key('worker-name-field'),
            controller: _nameController,
            enabled: !isLoading,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(hintText: 'Your name'),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Name is required';
              if (text.length > 255) return 'Name must be 255 characters or fewer';
              return null;
            },
          ),
          const SizedBox(height: 22),
          const FieldLabel('What work do you do?'),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final trade in {..._trades, ..._skills})
                ChoicePill(
                  label: trade,
                  selected: _skills.contains(trade),
                  onTap: isLoading
                      ? null
                      : () => setState(() => _skills.contains(trade) ? _skills.remove(trade) : _skills.add(trade)),
                ),
              ChoicePill(label: '+ Other', selected: false, onTap: isLoading ? null : _addOtherSkill),
            ],
          ),
          const SizedBox(height: 22),
          const FieldLabel('Experience'),
          SegmentedPills(
            labels: const ['< 1 yr', '1–3 yrs', '3+ yrs'],
            selectedIndex: _experienceIndex,
            height: 46,
            onChanged: (index) => setState(() {
              // Keep an exact existing value when its bucket is re-tapped.
              if (index == _experienceIndex) return;
              _experience = const [0, 1, 3][index];
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildStepTwo(bool isLoading) {
    return Form(
      key: _stepTwoKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Where do you work?', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 22),
          const FieldLabel('Work areas'),
          TextFormField(
            key: const Key('worker-areas-field'),
            controller: _areasController,
            enabled: !isLoading,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'e.g. Andheri, Bandra',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Icon(Icons.location_on_outlined, color: AppColors.accent),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const FieldLabel('Expected pay per day', optional: true),
          TextFormField(
            key: const Key('worker-wage-field'),
            controller: _wageController,
            enabled: !isLoading,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              hintText: '900',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 20, right: 6),
                child: Text('₹', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return null;
              final parsed = num.tryParse(text);
              if (parsed == null || parsed < 0) return 'Enter a valid amount';
              return null;
            },
          ),
          const SizedBox(height: 22),
          const FieldLabel('Availability', optional: true),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final option in {..._availabilityOptions, ?_availability})
                ChoicePill(
                  label: option,
                  selected: _availability == option,
                  onTap: isLoading
                      ? null
                      : () => setState(() => _availability = _availability == option ? null : option),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
