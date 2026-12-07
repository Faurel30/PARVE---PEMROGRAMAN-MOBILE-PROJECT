import 'dart:convert';
import 'package:http/http.dart' as http;

class MidtransException implements Exception {
  final String message;
  const MidtransException(this.message);

  @override
  String toString() => message;
}

class MidtransSnapSession {
  final String orderId;
  final String token;
  final String redirectUrl;

  const MidtransSnapSession({
    required this.orderId,
    required this.token,
    required this.redirectUrl,
  });
}

class MidtransTxStatus {
  final String orderId;
  final String transactionStatus;
  final String paymentType;
  final bool isPaid;
  final bool isFailed;
  final String message;

  const MidtransTxStatus({
    required this.orderId,
    required this.transactionStatus,
    required this.paymentType,
    required this.isPaid,
    required this.isFailed,
    required this.message,
  });
}

class MidtransService {
  MidtransService._();

  /// URL mini backend Node.js (`midtrans_backend/server.js`).
  /// Bisa diubah saat build lewat `--dart-define=MIDTRANS_BACKEND_URL=http://...`
  static const String baseUrl = String.fromEnvironment(
    'MIDTRANS_BACKEND_URL',
    defaultValue: 'http://localhost:3001',
  );

  static const String simulatorUrl = 'https://simulator.sandbox.midtrans.com';

  static Future<MidtransSnapSession> createSnapTransaction({
    required int amount,
    required String description,
    required String paymentType,
    required String customerName,
    required String customerEmail,
    String customerPhone = '081234567890',
  }) async {
    final uri = Uri.parse('$baseUrl/api/midtrans/create-transaction');
    http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'amount': amount,
              'description': description,
              'payment_type': paymentType,
              'customer_name': customerName,
              'customer_email': customerEmail,
              'customer_phone': customerPhone,
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const MidtransException(
        'Tidak dapat terhubung ke Midtrans Backend (http://localhost:3001). '
        'Pastikan Anda sudah menjalankan `node server.js` di folder `midtrans_backend`.',
      );
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw MidtransException(
        'Respons server Midtrans tidak valid (HTTP ${response.statusCode}).',
      );
    }

    if (response.statusCode != 200 || data['ok'] != true) {
      throw MidtransException(
        (data['error'] ?? 'Gagal membuat transaksi Midtrans Snap.').toString(),
      );
    }

    final redirectUrl = (data['redirect_url'] ?? '').toString();
    final orderId = (data['order_id'] ?? '').toString();
    final token = (data['token'] ?? '').toString();

    if (redirectUrl.isEmpty || orderId.isEmpty) {
      throw const MidtransException(
        'Midtrans tidak mengembalikan tautan pembayaran (redirect_url).',
      );
    }

    return MidtransSnapSession(
      orderId: orderId,
      token: token,
      redirectUrl: redirectUrl,
    );
  }

  static Future<MidtransTxStatus> checkTransactionStatus(String orderId) async {
    final uri = Uri.parse(
      '$baseUrl/api/midtrans/status/${Uri.encodeComponent(orderId)}',
    );
    http.Response response;
    try {
      response = await http.get(uri).timeout(const Duration(seconds: 12));
    } catch (_) {
      throw const MidtransException(
        'Gagal menghubungi server Midtrans untuk memeriksa status pembayaran.',
      );
    }

    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw MidtransException(
        'Respons cek status tidak valid (HTTP ${response.statusCode}).',
      );
    }

    if (response.statusCode != 200 || data['ok'] != true) {
      throw MidtransException(
        (data['error'] ?? 'Gagal memeriksa status transaksi.').toString(),
      );
    }

    return MidtransTxStatus(
      orderId: (data['order_id'] ?? orderId).toString(),
      transactionStatus: (data['transaction_status'] ?? 'pending').toString(),
      paymentType: (data['payment_type'] ?? '').toString(),
      isPaid: data['is_paid'] == true,
      isFailed: data['is_failed'] == true,
      message: (data['message'] ?? data['status_message'] ?? '').toString(),
    );
  }
}
