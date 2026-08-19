import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../models/job.dart';
import '../../models/job_category.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/feedback/error_state.dart';
import '../../widgets/feedback/loading_indicator.dart';
import '../../widgets/inputs/app_text_field.dart';
import '../jobs/job_details_controller.dart';
import 'edit_job_controller.dart';
import 'job_categories_provider.dart';

/// `/business/jobs/:jobId/edit` (Task 18 Step 11) - pre-populated with the
/// job's current values (fetched via the same `jobDetailsProvider(jobId)`
/// `JobManagementScreen` uses), submitted as a `PATCH` via
/// `EditJobController`. Field set and validation mirror
/// `CreateJobScreen` exactly (same `JobCreate`/`JobUpdate` schema, same
/// max lengths) - the only difference is this form starts non-empty and
/// calls `EditJobController.submit` instead of `CreateJobController.submit`.
class EditJobScreen extends ConsumerWidget {
  const EditJobScreen({super.key, required this.jobId});

  final String jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobAsync = ref.watch(jobDetailsProvider(jobId));
    final categoriesAsync = ref.watch(jobCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Edit job')),
      body: SafeArea(
        child: jobAsync.when(
          loading: () => const LoadingIndicator(message: 'Loading job...'),
          error: (error, _) => Center(
            child: ErrorState(
              message: error is AppException ? error.message : 'Something went wrong. Please try again.',
              onRetry: () => ref.invalidate(jobDetailsProvider(jobId)),
            ),
          ),
          data: (job) => categoriesAsync.when(
            loading: () => const LoadingIndicator(message: 'Loading categories...'),
            error: (error, _) => Center(
              child: ErrorState(
                message: error is AppException ? error.message : 'Could not load job categories.',
                onRetry: () => ref.invalidate(jobCategoriesProvider),
              ),
            ),
            data: (categories) => _EditJobForm(job: job, categories: categories),
          ),
        ),
      ),
    );
  }
}

class _EditJobForm extends ConsumerStatefulWidget {
  const _EditJobForm({required this.job, required this.categories});

  final Job job;
  final List<JobCategory> categories;

  @override
  ConsumerState<_EditJobForm> createState() => _EditJobFormState();
}

class _EditJobFormState extends ConsumerState<_EditJobForm> {
  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(text: widget.job.title);
  late final _descriptionController = TextEditingController(text: widget.job.description ?? '');
  late final _budgetController = TextEditingController(text: widget.job.budget);
  late final _locationController = TextEditingController(text: widget.job.location);
  late final _durationController = TextEditingController(text: widget.job.duration ?? '');
  late String? _selectedCategoryId = widget.job.categoryId;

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

    final notifier = ref.read(editJobControllerProvider.notifier);
    final duration = _durationController.text.trim().isEmpty ? null : _durationController.text.trim();

    final ok = await notifier.submit(
      widget.job.jobId,
      categoryId: _selectedCategoryId!,
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      budget: _budgetController.text.trim(),
      location: _locationController.text.trim(),
      duration: duration,
    );

    if (!mounted) return;

    if (!ok) {
      final error = ref.read(editJobControllerProvider).error;
      ref.read(editJobControllerProvider.notifier).reset();

      // See `CreateJobScreen._submit`'s identical comment - same rare
      // stale-local-session case `ApplyButton` (Task 17 Step 16) handles.
      if (error is UnauthorizedException) {
        await ref.read(authRepositoryProvider).signOut();
        if (!mounted) return;
        final target = RoutePaths.businessJobEditPath(widget.job.jobId);
        context.go('${RoutePaths.signIn}?redirect=${Uri.encodeComponent(target)}');
        return;
      }

      final message = error is AppException ? error.message : 'Something went wrong. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job updated')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(editJobControllerProvider);
    final isSubmitting = formState.isLoading;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _selectedCategoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: widget.categories
                  .map((category) => DropdownMenuItem(value: category.categoryId, child: Text(category.name)))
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
            AppPrimaryButton(label: 'Save changes', isLoading: isSubmitting, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
