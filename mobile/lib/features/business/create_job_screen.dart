import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/errors/storage_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../models/job_category.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inputs/app_text_field.dart';
import 'business_profile_status_controller.dart';
import 'create_job_controller.dart';
import 'job_categories_provider.dart';

/// `/business/jobs/create` (Task 18 Steps 5-7) - a real form built only
/// from `JobCreate`'s actual fields (backend/app/schemas/job.py):
/// `category_id`, `title`, `description`, `budget`, `location`,
/// `duration` (optional). No `status` field here at all - every new job
/// starts as `draft` server-side, not something this form chooses (see
/// `CreateJobController`'s doc comment).
///
/// Checks [businessProfileStatusProvider] before rendering the form
/// (mirrors Task 17 Step 6's "Worker-profile-required check before
/// allowing submission, not blind submit-and-fail" - `POST /api/v1/jobs`
/// requires a Business profile server-side, so a missing profile is
/// guided toward `/business/profile` here rather than left to surface as
/// a raw `403` after the user has already filled out the whole form).
class CreateJobScreen extends ConsumerStatefulWidget {
  const CreateJobScreen({super.key});

  @override
  ConsumerState<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends ConsumerState<CreateJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _budgetController = TextEditingController();
  final _locationController = TextEditingController();
  final _durationController = TextEditingController();
  String? _selectedCategoryId;
  String? _imageUrl;
  bool _isUploadingImage = false;

  Future<void> _pickAndUploadImage() async {
    final firebaseUid = ref.read(firebaseAuthProvider).currentUser?.uid;
    if (firebaseUid == null) return; // unreachable in practice - this screen is auth-protected

    final storage = ref.read(storageServiceProvider);
    final file = await () async {
      try {
        return await storage.pickImage();
      } on StorageException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
        return null;
      }
    }();
    if (file == null) return; // user cancelled - silent no-op

    setState(() => _isUploadingImage = true);
    try {
      final url = await storage.uploadJobImage(firebaseUid: firebaseUid, file: file);
      if (!mounted) return;
      setState(() {
        _imageUrl = url;
        _isUploadingImage = false;
      });
    } on StorageException catch (error) {
      if (!mounted) return;
      setState(() => _isUploadingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _budgetController.dispose();
    _locationController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a category')));
      return;
    }

    final notifier = ref.read(createJobControllerProvider.notifier);
    final duration = _durationController.text.trim().isEmpty ? null : _durationController.text.trim();

    final created = await notifier.submit(
      categoryId: _selectedCategoryId!,
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      budget: _budgetController.text.trim(),
      location: _locationController.text.trim(),
      duration: duration,
      imageUrl: _imageUrl,
    );

    if (!mounted) return;

    if (created == null) {
      final result = ref.read(createJobControllerProvider);
      final error = result.error;
      ref.read(createJobControllerProvider.notifier).reset();

      // Same rare-but-possible case `ApplyButton` handles (Task 17 Step
      // 16) - a submission-time 401 despite Firebase's local client state
      // still saying signed in. Sign out locally first, or the router's
      // redirect logic bounces this "still signed in" client straight
      // back off `/sign-in`.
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

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job created as a draft')));
    context.pushReplacement(RoutePaths.businessJobDetailPath(created.jobId));
  }

  @override
  Widget build(BuildContext context) {
    final businessStatus = ref.watch(businessProfileStatusProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Create job')),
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
            BusinessProfileMissing() => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('You need a business profile before you can post a job.'),
                    const SizedBox(height: AppSpacing.md),
                    AppPrimaryButton(
                      label: 'Set up business profile',
                      onPressed: () => context.push(RoutePaths.businessProfile),
                    ),
                  ],
                ),
              ),
            ),
            BusinessProfileFound() => _buildForm(context),
          },
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final formState = ref.watch(createJobControllerProvider);
    final isSubmitting = formState.isLoading;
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

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _JobPhotoPicker(
                  imageUrl: _imageUrl,
                  isUploading: _isUploadingImage,
                  enabled: !isSubmitting,
                  onPick: _pickAndUploadImage,
                  onRemove: () => setState(() => _imageUrl = null),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: categories
                      .map((JobCategory category) {
                        return DropdownMenuItem(value: category.categoryId, child: Text(category.name));
                      })
                      .toList(),
                  onChanged: isSubmitting ? null : (value) => setState(() => _selectedCategoryId = value),
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Title',
                  controller: _titleController,
                  enabled: !isSubmitting,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Title is required';
                    if (text.length > 255) return 'Title must be 255 characters or fewer';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Description',
                  controller: _descriptionController,
                  enabled: !isSubmitting,
                  maxLines: 5,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Description is required';
                    if (text.length > 5000) return 'Description must be 5000 characters or fewer';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Budget',
                  controller: _budgetController,
                  enabled: !isSubmitting,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Budget is required';
                    final parsed = num.tryParse(text);
                    if (parsed == null || parsed < 0) return 'Enter a valid budget';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Location',
                  controller: _locationController,
                  enabled: !isSubmitting,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) return 'Location is required';
                    if (text.length > 500) return 'Location must be 500 characters or fewer';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: 'Duration (optional)',
                  controller: _durationController,
                  enabled: !isSubmitting,
                  validator: (value) =>
                      (value != null && value.length > 100) ? 'Duration must be 100 characters or fewer' : null,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppPrimaryButton(label: 'Create job', isLoading: isSubmitting, onPressed: _submit),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The job photo picker/preview (optional) - upload happens immediately
/// on selection (see `_CreateJobScreenState._pickAndUploadImage`'s doc
/// comment / `StorageService.uploadJobImage`), so by the time the form is
/// actually submitted this is either `null` (no photo) or a real,
/// already-uploaded Storage URL - never a local file path sent to the
/// backend.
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
    if (isUploading) {
      return _shell(child: const CircularProgressIndicator());
    }

    if (imageUrl != null) {
      return _shell(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(imageUrl!, fit: BoxFit.cover),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: AppColors.primary.withValues(alpha: 0.6),
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: enabled ? onRemove : null,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return _shell(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? onPick : null,
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_photo_alternate_outlined, size: 32, color: AppColors.textSecondary),
            SizedBox(height: 6),
            Text('Add a photo (optional)', style: TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _shell({required Widget child}) {
    return Container(
      height: 160,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}
