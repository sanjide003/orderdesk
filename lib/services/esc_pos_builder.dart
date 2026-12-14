import 'dart:convert';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/voucher_models.dart';

class EscPosReceiptBuilder {
  static const List<int> _cmdInit = [0x1B, 0x40]; // ESC @
  static const List<int> _cmdAlignLeft = [0x1B, 0x61, 0x00];
  static const List<int> _cmdAlignCenter = [0x1B, 0x61, 0x01];
  static const List<int> _cmdBoldOn = [0x1B, 0x45, 0x01];
  static const List<int> _cmdBoldOff = [0x1B, 0x45, 0x00];
  static const List<int> _cmdSizeNormal = [0x1D, 0x21, 0x00];
  static const List<int> _cmdSizeDoubleH = [0x1D, 0x21, 0x01];
  static const List<int> _cmdCut = [0x1D, 0x56, 0x42, 0x00]; // GS V B 0

  static String _asciiSafe(String raw) {
    final cleaned = raw
        .replaceAll('₹', 'Rs.')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '*')
        .replaceAll('·', '|')
        .replaceAll('\r', '');
    final sb = StringBuffer();
    for (final code in cleaned.runes) {
      if (code == 10 || (code >= 32 && code <= 126)) {
        sb.writeCharCode(code);
      } else {
        sb.write(' ');
      }
    }
    return sb.toString();
  }

  static String _money(double amount) => 'Rs.${amount.toStringAsFixed(2)}';

  static void _writeLine(List<int> out, String text) {
    out.addAll(ascii.encode('${_asciiSafe(text)}\n'));
  }

  static void _writeTwoCol(
    List<int> out,
    String left,
    String right,
    int cols,
  ) {
    final l = _asciiSafe(left).trim();
    final r = _asciiSafe(right).trim();
    final maxLeft = cols - r.length - 1;
    if (maxLeft <= 2) {
      _writeLine(out, '$l $r');
      return;
    }
    final clippedLeft =
        l.length > maxLeft ? l.substring(0, maxLeft) : l.padRight(maxLeft);
    _writeLine(out, '$clippedLeft $r');
  }

  static List<String> _wrapText(String text, int width) {
    final safe = _asciiSafe(text).trim();
    if (safe.isEmpty) return const [];
    final words = safe.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    for (final w in words) {
      if (w.length > width) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = '';
        }
        for (var i = 0; i < w.length; i += width) {
          final end = (i + width < w.length) ? i + width : w.length;
          lines.add(w.substring(i, end));
        }
        continue;
      }
      if (current.isEmpty) {
        current = w;
      } else if (current.length + 1 + w.length <= width) {
        current = '$current $w';
      } else {
        lines.add(current);
        current = w;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  /// Native ESC/POS QR Code block (GS ( k Model 2).
  static void _appendQrCode(List<int> out, String payload, {int moduleSize = 5}) {
    final data = utf8.encode(payload);
    if (data.isEmpty || data.length > 700) return;
    final len = data.length + 3;
    final pL = len & 0xFF;
    final pH = (len >> 8) & 0xFF;

    out.addAll(_cmdAlignCenter);
    // Select QR model 2
    out.addAll([0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]);
    // Module size
    out.addAll([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, moduleSize.clamp(3, 8)]);
    // Error correction level M (49)
    out.addAll([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]);
    // Store data
    out.addAll([0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]);
    out.addAll(data);
    // Print QR
    out.addAll([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);
    out.addAll(_cmdAlignLeft);
  }

  static Uint8List buildOrderReceipt({
    required OrderModel order,
    required BusinessProfile profile,
    int paperWidthMm = 80,
  }) {
    final cols = paperWidthMm <= 60 ? 32 : 48;
    final sep = '-' * cols;
    final out = <int>[..._cmdInit];
    final df = DateFormat('dd/MM/yy hh:mm a');

    final sellerTitle = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();

    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleH);
    _writeLine(out, sellerTitle.toUpperCase());
    out.addAll(_cmdSizeNormal);
    out.addAll(_cmdBoldOff);

    if (profile.businessAddress.trim().isNotEmpty) {
      for (final line in _wrapText(
        profile.businessAddress.replaceAll('\n', ', '),
        cols,
      )) {
        _writeLine(out, line);
      }
    }
    if (profile.phone.trim().isNotEmpty) {
      _writeLine(out, 'Ph: ${profile.phone.trim()}');
    }
    if (profile.gstin.trim().isNotEmpty) {
      _writeLine(out, 'GSTIN: ${profile.gstin.trim().toUpperCase()}');
    }

    out.addAll(_cmdAlignLeft);
    _writeLine(out, sep);
    _writeTwoCol(out, 'Bill: ${order.displayInvoiceNumber}', df.format(order.createdAt), cols);
    _writeLine(
      out,
      'Cust: ${order.customerName}${order.phone.isNotEmpty ? " (${order.phone})" : ""}',
    );
    _writeLine(out, sep);

    // Header
    out.addAll(_cmdBoldOn);
    _writeTwoCol(out, 'Item / Qty x Rate', 'Amount', cols);
    out.addAll(_cmdBoldOff);
    _writeLine(out, sep);

    for (final it in order.items) {
      for (final line in _wrapText('${it.productName} (${it.packLabel})', cols)) {
        _writeLine(out, line);
      }
      final ratePart = '  ${it.quantity} x ${_money(it.unitPrice)}'
          '${it.gstPercent > 0 ? " (GST ${it.gstPercent.toStringAsFixed(0)}%)" : ""}';
      _writeTwoCol(out, ratePart, _money(it.lineSubtotal), cols);
    }

    _writeLine(out, sep);
    if (order.taxableSubtotal > 0) {
      _writeTwoCol(out, 'Taxable Subtotal', _money(order.taxableSubtotal), cols);
    }
    if (order.totalTax > 0) {
      _writeTwoCol(out, 'GST Total', _money(order.totalTax), cols);
    }
    if (order.discountAmount > 0) {
      _writeTwoCol(out, 'Discount', '-${_money(order.discountAmount)}', cols);
    }
    if (order.deliveryCharge > 0) {
      _writeTwoCol(out, 'Delivery', _money(order.deliveryCharge), cols);
    }

    _writeLine(out, sep);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleH);
    _writeTwoCol(out, 'GRAND TOTAL', _money(order.totalAmount), cols);
    out.addAll(_cmdSizeNormal);
    out.addAll(_cmdBoldOff);

    _writeTwoCol(
      out,
      'Paid (${order.paymentMode})',
      _money(order.effectivePaidAmount),
      cols,
    );
    if (order.paymentBreakdown.isNotEmpty) {
      for (final e in order.paymentBreakdown.entries) {
        _writeTwoCol(out, '  ${e.key}', _money(e.value), cols);
      }
    }
    if (order.upiTransactionUtr.trim().isNotEmpty) {
      _writeLine(out, 'UTR: ${order.upiTransactionUtr.trim()}');
    }
    if (order.balanceDue > 0.01) {
      out.addAll(_cmdBoldOn);
      _writeTwoCol(out, 'BALANCE DUE', _money(order.balanceDue), cols);
      out.addAll(_cmdBoldOff);
    }

    if (profile.showPaymentQrOnBills && profile.upiId.trim().isNotEmpty) {
      final qrAmount =
          order.balanceDue > 0.01 ? order.balanceDue : order.totalAmount;
      final upiUri = profile.buildUpiUri(
        amount: qrAmount,
        note: 'Bill ${order.displayInvoiceNumber}',
        trRef: order.upiRefId.isNotEmpty
            ? order.upiRefId
            : order.displayInvoiceNumber,
      );
      if (upiUri.isNotEmpty) {
        _writeLine(out, sep);
        out.addAll(_cmdAlignCenter);
        _writeLine(out, 'SCAN TO PAY UPI');
        _appendQrCode(out, upiUri, moduleSize: paperWidthMm <= 60 ? 4 : 5);
        _writeLine(out, profile.upiId.trim());
      }
    }

    _writeLine(out, sep);
    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    _writeLine(out, 'Thank you for your business!');
    out.addAll(_cmdBoldOff);
    _writeLine(out, '');
    _writeLine(out, '');
    out.addAll(_cmdCut);
    return Uint8List.fromList(out);
  }

  static Uint8List buildPaymentReceipt({
    required PaymentVoucherModel voucher,
    required BusinessProfile profile,
    int paperWidthMm = 80,
  }) {
    final cols = paperWidthMm <= 60 ? 32 : 48;
    final sep = '-' * cols;
    final out = <int>[..._cmdInit];
    final df = DateFormat('dd MMM yyyy');
    final sellerTitle = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();

    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleH);
    _writeLine(out, sellerTitle.toUpperCase());
    out.addAll(_cmdSizeNormal);
    _writeLine(
      out,
      voucher.isPaymentIn ? 'PAYMENT RECEIPT' : 'PAYMENT VOUCHER',
    );
    out.addAll(_cmdBoldOff);
    out.addAll(_cmdAlignLeft);
    _writeLine(out, sep);
    _writeTwoCol(out, 'Voucher:', voucher.displayVoucherNumber, cols);
    _writeTwoCol(out, 'Date:', df.format(voucher.date), cols);
    _writeTwoCol(out, 'Party:', voucher.partyName, cols);
    _writeTwoCol(out, 'Mode:', voucher.paymentMode, cols);
    if (voucher.referenceNo.isNotEmpty) {
      _writeTwoCol(out, 'Ref:', voucher.referenceNo, cols);
    }
    _writeLine(out, sep);
    out.addAll(_cmdBoldOn);
    _writeTwoCol(
      out,
      voucher.isPaymentIn ? 'RECEIVED' : 'PAID',
      _money(voucher.totalAmount),
      cols,
    );
    out.addAll(_cmdBoldOff);
    _writeLine(out, sep);
    out.addAll(_cmdAlignCenter);
    _writeLine(out, 'Thank you');
    _writeLine(out, '');
    _writeLine(out, '');
    out.addAll(_cmdCut);
    return Uint8List.fromList(out);
  }

  static Uint8List buildTestPage({
    required BusinessProfile profile,
    int paperWidthMm = 80,
  }) {
    final cols = paperWidthMm <= 60 ? 32 : 48;
    final sep = '-' * cols;
    final out = <int>[..._cmdInit];
    out.addAll(_cmdAlignCenter);
    out.addAll(_cmdBoldOn);
    out.addAll(_cmdSizeDoubleH);
    _writeLine(out, profile.brandName.trim().isNotEmpty ? profile.brandName : 'ORDERDESK');
    out.addAll(_cmdSizeNormal);
    _writeLine(out, 'THERMAL PRINTER TEST (${paperWidthMm}mm)');
    out.addAll(_cmdBoldOff);
    out.addAll(_cmdAlignLeft);
    _writeLine(out, sep);
    _writeTwoCol(out, 'Paper Columns:', '$cols chars', cols);
    _writeTwoCol(out, 'Printer:', profile.thermalPrinterName.isNotEmpty ? profile.thermalPrinterName : 'SPP Bluetooth', cols);
    _writeLine(out, 'Status: READY FOR RECEIPT PRINTING');
    _writeLine(out, sep);
    out.addAll(_cmdAlignCenter);
    _writeLine(out, 'Thank you!');
    _writeLine(out, '');
    _writeLine(out, '');
    out.addAll(_cmdCut);
    return Uint8List.fromList(out);
  }
}
