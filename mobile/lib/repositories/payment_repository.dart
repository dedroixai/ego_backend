import '../models/payment.dart';
import '../services/api/payment_api_service.dart';

class PaymentRepository {
  PaymentRepository(this._paymentApiService);

  final PaymentApiService _paymentApiService;

  Future<PaymentOrder> createOrder(String matchId) async {
    final json = await _paymentApiService.createOrder(matchId);
    return PaymentOrder.fromJson(json);
  }

  Future<Payment> confirm(
    String paymentId, {
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final json = await _paymentApiService.confirm(
      paymentId,
      razorpayOrderId: razorpayOrderId,
      razorpayPaymentId: razorpayPaymentId,
      razorpaySignature: razorpaySignature,
    );
    return Payment.fromJson(json);
  }

  Future<PaymentOrder> retry(String paymentId) async {
    final json = await _paymentApiService.retry(paymentId);
    return PaymentOrder.fromJson(json);
  }

  Future<Payment> getForApplication(String applicationId) async {
    final json = await _paymentApiService.getForApplication(applicationId);
    return Payment.fromJson(json);
  }
}
