import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/job_category.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../dashboard/device_location_controller.dart';
import 'business_profile_status_controller.dart';
import 'create_job_controller.dart';
import 'job_categories_provider.dart';

/// How the pay is quoted - stored in the job's `duration` text so it
/// reads naturally after the amount ("₹900 per day").
const _payBases = [('/day', 'per day'), ('/month', 'per month'), ('/job', 'one-time')];

/// Screen 16 - "Post a job" (2 steps). Step 1: who, title, pay and pay
/// basis, description. Step 2: where, an optional photo, and a summary;
/// "Post job" creates the job and publishes it (see [CreateJobResult]).
/// Requires a business profile first.
class CreateJobScreen extends ConsumerStatefulWidget {
  const CreateJobScreen({super.key});

  @override
  ConsumerState<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends ConsumerState<CreateJobScreen> {
  final _stepOneKey = GlobalKey<FormState>();
  final _stepTwoKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _budgetController = TextEditingController();
  late final TextEditingController _locationController;
  JobCategory? _category;
  int _payBasis = 0;
  String? _imageUrl;
  bool _isUploadingImage = false;
  int _step = 1;

  @override
  void initState() {
    super.initState();
    // Prefilled from the header's location; created eagerly (not a lazy
    // `late` initializer) so `dispose` never touches `ref`.
    _locationController = TextEditingController(text: ref.read(deviceLocationControllerProvider).value);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _budgetController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadImage() async {
    final firebaseUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (firebaseUid == null) return; // unreachable in practice - this screen is auth-protected

    final storage = ref.read(storageServiceProvider);
    try {
      final file = await storage.pickImage();
      if (file == null) return; // user cancelled - silent no-op
      setState(() => _isUploadingImage = true);
      final url = await storage.uploadJobImage(firebaseUid: firebaseUid, file: file);
      if (mounted) setState(() => _imageUrl = url);
    } on StorageException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _pickCategory(List<JobCategory> categories) async {
    final picked = await showModalBottomSheet<JobCategory>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Who do you need?', style: Theme.of(sheetContext).textTheme.headlineMedium),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  for (final category in categories)
                    ChoicePill(
                      label: category.name,
                      icon: iconForTrade(category.name),
                      selected: category.categoryId == _category?.categoryId,
                      onTap: () => Navigator.of(sheetContext).pop(category),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      final previousName = _category?.name;
      _category = picked;
      if (_titleController.text.trim().isEmpty || _titleController.text.trim() == previousName) {
        _titleController.text = picked.name;
      }
    });
  }

  void _next() {
    if (_category == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a category')));
      return;
    }
    if (!(_stepOneKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _step = 2);
  }

  void _back() {
    if (_step == 2) {
      setState(() => _step = 1);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(RoutePaths.dashboard);
    }
  }

  Future<void> _submit() async {
    if (!(_stepTwoKey.currentState?.validate() ?? false)) return;

    final result = await ref
        .read(createJobControllerProvider.notifier)
        .submit(
          categoryId: _category!.categoryId,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          budget: _budgetController.text.trim(),
          location: _locationController.text.trim(),
          duration: _payBases[_payBasis].$2,
          imageUrl: _imageUrl,
          publish: true,
        );

    if (!mounted) return;

    if (result == null) {
      final error = ref.read(createJobControllerProvider).error;
      ref.read(createJobControllerProvider.notifier).reset();

      if (error is UnauthorizedException) {
        await ref.read(authRepositoryProvider).signOut();
        if (!mounted) return;
        context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(RoutePaths.businessJobCreate)}');
        return;
      }

      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.published ? 'Job posted - workers can apply now' : 'Job saved as a draft. Publish it from Manage job.',
        ),
      ),
    );
    context.pushReplacement(RoutePaths.businessJobDetailPath(result.job.jobId));
  }

