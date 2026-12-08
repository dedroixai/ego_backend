import 'package:equatable/equatable.dart';

/// Backend-adopted status vocabulary for `Payment.status`
/// (backend/app/services/payment_service.py).
abstract final class PaymentStatus {
  static const created = 'created';
  static const authorized = 'authorized';
  static const captured = 'captured';
  static const captureFailed = 'capture_failed';
}

/// What the client needs to launch Razorpay Checkout - mirrors
/// `PaymentOrderResponse` (backend/app/schemas/payment.py). Returned by
/// both "create a payment" and "retry a failed payment".
class PaymentOrder extends Equatable {
  const PaymentOrder({
    required this.paymentId,
    required this.razorpayOrderId,
    required this.razorpayKeyId,
    required this.amount,
    required this.currency,
  });

  factory PaymentOrder.fromJson(Map<String, dynamic> json) {
    return PaymentOrder(
      paymentId: json['payment_id'] as String,
      razorpayOrderId: json['razorpay_order_id'] as String,
      razorpayKeyId: json['razorpay_key_id'] as String,
      amount: json['amount'] as String,
      currency: json['currency'] as String,
    );
  }

  final String paymentId;
  final String razorpayOrderId;
  final String razorpayKeyId;
  final String amount;
  final String currency;

  @override
  List<Object?> get props => [paymentId, razorpayOrderId, razorpayKeyId, amount, currency];
}

/// Mirrors `PaymentResponse` (backend/app/schemas/payment.py).
class Payment extends Equatable {
  const Payment({
    required this.paymentId,
    required this.matchId,
    required this.amount,
    required this.escrowStatus,
    required this.status,
    this.platformFee,
    this.releaseDate,
  });

  factory Payment.fromJson(Map<String, dynamic> json) {
    return Payment(
      paymentId: json['payment_id'] as String,
      matchId: json['match_id'] as String,
      amount: json['amount'] as String,
      platformFee: json['platform_fee'] as String?,
      escrowStatus: json['escrow_status'] as String,
      status: json['status'] as String,
      releaseDate: json['release_date'] == null ? null : DateTime.parse(json['release_date'] as String),
    );
  }

  final String paymentId;
  final String matchId;
  final String amount;
  final String? platformFee;
  final String escrowStatus;
  final String status;
  final DateTime? releaseDate;

  @override
  List<Object?> get props => [paymentId, matchId, amount, platformFee, escrowStatus, status, releaseDate];
}
