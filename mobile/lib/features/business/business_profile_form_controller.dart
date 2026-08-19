import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'business_profile_status_controller.dart';

/// Business Profile create/update submission (Task 18 Step 4) - the same
/// `AsyncNotifier<void>` shape as `SignInController`/`RegisterController`/
/// `ApplyController` (Steps 1: reuse the existing pattern, not a new one).
///
/// On success, refreshes [businessProfileStatusProvider] (Task 16) so the
/// profile screen - and the dashboard's `BusinessCapabilitiesSection`,
/// which reads the same provider - immediately reflect the change,
/// without a second manual fetch.
class BusinessProfileFormController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {
    // No initial async work - state starts as `AsyncData(null)` (idle).
  }

  /// `POST /api/v1/businesses/me` - `accountType` is a real, required
  /// choice (`AccountType.company`/`.individual`, lib/models/business.dart) -
  /// the form's account-type picker, not a hardcoded value. Returns the
  /// error on failure, `null` on success - lets the caller learn the
  /// outcome without reading `.state` from outside the notifier (a
  /// `@protected` member - and, separately, unsafe to rely on anyway: a
  /// successful CREATE's own `businessProfileStatusProvider.refresh()`
  /// below can trigger the calling widget to be disposed before this
  /// returns, see `BusinessProfileScreen`'s `_submit` doc comment).
  Future<Object?> create({required String accountType, String? businessName, String? address}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(businessRepositoryProvider)
          .createMyProfile(accountType: accountType, businessName: businessName, address: address);
      await ref.read(businessProfileStatusProvider.notifier).refresh();
    });
    return state.error;
  }

  /// `PATCH /api/v1/businesses/me`. Named `updateProfile`, not `update` -
  /// `AsyncNotifier` already defines its own `update()` method (a
  /// different, framework-level concept), so reusing that name here would
  /// be an invalid override, not just a style issue. Returns the error on
  /// failure, `null` on success - see [create]'s doc comment.
  Future<Object?> updateProfile({String? businessName, String? address}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(businessRepositoryProvider).updateMyProfile(businessName: businessName, address: address);
      await ref.read(businessProfileStatusProvider.notifier).refresh();
    });
    return state.error;
  }

  /// Back to idle - e.g. after showing an error so a retry attempt isn't
  /// stuck reading the previous one (mirrors `ApplyController.reset`).
  void reset() {
    state = const AsyncData(null);
  }
}

final businessProfileFormControllerProvider = AsyncNotifierProvider<BusinessProfileFormController, void>(
  BusinessProfileFormController.new,
);
