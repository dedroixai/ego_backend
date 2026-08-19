import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/providers.dart';
import '../../models/business.dart';

/// Business-profile counterpart to `WorkerProfileStatusController` - see
/// its doc comment for the full rationale (same shape, same
/// lazy-only-when-watched behavior, same `404` = "no profile yet, not an
/// error" treatment).
sealed class BusinessProfileStatus {
  const BusinessProfileStatus();
}

final class BusinessProfileLoading extends BusinessProfileStatus {
  const BusinessProfileLoading();
}

final class BusinessProfileFound extends BusinessProfileStatus {
  const BusinessProfileFound(this.business);
  final Business business;
}

final class BusinessProfileMissing extends BusinessProfileStatus {
  const BusinessProfileMissing();
}

final class BusinessProfileError extends BusinessProfileStatus {
  const BusinessProfileError(this.exception);
  final AppException exception;
}

class BusinessProfileStatusController extends AsyncNotifier<BusinessProfileStatus> {
  @override
  FutureOr<BusinessProfileStatus> build() {
    // See `WorkerProfileStatusController.build`'s identical doc comment -
    // same not-autoDispose-so-it-outlives-a-sign-in-transition bug, same
    // fix (also refetch when BECOMING authenticated, not only reset when
    // becoming unauthenticated).
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.status == next.status) return;
      if (next.isAuthenticated) {
        unawaited(refresh());
      } else {
        state = const AsyncData(BusinessProfileLoading());
      }
    });
    return _fetch();
  }

  Future<BusinessProfileStatus> _fetch() async {
    if (!ref.read(authStateProvider).isAuthenticated) {
      return const BusinessProfileLoading();
    }
    try {
      final business = await ref.read(businessRepositoryProvider).getMyProfile();
      return BusinessProfileFound(business);
    } on NotFoundException {
      return const BusinessProfileMissing();
    } on AppException catch (exception) {
      return BusinessProfileError(exception);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }
}

final businessProfileStatusProvider = AsyncNotifierProvider<BusinessProfileStatusController, BusinessProfileStatus>(
  BusinessProfileStatusController.new,
);
