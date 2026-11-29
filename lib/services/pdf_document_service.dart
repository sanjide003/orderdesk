import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';

class _ResolvedOrderTaxLine {
  final OrderItem item;
  final String hsn;
  final double gstPercent;
  final bool gstInclusive;
  final double taxable;
  final double tax;
  final double lineTotal;

  const _ResolvedOrderTaxLine({
    required this.item,
    required this.hsn,
    required this.gstPercent,
    required this.gstInclusive,
    required this.taxable,
    required this.tax,
    required this.lineTotal,
  });
}

class _ResolvedOrderTotals {
  final List<_ResolvedOrderTaxLine> lines;
  final double taxableTotal;
  final double taxTotal;
  final bool isInterState;

  const _ResolvedOrderTotals({
    required this.lines,
    required this.taxableTotal,
    required this.taxTotal,
    required this.isInterState,
  });
}

class _HsnSummaryRow {
  final String hsn;
  final double gstPercent;
  double taxable = 0;
  double tax = 0;

  _HsnSummaryRow({required this.hsn, required this.gstPercent});
}

class _PickAggregate {
  final String productName;
  final String packLabel;
  int totalQty = 0;
  final List<String> orderRefs = [];

  _PickAggregate({required this.productName, required this.packLabel});
}

class _FontBundle {
  final pw.Font regular;
  final pw.Font bold;
  final bool supportsRupee;

  const _FontBundle({
    required this.regular,
    required this.bold,
    required this.supportsRupee,
  });
}

class PdfDocumentService {
  static double _round2(double v) => (v * 100).round() / 100.0;

  static Future<_FontBundle> _loadFonts() async {
    try {
      final reg = await PdfGoogleFonts.notoSansRegular();
      final bold = await PdfGoogleFonts.notoSansBold();
      return _FontBundle(regular: reg, bold: bold, supportsRupee: true);
    } catch (_) {
      return _FontBundle(
        regular: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        supportsRupee: false,
      );
    }
  }

  static String _money(double amount, bool supportsRupee) {
    final sym = supportsRupee ? '₹' : 'Rs.';
    if ((amount - amount.roundToDouble()).abs() < 0.005) {
      return '$sym${amount.round()}';
    }
    return '$sym${amount.toStringAsFixed(2)}';
  }

  static _ResolvedOrderTotals _resolveOrderTax(
    OrderModel order,
    List<ProductModel> products,
    BusinessProfile profile,
  ) {
    final discountFactor = order.subtotal > 0
        ? ((order.subtotal - order.discountAmount).clamp(0.0, order.subtotal) /
            order.subtotal)
        : 1.0;

    final lines = <_ResolvedOrderTaxLine>[];
    double taxableSum = 0;
    double taxSum = 0;

    for (final item in order.items) {
      ProductModel? prod;
      for (final p in products) {
        if (p.id == item.productId ||
            p.name.toLowerCase() == item.productName.toLowerCase()) {
          prod = p;
          break;
        }
      }
      final hsn =
          item.hsnCode.isNotEmpty ? item.hsnCode : (prod?.hsnCode ?? '');
      final gstPct =
          item.gstPercent > 0 ? item.gstPercent : (prod?.gstPercent ?? 0);
      final inclusive =
          item.gstPercent > 0 ? item.gstInclusive : (prod?.gstInclusive ?? true);

      double taxable;
      double tax;
      final lineAfterDisc = _round2(item.lineSubtotal * discountFactor);

      if (item.taxAmount > 0 || item.taxableAmount > 0) {
        taxable = item.taxableAmount;
        tax = item.taxAmount;
      } else if (gstPct > 0) {
        if (inclusive) {
          taxable = _round2(lineAfterDisc / (1 + gstPct / 100.0));
          tax = _round2(lineAfterDisc - taxable);
        } else {
          taxable = lineAfterDisc;
          tax = _round2(taxable * (gstPct / 100.0));
        }
      } else {
        taxable = lineAfterDisc;
        tax = 0;
      }

      taxableSum = _round2(taxableSum + taxable);
      taxSum = _round2(taxSum + tax);
      lines.add(
        _ResolvedOrderTaxLine(
          item: item,
          hsn: hsn.isEmpty ? '-' : hsn,
          gstPercent: gstPct,
          gstInclusive: inclusive,
          taxable: taxable,
          tax: tax,
          lineTotal: inclusive ? lineAfterDisc : _round2(taxable + tax),
        ),
      );
    }

    final bizState = profile.businessState.trim().toLowerCase();
    final supplyState = order.placeOfSupply.trim().toLowerCase();
    final isInterState = order.isInterState ||
        (bizState.isNotEmpty &&
            supplyState.isNotEmpty &&
            !supplyState.contains(bizState) &&
            !bizState.contains(supplyState));

    return _ResolvedOrderTotals(
      lines: lines,
      taxableTotal: order.taxableSubtotal > 0 ? order.taxableSubtotal : taxableSum,
      taxTotal: order.totalTax > 0 ? order.totalTax : taxSum,
      isInterState: isInterState,
    );
  }

