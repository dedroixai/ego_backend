import 'dart:async';

import 'package:razorpay_web/razorpay_web.dart';

/// Thin wrapper around Razorpay Checkout (`package:razorpay_web` - despite
/// the name, a genuine federated plugin covering Android/iOS/Web/desktop
/// behind one identical `Razorpay` API, chosen over the official
/// `razorpay_flutter` specifically so checkout also works in the Chrome
/// dev builds this app is tested in - see pubspec.yaml). Every other part
/// of the app goes through [PaymentGateway.open], never the `Razorpay`
/// class directly, so the event-listener plumbing and success/failure
/// mapping lives in exactly one place.
class PaymentGatewayResult {
  const PaymentGatewayResult.success({required this.paymentId, required this.orderId, required this.signature})
    : cancelled = false,
      errorMessage = null;

  const PaymentGatewayResult.failure(this.errorMessage, {this.cancelled = false})
    : paymentId = null,
      orderId = null,
      signature = null;

  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String? errorMessage;
  final bool cancelled;

  bool get isSuccess => paymentId != null && orderId != null && signature != null;
}

class PaymentGateway {
  /// Opens Razorpay Checkout for the given order and resolves once the
  /// user completes it, cancels it, or it fails - never throws. A
  /// user-cancelled checkout (Razorpay's own `PAYMENT_CANCELLED` code) is
  /// reported as a non-error [PaymentGatewayResult.failure] with
  /// `cancelled: true`, so the caller can skip showing an error snackbar
  /// for a plain "changed my mind" close.
  static Future<PaymentGatewayResult> open({
    required String keyId,
    required String orderId,
    required int amountPaise,
    required String name,
    required String description,
    String? prefillContact,
    String? prefillEmail,
  }) {
    final completer = Completer<PaymentGatewayResult>();
    final razorpay = Razorpay();

    void finish(PaymentGatewayResult result) {
      if (!completer.isCompleted) completer.complete(result);
      razorpay.clear();
    }

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse response) {
      finish(
        PaymentGatewayResult.success(
          paymentId: response.paymentId ?? '',
          orderId: response.orderId ?? orderId,
          signature: response.signature ?? '',
        ),
      );
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
      finish(
        PaymentGatewayResult.failure(
          response.message ?? 'Payment failed.',
          cancelled: response.code == Razorpay.PAYMENT_CANCELLED,
        ),
      );
    });
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (_) {
      // Not a flow this app supports - treat as a non-error cancellation
      // rather than leaving the caller waiting on a success/error event
      // that will never fire.
      finish(const PaymentGatewayResult.failure('External wallet payments are not supported.', cancelled: true));
    });

    razorpay.open({
      'key': keyId,
      'order_id': orderId,
      'amount': amountPaise,
      'name': name,
      'description': description,
      'prefill': {'contact': ?prefillContact, 'email': ?prefillEmail},
    });

    return completer.future;
  }
}