  @override
  Widget build(BuildContext context) {
    final businessStatus = ref.watch(businessProfileStatusProvider);

    return Scaffold(
      body: SafeArea(
        child: businessStatus.when(
          loading: () => const LoadingIndicator(),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is AppException ? error.message : 'Could not verify your business profile.',
              onRetry: () => ref.invalidate(businessProfileStatusProvider),
            ),
          ),
          data: (status) => switch (status) {
            BusinessProfileLoading() => const LoadingIndicator(),
            BusinessProfileError(:final exception) => Center(
              child: ErrorState(
                message: exception.message,
                onRetry: () => ref.read(businessProfileStatusProvider.notifier).refresh(),
              ),
            ),
            BusinessProfileMissing() => Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackCircleButton(fallback: () => context.go(RoutePaths.dashboard)),
                  ),
                  const Spacer(),
                  Text('Set up your business first', style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 10),
                  Text(
                    'You need a business profile before you can post a job.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const Spacer(),
                  AppPrimaryButton(
                    label: 'Set up business profile',
                    onPressed: () => context.push(RoutePaths.businessProfile),
                  ),
                ],
              ),
            ),
            BusinessProfileFound() => _buildForm(context),
          },
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final isSubmitting = ref.watch(createJobControllerProvider).isLoading;
    final categoriesAsync = ref.watch(jobCategoriesProvider);

    return categoriesAsync.when(
      loading: () => const LoadingIndicator(message: 'Loading categories...'),
      error: (error, _) => Center(
        child: ErrorState(
          message: error is AppException ? error.message : 'Could not load job categories.',
          onRetry: () => ref.invalidate(jobCategoriesProvider),
        ),
      ),
      data: (categories) {
        if (categories.isEmpty) {
          return const Center(
            child: ErrorState(message: 'No job categories are available yet. Please try again later.'),
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: StepHeader(step: _step, total: 2, onBack: isSubmitting ? null : _back),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: _step == 1 ? _buildStepOne(categories, isSubmitting) : _buildStepTwo(isSubmitting),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: _step == 1
                  ? AppPrimaryButton(label: 'Review & post', onPressed: _next)
                  : AppPrimaryButton(
                      label: 'Post job',
                      isLoading: isSubmitting,
                      onPressed: _isUploadingImage ? null : _submit,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStepOne(List<JobCategory> categories, bool isSubmitting) {
    return Form(
      key: _stepOneKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Post a job', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 20),
          const FieldLabel('Who do you need?'),
          Material(
            color: AppColors.background,
            shape: StadiumBorder(
              side: BorderSide(
                color: _category == null ? AppColors.border : AppColors.primary,
                width: _category == null ? 1 : 1.8,
              ),
            ),
            child: InkWell(
              key: const Key('category-picker'),
              customBorder: const StadiumBorder(),
              onTap: isSubmitting ? null : () => _pickCategory(categories),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
                child: Row(
                  children: [
                    Icon(
                      _category == null ? Icons.search_rounded : iconForTrade(_category!.name),
                      color: AppColors.accent,
                      size: 21,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _category?.name ?? 'Choose a category',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: _category == null ? FontWeight.w400 : FontWeight.w700,
                          color: _category == null ? AppColors.textSecondary : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const FieldLabel('Job title'),
          TextFormField(
            key: const Key('job-title-field'),
            controller: _titleController,
            enabled: !isSubmitting,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'e.g. Site Electrician'),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Title is required';
              if (text.length > 255) return 'Title must be 255 characters or fewer';
              return null;
            },
          ),
          const SizedBox(height: 20),
          const FieldLabel('Pay'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('job-budget-field'),
                  controller: _budgetController,
                  enabled: !isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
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
                    if (text.isEmpty) return 'Pay is required';
                    final parsed = num.tryParse(text);
                    if (parsed == null || parsed < 0) return 'Enter a valid amount';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SegmentedPills(
                  labels: [for (final basis in _payBases) basis.$1],
                  selectedIndex: _payBasis,
                  height: 50,
                  fontSize: 13.5,
                  onChanged: (index) => setState(() => _payBasis = index),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const FieldLabel('Description'),
          TextFormField(
            key: const Key('job-description-field'),
            controller: _descriptionController,
            enabled: !isSubmitting,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'What will they do? Tools provided? Timings?',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
              ),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Description is required';
              if (text.length > 5000) return 'Description must be 5000 characters or fewer';
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStepTwo(bool isSubmitting) {
    return Form(
      key: _stepTwoKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Where is the work?', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 20),
          const FieldLabel('Work location'),
          TextFormField(
            key: const Key('job-location-field'),
            controller: _locationController,
            enabled: !isSubmitting,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'Area, city',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Icon(Icons.location_on_outlined, color: AppColors.accent),
              ),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Location is required';
              if (text.length > 500) return 'Location must be 500 characters or fewer';
              return null;
            },
          ),
          const SizedBox(height: 20),
          const FieldLabel('Photo of the site', optional: true),
          _JobPhotoPicker(
            imageUrl: _imageUrl,
            isUploading: _isUploadingImage,
            enabled: !isSubmitting,
            onPick: _pickAndUploadImage,
            onRemove: () => setState(() => _imageUrl = null),
          ),
          const SizedBox(height: 24),
          const FieldLabel('Summary'),
          SurfaceCard(
            onTap: isSubmitting ? null : () => setState(() => _step = 1),
            child: Row(
              children: [
                TradeTile(label: _category?.name ?? _titleController.text),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _titleController.text.trim(),
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_category?.name ?? ''} · ${formatRupees(_budgetController.text.trim())} ${_payBases[_payBasis].$2}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'Edit',
                  style: TextStyle(fontWeight: FontWeight.w800, decoration: TextDecoration.underline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _JobPhotoPicker extends StatelessWidget {
  const _JobPhotoPicker({
    required this.imageUrl,
    required this.isUploading,
    required this.enabled,
    required this.onPick,
    required this.onRemove,
  });

  final String? imageUrl;
  final bool isUploading;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    Widget shell(Widget child) => Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: child,
    );

    if (isUploading) return shell(const CircularProgressIndicator());

    if (imageUrl != null) {
      return shell(
        Stack(
          fit: StackFit.expand,
          children: [
            Image.network(imageUrl!, fit: BoxFit.cover),
            Positioned(
              top: 10,
              right: 10,
              child: CircleIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Remove photo',
                size: 38,
                background: Colors.white,
                onTap: enabled ? onRemove : null,
              ),
            ),
          ],
        ),
      );
    }

    return shell(
      InkWell(
        onTap: enabled ? onPick : null,
        child: const SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_photo_alternate_outlined, size: 30, color: AppColors.textSecondary),
              SizedBox(height: 6),
              Text(
                'Add a photo',
                style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