  static String _amountInWords(double amount) {
    final rupees = amount.floor();
    final paise = ((amount - rupees) * 100).round();

    const ones = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    String twoDigits(int n) {
      if (n < 20) return ones[n];
      final t = tens[n ~/ 10];
      final o = ones[n % 10];
      return o.isEmpty ? t : '$t $o';
    }

    String convertInt(int n) {
      if (n == 0) return 'Zero';
      final parts = <String>[];
      if (n >= 10000000) {
        parts.add('${convertInt(n ~/ 10000000)} Crore');
        n %= 10000000;
      }
      if (n >= 100000) {
        parts.add('${twoDigits(n ~/ 100000)} Lakh');
        n %= 100000;
      }
      if (n >= 1000) {
        parts.add('${twoDigits(n ~/ 1000)} Thousand');
        n %= 1000;
      }
      if (n >= 100) {
        parts.add('${ones[n ~/ 100]} Hundred');
        n %= 100;
      }
      if (n > 0) {
        parts.add(twoDigits(n));
      }
      return parts.join(' ').trim();
    }

    final rupeeText = 'Rupees ${convertInt(rupees)}';
    if (paise > 0) {
      return '$rupeeText and ${twoDigits(paise)} Paise Only';
    }
    return '$rupeeText Only';
  }

  /// Builds A4 (210x297mm) GST Tax Invoice PDF for one or more orders (1 A4 page per invoice).
  static Future<Uint8List> buildGstTaxInvoicesPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
    required List<ProductModel> products,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final brandColor = PdfColor.fromInt(profile.primaryColorHex);
    final lightBg = PdfColor.fromInt(0xFFF4F7F6);
    final borderGrey = PdfColor.fromInt(0xFFD1D5DB);
    final mutedText = PdfColor.fromInt(0xFF4B5563);
    final df = DateFormat('dd MMM yyyy');

