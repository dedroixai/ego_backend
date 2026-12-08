import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../models/payment.dart';
import '../../services/payments/payment_gateway.dart';
import 'application_details_controller.dart';

/// Pay for an accepted hire (post-hire lifecycle) - the same established
/// action-controller shape as `ReviewApplicationController`
/// (`AsyncNotifier<void>`, `AsyncLoading` -> `AsyncValue.guard`), but with
/// a real external step (Razorpay Checkout) between the two backend calls:
///
///     Pay button -> PaymentController.payForHire()
///     -> PaymentRepository.createOrder() -> POST /api/v1/payments
///     -> PaymentGateway.open() (Razorpay Checkout, outside our backend)
///     -> PaymentRepository.confirm() -> POST /api/v1/payments/{id}/confirm
///
/// A cancelled checkout is reported as [PaymentOutcome.cancelled], not an
/// error - the business can just try again, nothing went wrong. The order
/// itself is still valid for a retry (same Payment row, same Razorpay
/// order) since the backend only creates one order per hire.
enum PaymentOutcome { success, cancelled, failed }

class PaymentController extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  Future<PaymentOutcome> payForHire({
    required String applicationId,
    required String jobTitle,
  }) async {
    state = const AsyncLoading();
    PaymentOutcome outcome = PaymentOutcome.failed;

    state = await AsyncValue.guard(() async {
      final repo = ref.read(paymentRepositoryProvider);
      final PaymentOrder order = await repo.createOrder(applicationId);

      final amountPaise = (double.parse(order.amount) * 100).round();
      final result = await PaymentGateway.open(
        keyId: order.razorpayKeyId,
        orderId: order.razorpayOrderId,
        amountPaise: amountPaise,
        name: 'Inaivu',
        description: jobTitle,
      );

      if (result.cancelled) {
        outcome = PaymentOutcome.cancelled;
        return;
      }
      if (!result.isSuccess) {
        throw StateError(result.errorMessage ?? 'Payment failed.');
      }

      await repo.confirm(
        order.paymentId,
        razorpayOrderId: result.orderId!,
        razorpayPaymentId: result.paymentId!,
        razorpaySignature: result.signature!,
      );
      ref.invalidate(applicationDetailsProvider(applicationId));
      outcome = PaymentOutcome.success;
    });

    return state.hasError ? PaymentOutcome.failed : outcome;
  }

  /// A payment that previously failed (`capture_failed`) - issues a fresh
  /// Razorpay order on the same Payment row and reopens checkout.
  Future<PaymentOutcome> retry({required String paymentId, required String applicationId, required String jobTitle}) async {
    state = const AsyncLoading();
    PaymentOutcome outcome = PaymentOutcome.failed;

    state = await AsyncValue.guard(() async {
      final repo = ref.read(paymentRepositoryProvider);
      final order = await repo.retry(paymentId);

      final amountPaise = (double.parse(order.amount) * 100).round();
      final result = await PaymentGateway.open(
        keyId: order.razorpayKeyId,
        orderId: order.razorpayOrderId,
        amountPaise: amountPaise,
        name: 'Inaivu',
        description: jobTitle,
      );

      if (result.cancelled) {
        outcome = PaymentOutcome.cancelled;
        return;
      }
      if (!result.isSuccess) {
        throw StateError(result.errorMessage ?? 'Payment failed.');
      }

      await repo.confirm(
        order.paymentId,
        razorpayOrderId: result.orderId!,
        razorpayPaymentId: result.paymentId!,
        razorpaySignature: result.signature!,
      );
      ref.invalidate(applicationDetailsProvider(applicationId));
      outcome = PaymentOutcome.success;
    });

    return state.hasError ? PaymentOutcome.failed : outcome;
  }

  void reset() {
    state = const AsyncData(null);
  }
}

final paymentControllerProvider = AsyncNotifierProvider<PaymentController, void>(PaymentController.new);
