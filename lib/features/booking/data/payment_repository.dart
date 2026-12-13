import '../../../core/services/api_client.dart';

class PaymentOrderResult {
  const PaymentOrderResult({
    required this.orderId,
    required this.amountPaise,
    required this.currency,
    required this.keyId,
    required this.bookingId,
  });

  final String orderId;
  final int amountPaise;
  final String currency;
  final String keyId;
  final String bookingId;

  factory PaymentOrderResult.fromMap(Map<String, dynamic> map) {
    return PaymentOrderResult(
      orderId: map['orderId']?.toString() ?? '',
      amountPaise: (map['amountPaise'] as num?)?.toInt() ?? 0,
      currency: map['currency']?.toString() ?? 'INR',
      keyId: map['keyId']?.toString() ?? '',
      bookingId: map['bookingId']?.toString() ?? '',
    );
  }
}

/// Payment gateway repository abstraction.
abstract class PaymentRepository {
  Future<PaymentOrderResult> createOrder({required String bookingId});

  Future<void> verifyPayment({
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  });
}

/// Server-verified Razorpay integration repository.
///
/// INTEGRATION POINT:
/// Once `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, and `RAZORPAY_WEBHOOK_SECRET`
/// are set on the Render backend and `razorpay_flutter` is opened on mobile,
/// pass `PaymentOrderResult.orderId` & `keyId` to Razorpay Checkout, then call
/// [verifyPayment] with the returned signature.
class RazorpayPaymentRepository implements PaymentRepository {
  RazorpayPaymentRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<PaymentOrderResult> createOrder({required String bookingId}) async {
    final resp = await _apiClient.post(
      '/payments/create-order',
      body: {'bookingId': bookingId},
    );
    return PaymentOrderResult.fromMap(resp);
  }

  @override
  Future<void> verifyPayment({
    required String bookingId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    await _apiClient.post(
      '/payments/verify',
      body: {
        'bookingId': bookingId,
        'razorpayOrderId': razorpayOrderId,
        'razorpayPaymentId': razorpayPaymentId,
        'razorpaySignature': razorpaySignature,
      },
    );
  }
}
