import 'dart:convert';
import 'package:http/http.dart' as http;

class UpiVerifyResponse {
  final bool verified;
  final String status; // 'verified' | 'pending' | 'failed'
  final String utr;
  final String message;

  const UpiVerifyResponse({
    required this.verified,
    required this.status,
    this.utr = '',
    this.message = '',
  });
}

class UpiVerificationService {
  /// Builds an NPCI-compatible alphanumeric transaction reference (`tr` / `tn`).
  static String generateUpiRef(String docNumber, DateTime date) {
    final cleanedDoc =
        docNumber.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final d =
        '${date.year % 100}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    final prefix = cleanedDoc.isEmpty ? 'OD' : cleanedDoc;
    final ref = 'OD$d$prefix';
    return ref.length > 35 ? ref.substring(0, 35) : ref;
  }

  /// Normalizes a raw UTR / RRN string to uppercase alphanumeric characters.
  static String normalizeUtr(String raw) =>
      raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// Standard Indian UPI RRN / UTR is typically 12 digits (or 12–22 alphanumeric ref).
  static bool isValidUtr(String raw) {
    final norm = normalizeUtr(raw);
    return RegExp(r'^[0-9]{12}$').hasMatch(norm) ||
        RegExp(r'^[A-Z0-9]{12,22}$').hasMatch(norm);
  }

  /// Queries a merchant-configured webhook/verification proxy endpoint
  /// (never storing private gateway secrets inside the Flutter client).
  static Future<UpiVerifyResponse> verifyViaGatewayProxy({
    required String apiUrl,
    required String merchantId,
    required String refId,
    required double expectedAmount,
    String utr = '',
  }) async {
    final trimmedUrl = apiUrl.trim();
    if (trimmedUrl.isEmpty) {
      return const UpiVerifyResponse(
        verified: false,
        status: 'pending',
        message: 'No gateway verification endpoint configured',
      );
    }
    try {
      final baseUri = Uri.parse(trimmedUrl);
      final uri = baseUri.replace(
        queryParameters: {
          ...baseUri.queryParameters,
          'ref': refId,
          if (merchantId.trim().isNotEmpty) 'merchantId': merchantId.trim(),
          'amount': expectedAmount.toStringAsFixed(2),
          if (utr.trim().isNotEmpty) 'utr': normalizeUtr(utr),
        },
      );
      final res = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return UpiVerifyResponse(
          verified: false,
          status: 'pending',
          message: 'HTTP ${res.statusCode}',
        );
      }
      final body = jsonDecode(res.body);
      if (body is Map) {
        final rawStatus =
            (body['status'] ?? body['paymentStatus'] ?? '').toString().toLowerCase();
        final paidFlag = body['verified'] == true ||
            body['paid'] == true ||
            rawStatus == 'verified' ||
            rawStatus == 'paid' ||
            rawStatus == 'success' ||
            rawStatus == 'captured';
        final returnedUtr = normalizeUtr((body['utr'] ?? body['rrn'] ?? utr).toString());
        final msg = (body['message'] ?? '').toString();
        if (paidFlag) {
          return UpiVerifyResponse(
            verified: true,
            status: 'verified',
            utr: returnedUtr,
            message: msg,
          );
        }
        return UpiVerifyResponse(
          verified: false,
          status: rawStatus == 'failed' ? 'failed' : 'pending',
          utr: returnedUtr,
          message: msg,
        );
      }
      return const UpiVerifyResponse(
        verified: false,
        status: 'pending',
        message: 'Unexpected response format',
      );
    } catch (e) {
      return UpiVerifyResponse(
        verified: false,
        status: 'pending',
        message: e.toString(),
      );
    }
  }
}
