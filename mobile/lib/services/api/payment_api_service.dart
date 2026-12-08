import '../../core/network/api_client.dart';

/// Every payment-related route - see backend/app/api/v1/endpoints/payments.py.
/// All but the webhook (never called from the client) require auth.
class PaymentApiService {
  PaymentApiService(this._client);

  final ApiClient _client;

  /// `POST /api/v1/payments` - Business-only, job-owner-only. Creates a
  /// Razorpay order for the given hire's budget.
  Future<Map<String, dynamic>> createOrder(String matchId) async {
    final data = await _client.post('/api/v1/payments', body: {'match_id': matchId});
    return data as Map<String, dynamic>;
  }

  /// `POST /api/v1/payments/{paymentId}/confirm` - the three values
  /// Razorpay Checkout hands back on success.
  Future<Map<String, dynamic>> confirm(
    String paymentId, {
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final data = await _client.post(
      '/api/v1/payments/$paymentId/confirm',
      body: {
        'razorpay_order_id': razorpayOrderId,
        'razorpay_payment_id': razorpayPaymentId,
        'razorpay_signature': razorpaySignature,
      },
    );
    return data as Map<String, dynamic>;
  }

  /// `POST /api/v1/payments/{paymentId}/retry` - only from `capture_failed`.
  Future<Map<String, dynamic>> retry(String paymentId) async {
    final data = await _client.post('/api/v1/payments/$paymentId/retry');
    return data as Map<String, dynamic>;
  }

  /// `GET /api/v1/applications/{id}/payment` - either party to the hire.
  Future<Map<String, dynamic>> getForApplication(String applicationId) async {
    final data = await _client.get('/api/v1/applications/$applicationId/payment');
    return data as Map<String, dynamic>;
  }
}