    for (final order in orders) {
      final taxData = _resolveOrderTax(order, products, profile);
      final sellerTitle = profile.legalName.trim().isNotEmpty
          ? profile.legalName.trim()
          : profile.brandName;

      // Group HSN summary
      final hsnMap = <String, _HsnSummaryRow>{};
      for (final line in taxData.lines) {
        final key = '${line.hsn}_${line.gstPercent}';
        final row = hsnMap.putIfAbsent(
          key,
          () => _HsnSummaryRow(hsn: line.hsn, gstPercent: line.gstPercent),
        );
        row.taxable = _round2(row.taxable + line.taxable);
        row.tax = _round2(row.tax + line.tax);
      }

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Header Banner
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: lightBg,
                  border: pw.Border.all(color: borderGrey),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      flex: 6,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            sellerTitle,
                            style: pw.TextStyle(
                              fontSize: 16,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                            ),
                          ),
                          if (profile.legalName.trim().isNotEmpty &&
                              profile.legalName.trim() != profile.brandName)
                            pw.Text(
                              profile.brandName,
                              style: pw.TextStyle(
                                fontSize: 9.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          if (profile.businessAddress.trim().isNotEmpty)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 3),
                              child: pw.Text(
                                profile.businessAddress.trim(),
                                style:
                                    pw.TextStyle(fontSize: 9, color: mutedText),
                              ),
                            ),
                          pw.SizedBox(height: 3),
                          pw.Text(
                            [
                              if (profile.phone.trim().isNotEmpty)
                                'Ph: ${profile.phone.trim()}',
                              if (profile.website.trim().isNotEmpty)
                                profile.website.trim(),
                            ].join('  |  '),
                            style: pw.TextStyle(fontSize: 8.5, color: mutedText),
                          ),
                          if (profile.gstin.trim().isNotEmpty ||
                              profile.businessState.trim().isNotEmpty)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 3),
                              child: pw.Text(
                                [
                                  if (profile.gstin.trim().isNotEmpty)
                                    'GSTIN: ${profile.gstin.trim().toUpperCase()}',
                                  if (profile.businessState.trim().isNotEmpty)
                                    'State: ${profile.businessState.trim()}${profile.businessStateCode.trim().isNotEmpty ? " (${profile.businessStateCode.trim()})" : ""}',
                                ].join('  |  '),
                                style: pw.TextStyle(
                                  fontSize: 9,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 12),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: pw.BoxDecoration(
                            color: brandColor,
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                          child: pw.Text(
                            'TAX INVOICE',
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          'Invoice No: ${order.displayInvoiceNumber}',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Date: ${df.format(order.createdAt)}',
                          style: pw.TextStyle(fontSize: 9, color: mutedText),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'Payment: ${order.paymentStatus.toUpperCase()}',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: order.isPaid
                                ? PdfColors.green800
                                : PdfColors.orange800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 10),

              // Bill To & Order Dispatch Details
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 6,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: borderGrey),
                        borderRadius: pw.BorderRadius.circular(5),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'BILL TO / SHIP TO',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            order.customerName.trim().isEmpty
                                ? 'Customer'
                                : order.customerName.trim(),
                            style: pw.TextStyle(
                              fontSize: 10.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          if (order.phone.trim().isNotEmpty)
                            pw.Text(
                              'Phone: ${order.phone.trim()}',
                              style: const pw.TextStyle(fontSize: 9),
                            ),
                          if (order.address.trim().isNotEmpty)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 2),
                              child: pw.Text(
                                order.address.trim(),
                                style:
                                    pw.TextStyle(fontSize: 9, color: mutedText),
                              ),
                            ),
                          if (order.customerGstin.trim().isNotEmpty)
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(top: 3),
                              child: pw.Text(
                                'Customer GSTIN: ${order.customerGstin.trim().toUpperCase()}',
                                style: pw.TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    flex: 4,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: borderGrey),
                        borderRadius: pw.BorderRadius.circular(5),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'ORDER & DISPATCH',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          _kvLine('Order Status:', order.status),
                          _kvLine(
                            'Supply Type:',
                            taxData.isInterState
                                ? 'Inter-State (IGST)'
                                : 'Intra-State (CGST+SGST)',
                          ),
                          if (order.placeOfSupply.trim().isNotEmpty)
                            _kvLine('Place of Supply:', order.placeOfSupply),
                          if (profile.courierName.trim().isNotEmpty)
                            _kvLine('Courier:', profile.courierName),
                          if (order.trackingId.trim().isNotEmpty)
                            _kvLine('Tracking ID:', order.trackingId),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),

              // Itemized Invoice Table
              pw.Table(
                border: pw.TableBorder.all(color: borderGrey, width: 0.6),
                columnWidths: const {
                  0: pw.FixedColumnWidth(24),
                  1: pw.FlexColumnWidth(3.4),
                  2: pw.FixedColumnWidth(48),
                  3: pw.FixedColumnWidth(30),
                  4: pw.FixedColumnWidth(54),
                  5: pw.FixedColumnWidth(62),
                  6: pw.FixedColumnWidth(44),
                  7: pw.FixedColumnWidth(54),
                  8: pw.FixedColumnWidth(62),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: brandColor),
                    children: [
                      _th('#'),
                      _th('Item & Pack', align: pw.TextAlign.left),
                      _th('HSN'),
                      _th('Qty'),
                      _th('Rate', align: pw.TextAlign.right),
                      _th('Taxable', align: pw.TextAlign.right),
                      _th('GST%', align: pw.TextAlign.right),
                      _th('Tax', align: pw.TextAlign.right),
                      _th('Total', align: pw.TextAlign.right),
                    ],
                  ),
                  ...taxData.lines.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final line = entry.value;
                    final item = line.item;
                    return pw.TableRow(
                      children: [
                        _td('$idx', align: pw.TextAlign.center),
                        _td('${item.productName} (${item.packLabel})'),
                        _td(line.hsn, align: pw.TextAlign.center),
                        _td('${item.quantity}', align: pw.TextAlign.center),
                        _td(_money(item.unitPrice, fonts.supportsRupee),
                            align: pw.TextAlign.right),
                        _td(_money(line.taxable, fonts.supportsRupee),
                            align: pw.TextAlign.right),
                        _td(
                          line.gstPercent > 0
                              ? '${line.gstPercent.toStringAsFixed(line.gstPercent == line.gstPercent.roundToDouble() ? 0 : 1)}%'
                              : '0%',
                          align: pw.TextAlign.right,
                        ),
                        _td(_money(line.tax, fonts.supportsRupee),
                            align: pw.TextAlign.right),
                        _td(_money(line.lineTotal, fonts.supportsRupee),
                            align: pw.TextAlign.right, bold: true),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 10),

              // GST Tax Breakup + Totals Side-by-Side
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // Tax Breakup Table
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'GST TAX SUMMARY',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: brandColor,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Table(
                          border:
                              pw.TableBorder.all(color: borderGrey, width: 0.5),
                          children: [
                            pw.TableRow(
                              decoration: pw.BoxDecoration(color: lightBg),
                              children: taxData.isInterState
                                  ? [
                                      _td('HSN', bold: true),
                                      _td('Taxable',
                                          bold: true, align: pw.TextAlign.right),
                                      _td('IGST',
                                          bold: true, align: pw.TextAlign.right),
                                      _td('Total Tax',
                                          bold: true, align: pw.TextAlign.right),
                                    ]
                                  : [
                                      _td('HSN', bold: true),
                                      _td('Taxable',
                                          bold: true, align: pw.TextAlign.right),
                                      _td('CGST',
                                          bold: true, align: pw.TextAlign.right),
                                      _td('SGST',
                                          bold: true, align: pw.TextAlign.right),
                                      _td('Tax',
                                          bold: true, align: pw.TextAlign.right),
                                    ],
                            ),
                            ...hsnMap.values.map((row) {
                              if (taxData.isInterState) {
                                return pw.TableRow(
                                  children: [
                                    _td(row.hsn),
                                    _td(_money(row.taxable, fonts.supportsRupee),
                                        align: pw.TextAlign.right),
                                    _td(_money(row.tax, fonts.supportsRupee),
                                        align: pw.TextAlign.right),
                                    _td(_money(row.tax, fonts.supportsRupee),
                                        align: pw.TextAlign.right, bold: true),
                                  ],
                                );
                              }
                              final half = _round2(row.tax / 2);
                              final otherHalf = _round2(row.tax - half);
                              return pw.TableRow(
                                children: [
                                  _td(row.hsn),
                                  _td(_money(row.taxable, fonts.supportsRupee),
                                      align: pw.TextAlign.right),
                                  _td(_money(half, fonts.supportsRupee),
                                      align: pw.TextAlign.right),
                                  _td(_money(otherHalf, fonts.supportsRupee),
                                      align: pw.TextAlign.right),
                                  _td(_money(row.tax, fonts.supportsRupee),
                                      align: pw.TextAlign.right, bold: true),
                                ],
                              );
                            }),
                          ],
                        ),
                        pw.SizedBox(height: 8),
                        pw.Text(
                          'Amount in Words:',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: mutedText,
                          ),
                        ),
                        pw.Text(
                          _amountInWords(order.totalAmount),
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  // Totals Box
                  pw.Expanded(
                    flex: 4,
                    child: pw.Container(
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        color: lightBg,
                        border: pw.Border.all(color: borderGrey),
                        borderRadius: pw.BorderRadius.circular(5),
                      ),
                      child: pw.Column(
                        children: [
                          _totalRow(
                            'Taxable Value',
                            _money(taxData.taxableTotal, fonts.supportsRupee),
                          ),
                          if (taxData.isInterState)
                            _totalRow(
                              'IGST',
                              _money(taxData.taxTotal, fonts.supportsRupee),
                            )
                          else ...[
                            _totalRow(
                              'CGST',
                              _money(_round2(taxData.taxTotal / 2),
                                  fonts.supportsRupee),
                            ),
                            _totalRow(
                              'SGST',
                              _money(
                                _round2(taxData.taxTotal -
                                    _round2(taxData.taxTotal / 2)),
                                fonts.supportsRupee,
                              ),
                            ),
                          ],
                          if (order.discountAmount > 0)
                            _totalRow(
                              'Discount',
                              '-${_money(order.discountAmount, fonts.supportsRupee)}',
                            ),
                          _totalRow(
                            'Delivery Charge',
                            order.deliveryCharge <= 0
                                ? 'FREE'
                                : _money(
                                    order.deliveryCharge, fonts.supportsRupee),
                          ),
                          pw.Divider(color: borderGrey),
                          _totalRow(
                            'Grand Total',
                            _money(order.totalAmount, fonts.supportsRupee),
                            bold: true,
                            fontSize: 11,
                          ),
                          pw.SizedBox(height: 4),
                          _totalRow(
                            'Paid Amount',
                            _money(
                                order.effectivePaidAmount, fonts.supportsRupee),
                          ),
                          if (order.balanceDue > 0)
                            _totalRow(
                              'Balance Due',
                              _money(order.balanceDue, fonts.supportsRupee),
                              bold: true,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              pw.Spacer(),
              // Footer / Bank & Signatory
              pw.Container(
                padding: const pw.EdgeInsets.only(top: 10),
                decoration: pw.BoxDecoration(
                  border: pw.Border(top: pw.BorderSide(color: borderGrey)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (profile.paymentBankLabel.trim().isNotEmpty)
                            pw.Text(
                              'Payment Mode / Bank: ${profile.paymentBankLabel}',
                              style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            profile.invoiceTerms.trim().isNotEmpty
                                ? profile.invoiceTerms.trim()
                                : 'Thank you for your business!',
                            style: pw.TextStyle(fontSize: 8, color: mutedText),
                          ),
                        ],
                      ),
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'For $sellerTitle',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 22),
                        pw.Text(
                          'Authorized Signatory',
                          style: pw.TextStyle(fontSize: 8, color: mutedText),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return pdf.save();
  }

  /// Builds A4 Packing Slips (either 1 Full A4 Slip per page OR 2 Compact Slips per A4 page).
  static Future<Uint8List> buildPackingSlipsPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
    bool twoPerPage = false,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final brandColor = PdfColor.fromInt(profile.primaryColorHex);
    final lightBg = PdfColor.fromInt(0xFFF4F7F6);
    final borderGrey = PdfColor.fromInt(0xFFD1D5DB);
    final mutedText = PdfColor.fromInt(0xFF4B5563);
    final df = DateFormat('dd MMM yyyy');

    pw.Widget buildSlipCard(OrderModel order, {required bool compact}) {
      final totalUnits =
          order.items.fold<int>(0, (sum, item) => sum + item.quantity);
      final sellerTitle = profile.legalName.trim().isNotEmpty
          ? profile.legalName.trim()
          : profile.brandName;

      return pw.Container(
        padding: pw.EdgeInsets.all(compact ? 10 : 14),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: borderGrey, width: 1),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Top Slip Bar
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'PACKING SLIP',
                      style: pw.TextStyle(
                        fontSize: compact ? 12 : 14,
                        fontWeight: pw.FontWeight.bold,
                        color: brandColor,
                      ),
                    ),
                    pw.Text(
                      'Order / Ref: ${order.displayInvoiceNumber}   •   ${df.format(order.createdAt)}',
                      style: pw.TextStyle(fontSize: 8.5, color: mutedText),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (profile.courierName.trim().isNotEmpty)
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: pw.BoxDecoration(
                          color: lightBg,
                          border: pw.Border.all(color: borderGrey),
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Text(
                          profile.courierName.trim(),
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                    if (order.trackingId.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(
                          'AWB / Track: ${order.trackingId}',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: compact ? 6 : 10),

            // FROM & SHIP TO
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 4,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      color: lightBg,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FROM (SENDER)',
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: mutedText,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          sellerTitle,
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        if (profile.businessAddress.trim().isNotEmpty)
                          pw.Text(
                            profile.businessAddress.trim(),
                            style: const pw.TextStyle(fontSize: 8),
                          ),
                        if (profile.phone.trim().isNotEmpty)
                          pw.Text(
                            'Ph: ${profile.phone.trim()}',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  flex: 6,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: brandColor, width: 0.9),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'SHIP TO (DELIVERY ADDRESS)',
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: brandColor,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          order.customerName.trim().isEmpty
                              ? 'Customer'
                              : order.customerName.trim(),
                          style: pw.TextStyle(
                            fontSize: compact ? 10.5 : 11.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        if (order.phone.trim().isNotEmpty)
                          pw.Text(
                            'Mobile: ${order.phone.trim()}',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        if (order.address.trim().isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              order.address.trim(),
                              style: pw.TextStyle(
                                fontSize: compact ? 8.5 : 9.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: compact ? 6 : 10),

            // Items to Pack Table
            pw.Table(
              border: pw.TableBorder.all(color: borderGrey, width: 0.6),
              columnWidths: const {
                0: pw.FixedColumnWidth(24),
                1: pw.FlexColumnWidth(4),
                2: pw.FixedColumnWidth(72),
                3: pw.FixedColumnWidth(36),
                4: pw.FixedColumnWidth(48),
              },
              children: [
                pw.TableRow(
                  decoration: pw.BoxDecoration(color: brandColor),
                  children: [
                    _th('#'),
                    _th('Item Name', align: pw.TextAlign.left),
                    _th('Pack'),
                    _th('Qty'),
                    _th('Packed'),
                  ],
                ),
                ...order.items.asMap().entries.map((entry) {
                  final i = entry.key + 1;
                  final item = entry.value;
                  return pw.TableRow(
                    children: [
                      _td('$i', align: pw.TextAlign.center),
                      _td(item.productName, bold: true),
                      _td(item.packLabel, align: pw.TextAlign.center),
                      _td('${item.quantity}',
                          align: pw.TextAlign.center, bold: true),
                      _td('[   ]', align: pw.TextAlign.center),
                    ],
                  );
                }),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Total Packs / Units: $totalUnits   •   Payment: ${order.paymentStatus}',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                if (order.notes.trim().isNotEmpty)
                  pw.Expanded(
                    child: pw.Text(
                      'Note: ${order.notes.trim()}',
                      textAlign: pw.TextAlign.right,
                      maxLines: 1,
                      style: pw.TextStyle(fontSize: 8, color: mutedText),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    if (!twoPerPage) {
      for (final order in orders) {
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(24),
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                buildSlipCard(order, compact: false),
                pw.Spacer(),
                pw.Text(
                  'Generated by ${profile.brandName}',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 8, color: mutedText),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      for (int i = 0; i < orders.length; i += 2) {
        final topOrder = orders[i];
        final bottomOrder = (i + 1 < orders.length) ? orders[i + 1] : null;
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Expanded(
                  child: pw.Align(
                    alignment: pw.Alignment.topCenter,
                    child: buildSlipCard(topOrder, compact: true),
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 8),
                  child: pw.Row(
                    children: [
                      pw.Text(
                        '--- CUT HERE ---',
                        style: pw.TextStyle(fontSize: 7.5, color: mutedText),
                      ),
                      pw.SizedBox(width: 6),
                      pw.Expanded(
                        child: pw.Divider(
                          color: borderGrey,
                          borderStyle: pw.BorderStyle.dashed,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Expanded(
                  child: bottomOrder != null
                      ? pw.Align(
                          alignment: pw.Alignment.topCenter,
                          child: buildSlipCard(bottomOrder, compact: true),
                        )
                      : pw.SizedBox(),
                ),
              ],
            ),
          ),
        );
      }
    }

    return pdf.save();
  }

  /// Builds A4 Consolidated Multi-Order Pick List PDF (Aggregated Stock Summary + Order Checklist).
  static Future<Uint8List> buildPickListPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final brandColor = PdfColor.fromInt(profile.primaryColorHex);
    final lightBg = PdfColor.fromInt(0xFFF4F7F6);
    final borderGrey = PdfColor.fromInt(0xFFD1D5DB);
    final mutedText = PdfColor.fromInt(0xFF4B5563);
    final df = DateFormat('dd MMM yyyy, hh:mm a');

    final aggMap = <String, _PickAggregate>{};
    int grandUnits = 0;

    for (final order in orders) {
      for (final item in order.items) {
        grandUnits += item.quantity;
        final key = '${item.productName.toLowerCase()}__${item.packLabel.toLowerCase()}';
        final agg = aggMap.putIfAbsent(
          key,
          () => _PickAggregate(
            productName: item.productName,
            packLabel: item.packLabel,
          ),
        );
        agg.totalQty += item.quantity;
        agg.orderRefs.add('${order.displayInvoiceNumber} (x${item.quantity})');
      }
    }
    final aggregates = aggMap.values.toList()
      ..sort((a, b) {
        final cmp = a.productName.compareTo(b.productName);
        return cmp != 0 ? cmp : a.packLabel.compareTo(b.packLabel);
      });

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'WAREHOUSE PICK LIST',
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: brandColor,
                    ),
                  ),
                  pw.Text(
                    '${profile.brandName}   •   Generated: ${df.format(DateTime.now())}',
                    style: pw.TextStyle(fontSize: 8.5, color: mutedText),
                  ),
                ],
              ),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: pw.BoxDecoration(
                  color: lightBg,
                  border: pw.Border.all(color: borderGrey),
                  borderRadius: pw.BorderRadius.circular(5),
                ),
                child: pw.Text(
                  '${orders.length} Orders  |  $grandUnits Total Packs',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.Text(
            '1. CONSOLIDATED STOCK TO PICK',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: brandColor,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: borderGrey, width: 0.6),
            columnWidths: const {
              0: pw.FixedColumnWidth(24),
              1: pw.FlexColumnWidth(2.6),
              2: pw.FixedColumnWidth(72),
              3: pw.FixedColumnWidth(44),
              4: pw.FlexColumnWidth(2.4),
              5: pw.FixedColumnWidth(48),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: brandColor),
                children: [
                  _th('#'),
                  _th('Product Name', align: pw.TextAlign.left),
                  _th('Pack Size'),
                  _th('Qty'),
                  _th('Order Breakdown', align: pw.TextAlign.left),
                  _th('Picked'),
                ],
              ),
              ...aggregates.asMap().entries.map((entry) {
                final i = entry.key + 1;
                final agg = entry.value;
                return pw.TableRow(
                  children: [
                    _td('$i', align: pw.TextAlign.center),
                    _td(agg.productName, bold: true),
                    _td(agg.packLabel, align: pw.TextAlign.center),
                    _td('${agg.totalQty}',
                        align: pw.TextAlign.center, bold: true),
                    _td(agg.orderRefs.join(', ')),
                    _td('[   ]', align: pw.TextAlign.center),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            '2. ORDER-BY-ORDER DISPATCH CHECKLIST',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: brandColor,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: borderGrey, width: 0.6),
            columnWidths: const {
              0: pw.FixedColumnWidth(24),
              1: pw.FixedColumnWidth(72),
              2: pw.FlexColumnWidth(2.2),
              3: pw.FlexColumnWidth(2.8),
              4: pw.FixedColumnWidth(62),
              5: pw.FixedColumnWidth(48),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: lightBg),
                children: [
                  _td('#', bold: true, align: pw.TextAlign.center),
                  _td('Inv / Ref', bold: true),
                  _td('Customer', bold: true),
                  _td('Items', bold: true),
                  _td('Payment', bold: true, align: pw.TextAlign.center),
                  _td('Packed', bold: true, align: pw.TextAlign.center),
                ],
              ),
              ...orders.asMap().entries.map((entry) {
                final i = entry.key + 1;
                final o = entry.value;
                return pw.TableRow(
                  children: [
                    _td('$i', align: pw.TextAlign.center),
                    _td(o.displayInvoiceNumber, bold: true),
                    _td('${o.customerName}\n${o.phone}'),
                    _td(o.itemsSummary.isEmpty ? '-' : o.itemsSummary),
                    _td(o.paymentStatus, align: pw.TextAlign.center),
                    _td('[   ]', align: pw.TextAlign.center),
                  ],
                );
              }),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<void> printOrPreviewA4(Uint8List bytes, String filename) async {
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: filename,
      format: PdfPageFormat.a4,
    );
  }

  static Future<void> downloadOrSharePdf(
      Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static pw.Widget _th(String text,
      {pw.TextAlign align = pw.TextAlign.center}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          color: PdfColors.white,
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  static pw.Widget _td(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 8.2,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _kvLine(String k, String v) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('$k ',
              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          pw.Expanded(
            child: pw.Text(v, style: const pw.TextStyle(fontSize: 8.5)),
          ),
        ],
      ),
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value, {
    bool bold = false,
    double fontSize = 9,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
