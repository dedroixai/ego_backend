import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/inputs/app_text_field.dart';
import 'phone_auth_controller.dart';

/// The app's single authentication screen - phone number + SMS OTP.
/// There is no separate register screen: Firebase Phone Auth doesn't
/// distinguish a new account from a returning one, so the very same
/// "enter phone, enter code" flow both signs a returning user in and
/// creates a brand-new account on first use, exactly like WhatsApp/most
/// India-market consumer apps.
///
/// On success, [_goToDestination] checks whether this person has EITHER
/// a Worker or a Business profile yet (two real `GET .../me` calls, not a
/// guess) - genuinely new (neither exists) goes to
/// [RoutePaths.roleSelection] first ("ask for work or hire," per the
/// product request this was built for); a returning user with either
/// profile skips straight to [widget.redirectPath]/the dashboard exactly
/// as before. A profile-status check failing for some OTHER reason (a
/// transient network error, not a clean 404) does NOT block sign-in -
/// this app's standing principle that a status-check failure should
/// degrade gracefully, not lock a real user out (same as
/// `WorkerProfileStatusController`'s own `AppException` handling).
///
/// Internally two steps, tracked as plain widget-local state (no
/// Riverpod involved in which step is showing - see
/// `phone_auth_controller.dart`'s doc comment for why):
///   1. Enter phone number -> "Send code" -> an SMS is requested.
///   2. Enter the 6-digit code -> "Verify" -> Firebase signs the user in.
///
/// [redirectPath], when provided (set by `app_router.dart`'s redirect
/// logic via a `?redirect=` query parameter), is where the user is sent
/// back to after a successful sign-in.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.redirectPath});

  final String? redirectPath;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _phoneFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController(text: '+91');
  final _otpController = TextEditingController();

  /// `null` = still on the phone-entry step. Non-null = an SMS was sent
  /// for this ID and we're showing the code-entry step.
  String? _verificationId;

  static final _phoneRegExp = RegExp(r'^\+[1-9]\d{7,14}$');

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!(_phoneFormKey.currentState?.validate() ?? false)) return;
    await _requestCode();
  }

  /// The actual "ask Firebase to send/resend an SMS" call, deliberately
  /// separate from [_sendCode]'s validation - "Resend code" is only ever
  /// shown on the OTP step, where `_phoneFormKey`'s `Form` isn't in the
  /// widget tree at all (it belongs to `_PhoneNumberStep`, not
  /// `_OtpStep`), so `_phoneFormKey.currentState` would be `null` and
  /// validation would silently no-op the resend if [_sendCode] were
  /// reused directly - a real bug this screen's own tests caught.
  Future<void> _requestCode() async {
    final phoneNumber = _phoneController.text.trim();
    final verificationId = await ref.read(phoneAuthControllerProvider.notifier).sendOtp(phoneNumber: phoneNumber);

    if (!mounted) return;
    final state = ref.read(phoneAuthControllerProvider);
    if (state.hasError) return;

    if (verificationId == null) {
      // Auto-verified with no SMS at all (some Android devices) - already
      // signed in, nothing left to do here.
      _goToDestination();
      return;
    }
    setState(() => _verificationId = verificationId);
  }

  Future<void> _verifyCode() async {
    if (!(_otpFormKey.currentState?.validate() ?? false)) return;
    final verificationId = _verificationId;
    if (verificationId == null) return;

    final success = await ref
        .read(phoneAuthControllerProvider.notifier)
        .verifyOtp(verificationId: verificationId, smsCode: _otpController.text.trim());

    if (!mounted || !success) return;
    _goToDestination();
  }

  Future<void> _goToDestination() async {
    final destination = widget.redirectPath ?? RoutePaths.dashboard;
    if (!mounted) return;

    if (await _isNewUser()) {
      if (!mounted) return;
      context.go('${RoutePaths.roleSelection}?redirect=${Uri.encodeComponent(destination)}');
      return;
    }

    // go_router's own redirect logic (`app_router.dart`) will also react
    // to the auth-state change, but navigating explicitly gives an
    // immediate transition rather than waiting a frame for the stream to
    // fire.
    if (mounted) context.go(destination);
  }

  /// Neither a Worker nor a Business profile exists yet - the real
  /// "first time here" signal (see class doc comment). Never throws:
  /// a `404` on either check means "doesn't have that one," and any
  /// OTHER failure is treated the same way (skip onboarding, let a
  /// returning-feeling user through) rather than risk trapping a real
  /// user behind a broken status check.
  Future<bool> _isNewUser() async {
    try {
      await ref.read(workerRepositoryProvider).getMyProfile();
      return false;
    } on NotFoundException {
      // no Worker profile - keep checking Business below
    } on AppException {
      return false;
    }

    try {
      await ref.read(businessRepositoryProvider).getMyProfile();
      return false;
    } on NotFoundException {
      return true; // neither profile exists - genuinely new
    } on AppException {
      return false;
    }
  }

  void _editPhoneNumber() {
    setState(() {
      _verificationId = null;
      _otpController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(phoneAuthControllerProvider);
    final isLoading = authState.isLoading;
    final errorMessage = authState.hasError ? _errorMessage(authState.error) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      // SingleChildScrollView - avoids a small/short viewport (a real
      // device in landscape, or with the keyboard open) overflowing this
      // form.
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The one branding moment outside the splash - a real
                  // sign-in/account-creation screen (see class doc
                  // comment) earns a bit more than the small "INAIVU"
                  // dashboard subtitle.
                  Center(
                    child: Image.asset('assets/images/logo.png', height: 72, fit: BoxFit.contain),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _verificationId == null
                      ? _PhoneNumberStep(
                          formKey: _phoneFormKey,
                          phoneController: _phoneController,
                          isLoading: isLoading,
                          errorMessage: errorMessage,
                          phoneValidator: (value) =>
                              (value == null || !_phoneRegExp.hasMatch(value.trim()))
                              ? 'Enter a valid phone number (e.g. +919876543210)'
                              : null,
                          onSubmit: _sendCode,
                        )
                      : _OtpStep(
                          formKey: _otpFormKey,
                          otpController: _otpController,
                          phoneNumber: _phoneController.text.trim(),
                          isLoading: isLoading,
                          errorMessage: errorMessage,
                          onSubmit: _verifyCode,
                          onEditPhoneNumber: isLoading ? null : _editPhoneNumber,
                          onResend: isLoading ? null : _requestCode,
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _errorMessage(Object? error) {
    if (error is AppException) return error.message;
    return 'Something went wrong. Please try again.';
  }
}

class _PhoneNumberStep extends StatelessWidget {
  const _PhoneNumberStep({
    required this.formKey,
    required this.phoneController,
    required this.isLoading,
    required this.errorMessage,
    required this.phoneValidator,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController phoneController;
  final bool isLoading;
  final String? errorMessage;
  final String? Function(String?) phoneValidator;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sign in to Inaivu', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            "Enter your phone number and we'll text you a code. New here? "
            "The same code creates your account automatically.",
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Phone number',
            controller: phoneController,
            keyboardType: TextInputType.phone,
            enabled: !isLoading,
            validator: phoneValidator,
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(errorMessage!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(label: 'Send code', isLoading: isLoading, onPressed: onSubmit),
        ],
      ),
    );
  }
}

class _OtpStep extends StatelessWidget {
  const _OtpStep({
    required this.formKey,
    required this.otpController,
    required this.phoneNumber,
    required this.isLoading,
    required this.errorMessage,
    required this.onSubmit,
    required this.onEditPhoneNumber,
    required this.onResend,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController otpController;
  final String phoneNumber;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onSubmit;
  final VoidCallback? onEditPhoneNumber;
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Enter the code', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text('We sent a 6-digit code to $phoneNumber.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Verification code',
            controller: otpController,
            keyboardType: TextInputType.number,
            enabled: !isLoading,
            validator: (value) => (value == null || value.trim().length < 6) ? 'Enter the 6-digit code' : null,
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(errorMessage!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppPrimaryButton(label: 'Verify', isLoading: isLoading, onPressed: onSubmit),
          const SizedBox(height: AppSpacing.md),
          // Flexible + ellipsis (not a bare Row) - two TextButtons at
          // default padding overflow a narrow phone screen otherwise, the
          // same class of bug `SingleChildScrollView` fixes vertically
          // elsewhere in this screen, just horizontal here.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: TextButton(
                  onPressed: onEditPhoneNumber,
                  child: const Text('Wrong number?', overflow: TextOverflow.ellipsis),
                ),
              ),
              Flexible(
                child: TextButton(
                  onPressed: onResend,
                  child: const Text('Resend code', overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
