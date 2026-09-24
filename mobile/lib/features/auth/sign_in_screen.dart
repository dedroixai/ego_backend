import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../routing/route_paths.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/inaivu/inaivu_kit.dart';
import '../dashboard/app_mode_controller.dart';
import '../dashboard/device_location_controller.dart';
import 'phone_auth_controller.dart';

/// The app's single authentication screen - phone number + SMS OTP
/// (redesign screens 05 "Enter your mobile number" and 06 "Enter the
/// code"). There is no separate register screen: Firebase Phone Auth
/// doesn't distinguish a new account from a returning one.
///
/// On success, [_goToDestination] checks whether this person has EITHER
/// a Worker or a Business profile yet (two real `GET .../me` calls, not a
/// guess). A genuinely new user continues into onboarding - straight into
/// the matching profile setup if they already picked a role on the
/// welcome screen, otherwise via [RoutePaths.roleSelection]. Either way,
/// if no location has been resolved yet the "See jobs close to home"
/// step ([RoutePaths.locationPermission]) is shown first. A profile-status
/// check failing for some OTHER reason never blocks sign-in.
///
/// Digits are entered with the in-screen [NumericKeypad] (as designed);
/// the fields also accept a hardware keyboard.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.redirectPath});

  final String? redirectPath;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _phoneFocus = FocusNode();
  final _otpFocus = FocusNode();
  String _countryCode = '+91';
  String? _validationError;

  /// `null` = still on the phone-entry step. Non-null = an SMS was sent
  /// for this ID and we're showing the code-entry step.
  String? _verificationId;

  Timer? _resendTimer;
  int _resendSeconds = 0;

  static const _countryCodes = ['+91', '+971', '+1', '+44', '+61', '+65'];
  static final _phoneRegExp = RegExp(r'^\+[1-9]\d{7,14}$');

  String get _fullPhoneNumber => '$_countryCode${_phoneController.text.replaceAll(' ', '')}';

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _phoneFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _resendSeconds = (_resendSeconds - 1).clamp(0, 30));
      if (_resendSeconds == 0) timer.cancel();
    });
  }

  Future<void> _sendCode() async {
    if (!_phoneRegExp.hasMatch(_fullPhoneNumber)) {
      setState(() => _validationError = 'Enter a valid mobile number');
      return;
    }
    setState(() => _validationError = null);
    await _requestCode();
  }

  /// The actual "ask Firebase to send/resend an SMS" call, separate from
  /// [_sendCode]'s validation so "Resend code" on the OTP step reuses it.
  Future<void> _requestCode() async {
    final verificationId = await ref.read(phoneAuthControllerProvider.notifier).sendOtp(phoneNumber: _fullPhoneNumber);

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
    _startResendCountdown();
  }

  Future<void> _verifyCode() async {
    if (_otpController.text.trim().length < 6) {
      setState(() => _validationError = 'Enter the 6-digit code');
      return;
    }
    setState(() => _validationError = null);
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

    var next = destination;
    if (await _isNewUser()) {
      if (!mounted) return;
      final kycPath = '${RoutePaths.kyc}?redirect=${Uri.encodeComponent(destination)}';
      if (ref.read(roleChosenProvider)) {
        final mode = ref.read(appModeProvider);
        final profilePath = mode.isWorker ? RoutePaths.workerProfile : RoutePaths.businessProfile;
        next = '$profilePath?redirect=${Uri.encodeComponent(kycPath)}';
      } else {
        next = '${RoutePaths.roleSelection}?redirect=${Uri.encodeComponent(destination)}';
      }
    }

    if (!await _hasLocation()) {
      next = '${RoutePaths.locationPermission}?redirect=${Uri.encodeComponent(next)}';
    }

    if (mounted) context.go(next);
  }

  /// Whether a location (device or manual) is already known - the
  /// location step is skipped when it is. Never throws.
  Future<bool> _hasLocation() async {
    try {
      final location = await ref.read(deviceLocationControllerProvider.future).timeout(const Duration(seconds: 4));
      return location != null;
    } catch (_) {
      return false;
    }
  }

  /// Neither a Worker nor a Business profile exists yet - the real
  /// "first time here" signal. Never throws: a `404` on either check means
  /// "doesn't have that one," and any OTHER failure is treated as a
  /// returning user rather than risk trapping a real user.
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
    _resendTimer?.cancel();
    setState(() {
      _verificationId = null;
      _validationError = null;
      _otpController.clear();
    });
  }

  void _onBack() {
    if (_verificationId != null) {
      _editPhoneNumber();
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RoutePaths.welcome);
    }
  }

  void _onDigit(String digit) {
    final controller = _verificationId == null ? _phoneController : _otpController;
    final max = _verificationId == null ? 12 : 6;
    final raw = controller.text.replaceAll(' ', '');
    if (raw.length >= max) return;
    controller.text = _verificationId == null ? _groupPhone(raw + digit) : raw + digit;
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
    setState(() => _validationError = null);
  }

  void _onBackspace() {
    final controller = _verificationId == null ? _phoneController : _otpController;
    final raw = controller.text.replaceAll(' ', '');
    if (raw.isEmpty) return;
    final shorter = raw.substring(0, raw.length - 1);
    controller.text = _verificationId == null ? _groupPhone(shorter) : shorter;
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
    setState(() {});
  }

  /// "9876543210" -> "98765 43210".
  static String _groupPhone(String digits) {
    if (digits.length <= 5) return digits;
    return '${digits.substring(0, 5)} ${digits.substring(5)}';
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(phoneAuthControllerProvider);
    final isLoading = authState.isLoading;
    final errorMessage = _validationError ?? (authState.hasError ? _errorMessage(authState.error) : null);
    final onOtpStep = _verificationId != null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CircleIconButton(icon: Icons.chevron_left_rounded, tooltip: 'Back', onTap: _onBack),
                        ),
                        const SizedBox(height: 22),
                        onOtpStep ? _buildOtpStep(isLoading) : _buildPhoneStep(isLoading),
                        if (errorMessage != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            errorMessage,
                            style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    AppPrimaryButton(
                      label: onOtpStep ? 'Verify & continue' : 'Send code',
                      isLoading: isLoading,
                      onPressed: onOtpStep ? _verifyCode : _sendCode,
                    ),
                    if (!onOtpStep) ...[
                      const SizedBox(height: 12),
                      const Text.rich(
                        TextSpan(
                          text: 'By continuing you agree to the ',
                          children: [
                            TextSpan(
                              text: 'Terms',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            TextSpan(text: ' and '),
                            TextSpan(
                              text: 'Privacy Policy',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            TextSpan(text: '.'),
                          ],
                        ),
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: NumericKeypad(onDigit: _onDigit, onBackspace: _onBackspace, enabled: !isLoading),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneStep(bool isLoading) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Enter your mobile number', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 10),
        Text(
          "We'll send a 6-digit code by SMS.",
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 26),
        Container(
          height: 64,
          padding: const EdgeInsets.only(left: 8, right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: AppColors.primary, width: 1.8),
          ),
          child: Row(
            children: [
              PopupMenuButton<String>(
                tooltip: 'Country code',
                initialValue: _countryCode,
                enabled: !isLoading,
                onSelected: (value) => setState(() => _countryCode = value),
                itemBuilder: (context) => [
                  for (final code in _countryCodes) PopupMenuItem(value: code, child: Text(code)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Text(_countryCode, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                    ],
                  ),
                ),
              ),
              Container(width: 1.4, height: 26, color: AppColors.border),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  key: const Key('phone-number-field'),
                  controller: _phoneController,
                  focusNode: _phoneFocus,
                  enabled: !isLoading,
                  autofocus: true,
                  keyboardType: TextInputType.none,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))],
                  onChanged: (_) => setState(() => _validationError = null),
                  onSubmitted: (_) => _sendCode(),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.8),
                  decoration: const InputDecoration(
                    hintText: '98765 43210',
                    filled: false,
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_phoneController.text.isNotEmpty)
                CircleIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Clear',
                  size: 40,
                  onTap: isLoading ? null : () => setState(() => _phoneController.clear()),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOtpStep(bool isLoading) {
    final code = _otpController.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Enter the code', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 10),
        Row(
          children: [
            Flexible(
              child: Text(
                'Sent to $_countryCode ${_phoneController.text} · ',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
              ),
            ),
            InkWell(
              onTap: isLoading ? null : _editPhoneNumber,
              child: const Text(
                'Edit',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, decoration: TextDecoration.underline),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        // A hidden field keeps hardware-keyboard entry/paste working; the
        // six boxes below are purely its visual.
        Stack(
          children: [
            Opacity(
              opacity: 0,
              child: SizedBox(
                height: 64,
                child: TextField(
                  key: const Key('otp-field'),
                  controller: _otpController,
                  focusNode: _otpFocus,
                  autofocus: true,
                  enabled: !isLoading,
                  keyboardType: TextInputType.none,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  onChanged: (_) => setState(() => _validationError = null),
                  onSubmitted: (_) => _verifyCode(),
                ),
              ),
            ),
            IgnorePointer(
              child: Row(
                children: [
                  for (var i = 0; i < 6; i++) ...[
                    if (i > 0) const SizedBox(width: 9),
                    Expanded(
                      child: _OtpBox(digit: i < code.length ? code[i] : null, active: i == code.length),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Icon(Icons.schedule_rounded, size: 19, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            if (_resendSeconds > 0) ...[
              const Text('Resend code in ', style: TextStyle(color: AppColors.textSecondary, fontSize: 14.5)),
              Text(
                '0:${_resendSeconds.toString().padLeft(2, '0')}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ] else
              InkWell(
                onTap: isLoading ? null : _requestCode,
                child: const Text(
                  'Resend code',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, decoration: TextDecoration.underline),
                ),
              ),
          ],
        ),
      ],
    );
  }

  String _errorMessage(Object? error) {
    if (error is AppException) return error.message;
    return 'Something went wrong. Please try again.';
  }
}

class _OtpBox extends StatelessWidget {
  const _OtpBox({required this.digit, required this.active});

  final String? digit;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final filled = digit != null;
    return AspectRatio(
      aspectRatio: 0.8,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled || active ? AppColors.background : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? AppColors.accent : (filled ? AppColors.primary : AppColors.border),
            width: filled || active ? 1.8 : 1.2,
          ),
        ),
        child: Text(digit ?? '', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      ),
    );
  }
}
