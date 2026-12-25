import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/expansion_models.dart';
import '../models/staff_models.dart';
import '../models/voucher_models.dart';
import 'accounting_service.dart';
import 'pincode_service.dart';

class BarcodeLabelRequest {
  final String productName;
  final String packLabel;
  final String skuCode;
  final double price;
  final String hsnCode;
  final String subtitle;
  final int copies;

  const BarcodeLabelRequest({
    required this.productName,
    required this.packLabel,
    required this.skuCode,
    required this.price,
    this.hsnCode = '',
    this.subtitle = '',
    this.copies = 1,
  });
}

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
  final List<pw.Font> fallback;
  final bool supportsRupee;
  final bool canRasterizeMalayalam;

  const _FontBundle({
    required this.regular,
    required this.bold,
    required this.fallback,
    required this.supportsRupee,
    required this.canRasterizeMalayalam,
  });
}

class _RenderedTextImg {
  final pw.MemoryImage image;
  final double width;
  final double height;

  const _RenderedTextImg({
    required this.image,
    required this.width,
    required this.height,
  });
}

class PdfDocumentService {
  static const _black = PdfColors.black;
  static const _white = PdfColors.white;
  static const _ribbonFill = PdfColor.fromInt(0xFFF4F4F5);
  static const _subtleRule = PdfColor.fromInt(0xFFD4D4D8);
  static const _mutedInk = PdfColor.fromInt(0xFF52525B);
  static final RegExp _malayalamRegex = RegExp(r'[\u0D00-\u0D7F]');

  static const String _notoMalRegUrl =
      'https://fonts.gstatic.com/s/notosansmalayalam/v26/sJoi3K5XjsSdcnzn071rL37lpAOsUThnDZIfPdbeSNzVakglNM-Qw8EaeB8Nss-_RuD9BFzEr6HxEA.ttf';
  static const String _notoMalBoldUrl =
      'https://fonts.gstatic.com/s/notosansmalayalam/v26/sJoi3K5XjsSdcnzn071rL37lpAOsUThnDZIfPdbeSNzVakglNM-Qw8EaeB8Nss-_oef9BFzEr6HxEA.ttf';

  static bool _flutterMalFontLoaded = false;

  static double _round2(double v) => (v * 100).round() / 100.0;

  static bool containsMalayalam(String text) => _malayalamRegex.hasMatch(text);

  static bool _isUiBindingReady() {
    try {
      WidgetsBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _ensureFlutterMalayalamFont() async {
    if (_flutterMalFontLoaded || !_isUiBindingReady()) return;
    try {
      final cache = PdfBaseCache.defaultCache;
      final regBytes = await cache.resolve(
        name: 'NotoSansMalayalam-Regular',
        uri: Uri.parse(_notoMalRegUrl),
      );
      final boldBytes = await cache.resolve(
        name: 'NotoSansMalayalam-Bold',
        uri: Uri.parse(_notoMalBoldUrl),
      );
      final loader = FontLoader('NotoSansMalayalamPdf')
        ..addFont(Future.value(
            regBytes.buffer.asByteData(regBytes.offsetInBytes, regBytes.lengthInBytes)))
        ..addFont(Future.value(
            boldBytes.buffer.asByteData(boldBytes.offsetInBytes, boldBytes.lengthInBytes)));
      await loader.load();
      _flutterMalFontLoaded = true;
    } catch (_) {
      // System/CanvasKit fallback font will be used if available
    }
  }

  static Future<_FontBundle> _loadFonts() async {
    final canRasterize = _isUiBindingReady();
    try {
      final reg = await PdfGoogleFonts.notoSansRegular();
      final bold = await PdfGoogleFonts.notoSansBold();
      final fallback = <pw.Font>[];
      try {
        final malReg = await PdfGoogleFonts.notoSansMalayalamRegular();
        final malBold = await PdfGoogleFonts.notoSansMalayalamBold();
        fallback.addAll([malReg, malBold]);
      } catch (_) {}
      if (canRasterize) {
        await _ensureFlutterMalayalamFont();
      }
      return _FontBundle(
        regular: reg,
        bold: bold,
        fallback: fallback,
        supportsRupee: true,
        canRasterizeMalayalam: canRasterize,
      );
    } catch (_) {
      return _FontBundle(
        regular: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        fallback: const [],
        supportsRupee: false,
        canRasterizeMalayalam: canRasterize,
      );
    }
  }

  static String _cacheKey(
    String text,
    double fontSize,
    bool bold,
    double maxWidth,
    pw.TextAlign align,
  ) =>
      '$fontSize|${bold ? 1 : 0}|${maxWidth.round()}|${align.index}|$text';

  static Future<_RenderedTextImg?> _rasterizeMalayalamText({
    required String text,
    required double fontSize,
    required bool bold,
    required double maxWidth,
    required pw.TextAlign align,
  }) async {
    if (text.trim().isEmpty || !_isUiBindingReady()) return null;
    ui.Picture? picture;
    ui.Image? image;
    try {
      const double scale = 3.5;
      final uiAlign = switch (align) {
        pw.TextAlign.center => ui.TextAlign.center,
        pw.TextAlign.right => ui.TextAlign.right,
        _ => ui.TextAlign.left,
      };
      final pb = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          textAlign: uiAlign,
          fontSize: fontSize * scale,
          fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
          fontFamily: _flutterMalFontLoaded ? 'NotoSansMalayalamPdf' : null,
          height: 1.25,
        ),
      )
        ..pushStyle(
          ui.TextStyle(
            color: const ui.Color(0xFF000000),
            fontSize: fontSize * scale,
            fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
            fontFamily: _flutterMalFontLoaded ? 'NotoSansMalayalamPdf' : null,
            fontFamilyFallback: const [
              'NotoSansMalayalamPdf',
              'Noto Sans Malayalam',
              'Roboto',
              'sans-serif',
            ],
          ),
        )
        ..addText(text);

      final paragraph = pb.build();
      final constraintPx = maxWidth * scale;
      paragraph.layout(ui.ParagraphConstraints(width: constraintPx));

      final usedPx = paragraph.maxIntrinsicWidth.clamp(1.0, constraintPx);
      final wPx = (align == pw.TextAlign.left ? usedPx : constraintPx)
          .ceil()
          .clamp(1, 2400);
      final hPx = paragraph.height.ceil().clamp(1, 2400);

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (align == pw.TextAlign.left) {
        // When measuring intrinsic width for left-aligned single/short text, re-layout if needed
        if (paragraph.maxIntrinsicWidth < constraintPx) {
          paragraph.layout(ui.ParagraphConstraints(width: wPx.toDouble()));
        }
      }
      canvas.drawParagraph(paragraph, ui.Offset.zero);
      picture = recorder.endRecording();
      image = await picture.toImage(wPx, hPx);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      return _RenderedTextImg(
        image: pw.MemoryImage(byteData.buffer.asUint8List()),
        width: wPx / scale,
        height: hPx / scale,
      );
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      picture?.dispose();
    }
  }

  static Future<void> _warmCache(
    Map<String, _RenderedTextImg> cache,
    _FontBundle fonts,
    Iterable<({String text, double fontSize, bool bold, double maxWidth, pw.TextAlign align})>
        requests,
  ) async {
    if (!fonts.canRasterizeMalayalam) return;
    for (final r in requests) {
      if (!containsMalayalam(r.text)) continue;
      final key = _cacheKey(r.text, r.fontSize, r.bold, r.maxWidth, r.align);
      if (cache.containsKey(key)) continue;
      final rendered = await _rasterizeMalayalamText(
        text: r.text,
        fontSize: r.fontSize,
        bold: r.bold,
        maxWidth: r.maxWidth,
        align: r.align,
      );
      if (rendered != null) {
        cache[key] = rendered;
      }
    }
  }

  static pw.Widget _pdfText(
    String text, {
    required _FontBundle fonts,
    required Map<String, _RenderedTextImg> malCache,
    double fontSize = 9,
    bool bold = false,
    double maxWidth = 220,
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    if (containsMalayalam(text)) {
      final key = _cacheKey(text, fontSize, bold, maxWidth, align);
      final img = malCache[key];
      if (img != null) {
        final pwAlign = switch (align) {
          pw.TextAlign.center => pw.Alignment.center,
          pw.TextAlign.right => pw.Alignment.centerRight,
          _ => pw.Alignment.centerLeft,
        };
        return pw.Align(
          alignment: pwAlign,
          child: pw.Image(
            img.image,
            width: img.width,
            height: img.height,
            fit: pw.BoxFit.scaleDown,
          ),
        );
      }
    }
    return pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        color: _black,
        fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        fontFallback: fonts.fallback,
      ),
    );
  }

  static String _money(double amount, bool supportsRupee) {
    final sym = supportsRupee ? '₹' : 'Rs.';
    if ((amount - amount.roundToDouble()).abs() < 0.005) {
      return '$sym${amount.round()}';
    }
    return '$sym${amount.toStringAsFixed(2)}';
  }

  static pw.Widget? _pdfLogoBox(
    BusinessProfile profile, {
    double size = 38,
    double rightMargin = 10,
  }) {
    final bytes = profile.brandLogoBytes;
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final img = pw.MemoryImage(bytes);
      return pw.Container(
        width: size,
        height: size,
        margin: pw.EdgeInsets.only(right: rightMargin),
        child: pw.Image(img, fit: pw.BoxFit.contain),
      );
    } catch (_) {
      return null;
    }
  }

  static pw.Widget? _pdfQrBox(
    BusinessProfile profile, {
    double? amount,
    String? note,
    String? trRef,
    double size = 64,
    bool compact = false,
  }) {
    if (!profile.showPaymentQrOnBills || !profile.hasAnyPaymentQr) {
      return null;
    }
    final resolved = profile.resolvePaymentQr(
      amount: amount,
      note: note,
      trRef: trRef,
    );
    if (!resolved.hasRenderableQr) return null;

    pw.Widget qrGraphic;
    if (resolved.isCustomImage && resolved.customImageBytes != null) {
      try {
        qrGraphic = pw.Image(
          pw.MemoryImage(resolved.customImageBytes!),
          width: size,
          height: size,
          fit: pw.BoxFit.contain,
        );
      } catch (_) {
        if (resolved.upiUri.isEmpty) return null;
        qrGraphic = pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: resolved.upiUri,
          width: size,
          height: size,
          color: _black,
          drawText: false,
        );
      }
    } else {
      qrGraphic = pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: resolved.upiUri,
        width: size,
        height: size,
        color: _black,
        drawText: false,
      );
    }

    return pw.Container(
      padding: pw.EdgeInsets.all(compact ? 4 : 6),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _black, width: 0.6),
      ),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(
            'SCAN & PAY (UPI)',
            style: pw.TextStyle(
              fontSize: compact ? 6.2 : 7.0,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
          pw.SizedBox(height: 3),
          qrGraphic,
          if (resolved.upiId.isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              resolved.upiId,
              style: pw.TextStyle(
                fontSize: compact ? 5.8 : 6.5,
                color: _black,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  static String _formatSellerAddress(BusinessProfile profile) {
    final parts = <String>[
      if (profile.businessAddress.trim().isNotEmpty)
        profile.businessAddress.trim(),
      if (profile.businessState.trim().isNotEmpty ||
          profile.businessPincode.trim().isNotEmpty)
        [
          if (profile.businessState.trim().isNotEmpty)
            profile.businessState.trim(),
          if (profile.businessPincode.trim().isNotEmpty)
            'PIN: ${profile.businessPincode.trim()}',
        ].join(' - '),
    ];
    return parts.join('\n');
  }

  static String _formatOrderAddress(OrderModel order) {
    final locationParts = <String>[
      if (order.district.trim().isNotEmpty) order.district.trim(),
      if (order.placeOfSupply.trim().isNotEmpty) order.placeOfSupply.trim(),
    ];
    final locLine = locationParts.join(', ');
    final pinPart =
        order.pincode.trim().isNotEmpty ? 'PIN: ${order.pincode.trim()}' : '';
    final tail = [
      if (locLine.isNotEmpty) locLine,
      if (pinPart.isNotEmpty) pinPart,
    ].join(' - ');

    final parts = <String>[
      if (order.address.trim().isNotEmpty) order.address.trim(),
      if (tail.isNotEmpty &&
          !order.address.toLowerCase().contains(order.pincode.trim().toLowerCase()))
        tail,
    ];
    return parts.join('\n');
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

    final verifiedInterState = PincodeService.verifyInterStateSupply(
      businessState: profile.businessState,
      businessStateCode: profile.businessStateCode,
      businessPincode: profile.businessPincode,
      customerState: order.placeOfSupply,
      customerPincode: order.pincode,
    );
    final isInterState = verifiedInterState ?? order.isInterState;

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

  static Future<void> _warmCommercialProfileCache(
    Map<String, _RenderedTextImg> malCache,
    _FontBundle fonts,
    BusinessProfile profile,
    String sellerTitle,
    String sellerAddr,
  ) async {
    await _warmCache(malCache, fonts, [
      (text: sellerTitle, fontSize: 18, bold: true, maxWidth: 420, align: pw.TextAlign.left),
      (text: sellerTitle, fontSize: 8.5, bold: false, maxWidth: 220, align: pw.TextAlign.right),
      (text: profile.brandName, fontSize: 9, bold: true, maxWidth: 420, align: pw.TextAlign.left),
      (text: sellerAddr.replaceAll('\n', ', '), fontSize: 8.6, bold: false, maxWidth: 420, align: pw.TextAlign.left),
      (text: profile.courierName.trim(), fontSize: 8.5, bold: false, maxWidth: 160, align: pw.TextAlign.left),
      (text: profile.paymentBankLabel.trim(), fontSize: 8.2, bold: false, maxWidth: 255, align: pw.TextAlign.left),
      (text: profile.bankAccountName.trim(), fontSize: 8.2, bold: false, maxWidth: 185, align: pw.TextAlign.left),
      (text: profile.bankNameBranch.trim(), fontSize: 8.2, bold: false, maxWidth: 185, align: pw.TextAlign.left),
      for (final term in profile.formattedTermsLines)
        (text: term, fontSize: 8.0, bold: false, maxWidth: 255, align: pw.TextAlign.left),
    ]);
  }

  static pw.Widget _commercialKvRich(String label, String value, {double fontSize = 8.6}) {
    return pw.RichText(
      text: pw.TextSpan(
        style: pw.TextStyle(color: _black, fontSize: fontSize),
        children: [
          pw.TextSpan(
            text: '$label ',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.TextSpan(text: value),
        ],
      ),
    );
  }

  static pw.Widget _buildCommercialHeader({
    required BusinessProfile profile,
    required _FontBundle fonts,
    required Map<String, _RenderedTextImg> malCache,
    required String docTitle,
    String badgeText = 'ORIGINAL',
  }) {
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final sellerAddrLine = _formatSellerAddress(profile).replaceAll('\n', ', ');
    final logoBox = _pdfLogoBox(profile, size: 62, rightMargin: 14);
    final headerMaxW = logoBox != null ? 440.0 : 520.0;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              docTitle,
              style: pw.TextStyle(
                color: _black,
                fontSize: 9.8,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
            pw.SizedBox(width: 6),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _subtleRule, width: 0.8),
              ),
              child: pw.Text(
                badgeText,
                style: pw.TextStyle(
                  color: _mutedInk,
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (logoBox != null) logoBox,
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _pdfText(
                    sellerTitle,
                    fonts: fonts,
                    malCache: malCache,
                    fontSize: 18,
                    bold: true,
                    maxWidth: headerMaxW,
                  ),
                  if (profile.legalName.trim().isNotEmpty &&
                      profile.brandName.trim().isNotEmpty &&
                      profile.legalName.trim() != profile.brandName.trim())
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1.5),
                      child: _pdfText(
                        profile.brandName.trim(),
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 9,
                        bold: true,
                        maxWidth: headerMaxW,
                      ),
                    ),
                  if (sellerAddrLine.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 3),
                      child: _pdfText(
                        sellerAddrLine,
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.6,
                        maxWidth: headerMaxW,
                      ),
                    ),
                  if (profile.phone.trim().isNotEmpty ||
                      profile.panNumber.trim().isNotEmpty ||
                      profile.gstin.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 3),
                      child: pw.Wrap(
                        spacing: 14,
                        runSpacing: 2,
                        children: [
                          if (profile.phone.trim().isNotEmpty)
                            _commercialKvRich('Mobile:', profile.phone.trim()),
                          if (profile.panNumber.trim().isNotEmpty)
                            _commercialKvRich(
                                'PAN Number:', profile.panNumber.trim().toUpperCase()),
                          if (profile.gstin.trim().isNotEmpty)
                            _commercialKvRich(
                                'GSTIN:', profile.gstin.trim().toUpperCase()),
                        ],
                      ),
                    ),
                  if (profile.businessEmail.trim().isNotEmpty ||
                      profile.businessState.trim().isNotEmpty ||
                      profile.website.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 2),
                      child: pw.Wrap(
                        spacing: 14,
                        runSpacing: 2,
                        children: [
                          if (profile.businessEmail.trim().isNotEmpty)
                            _commercialKvRich('Email:', profile.businessEmail.trim()),
                          if (profile.businessState.trim().isNotEmpty)
                            _commercialKvRich(
                              'State:',
                              '${profile.businessState.trim()}${profile.businessStateCode.trim().isNotEmpty ? " (${profile.businessStateCode.trim()})" : ""}',
                            ),
                          if (profile.website.trim().isNotEmpty)
                            pw.Text(
                              profile.website.trim(),
                              style: const pw.TextStyle(fontSize: 8.4, color: _black),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Container(height: 2.8, color: _black),
      ],
    );
  }

  static pw.Widget _buildCommercialMetaRibbon({
    required String leftLabel,
    required String leftValue,
    required String centerLabel,
    required String centerValue,
    required String rightLabel,
    required String rightValue,
  }) {
    return pw.Container(
      color: _ribbonFill,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: _commercialKvRich(leftLabel, leftValue, fontSize: 8.6),
            ),
          ),
          pw.Expanded(
            child: pw.Align(
              alignment: pw.Alignment.center,
              child: _commercialKvRich(centerLabel, centerValue, fontSize: 8.6),
            ),
          ),
          pw.Expanded(
            child: pw.Align(
              alignment: pw.Alignment.centerRight,
              child: _commercialKvRich(rightLabel, rightValue, fontSize: 8.6),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _commercialTh(
    String text, {
    pw.TextAlign align = pw.TextAlign.center,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          color: _black,
          fontSize: 7.8,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  static pw.Widget _commercialTd(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5.5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          color: _black,
          fontSize: 8.2,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _buildCommercialBankBlock({
    required BusinessProfile profile,
    required _FontBundle fonts,
    required Map<String, _RenderedTextImg> malCache,
  }) {
    if (!profile.hasStructuredBankDetails &&
        profile.paymentBankLabel.trim().isEmpty) {
      return pw.SizedBox.shrink();
    }

    pw.Widget bankRow(String label, String val, {bool isMalText = false}) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2.5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 68,
              child: pw.Text(
                label,
                style: const pw.TextStyle(fontSize: 8.2, color: _black),
              ),
            ),
            pw.Expanded(
              child: isMalText
                  ? _pdfText(
                      val,
                      fonts: fonts,
                      malCache: malCache,
                      fontSize: 8.2,
                      maxWidth: 185,
                    )
                  : pw.Text(
                      val,
                      style: const pw.TextStyle(fontSize: 8.2, color: _black),
                    ),
            ),
          ],
        ),
      );
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'BANK DETAILS',
            style: pw.TextStyle(
              fontSize: 8.6,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
          pw.SizedBox(height: 4),
          if (profile.hasStructuredBankDetails) ...[
            if (profile.bankAccountName.trim().isNotEmpty)
              bankRow('Name:', profile.bankAccountName.trim(), isMalText: true),
            if (profile.bankIfscCode.trim().isNotEmpty)
              bankRow('IFSC Code:', profile.bankIfscCode.trim().toUpperCase()),
            if (profile.bankAccountNumber.trim().isNotEmpty)
              bankRow('Account No:', profile.bankAccountNumber.trim()),
            if (profile.bankNameBranch.trim().isNotEmpty)
              bankRow('Bank:', profile.bankNameBranch.trim(), isMalText: true),
          ] else
            _pdfText(
              profile.paymentBankLabel.trim(),
              fonts: fonts,
              malCache: malCache,
              fontSize: 8.2,
              maxWidth: 255,
            ),
        ],
      ),
    );
  }

  static pw.Widget _buildCommercialQrBlock({
    required BusinessProfile profile,
    double? amount,
    String? note,
    String? trRef,
  }) {
    if (!profile.showPaymentQrOnBills || !profile.hasAnyPaymentQr) {
      return pw.SizedBox.shrink();
    }
    final resolved = profile.resolvePaymentQr(
      amount: amount,
      note: note,
      trRef: trRef,
    );
    if (!resolved.hasRenderableQr) return pw.SizedBox.shrink();

    const qrSize = 68.0;
    pw.Widget qrGraphic;
    if (resolved.isCustomImage && resolved.customImageBytes != null) {
      try {
        qrGraphic = pw.Image(
          pw.MemoryImage(resolved.customImageBytes!),
          width: qrSize,
          height: qrSize,
          fit: pw.BoxFit.contain,
        );
      } catch (_) {
        if (resolved.upiUri.isEmpty) return pw.SizedBox.shrink();
        qrGraphic = pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: resolved.upiUri,
          width: qrSize,
          height: qrSize,
          color: _black,
          drawText: false,
        );
      }
    } else {
      qrGraphic = pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: resolved.upiUri,
        width: qrSize,
        height: qrSize,
        color: _black,
        drawText: false,
      );
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'PAYMENT QR CODE',
                  style: pw.TextStyle(
                    fontSize: 8.6,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
                pw.SizedBox(height: 4),
                if (resolved.upiId.isNotEmpty) ...[
                  pw.Text(
                    'UPI ID:',
                    style: const pw.TextStyle(fontSize: 8.0, color: _black),
                  ),
                  pw.SizedBox(height: 1),
                  pw.Text(
                    resolved.upiId,
                    style: const pw.TextStyle(fontSize: 8.2, color: _black),
                  ),
                  pw.SizedBox(height: 5),
                ],
                pw.Text(
                  'PhonePe · GPay · Paytm · UPI',
                  style: pw.TextStyle(
                    fontSize: 7.0,
                    fontWeight: pw.FontWeight.bold,
                    color: _mutedInk,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          qrGraphic,
        ],
      ),
    );
  }

  static pw.Widget _buildCommercialTermsBlock({
    required BusinessProfile profile,
    required _FontBundle fonts,
    required Map<String, _RenderedTextImg> malCache,
    String? extraNote,
  }) {
    final terms = profile.formattedTermsLines;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'TERMS AND CONDITIONS',
          style: pw.TextStyle(
            fontSize: 8.6,
            fontWeight: pw.FontWeight.bold,
            color: _black,
          ),
        ),
        pw.SizedBox(height: 4),
        ...terms.map(
          (line) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2),
            child: _pdfText(
              line,
              fonts: fonts,
              malCache: malCache,
              fontSize: 8.0,
              maxWidth: 255,
            ),
          ),
        ),
        if (extraNote != null && extraNote.trim().isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(
              'Note: ${extraNote.trim()}',
              style: const pw.TextStyle(fontSize: 7.8, color: _mutedInk),
            ),
          ),
      ],
    );
  }

  static pw.Widget _buildCommercialSignatureBlock({
    required BusinessProfile profile,
    required _FontBundle fonts,
    required Map<String, _RenderedTextImg> malCache,
    required String sellerTitle,
    String prefixText = 'AUTHORISED SIGNATORY FOR',
  }) {
    final sigBytes = profile.signatureBytes;
    pw.Widget? sigImgWidget;
    if (sigBytes != null && sigBytes.isNotEmpty) {
      try {
        sigImgWidget = pw.Container(
          height: 38,
          constraints: const pw.BoxConstraints(maxWidth: 118),
          margin: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Image(pw.MemoryImage(sigBytes), fit: pw.BoxFit.contain),
        );
      } catch (_) {
        sigImgWidget = null;
      }
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        if (sigImgWidget != null)
          sigImgWidget
        else
          pw.SizedBox(height: 28),
        pw.Text(
          prefixText,
          style: pw.TextStyle(
            fontSize: 8.0,
            fontWeight: pw.FontWeight.bold,
            color: _black,
          ),
          textAlign: pw.TextAlign.right,
        ),
        pw.SizedBox(height: 1.5),
        _pdfText(
          sellerTitle,
          fonts: fonts,
          malCache: malCache,
          fontSize: 8.5,
          maxWidth: 220,
          align: pw.TextAlign.right,
        ),
      ],
    );
  }

  /// Builds monochrome A4 (210x297mm) Tax Invoice / Bill of Supply PDF matching the
  /// crisp commercial invoice layout with full GST column breakup, PAN, Email, Due Date,
  /// structured Bank Details, Payment QR Code, Terms, and Authorised Signature image.
  static Future<Uint8List> buildGstTaxInvoicesPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
    required List<ProductModel> products,
  }) async {
    final fonts = await _loadFonts();
    final malCache = <String, _RenderedTextImg>{};

    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final sellerAddr = _formatSellerAddress(profile);

    await _warmCommercialProfileCache(
        malCache, fonts, profile, sellerTitle, sellerAddr);

    final warmReqs = <({
      String text,
      double fontSize,
      bool bold,
      double maxWidth,
      pw.TextAlign align,
    })>[];

    for (final order in orders) {
      final custName = order.customerName.trim().isEmpty
          ? 'Customer'
          : order.customerName.trim();
      final custAddr = _formatOrderAddress(order);
      warmReqs.addAll([
        (text: custName, fontSize: 10, bold: true, maxWidth: 270, align: pw.TextAlign.left),
        (text: custAddr, fontSize: 8.6, bold: false, maxWidth: 270, align: pw.TextAlign.left),
      ]);
      for (final item in order.items) {
        warmReqs.add((
          text: '${item.productName} (${item.packLabel})',
          fontSize: 8.2,
          bold: false,
          maxWidth: 165,
          align: pw.TextAlign.left,
        ));
      }
    }
    await _warmCache(malCache, fonts, warmReqs);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );
    final df = DateFormat('dd/MM/yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    for (final order in orders) {
      final taxData = _resolveOrderTax(order, products, profile);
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

      final custAddr = _formatOrderAddress(order);
      final placeText = [
        if (order.placeOfSupply.trim().isNotEmpty) order.placeOfSupply.trim(),
        if (order.pincode.trim().isNotEmpty) order.pincode.trim(),
      ].join(' - ');
      final resolvedDueDate = order.resolveDueDate(profile.defaultDueDays);
      final totalQty = order.items.fold<int>(0, (sum, i) => sum + i.quantity);
      final docTitle =
          (profile.gstRegime == 'composition' && taxData.taxTotal <= 0.005)
              ? 'BILL OF SUPPLY'
              : 'TAX INVOICE';
      final courierLabel = profile.courierName.trim().isNotEmpty
          ? '${profile.courierName.trim()} Courier Charges'
          : 'Courier / Delivery Charges';

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(26),
          build: (ctx) => [
            _buildCommercialHeader(
              profile: profile,
              fonts: fonts,
              malCache: malCache,
              docTitle: docTitle,
            ),
            _buildCommercialMetaRibbon(
              leftLabel: 'Invoice No.:',
              leftValue: order.displayInvoiceNumber,
              centerLabel: 'Invoice Date:',
              centerValue: df.format(order.createdAt),
              rightLabel: 'Due Date:',
              rightValue: df.format(resolvedDueDate),
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 6,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'BILL TO',
                        style: pw.TextStyle(
                          fontSize: 8.4,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      _pdfText(
                        order.customerName.trim().isEmpty
                            ? 'Customer'
                            : order.customerName.trim(),
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 10.2,
                        bold: true,
                        maxWidth: 270,
                      ),
                      if (order.phone.trim().isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 1.5),
                          child: pw.Text(
                            'Mobile: ${order.phone.trim()}',
                            style: const pw.TextStyle(fontSize: 8.6, color: _black),
                          ),
                        ),
                      if (custAddr.isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 2),
                          child: _pdfText(
                            custAddr,
                            fonts: fonts,
                            malCache: malCache,
                            fontSize: 8.6,
                            maxWidth: 270,
                          ),
                        ),
                      if (order.customerGstin.trim().isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 2),
                          child: pw.Text(
                            'GSTIN: ${order.customerGstin.trim().toUpperCase()}',
                            style: pw.TextStyle(
                              fontSize: 8.2,
                              fontWeight: pw.FontWeight.bold,
                              color: _black,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  flex: 4,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        taxData.isInterState
                            ? 'Supply: Inter-State (IGST)'
                            : 'Supply: Intra-State (CGST+SGST)',
                        style: const pw.TextStyle(fontSize: 8.0, color: _mutedInk),
                      ),
                      if (placeText.isNotEmpty)
                        pw.Text(
                          'Place of Supply: $placeText',
                          style: const pw.TextStyle(fontSize: 8.0, color: _mutedInk),
                        ),
                      if (order.paymentMode.trim().isNotEmpty)
                        pw.Text(
                          'Payment Mode: ${order.paymentMode.trim()} (${order.paymentStatus})',
                          style: const pw.TextStyle(fontSize: 8.0, color: _mutedInk),
                        ),
                      if (order.trackingId.trim().isNotEmpty)
                        pw.Text(
                          'Tracking ID: ${order.trackingId.trim()}',
                          style: pw.TextStyle(
                            fontSize: 8.0,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 12),

            // Open-Rule Itemized Table (Specimen Style with GST Columns)
            pw.Table(
              border: const pw.TableBorder(
                top: pw.BorderSide(color: _black, width: 1.2),
                bottom: pw.BorderSide(color: _black, width: 1.2),
                horizontalInside: pw.BorderSide(color: _subtleRule, width: 0.45),
              ),
              columnWidths: const {
                0: pw.FixedColumnWidth(20),
                1: pw.FlexColumnWidth(3.3),
                2: pw.FixedColumnWidth(44),
                3: pw.FixedColumnWidth(28),
                4: pw.FixedColumnWidth(48),
                5: pw.FixedColumnWidth(54),
                6: pw.FixedColumnWidth(36),
                7: pw.FixedColumnWidth(46),
                8: pw.FixedColumnWidth(56),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      bottom: pw.BorderSide(color: _black, width: 1.2),
                    ),
                  ),
                  children: [
                    _commercialTh('#'),
                    _commercialTh('ITEMS', align: pw.TextAlign.left),
                    _commercialTh('HSN'),
                    _commercialTh('QTY.'),
                    _commercialTh('RATE', align: pw.TextAlign.right),
                    _commercialTh('TAXABLE', align: pw.TextAlign.right),
                    _commercialTh('GST%', align: pw.TextAlign.right),
                    _commercialTh('TAX', align: pw.TextAlign.right),
                    _commercialTh('AMOUNT', align: pw.TextAlign.right),
                  ],
                ),
                ...taxData.lines.asMap().entries.map((entry) {
                  final idx = entry.key + 1;
                  final line = entry.value;
                  final item = line.item;
                  return pw.TableRow(
                    children: [
                      _commercialTd('$idx', align: pw.TextAlign.center),
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 4, vertical: 5.5),
                        child: _pdfText(
                          '${item.productName} (${item.packLabel})',
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: 8.2,
                          maxWidth: 165,
                        ),
                      ),
                      _commercialTd(line.hsn, align: pw.TextAlign.center),
                      _commercialTd('${item.quantity}', align: pw.TextAlign.center),
                      _commercialTd(m(item.unitPrice), align: pw.TextAlign.right),
                      _commercialTd(m(line.taxable), align: pw.TextAlign.right),
                      _commercialTd(
                        line.gstPercent > 0
                            ? '${line.gstPercent.toStringAsFixed(line.gstPercent == line.gstPercent.roundToDouble() ? 0 : 1)}%'
                            : '0%',
                        align: pw.TextAlign.right,
                      ),
                      _commercialTd(m(line.tax), align: pw.TextAlign.right),
                      _commercialTd(m(line.lineTotal),
                          align: pw.TextAlign.right, bold: true),
                    ],
                  );
                }),
              ],
            ),

            // Heavy Divider + Shaded SUBTOTAL Band
            pw.Container(height: 1.8, color: _black),
            pw.Container(
              color: _ribbonFill,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: pw.Row(
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text(
                      'SUBTOTAL',
                      style: pw.TextStyle(
                        fontSize: 8.6,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                  ),
                  pw.SizedBox(
                    width: 48,
                    child: pw.Text(
                      '$totalQty',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 8.6,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                  ),
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      m(order.subtotal),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: 8.8,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),

            // Lower Split: Left (Bank Details + Payment QR Code + Terms) | Right (Tax Summary + Totals + Amount in Words + Authorised Signature)
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 52,
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.only(right: 16),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _buildCommercialBankBlock(
                          profile: profile,
                          fonts: fonts,
                          malCache: malCache,
                        ),
                        _buildCommercialQrBlock(
                          profile: profile,
                          amount:
                              order.balanceDue > 0.01 ? order.balanceDue : null,
                          note: 'Invoice ${order.displayInvoiceNumber}',
                          trRef: order.displayInvoiceNumber,
                        ),
                        _buildCommercialTermsBlock(
                          profile: profile,
                          fonts: fonts,
                          malCache: malCache,
                        ),
                      ],
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 48,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      if (taxData.taxTotal > 0.005) ...[
                        pw.Align(
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Text(
                            'GST TAX SUMMARY',
                            style: pw.TextStyle(
                              fontSize: 7.8,
                              fontWeight: pw.FontWeight.bold,
                              color: _mutedInk,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Table(
                          border: const pw.TableBorder(
                            top: pw.BorderSide(color: _subtleRule, width: 0.7),
                            bottom: pw.BorderSide(color: _subtleRule, width: 0.7),
                            horizontalInside:
                                pw.BorderSide(color: _subtleRule, width: 0.4),
                          ),
                          children: [
                            pw.TableRow(
                              decoration:
                                  const pw.BoxDecoration(color: _ribbonFill),
                              children: taxData.isInterState
                                  ? [
                                      _commercialTd('HSN', bold: true),
                                      _commercialTd('Taxable',
                                          bold: true, align: pw.TextAlign.right),
                                      _commercialTd('IGST',
                                          bold: true, align: pw.TextAlign.right),
                                    ]
                                  : [
                                      _commercialTd('HSN', bold: true),
                                      _commercialTd('Taxable',
                                          bold: true, align: pw.TextAlign.right),
                                      _commercialTd('CGST',
                                          bold: true, align: pw.TextAlign.right),
                                      _commercialTd('SGST',
                                          bold: true, align: pw.TextAlign.right),
                                    ],
                            ),
                            ...hsnMap.values.map((row) {
                              if (taxData.isInterState) {
                                return pw.TableRow(
                                  children: [
                                    _commercialTd(row.hsn),
                                    _commercialTd(m(row.taxable),
                                        align: pw.TextAlign.right),
                                    _commercialTd(m(row.tax),
                                        align: pw.TextAlign.right, bold: true),
                                  ],
                                );
                              }
                              final half = _round2(row.tax / 2);
                              final otherHalf = _round2(row.tax - half);
                              return pw.TableRow(
                                children: [
                                  _commercialTd(row.hsn),
                                  _commercialTd(m(row.taxable),
                                      align: pw.TextAlign.right),
                                  _commercialTd(m(half),
                                      align: pw.TextAlign.right),
                                  _commercialTd(m(otherHalf),
                                      align: pw.TextAlign.right),
                                ],
                              );
                            }),
                          ],
                        ),
                        pw.SizedBox(height: 8),
                      ],
                      if (order.discountAmount > 0)
                        _totalRow(
                          'Discount',
                          '-${m(order.discountAmount)}',
                          fontSize: 8.8,
                        ),
                      _totalRow(
                        courierLabel,
                        order.deliveryCharge <= 0
                            ? 'FREE'
                            : m(order.deliveryCharge),
                        fontSize: 8.8,
                      ),
                      pw.Divider(color: _subtleRule, thickness: 0.7),
                      _totalRow(
                        'Total Amount',
                        m(order.totalAmount),
                        bold: true,
                        fontSize: 10.5,
                      ),
                      pw.Divider(color: _subtleRule, thickness: 0.7),
                      _totalRow(
                        'Received Amount',
                        m(order.effectivePaidAmount),
                        fontSize: 9.0,
                      ),
                      if (order.balanceDue > 0.01)
                        _totalRow(
                          'Balance Due',
                          m(order.balanceDue),
                          bold: true,
                          fontSize: 9.0,
                        ),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Total Amount (in words)',
                        style: pw.TextStyle(
                          fontSize: 8.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                        textAlign: pw.TextAlign.right,
                      ),
                      pw.SizedBox(height: 1.5),
                      pw.Text(
                        _amountInWords(order.totalAmount),
                        style: const pw.TextStyle(fontSize: 8.4, color: _black),
                        textAlign: pw.TextAlign.right,
                      ),
                      pw.SizedBox(height: 18),
                      _buildCommercialSignatureBlock(
                        profile: profile,
                        fonts: fonts,
                        malCache: malCache,
                        sellerTitle: sellerTitle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return pdf.save();
  }

  /// Builds pure Black & White A4 Packing Slips (1 Full A4, 2 Compact, or 4 Box-Fit 9.6x12cm Slips per A4),
  /// with enlarged FROM & SHIP TO address blocks and Malayalam-safe rendering.
  static Future<Uint8List> buildPackingSlipsPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
    bool twoPerPage = false,
    int? slipsPerPage,
  }) async {
    final resolvedPerPage = slipsPerPage ?? (twoPerPage ? 2 : 1);
    final isTwo = resolvedPerPage == 2;
    final isFour = resolvedPerPage == 4;
    final fonts = await _loadFonts();
    final malCache = <String, _RenderedTextImg>{};

    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final sellerAddr = _formatSellerAddress(profile);

    final warmReqs = <({
      String text,
      double fontSize,
      bool bold,
      double maxWidth,
      pw.TextAlign align,
    })>[
      (
        text: sellerTitle,
        fontSize: isFour ? 8.2 : (isTwo ? 11.5 : 13),
        bold: true,
        maxWidth: isFour ? 210 : 190,
        align: pw.TextAlign.left,
      ),
      (
        text: sellerAddr,
        fontSize: isFour ? 7.0 : (isTwo ? 9.8 : 11),
        bold: false,
        maxWidth: isFour ? 245 : 190,
        align: pw.TextAlign.left,
      ),
      (
        text: profile.brandName,
        fontSize: 8,
        bold: false,
        maxWidth: 300,
        align: pw.TextAlign.center,
      ),
    ];

    for (final order in orders) {
      final custName = order.customerName.trim().isEmpty
          ? 'Customer'
          : order.customerName.trim();
      final custAddr = _formatOrderAddress(order);
      final compactItemFont = order.items.length > 5 ? 6.4 : 7.2;
      warmReqs.addAll([
        (
          text: custName,
          fontSize: isFour ? 10.5 : (isTwo ? 12.5 : 14),
          bold: true,
          maxWidth: isFour ? 245 : 280,
          align: pw.TextAlign.left,
        ),
        (
          text: custAddr,
          fontSize: isFour ? 8.2 : (isTwo ? 10.2 : 11.5),
          bold: false,
          maxWidth: isFour ? 245 : 280,
          align: pw.TextAlign.left,
        ),
        (
          text: 'Note: ${order.notes.trim()}',
          fontSize: 8,
          bold: false,
          maxWidth: 240,
          align: pw.TextAlign.right,
        ),
      ]);
      for (final item in order.items) {
        warmReqs.add((
          text: item.productName,
          fontSize: isFour ? compactItemFont : 8.8,
          bold: true,
          maxWidth: isFour ? 195 : 240,
          align: pw.TextAlign.left,
        ));
      }
    }
    await _warmCache(malCache, fonts, warmReqs);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );
    final df = DateFormat('dd MMM yyyy');

    pw.Widget buildSlipCard(OrderModel order, {required bool compact}) {
      final totalUnits =
          order.items.fold<int>(0, (sum, item) => sum + item.quantity);
      final custAddr = _formatOrderAddress(order);

      final fromNameSize = compact ? 11.5 : 13.0;
      final fromAddrSize = compact ? 9.8 : 11.0;
      final fromPhoneSize = compact ? 10.0 : 11.5;

      final toNameSize = compact ? 12.5 : 14.0;
      final toPhoneSize = compact ? 10.5 : 12.0;
      final toAddrSize = compact ? 10.2 : 11.5;

      return pw.Padding(
        padding: pw.EdgeInsets.all(compact ? 6 : 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Top Slip Bar (Borderless)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      order.isPromotional
                          ? 'PACKING SLIP  •  PROMOTION / FREE SAMPLE'
                          : 'PACKING SLIP',
                      style: pw.TextStyle(
                        fontSize: compact ? 11.5 : 14,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                    pw.Text(
                      'Order / Ref: ${order.displayInvoiceNumber}   •   ${df.format(order.createdAt)}',
                      style: const pw.TextStyle(fontSize: 8.5, color: _black),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (profile.courierName.trim().isNotEmpty)
                      pw.Text(
                        profile.courierName.trim(),
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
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
                            color: _black,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: compact ? 8 : 12),

            // ENLARGED FROM (borderless) & SHIP TO (ONLY BOX ON SLIP)
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 4,
                  child: pw.Padding(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: compact ? 4 : 6,
                      vertical: compact ? 6 : 8,
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FROM (SENDER)',
                          style: pw.TextStyle(
                            fontSize: compact ? 8 : 9,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        _pdfText(
                          sellerTitle,
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: fromNameSize,
                          bold: true,
                          maxWidth: 190,
                        ),
                        if (sellerAddr.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 3),
                            child: _pdfText(
                              sellerAddr,
                              fonts: fonts,
                              malCache: malCache,
                              fontSize: fromAddrSize,
                              maxWidth: 190,
                            ),
                          ),
                        if (profile.phone.trim().isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 3),
                            child: pw.Text(
                              'Ph: ${profile.phone.trim()}',
                              style: pw.TextStyle(
                                fontSize: fromPhoneSize,
                                fontWeight: pw.FontWeight.bold,
                                color: _black,
                              ),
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
                    padding: pw.EdgeInsets.all(compact ? 8 : 10),
                    decoration: pw.BoxDecoration(
                      color: _white,
                      border: pw.Border.all(color: _black, width: 1.4),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'SHIP TO (DELIVERY ADDRESS)',
                          style: pw.TextStyle(
                            fontSize: compact ? 8.5 : 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        _pdfText(
                          order.customerName.trim().isEmpty
                              ? 'Customer'
                              : order.customerName.trim(),
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: toNameSize,
                          bold: true,
                          maxWidth: 280,
                        ),
                        if (order.phone.trim().isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 2),
                            child: pw.Text(
                              'Mobile: ${order.phone.trim()}',
                              style: pw.TextStyle(
                                fontSize: toPhoneSize,
                                fontWeight: pw.FontWeight.bold,
                                color: _black,
                              ),
                            ),
                          ),
                        if (custAddr.isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 3),
                            child: _pdfText(
                              custAddr,
                              fonts: fonts,
                              malCache: malCache,
                              fontSize: toAddrSize,
                              maxWidth: 280,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: compact ? 8 : 12),

            // Items to Pack Table (Borderless Pure B&W)
            pw.Table(
              border: const pw.TableBorder(),
              columnWidths: const {
                0: pw.FixedColumnWidth(24),
                1: pw.FlexColumnWidth(4),
                2: pw.FixedColumnWidth(72),
                3: pw.FixedColumnWidth(36),
                4: pw.FixedColumnWidth(48),
              },
              children: [
                pw.TableRow(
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
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 5, vertical: 5),
                        child: _pdfText(
                          item.productName,
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: 8.8,
                          bold: true,
                          maxWidth: 240,
                        ),
                      ),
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
                  order.isPromotional
                      ? 'Total Packs / Units: $totalUnits   •   PROMOTION - NO PAYMENT'
                      : 'Total Packs / Units: $totalUnits   •   Payment: ${order.paymentStatus}${order.paymentMode.trim().isNotEmpty ? " (${order.paymentMode.trim()})" : ""}',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
                if (order.notes.trim().isNotEmpty)
                  pw.Expanded(
                    child: _pdfText(
                      'Note: ${order.notes.trim()}',
                      fonts: fonts,
                      malCache: malCache,
                      fontSize: 8,
                      maxWidth: 240,
                      align: pw.TextAlign.right,
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    pw.Widget buildFourUpBoxSlip(OrderModel order) {
      const boxW = 9.6 * PdfPageFormat.cm;
      const boxH = 12.0 * PdfPageFormat.cm;
      final totalUnits =
          order.items.fold<int>(0, (sum, item) => sum + item.quantity);
      final custName = order.customerName.trim().isEmpty
          ? 'Customer'
          : order.customerName.trim();
      final custAddr = _formatOrderAddress(order);
      final payModeLower = order.paymentMode.trim().toLowerCase();
      final isCod = !order.isPromotional &&
          (payModeLower.contains('cod') ||
              payModeLower.contains('cash on delivery'));
      final isPrepaid = !order.isPromotional &&
          !isCod &&
          order.paymentStatus.trim().toLowerCase() == 'paid';
      final badgeLabel = order.isPromotional
          ? 'PROMO'
          : (isCod
              ? 'COD'
              : (isPrepaid
                  ? 'PREPAID'
                  : order.paymentStatus.trim().toUpperCase()));
      final itemFontSize = order.items.length > 5 ? 6.4 : 7.2;
      final balanceDue = order.balanceDue > 0.01 ? order.balanceDue : order.totalAmount;

      return pw.Container(
        width: boxW,
        height: boxH,
        padding: const pw.EdgeInsets.all(7),
        decoration: pw.BoxDecoration(
          color: _white,
          border: pw.Border.all(
            color: _black,
            width: 0.6,
            style: pw.BorderStyle.dashed,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Header: Title + Ref + COD/PREPAID Badge
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'PACKING SLIP',
                        style: pw.TextStyle(
                          fontSize: 9.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.Text(
                        '${order.displayInvoiceNumber} • ${df.format(order.createdAt)}',
                        style: const pw.TextStyle(
                          fontSize: 6.9,
                          color: _black,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: isCod ? _black : _white,
                    border: pw.Border.all(color: _black, width: 1.0),
                    borderRadius: pw.BorderRadius.circular(2),
                  ),
                  child: pw.Text(
                    isCod && balanceDue > 0.01
                        ? '$badgeLabel ₹${balanceDue.toStringAsFixed(0)}'
                        : badgeLabel,
                    style: pw.TextStyle(
                      fontSize: 7.4,
                      fontWeight: pw.FontWeight.bold,
                      color: isCod ? _white : _black,
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 5),

            // SHIP TO (Prominent bordered box)
            pw.Container(
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                color: _white,
                border: pw.Border.all(color: _black, width: 1.2),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'SHIP TO',
                        style: pw.TextStyle(
                          fontSize: 6.8,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      if (profile.courierName.trim().isNotEmpty)
                        pw.Text(
                          profile.courierName.trim(),
                          style: pw.TextStyle(
                            fontSize: 6.6,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  _pdfText(
                    custName,
                    fonts: fonts,
                    malCache: malCache,
                    fontSize: 10.5,
                    bold: true,
                    maxWidth: 245,
                  ),
                  if (order.phone.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1.5),
                      child: pw.Text(
                        'Ph: ${order.phone.trim()}',
                        style: pw.TextStyle(
                          fontSize: 9.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                    ),
                  if (custAddr.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 2),
                      child: _pdfText(
                        custAddr,
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.2,
                        maxWidth: 245,
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 5),

            // FROM (Compact sender block)
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 4),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: _black, width: 0.6),
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'FROM: ',
                        style: pw.TextStyle(
                          fontSize: 6.8,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.Expanded(
                        child: _pdfText(
                          sellerTitle,
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: 8.2,
                          bold: true,
                          maxWidth: 210,
                        ),
                      ),
                    ],
                  ),
                  if (sellerAddr.isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1),
                      child: _pdfText(
                        sellerAddr,
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 7.0,
                        maxWidth: 245,
                      ),
                    ),
                  if (profile.phone.trim().isNotEmpty)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 1),
                      child: pw.Text(
                        'Ph: ${profile.phone.trim()}',
                        style: pw.TextStyle(
                          fontSize: 7.3,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(height: 4),

            // Items list
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'ITEMS',
                        style: pw.TextStyle(
                          fontSize: 6.6,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.Text(
                        'QTY',
                        style: pw.TextStyle(
                          fontSize: 6.6,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  ...order.items.map((item) => pw.Padding(
                        padding: const pw.EdgeInsets.only(bottom: 1.5),
                        child: pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Expanded(
                              child: pw.Row(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Flexible(
                                    child: _pdfText(
                                      item.productName,
                                      fonts: fonts,
                                      malCache: malCache,
                                      fontSize: itemFontSize,
                                      bold: true,
                                      maxWidth: 195,
                                    ),
                                  ),
                                  if (item.packLabel.trim().isNotEmpty)
                                    pw.Text(
                                      ' (${item.packLabel.trim()})',
                                      style: pw.TextStyle(
                                        fontSize: itemFontSize - 0.5,
                                        color: _black,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            pw.SizedBox(width: 4),
                            pw.Text(
                              '× ${item.quantity}',
                              style: pw.TextStyle(
                                fontSize: itemFontSize,
                                fontWeight: pw.FontWeight.bold,
                                color: _black,
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),

            // Footer summary
            pw.Container(
              padding: const pw.EdgeInsets.only(top: 3),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: _black, width: 0.6),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Total: $totalUnits ${totalUnits == 1 ? "unit" : "units"}',
                    style: pw.TextStyle(
                      fontSize: 7.4,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  pw.Text(
                    order.isPromotional
                        ? 'PROMOTION • ₹0'
                        : '${order.paymentStatus}${order.paymentMode.trim().isNotEmpty ? " (${order.paymentMode.trim()})" : ""}',
                    style: pw.TextStyle(
                      fontSize: 7.0,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (isFour) {
      const boxW = 9.6 * PdfPageFormat.cm;
      const boxH = 12.0 * PdfPageFormat.cm;
      for (int i = 0; i < orders.length; i += 4) {
        final o0 = orders[i];
        final o1 = (i + 1 < orders.length) ? orders[i + 1] : null;
        final o2 = (i + 2 < orders.length) ? orders[i + 2] : null;
        final o3 = (i + 3 < orders.length) ? orders[i + 3] : null;
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.symmetric(
              horizontal: 0.4 * PdfPageFormat.cm,
              vertical: 1.4 * PdfPageFormat.cm,
            ),
            build: (_) => pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    buildFourUpBoxSlip(o0),
                    pw.SizedBox(
                      width: 1.0 * PdfPageFormat.cm,
                      height: boxH,
                      child: pw.Center(
                        child: pw.Container(
                          width: 0.5,
                          height: boxH,
                          decoration: const pw.BoxDecoration(
                            border: pw.Border(
                              left: pw.BorderSide(
                                color: _black,
                                width: 0.5,
                                style: pw.BorderStyle.dashed,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    o1 != null
                        ? buildFourUpBoxSlip(o1)
                        : pw.SizedBox(width: boxW, height: boxH),
                  ],
                ),
                pw.SizedBox(
                  height: 1.2 * PdfPageFormat.cm,
                  child: pw.Center(
                    child: pw.Divider(
                      color: _black,
                      thickness: 0.5,
                      borderStyle: pw.BorderStyle.dashed,
                    ),
                  ),
                ),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    o2 != null
                        ? buildFourUpBoxSlip(o2)
                        : pw.SizedBox(width: boxW, height: boxH),
                    pw.SizedBox(
                      width: 1.0 * PdfPageFormat.cm,
                      height: boxH,
                      child: pw.Center(
                        child: pw.Container(
                          width: 0.5,
                          height: boxH,
                          decoration: const pw.BoxDecoration(
                            border: pw.Border(
                              left: pw.BorderSide(
                                color: _black,
                                width: 0.5,
                                style: pw.BorderStyle.dashed,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    o3 != null
                        ? buildFourUpBoxSlip(o3)
                        : pw.SizedBox(width: boxW, height: boxH),
                  ],
                ),
              ],
            ),
          ),
        );
      }
    } else if (!isTwo) {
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
                _pdfText(
                  'Generated by ${profile.brandName}',
                  fonts: fonts,
                  malCache: malCache,
                  fontSize: 8,
                  maxWidth: 300,
                  align: pw.TextAlign.center,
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
                        style: const pw.TextStyle(fontSize: 7.5, color: _black),
                      ),
                      pw.SizedBox(width: 6),
                      pw.Expanded(
                        child: pw.Divider(
                          color: _black,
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

  /// Builds pure Black & White A4 Consolidated Multi-Order Pick List PDF.
  static Future<Uint8List> buildPickListPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final malCache = <String, _RenderedTextImg>{};
    final df = DateFormat('dd MMM yyyy, hh:mm a');

    final aggMap = <String, _PickAggregate>{};
    int grandUnits = 0;

    for (final order in orders) {
      for (final item in order.items) {
        grandUnits += item.quantity;
        final key =
            '${item.productName.toLowerCase()}__${item.packLabel.toLowerCase()}';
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

    final warmReqs = <({
      String text,
      double fontSize,
      bool bold,
      double maxWidth,
      pw.TextAlign align,
    })>[
      (
        text: '${profile.brandName}   •   Generated: ${df.format(DateTime.now())}',
        fontSize: 8.5,
        bold: false,
        maxWidth: 320,
        align: pw.TextAlign.left,
      ),
      for (final agg in aggregates)
        (
          text: agg.productName,
          fontSize: 8.5,
          bold: true,
          maxWidth: 165,
          align: pw.TextAlign.left,
        ),
      for (final o in orders) ...[
        (
          text: '${o.customerName}\n${o.phone}',
          fontSize: 8.2,
          bold: false,
          maxWidth: 130,
          align: pw.TextAlign.left,
        ),
        (
          text: o.itemsSummary.isEmpty ? '-' : o.itemsSummary,
          fontSize: 8.2,
          bold: false,
          maxWidth: 170,
          align: pw.TextAlign.left,
        ),
      ],
    ];
    await _warmCache(malCache, fonts, warmReqs);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );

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
                      color: _black,
                    ),
                  ),
                  _pdfText(
                    '${profile.brandName}   •   Generated: ${df.format(DateTime.now())}',
                    fonts: fonts,
                    malCache: malCache,
                    fontSize: 8.5,
                    maxWidth: 320,
                  ),
                ],
              ),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: pw.BoxDecoration(
                  color: _white,
                  border: pw.Border.all(color: _black, width: 1.0),
                ),
                child: pw.Text(
                  '${orders.length} Orders  |  $grandUnits Total Packs',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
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
              color: _black,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.7),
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
                decoration: const pw.BoxDecoration(
                  color: _white,
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _black, width: 1.3),
                  ),
                ),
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
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 5, vertical: 5),
                      child: _pdfText(
                        agg.productName,
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.5,
                        bold: true,
                        maxWidth: 165,
                      ),
                    ),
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
              color: _black,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.7),
            columnWidths: const {
              0: pw.FixedColumnWidth(24),
              1: pw.FixedColumnWidth(72),
              2: pw.FlexColumnWidth(2.2),
              3: pw.FlexColumnWidth(2.8),
              4: pw.FixedColumnWidth(68),
              5: pw.FixedColumnWidth(48),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: _white,
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _black, width: 1.3),
                  ),
                ),
                children: [
                  _th('#'),
                  _th('Inv / Ref', align: pw.TextAlign.left),
                  _th('Customer', align: pw.TextAlign.left),
                  _th('Items', align: pw.TextAlign.left),
                  _th('Payment'),
                  _th('Packed'),
                ],
              ),
              ...orders.asMap().entries.map((entry) {
                final i = entry.key + 1;
                final o = entry.value;
                return pw.TableRow(
                  children: [
                    _td('$i', align: pw.TextAlign.center),
                    _td(o.displayInvoiceNumber, bold: true),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 5, vertical: 5),
                      child: _pdfText(
                        '${o.customerName}\n${o.phone}',
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.2,
                        maxWidth: 130,
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 5, vertical: 5),
                      child: _pdfText(
                        o.itemsSummary.isEmpty ? '-' : o.itemsSummary,
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.2,
                        maxWidth: 170,
                      ),
                    ),
                    _td(
                      o.paymentMode.isNotEmpty
                          ? '${o.paymentStatus}\n(${o.paymentMode})'
                          : o.paymentStatus,
                      align: pw.TextAlign.center,
                    ),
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

  /// Builds pure Black & White A4 Profit & Loss + GSTR-1 + GSTR-3B + Balance Sheet Summary PDF.
  static Future<Uint8List> buildPnlAndGstr1Pdf({
    required BusinessProfile profile,
    required PnlSummary pnl,
    required Gstr1Summary gstr1,
    Gstr3bSummary? gstr3b,
    BalanceSheetSummary? balanceSheet,
    required String periodLabel,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
      ),
    );

    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    sellerTitle,
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  if (profile.gstin.trim().isNotEmpty)
                    pw.Text(
                      'GSTIN: ${profile.gstin.trim()}',
                      style: const pw.TextStyle(fontSize: 9, color: _black),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'ACCOUNTING, GST & BALANCE SHEET',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  pw.Text(
                    'Period: $periodLabel',
                    style: const pw.TextStyle(fontSize: 9, color: _black),
                  ),
                  pw.Text(
                    'Generated: ${df.format(DateTime.now())}',
                    style: const pw.TextStyle(fontSize: 8, color: _black),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(color: _black, thickness: 1),
          pw.SizedBox(height: 8),
          pw.Text(
            '1. PROFIT & LOSS SUMMARY',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.7),
            children: [
              pw.TableRow(
                children: [
                  _th('Particulars', align: pw.TextAlign.left),
                  _th('Count / Info', align: pw.TextAlign.center),
                  _th('Amount', align: pw.TextAlign.right),
                ],
              ),
              pw.TableRow(children: [
                _td('Taxable Sales Revenue (Excl. Promotion)'),
                _td('${pnl.billableOrdersCount} Invoices',
                    align: pw.TextAlign.center),
                _td(m(pnl.salesTaxable), align: pw.TextAlign.right, bold: true),
              ]),
              pw.TableRow(children: [
                _td('Output GST Collected on Sales'),
                _td('GSTR-1 Output', align: pw.TextAlign.center),
                _td(m(pnl.salesGst), align: pw.TextAlign.right),
              ]),
              pw.TableRow(children: [
                _td('Other Operating Income'),
                _td('Ledger Income', align: pw.TextAlign.center),
                _td(m(pnl.otherIncome), align: pw.TextAlign.right),
              ]),
              pw.TableRow(children: [
                _td('Purchases (Raw Materials & Stock, Taxable)'),
                _td('Purchase Bills', align: pw.TextAlign.center),
                _td('-${m(pnl.purchasesTaxable)}',
                    align: pw.TextAlign.right, bold: true),
              ]),
              pw.TableRow(children: [
                _td('Total Operating Expenses'),
                _td('${pnl.expenseByCategory.length} Categories',
                    align: pw.TextAlign.center),
                _td('-${m(pnl.totalExpenses)}',
                    align: pw.TextAlign.right, bold: true),
              ]),
              if (pnl.staffPayrollExpense > 0)
                pw.TableRow(children: [
                  _td('Staff Salaries & Payroll'),
                  _td('Paid Payroll Runs', align: pw.TextAlign.center),
                  _td('-${m(pnl.staffPayrollExpense)}',
                      align: pw.TextAlign.right, bold: true),
                ]),
              if (pnl.promoSampleCost > 0)
                pw.TableRow(children: [
                  _td('Promotional Sample Cost (COGS)'),
                  _td('${pnl.promoOrdersCount} Promo Samples',
                      align: pw.TextAlign.center),
                  _td('-${m(pnl.promoSampleCost)}',
                      align: pw.TextAlign.right, bold: true),
                ]),
              if (pnl.totalInventoryValue > 0)
                pw.TableRow(children: [
                  _td('Closing Stock Valuation (Raw + Finished)'),
                  _td('Memo Asset Value', align: pw.TextAlign.center),
                  _td(m(pnl.totalInventoryValue),
                      align: pw.TextAlign.right, bold: true),
                ]),
              pw.TableRow(children: [
                _td('Estimated Net Profit / Surplus', bold: true),
                _td('${pnl.promoOrdersCount} Promo Samples',
                    align: pw.TextAlign.center),
                _td(m(pnl.estimatedNetProfit),
                    align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
          if (pnl.expenseByCategory.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              '2. EXPENSE BREAKDOWN BY CATEGORY',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Expense Category', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                ]),
                ...pnl.expenseByCategory.entries.map(
                  (e) => pw.TableRow(children: [
                    _td(e.key),
                    _td(m(e.value), align: pw.TextAlign.right, bold: true),
                  ]),
                ),
              ],
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text(
            '3. GSTR-1 OUTWARD SUPPLIES SUMMARY',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _black,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.7),
            children: [
              pw.TableRow(children: [
                _th('Supply Type', align: pw.TextAlign.left),
                _th('Invoices', align: pw.TextAlign.center),
                _th('Taxable', align: pw.TextAlign.right),
                _th('CGST', align: pw.TextAlign.right),
                _th('SGST', align: pw.TextAlign.right),
                _th('IGST', align: pw.TextAlign.right),
                _th('Total', align: pw.TextAlign.right),
              ]),
              pw.TableRow(children: [
                _td('B2B (With GSTIN)'),
                _td('${gstr1.b2bInvoices.length}', align: pw.TextAlign.center),
                _td(
                  m(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.taxableValue)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.cgst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.sgst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.igst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.invoiceTotal)),
                  align: pw.TextAlign.right,
                  bold: true,
                ),
              ]),
              pw.TableRow(children: [
                _td('B2C (Retail)'),
                _td('${gstr1.b2cInvoices.length}', align: pw.TextAlign.center),
                _td(
                  m(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.taxableValue)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.cgst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.sgst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.igst)),
                  align: pw.TextAlign.right,
                ),
                _td(
                  m(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.invoiceTotal)),
                  align: pw.TextAlign.right,
                  bold: true,
                ),
              ]),
              pw.TableRow(children: [
                _td('TOTAL OUTWARD', bold: true),
                _td('${gstr1.totalBillableInvoices}',
                    align: pw.TextAlign.center, bold: true),
                _td(m(gstr1.totalTaxable),
                    align: pw.TextAlign.right, bold: true),
                _td(m(gstr1.totalCgst), align: pw.TextAlign.right, bold: true),
                _td(m(gstr1.totalSgst), align: pw.TextAlign.right, bold: true),
                _td(m(gstr1.totalIgst), align: pw.TextAlign.right, bold: true),
                _td(m(gstr1.totalInvoiceValue),
                    align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
          if (gstr1.hsnSummary.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              '4. HSN-WISE TAX SUMMARY',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('HSN', align: pw.TextAlign.left),
                  _th('Rate %', align: pw.TextAlign.center),
                  _th('Qty', align: pw.TextAlign.center),
                  _th('Taxable', align: pw.TextAlign.right),
                  _th('CGST', align: pw.TextAlign.right),
                  _th('SGST', align: pw.TextAlign.right),
                  _th('IGST', align: pw.TextAlign.right),
                ]),
                ...gstr1.hsnSummary.map(
                  (h) => pw.TableRow(children: [
                    _td(h.hsnCode),
                    _td('${h.gstRate.toStringAsFixed(0)}%',
                        align: pw.TextAlign.center),
                    _td('${h.totalQty}', align: pw.TextAlign.center),
                    _td(m(h.taxableValue), align: pw.TextAlign.right),
                    _td(m(h.cgst), align: pw.TextAlign.right),
                    _td(m(h.sgst), align: pw.TextAlign.right),
                    _td(m(h.igst), align: pw.TextAlign.right),
                  ]),
                ),
              ],
            ),
          ],
          if (gstr3b != null) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              '5. GSTR-3B NET GST LIABILITY & ITC SUMMARY',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Component', align: pw.TextAlign.left),
                  _th('CGST', align: pw.TextAlign.right),
                  _th('SGST', align: pw.TextAlign.right),
                  _th('IGST', align: pw.TextAlign.right),
                  _th('Total', align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Table 3.1 Output GST (Sales)'),
                  _td(m(gstr3b.outputCgst), align: pw.TextAlign.right),
                  _td(m(gstr3b.outputSgst), align: pw.TextAlign.right),
                  _td(m(gstr3b.outputIgst), align: pw.TextAlign.right),
                  _td(m(gstr3b.outputTotal),
                      align: pw.TextAlign.right, bold: true),
                ]),
                pw.TableRow(children: [
                  _td('Table 4 Purchase Input Tax Credit (ITC)'),
                  _td(m(gstr3b.purchaseItcCgst), align: pw.TextAlign.right),
                  _td(m(gstr3b.purchaseItcSgst), align: pw.TextAlign.right),
                  _td(m(gstr3b.purchaseItcIgst), align: pw.TextAlign.right),
                  _td('-${m(gstr3b.purchaseItcTotal)}',
                      align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Expense GST Input'),
                  _td('-', align: pw.TextAlign.right),
                  _td('-', align: pw.TextAlign.right),
                  _td('-', align: pw.TextAlign.right),
                  _td('-${m(gstr3b.expenseGstInput)}',
                      align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td(
                    gstr3b.itcCarryForward > 0
                        ? 'Net ITC Credit Carry Forward'
                        : 'Net GST Payable (Cash Ledger)',
                    bold: true,
                  ),
                  _td('-', align: pw.TextAlign.right),
                  _td('-', align: pw.TextAlign.right),
                  _td('-', align: pw.TextAlign.right),
                  _td(
                    m(gstr3b.itcCarryForward > 0
                        ? gstr3b.itcCarryForward
                        : gstr3b.netTaxPayable),
                    align: pw.TextAlign.right,
                    bold: true,
                  ),
                ]),
              ],
            ),
          ],
          if (balanceSheet != null) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              '6. BALANCE SHEET SNAPSHOT (ASSETS vs LIABILITIES & EQUITY)',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Assets', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                  _th('Liabilities & Equity', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Cash & Bank Balances'),
                  _td(m(balanceSheet.cashAndBankTotal),
                      align: pw.TextAlign.right),
                  _td('Supplier Payables Due'),
                  _td(m(balanceSheet.supplierPayables),
                      align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Customer Receivables Due'),
                  _td(m(balanceSheet.customerReceivables),
                      align: pw.TextAlign.right),
                  _td('Unpaid Staff Payroll'),
                  _td(m(balanceSheet.unpaidPayrollLiability),
                      align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Raw & Finished Stock Value'),
                  _td(m(balanceSheet.totalInventoryValue),
                      align: pw.TextAlign.right),
                  _td('Net GST Payable'),
                  _td(m(balanceSheet.gstPayableLiability),
                      align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Staff Advances Recoverable'),
                  _td(m(balanceSheet.staffAdvancesReceivable),
                      align: pw.TextAlign.right),
                  _td('Total Liabilities', bold: true),
                  _td(m(balanceSheet.totalLiabilities),
                      align: pw.TextAlign.right, bold: true),
                ]),
                pw.TableRow(children: [
                  _td('GST ITC Credit Carry Forward'),
                  _td(m(balanceSheet.gstItcCredit), align: pw.TextAlign.right),
                  _td('Owner Equity / Net Worth', bold: true),
                  _td(m(balanceSheet.netEquitySurplus),
                      align: pw.TextAlign.right, bold: true),
                ]),
                pw.TableRow(children: [
                  _td('TOTAL ASSETS', bold: true),
                  _td(m(balanceSheet.totalAssets),
                      align: pw.TextAlign.right, bold: true),
                  _td('TOTAL LIABILITIES & EQUITY', bold: true),
                  _td(m(balanceSheet.totalAssets),
                      align: pw.TextAlign.right, bold: true),
                ]),
              ],
            ),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  /// Builds pure Black & White A4 Staff Salary Payslip PDF.
  static Future<Uint8List> buildSalaryPayslipPdf({
    required BusinessProfile profile,
    required PayrollRunModel run,
    StaffModel? staff,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
      ),
    );
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final gross = run.baseSalary + run.overtimeBonus;
    final totalDed = run.deductions + run.advanceDeducted;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _black, width: 1),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        sellerTitle,
                        style: pw.TextStyle(
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      if (profile.businessAddress.trim().isNotEmpty)
                        pw.Text(
                          profile.businessAddress.trim(),
                          style: const pw.TextStyle(fontSize: 8.5, color: _black),
                        ),
                      if (profile.phone.trim().isNotEmpty)
                        pw.Text(
                          'Ph: ${profile.phone.trim()}',
                          style: const pw.TextStyle(fontSize: 8.5, color: _black),
                        ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'SALARY PAYSLIP',
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.Text(
                        'Month: ${run.monthKey}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.Text(
                        'Status: ${run.isPaid ? "PAID" : "DRAFT"}',
                        style: const pw.TextStyle(fontSize: 8.5, color: _black),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _td('Employee Name: ${run.staffName}', bold: true),
                  _td('Role: ${run.staffRole.isEmpty ? (staff?.role ?? "-") : run.staffRole}'),
                ]),
                pw.TableRow(children: [
                  _td('Phone: ${staff?.phone.isNotEmpty == true ? staff!.phone : "-"}'),
                  _td('Payment Mode: ${run.paymentMode}'),
                ]),
                pw.TableRow(children: [
                  _td('UPI / Bank: ${staff?.upiOrBank.isNotEmpty == true ? staff!.upiOrBank : "-"}'),
                  _td(
                    run.paidAt != null
                        ? 'Paid Date: ${df.format(run.paidAt!)}'
                        : 'Generated: ${df.format(DateTime.now())}',
                  ),
                ]),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Earnings', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                  _th('Deductions & Adjustments', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Monthly Base Salary'),
                  _td(m(run.baseSalary), align: pw.TextAlign.right),
                  _td('Deductions / Leave Cut'),
                  _td(m(run.deductions), align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Overtime / Bonus'),
                  _td(m(run.overtimeBonus), align: pw.TextAlign.right),
                  _td('Advance Adjusted'),
                  _td(m(run.advanceDeducted), align: pw.TextAlign.right),
                ]),
                pw.TableRow(children: [
                  _td('Total Gross Earnings', bold: true),
                  _td(m(gross), align: pw.TextAlign.right, bold: true),
                  _td('Total Deductions', bold: true),
                  _td(m(totalDed), align: pw.TextAlign.right, bold: true),
                ]),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _black, width: 1),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'NET SALARY PAYABLE',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  pw.Text(
                    m(run.netPayable),
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ],
              ),
            ),
            if (run.notes.trim().isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Text(
                'Notes: ${run.notes.trim()}',
                style: const pw.TextStyle(fontSize: 9, color: _black),
              ),
            ],
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Employee Signature: ___________________',
                  style: const pw.TextStyle(fontSize: 9, color: _black),
                ),
                pw.Text(
                  'Authorized Signatory: ___________________',
                  style: const pw.TextStyle(fontSize: 9, color: _black),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  /// Builds monochrome A4 Quotation / Estimate PDF using the unified commercial layout.
  static Future<Uint8List> buildQuotationPdf({
    required QuotationModel quotation,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final malCache = <String, _RenderedTextImg>{};
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final sellerAddr = _formatSellerAddress(profile);
    final df = DateFormat('dd/MM/yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    await _warmCommercialProfileCache(
        malCache, fonts, profile, sellerTitle, sellerAddr);
    await _warmCache(malCache, fonts, [
      (text: quotation.customerName, fontSize: 10.2, bold: true, maxWidth: 270, align: pw.TextAlign.left),
      (text: quotation.address, fontSize: 8.6, bold: false, maxWidth: 270, align: pw.TextAlign.left),
      for (final item in quotation.items)
        (text: '${item.productName} (${item.packLabel})', fontSize: 8.2, bold: false, maxWidth: 200, align: pw.TextAlign.left),
    ]);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );
    final totalQty = quotation.items.fold<int>(0, (s, i) => s + i.quantity);
    final courierLabel = profile.courierName.trim().isNotEmpty
        ? '${profile.courierName.trim()} Courier Charges'
        : 'Delivery Charges';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        build: (_) => [
          _buildCommercialHeader(
            profile: profile,
            fonts: fonts,
            malCache: malCache,
            docTitle: 'QUOTATION',
          ),
          _buildCommercialMetaRibbon(
            leftLabel: 'Quote No.:',
            leftValue: quotation.displayQuoteNumber,
            centerLabel: 'Quote Date:',
            centerValue: df.format(quotation.createdAt),
            rightLabel: 'Valid Until:',
            rightValue: df.format(quotation.validUntil),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'PREPARED FOR',
                      style: pw.TextStyle(
                        fontSize: 8.4,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    _pdfText(
                      quotation.customerName,
                      fonts: fonts,
                      malCache: malCache,
                      fontSize: 10.2,
                      bold: true,
                      maxWidth: 270,
                    ),
                    if (quotation.phone.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 1.5),
                        child: pw.Text(
                          'Mobile: ${quotation.phone}',
                          style: const pw.TextStyle(fontSize: 8.6, color: _black),
                        ),
                      ),
                    if (quotation.address.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: _pdfText(
                          quotation.address,
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: 8.6,
                          maxWidth: 270,
                        ),
                      ),
                    if (quotation.customerGstin.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(
                          'GSTIN: ${quotation.customerGstin.trim().toUpperCase()}',
                          style: pw.TextStyle(
                            fontSize: 8.2,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Pricing Tier: ${quotation.pricingTier.toUpperCase()}',
                      style: const pw.TextStyle(fontSize: 8.2, color: _mutedInk),
                    ),
                    pw.Text(
                      'Status: ${quotation.status}',
                      style: const pw.TextStyle(fontSize: 8.2, color: _mutedInk),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _black, width: 1.2),
              bottom: pw.BorderSide(color: _black, width: 1.2),
              horizontalInside: pw.BorderSide(color: _subtleRule, width: 0.45),
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(22),
              1: pw.FlexColumnWidth(3),
              2: pw.FixedColumnWidth(46),
              3: pw.FixedColumnWidth(32),
              4: pw.FixedColumnWidth(58),
              5: pw.FixedColumnWidth(44),
              6: pw.FixedColumnWidth(64),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _black, width: 1.2),
                  ),
                ),
                children: [
                  _commercialTh('#'),
                  _commercialTh('ITEMS', align: pw.TextAlign.left),
                  _commercialTh('HSN'),
                  _commercialTh('QTY.'),
                  _commercialTh('RATE', align: pw.TextAlign.right),
                  _commercialTh('GST%', align: pw.TextAlign.right),
                  _commercialTh('AMOUNT', align: pw.TextAlign.right),
                ],
              ),
              ...quotation.items.asMap().entries.map((e) {
                final it = e.value;
                return pw.TableRow(
                  children: [
                    _commercialTd('${e.key + 1}', align: pw.TextAlign.center),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 4, vertical: 5.5),
                      child: _pdfText(
                        '${it.productName} (${it.packLabel})',
                        fonts: fonts,
                        malCache: malCache,
                        fontSize: 8.2,
                        maxWidth: 200,
                      ),
                    ),
                    _commercialTd(it.hsnCode.isEmpty ? '-' : it.hsnCode,
                        align: pw.TextAlign.center),
                    _commercialTd('${it.quantity}', align: pw.TextAlign.center),
                    _commercialTd(m(it.unitPrice), align: pw.TextAlign.right),
                    _commercialTd('${it.gstPercent.toStringAsFixed(0)}%',
                        align: pw.TextAlign.right),
                    _commercialTd(m(it.lineSubtotal),
                        align: pw.TextAlign.right, bold: true),
                  ],
                );
              }),
            ],
          ),
          pw.Container(height: 1.8, color: _black),
          pw.Container(
            color: _ribbonFill,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    'SUBTOTAL',
                    style: pw.TextStyle(
                      fontSize: 8.6,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ),
                pw.SizedBox(
                  width: 52,
                  child: pw.Text(
                    '$totalQty',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 8.6,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    m(quotation.subtotal),
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 8.8,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 52,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 16),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildCommercialBankBlock(
                        profile: profile,
                        fonts: fonts,
                        malCache: malCache,
                      ),
                      _buildCommercialQrBlock(
                        profile: profile,
                        amount: quotation.totalAmount,
                        note: 'Quote ${quotation.displayQuoteNumber}',
                        trRef: quotation.displayQuoteNumber,
                      ),
                      _buildCommercialTermsBlock(
                        profile: profile,
                        fonts: fonts,
                        malCache: malCache,
                        extraNote: quotation.notes,
                      ),
                    ],
                  ),
                ),
              ),
              pw.Expanded(
                flex: 48,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    _totalRow('Taxable Value', m(quotation.taxableSubtotal),
                        fontSize: 8.8),
                    if (quotation.totalTax > 0)
                      _totalRow('Total GST', m(quotation.totalTax),
                          fontSize: 8.8),
                    if (quotation.discountAmount > 0)
                      _totalRow('Discount', '-${m(quotation.discountAmount)}',
                          fontSize: 8.8),
                    _totalRow(
                      courierLabel,
                      quotation.deliveryCharge <= 0
                          ? 'FREE'
                          : m(quotation.deliveryCharge),
                      fontSize: 8.8,
                    ),
                    pw.Divider(color: _subtleRule, thickness: 0.7),
                    _totalRow(
                      'Estimated Total',
                      m(quotation.totalAmount),
                      bold: true,
                      fontSize: 10.5,
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      'Estimated Total (in words)',
                      style: pw.TextStyle(
                        fontSize: 8.2,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                      textAlign: pw.TextAlign.right,
                    ),
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      _amountInWords(quotation.totalAmount),
                      style: const pw.TextStyle(fontSize: 8.4, color: _black),
                      textAlign: pw.TextAlign.right,
                    ),
                    pw.SizedBox(height: 18),
                    _buildCommercialSignatureBlock(
                      profile: profile,
                      fonts: fonts,
                      malCache: malCache,
                      sellerTitle: sellerTitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// Builds pure Black & White A4 Credit / Debit Note PDF.
  static Future<Uint8List> buildCreditDebitNotePdf({
    required CreditDebitNoteModel note,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
      ),
    );
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final title = note.isCreditNote ? 'GST CREDIT NOTE' : 'GST DEBIT NOTE';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(sellerTitle, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _black)),
                    if (profile.gstin.trim().isNotEmpty)
                      pw.Text('GSTIN: ${profile.gstin.trim().toUpperCase()}', style: const pw.TextStyle(fontSize: 8.8, color: _black)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _black)),
                    pw.Text('Note No: ${note.noteNumber}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _black)),
                    pw.Text('Date: ${df.format(note.date)}', style: const pw.TextStyle(fontSize: 8.8, color: _black)),
                    if (note.referenceNumber.isNotEmpty)
                      pw.Text('Ref Doc: ${note.referenceNumber}', style: const pw.TextStyle(fontSize: 8.5, color: _black)),
                  ],
                ),
              ],
            ),
            pw.Divider(color: _black, thickness: 0.9),
            pw.SizedBox(height: 6),
            pw.Text('PARTY: ${note.partyName}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            if (note.partyGstin.trim().isNotEmpty)
              pw.Text('Party GSTIN: ${note.partyGstin.trim().toUpperCase()}', style: const pw.TextStyle(fontSize: 8.5, color: _black)),
            pw.Text('Reason: ${note.reason}  |  Place of Supply: ${note.placeOfSupply.isEmpty ? "-" : note.placeOfSupply}', style: const pw.TextStyle(fontSize: 8.5, color: _black)),
            pw.SizedBox(height: 10),
            if (note.items.isNotEmpty)
              pw.Table(
                border: pw.TableBorder.all(color: _black, width: 0.7),
                children: [
                  pw.TableRow(children: [
                    _th('#'),
                    _th('Item', align: pw.TextAlign.left),
                    _th('Qty', align: pw.TextAlign.center),
                    _th('Rate', align: pw.TextAlign.right),
                    _th('Taxable', align: pw.TextAlign.right),
                    _th('GST', align: pw.TextAlign.right),
                  ]),
                  ...note.items.asMap().entries.map((e) {
                    final it = e.value;
                    return pw.TableRow(children: [
                      _td('${e.key + 1}', align: pw.TextAlign.center),
                      _td(it.packLabel.isNotEmpty ? '${it.itemName} (${it.packLabel})' : it.itemName),
                      _td('${it.qty} ${it.unit}', align: pw.TextAlign.center),
                      _td(m(it.rate), align: pw.TextAlign.right),
                      _td(m(it.taxableAmount), align: pw.TextAlign.right),
                      _td(m(it.taxAmount), align: pw.TextAlign.right),
                    ]);
                  }),
                ],
              ),
            pw.SizedBox(height: 14),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.SizedBox(
                  width: 220,
                  child: pw.Column(
                    children: [
                      _totalRow('Taxable Value', m(note.subtotalTaxable)),
                      if (note.isInterState)
                        _totalRow('IGST', m(note.igstTotal))
                      else ...[
                        _totalRow('CGST', m(note.cgstTotal)),
                        _totalRow('SGST', m(note.sgstTotal)),
                      ],
                      pw.Divider(color: _black, thickness: 1),
                      _totalRow('Total Note Value', m(note.totalAmount), bold: true, fontSize: 11),
                      _totalRow('Settlement', note.settledViaCash ? 'Paid (${note.paymentMode})' : 'Adjusted in Ledger'),
                    ],
                  ),
                ),
              ],
            ),
            pw.Spacer(),
            pw.Divider(color: _black, thickness: 0.7),
            pw.Text('Authorized Signatory ($sellerTitle)', style: const pw.TextStyle(fontSize: 8.5, color: _black)),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// Builds pure Black & White A4 Party Statement of Account PDF.
  static Future<Uint8List> buildPartyStatementPdf({
    required String partyName,
    String partyPhone = '',
    String partyGstin = '',
    required String partyType, // 'Customer' | 'Supplier'
    required List<PartyStatementRow> rows,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
      ),
    );
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final closing = rows.isNotEmpty ? rows.last.runningBalance : 0.0;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(sellerTitle, style: pw.TextStyle(fontSize: 14.5, fontWeight: pw.FontWeight.bold, color: _black)),
                  pw.Text('$partyType Statement: $partyName', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _black)),
                  if (partyPhone.isNotEmpty || partyGstin.isNotEmpty)
                    pw.Text(
                      [
                        if (partyPhone.isNotEmpty) 'Ph: $partyPhone',
                        if (partyGstin.isNotEmpty) 'GSTIN: $partyGstin',
                      ].join('  |  '),
                      style: const pw.TextStyle(fontSize: 8.5, color: _black),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('LEDGER STATEMENT', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _black)),
                  pw.Text('As of: ${df.format(DateTime.now())}', style: const pw.TextStyle(fontSize: 8.5, color: _black)),
                  pw.Text('Closing Balance: ${m(closing)}', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _black)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.7),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Ref No', align: pw.TextAlign.left),
                _th('Particulars', align: pw.TextAlign.left),
                _th('Debit', align: pw.TextAlign.right),
                _th('Credit', align: pw.TextAlign.right),
                _th('Balance', align: pw.TextAlign.right),
              ]),
              ...rows.map((r) => pw.TableRow(children: [
                    _td(df.format(r.date)),
                    _td(r.refNo),
                    _td(r.description),
                    _td(r.debit > 0 ? m(r.debit) : '-', align: pw.TextAlign.right),
                    _td(r.credit > 0 ? m(r.credit) : '-', align: pw.TextAlign.right),
                    _td(m(r.runningBalance), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  // -------------------- Phase 10 Universal Module & Barcode PDFs --------------------

  static pw.Widget _reportHeader({
    required BusinessProfile profile,
    required String reportTitle,
    required String rightMeta,
  }) {
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final df = DateFormat('dd MMM yyyy');
    final logoBox = _pdfLogoBox(profile, size: 32);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoBox != null) logoBox,
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(sellerTitle,
                            style: pw.TextStyle(
                                fontSize: 14,
                                fontWeight: pw.FontWeight.bold,
                                color: _black)),
                        if (profile.gstin.trim().isNotEmpty)
                          pw.Text('GSTIN: ${profile.gstin.trim()}',
                              style: const pw.TextStyle(
                                  fontSize: 8.5, color: _black)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(reportTitle,
                    style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        color: _black)),
                pw.Text('Generated: ${df.format(DateTime.now())}',
                    style: const pw.TextStyle(fontSize: 8, color: _black)),
                if (rightMeta.isNotEmpty)
                  pw.Text(rightMeta,
                      style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _black)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: _black, thickness: 0.9),
        pw.SizedBox(height: 8),
      ],
    );
  }

  /// 1. Sales / Orders Register A4 PDF
  static Future<Uint8List> buildSalesRegisterPdf({
    required List<OrderModel> orders,
    required BusinessProfile profile,
    String periodLabel = 'All Filtered Orders',
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);

    double sumTaxable = 0;
    double sumTax = 0;
    double sumTotal = 0;
    double sumDue = 0;
    for (final o in orders) {
      if (!o.isPromotional && !o.isRto) {
        sumTaxable += o.taxableSubtotal;
        sumTax += o.totalTax;
        sumTotal += o.totalAmount;
        sumDue += o.balanceDue;
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'SALES & ORDERS REGISTER',
            rightMeta: '$periodLabel · ${orders.length} orders',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Invoice', align: pw.TextAlign.left),
                _th('Customer', align: pw.TextAlign.left),
                _th('Status', align: pw.TextAlign.left),
                _th('Taxable', align: pw.TextAlign.right),
                _th('Tax', align: pw.TextAlign.right),
                _th('Total', align: pw.TextAlign.right),
                _th('Due', align: pw.TextAlign.right),
              ]),
              ...orders.map((o) => pw.TableRow(children: [
                    _td(df.format(o.createdAt)),
                    _td(o.displayInvoiceNumber),
                    _td('${o.customerName}${o.isPromotional ? " [PROMO]" : ""}'),
                    _td('${o.status} / ${o.paymentStatus}'),
                    _td(m(o.taxableSubtotal), align: pw.TextAlign.right),
                    _td(m(o.totalTax), align: pw.TextAlign.right),
                    _td(m(o.totalAmount), align: pw.TextAlign.right, bold: true),
                    _td(m(o.balanceDue), align: pw.TextAlign.right),
                  ])),
              pw.TableRow(children: [
                _td('TOTAL', bold: true),
                _td('${orders.length}', bold: true),
                _td(''),
                _td(''),
                _td(m(sumTaxable), align: pw.TextAlign.right, bold: true),
                _td(m(sumTax), align: pw.TextAlign.right, bold: true),
                _td(m(sumTotal), align: pw.TextAlign.right, bold: true),
                _td(m(sumDue), align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 2. Product Catalog & B2B Tier Price List A4 PDF
  static Future<Uint8List> buildProductCatalogPdf({
    required List<ProductModel> products,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    String m(double v) => _money(v, fonts.supportsRupee);

    final rows = <pw.TableRow>[
      pw.TableRow(children: [
        _th('Product', align: pw.TextAlign.left),
        _th('Pack', align: pw.TextAlign.left),
        _th('HSN / GST', align: pw.TextAlign.left),
        _th('MRP', align: pw.TextAlign.right),
        _th('Retail', align: pw.TextAlign.right),
        _th('Wholesale', align: pw.TextAlign.right),
        _th('Distributor', align: pw.TextAlign.right),
        _th('Stock', align: pw.TextAlign.right),
      ]),
    ];

    for (final p in products) {
      for (final pk in p.packs) {
        rows.add(pw.TableRow(children: [
          _td('${p.name}${p.active ? "" : " (Inactive)"}', bold: true),
          _td(pk.label),
          _td('${p.hsnCode.isEmpty ? "-" : p.hsnCode} (${p.gstPercent.toStringAsFixed(0)}%)'),
          _td(pk.mrp > 0 ? m(pk.mrp) : '-', align: pw.TextAlign.right),
          _td(m(pk.price), align: pw.TextAlign.right, bold: true),
          _td(pk.wholesalePrice > 0 ? '${m(pk.wholesalePrice)} (${pk.wholesaleMinQty}+)' : '-', align: pw.TextAlign.right),
          _td(pk.distributorPrice > 0 ? m(pk.distributorPrice) : '-', align: pw.TextAlign.right),
          _td(pk.finishedStock.toStringAsFixed(0), align: pw.TextAlign.right),
        ]));
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'PRODUCT & TIER PRICE CATALOG',
            rightMeta: '${products.length} products',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: rows,
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 3. Product Code128 Barcode & Price Tag Sticker Grid PDF (A4 3x8 = 24-up or 2x6 = 12-up)
  static Future<Uint8List> buildProductBarcodeLabelsPdf({
    required List<BarcodeLabelRequest> labels,
    required BusinessProfile profile,
    int columns = 3,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final brand = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();
    String m(double v) => _money(v, fonts.supportsRupee);

    final expanded = <BarcodeLabelRequest>[];
    for (final req in labels) {
      final count = req.copies.clamp(1, 96);
      for (int i = 0; i < count; i++) {
        expanded.add(req);
      }
    }
    if (expanded.isEmpty) {
      expanded.add(const BarcodeLabelRequest(
        productName: 'Sample SKU',
        packLabel: '500g',
        skuCode: 'OD-SAMPLE-500',
        price: 100,
      ));
    }

    final safeCols = columns.clamp(2, 3);
    final perPage = safeCols == 3 ? 24 : 12;

    for (int offset = 0; offset < expanded.length; offset += perPage) {
      final slice = expanded.skip(offset).take(perPage).toList();
      final gridRows = <pw.TableRow>[];
      for (int i = 0; i < slice.length; i += safeCols) {
        final cells = <pw.Widget>[];
        for (int c = 0; c < safeCols; c++) {
          if (i + c < slice.length) {
            final item = slice[i + c];
            final safeCode = item.skuCode.trim().isEmpty
                ? 'OD-SKU'
                : item.skuCode.trim().replaceAll(RegExp(r'[^A-Za-z0-9\-_]'), '-');
            cells.add(
              pw.Container(
                height: safeCols == 3 ? 90 : 120,
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: _black, width: 0.5),
                ),
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      brand,
                      maxLines: 1,
                      style: pw.TextStyle(
                          fontSize: 6.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _black),
                    ),
                    pw.Text(
                      '${item.productName} (${item.packLabel})',
                      maxLines: 2,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                          fontSize: safeCols == 3 ? 7.5 : 9,
                          fontWeight: pw.FontWeight.bold,
                          color: _black),
                    ),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.code128(),
                      data: safeCode,
                      width: safeCols == 3 ? 130 : 180,
                      height: safeCols == 3 ? 26 : 34,
                      drawText: true,
                      textStyle: const pw.TextStyle(fontSize: 6.5, color: _black),
                    ),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'MRP ${m(item.price)}',
                          style: pw.TextStyle(
                              fontSize: safeCols == 3 ? 8.5 : 10,
                              fontWeight: pw.FontWeight.bold,
                              color: _black),
                        ),
                        pw.Text(
                          item.subtitle.isNotEmpty
                              ? item.subtitle
                              : (item.hsnCode.isNotEmpty ? 'HSN ${item.hsnCode}' : ''),
                          style: const pw.TextStyle(fontSize: 6.5, color: _black),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          } else {
            cells.add(pw.SizedBox());
          }
        }
        gridRows.add(pw.TableRow(children: cells));
      }

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          build: (_) => pw.Table(
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: gridRows,
          ),
        ),
      );
    }
    return pdf.save();
  }

  /// 4. Receivables & Payables Aging Summary A4 PDF
  static Future<Uint8List> buildAgingSummaryPdf({
    required List<CustomerCreditAgingRow> customerAging,
    required List<SupplierPayableAgingRow> supplierAging,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    String m(double v) => _money(v, fonts.supportsRupee);
    final activeRec = customerAging.where((r) => r.totalDue > 0).toList();
    final activePay = supplierAging.where((r) => r.totalDue > 0).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'RECEIVABLES & PAYABLES AGING',
            rightMeta: '${activeRec.length} Customers · ${activePay.length} Suppliers',
          ),
          pw.Text('Customer Receivables Aging',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Customer', align: pw.TextAlign.left),
                _th('0-30d', align: pw.TextAlign.right),
                _th('31-60d', align: pw.TextAlign.right),
                _th('61+d', align: pw.TextAlign.right),
                _th('Total Due', align: pw.TextAlign.right),
                _th('Limit', align: pw.TextAlign.right),
              ]),
              ...activeRec.map((r) => pw.TableRow(children: [
                    _td('${r.customer.name}${r.overLimit ? " [OVER]" : ""}'),
                    _td(m(r.bucket0To30), align: pw.TextAlign.right),
                    _td(m(r.bucket31To60), align: pw.TextAlign.right),
                    _td(m(r.bucket61Plus), align: pw.TextAlign.right),
                    _td(m(r.totalDue), align: pw.TextAlign.right, bold: true),
                    _td(r.customer.creditLimit > 0 ? m(r.customer.creditLimit) : '-', align: pw.TextAlign.right),
                  ])),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text('Supplier Payables Aging',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Supplier', align: pw.TextAlign.left),
                _th('0-30d', align: pw.TextAlign.right),
                _th('31-60d', align: pw.TextAlign.right),
                _th('61+d', align: pw.TextAlign.right),
                _th('Total Payable', align: pw.TextAlign.right),
              ]),
              ...activePay.map((r) => pw.TableRow(children: [
                    _td(r.supplier.name),
                    _td(m(r.bucket0To30), align: pw.TextAlign.right),
                    _td(m(r.bucket31To60), align: pw.TextAlign.right),
                    _td(m(r.bucket61Plus), align: pw.TextAlign.right),
                    _td(m(r.totalDue), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 5. Quotations, Returns & RTO Summary A4 PDF
  static Future<Uint8List> buildReturnsAndRtoSummaryPdf({
    required List<QuotationModel> quotations,
    required List<CreditDebitNoteModel> notes,
    required List<OrderModel> rtoOrders,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'QUOTATIONS, RETURNS & RTO REPORT',
            rightMeta: '${quotations.length} Quotes · ${notes.length} Notes · ${rtoOrders.length} RTO',
          ),
          pw.Text('Quotations (${quotations.length})',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Quote No', align: pw.TextAlign.left),
                _th('Date', align: pw.TextAlign.left),
                _th('Customer', align: pw.TextAlign.left),
                _th('Status', align: pw.TextAlign.left),
                _th('Amount', align: pw.TextAlign.right),
              ]),
              ...quotations.map((q) => pw.TableRow(children: [
                    _td(q.displayQuoteNumber),
                    _td(df.format(q.createdAt)),
                    _td(q.customerName),
                    _td(q.status),
                    _td(m(q.totalAmount), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text('Credit / Debit Notes (${notes.length})',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Note No', align: pw.TextAlign.left),
                _th('Type', align: pw.TextAlign.left),
                _th('Party', align: pw.TextAlign.left),
                _th('Reason', align: pw.TextAlign.left),
                _th('Total', align: pw.TextAlign.right),
              ]),
              ...notes.map((n) => pw.TableRow(children: [
                    _td(n.noteNumber),
                    _td(n.isCreditNote ? 'Credit Note' : 'Debit Note'),
                    _td(n.partyName),
                    _td(n.reason),
                    _td(m(n.totalAmount), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text('RTO Orders (${rtoOrders.length})',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Invoice', align: pw.TextAlign.left),
                _th('Customer', align: pw.TextAlign.left),
                _th('Tracking', align: pw.TextAlign.left),
                _th('Freight Loss', align: pw.TextAlign.right),
              ]),
              ...rtoOrders.map((o) => pw.TableRow(children: [
                    _td(o.displayInvoiceNumber),
                    _td(o.customerName),
                    _td(o.trackingId),
                    _td(m(o.rtoLossCharge), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 6A. Single Purchase Bill Voucher A4 PDF
  static Future<Uint8List> buildPurchaseBillPdf({
    required PurchaseModel purchase,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _reportHeader(
              profile: profile,
              reportTitle: 'PURCHASE BILL VOUCHER',
              rightMeta: 'Bill: ${purchase.billNumber} · ${df.format(purchase.billDate)}',
            ),
            _kvLine('Supplier:', purchase.supplierName),
            if (purchase.supplierGstin.isNotEmpty)
              _kvLine('Supplier GSTIN:', purchase.supplierGstin),
            _kvLine('GST Mode:', '${purchase.gstMode} · POS: ${purchase.placeOfSupply}'),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Item', align: pw.TextAlign.left),
                  _th('HSN', align: pw.TextAlign.center),
                  _th('Qty', align: pw.TextAlign.right),
                  _th('Rate', align: pw.TextAlign.right),
                  _th('Taxable', align: pw.TextAlign.right),
                  _th('GST', align: pw.TextAlign.right),
                  _th('Total', align: pw.TextAlign.right),
                ]),
                ...purchase.items.map((it) => pw.TableRow(children: [
                      _td(it.itemName),
                      _td(it.hsnCode, align: pw.TextAlign.center),
                      _td('${it.qty} ${it.unit}', align: pw.TextAlign.right),
                      _td(m(it.rate), align: pw.TextAlign.right),
                      _td(m(it.taxableAmount), align: pw.TextAlign.right),
                      _td(m(it.taxAmount), align: pw.TextAlign.right),
                      _td(m(it.lineTotal), align: pw.TextAlign.right, bold: true),
                    ])),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 240,
                child: pw.Column(
                  children: [
                    _totalRow('Subtotal Taxable', m(purchase.subtotalTaxable)),
                    if (purchase.isInterState)
                      _totalRow('IGST ITC', m(purchase.igstTotal))
                    else ...[
                      _totalRow('CGST ITC', m(purchase.cgstTotal)),
                      _totalRow('SGST ITC', m(purchase.sgstTotal)),
                    ],
                    if (purchase.otherCharges > 0)
                      _totalRow('Other Charges', m(purchase.otherCharges)),
                    pw.Divider(color: _black, thickness: 1),
                    _totalRow('Grand Total', m(purchase.grandTotal), bold: true, fontSize: 11),
                    _totalRow('Paid Amount', m(purchase.paidAmount)),
                    _totalRow('Balance Due', m(purchase.balanceDue), bold: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// 6B. Purchase Register & ITC Summary A4 PDF
  static Future<Uint8List> buildPurchaseRegisterPdf({
    required List<PurchaseModel> purchases,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final totItc = purchases.fold<double>(0, (s, p) => s + p.totalTax);
    final totGrand = purchases.fold<double>(0, (s, p) => s + p.grandTotal);
    final totDue = purchases.fold<double>(0, (s, p) => s + p.balanceDue);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'PURCHASE & GST ITC REGISTER',
            rightMeta: '${purchases.length} bills',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Bill No', align: pw.TextAlign.left),
                _th('Supplier', align: pw.TextAlign.left),
                _th('GSTIN', align: pw.TextAlign.left),
                _th('Taxable', align: pw.TextAlign.right),
                _th('ITC Tax', align: pw.TextAlign.right),
                _th('Total', align: pw.TextAlign.right),
                _th('Due', align: pw.TextAlign.right),
              ]),
              ...purchases.map((p) => pw.TableRow(children: [
                    _td(df.format(p.billDate)),
                    _td(p.billNumber),
                    _td(p.supplierName),
                    _td(p.supplierGstin),
                    _td(m(p.subtotalTaxable), align: pw.TextAlign.right),
                    _td(m(p.totalTax), align: pw.TextAlign.right),
                    _td(m(p.grandTotal), align: pw.TextAlign.right, bold: true),
                    _td(m(p.balanceDue), align: pw.TextAlign.right),
                  ])),
              pw.TableRow(children: [
                _td('TOTAL', bold: true),
                _td('${purchases.length}', bold: true),
                _td(''),
                _td(''),
                _td(''),
                _td(m(totItc), align: pw.TextAlign.right, bold: true),
                _td(m(totGrand), align: pw.TextAlign.right, bold: true),
                _td(m(totDue), align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 7. Raw Materials, BOM & Production Batches A4 PDF
  static Future<Uint8List> buildRawMaterialsAndBomPdf({
    required List<RawMaterialModel> rawMaterials,
    required List<ProductBomModel> boms,
    required List<ProductionBatchModel> batches,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'RAW MATERIALS, BOM & PRODUCTION REPORT',
            rightMeta: '${rawMaterials.length} Raw · ${boms.length} BOMs · ${batches.length} Batches',
          ),
          pw.Text('Raw Materials Inventory Valuation',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Material', align: pw.TextAlign.left),
                _th('SKU', align: pw.TextAlign.left),
                _th('Stock', align: pw.TextAlign.right),
                _th('Avg Cost', align: pw.TextAlign.right),
                _th('Stock Value', align: pw.TextAlign.right),
              ]),
              ...rawMaterials.map((r) => pw.TableRow(children: [
                    _td('${r.name}${r.isLowStock ? " [LOW]" : ""}'),
                    _td(r.sku),
                    _td('${r.currentStock.toStringAsFixed(2)} ${r.unit}', align: pw.TextAlign.right),
                    _td(m(r.weightedAvgCost), align: pw.TextAlign.right),
                    _td(m(r.stockValue), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
          if (boms.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('BOM Recipes (${boms.length})',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.6),
              children: [
                pw.TableRow(children: [
                  _th('Product / Pack', align: pw.TextAlign.left),
                  _th('Yield', align: pw.TextAlign.right),
                  _th('Overhead', align: pw.TextAlign.right),
                  _th('Ingredients', align: pw.TextAlign.left),
                ]),
                ...boms.map((b) => pw.TableRow(children: [
                      _td('${b.productName} (${b.packLabel})'),
                      _td(b.yieldQty.toStringAsFixed(0), align: pw.TextAlign.right),
                      _td(m(b.overheadCostPerPack), align: pw.TextAlign.right),
                      _td(b.ingredients.map((i) => '${i.rawMaterialName}: ${i.qtyRequired} ${i.unit}').join(', ')),
                    ])),
              ],
            ),
          ],
          if (batches.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Production Batches (${batches.length})',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.6),
              children: [
                pw.TableRow(children: [
                  _th('Date', align: pw.TextAlign.left),
                  _th('Batch No', align: pw.TextAlign.left),
                  _th('Product', align: pw.TextAlign.left),
                  _th('Produced', align: pw.TextAlign.right),
                  _th('Unit COGS', align: pw.TextAlign.right),
                  _th('Total Cost', align: pw.TextAlign.right),
                ]),
                ...batches.map((bt) => pw.TableRow(children: [
                      _td(df.format(bt.productionDate)),
                      _td(bt.batchNumber),
                      _td('${bt.productName} (${bt.packLabel})'),
                      _td(bt.producedQty.toStringAsFixed(0), align: pw.TextAlign.right),
                      _td(m(bt.unitCogs), align: pw.TextAlign.right),
                      _td(m(bt.totalBatchCost), align: pw.TextAlign.right, bold: true),
                    ])),
              ],
            ),
          ],
        ],
      ),
    );
    return pdf.save();
  }

  /// 8. Stock Valuation & Movement Ledger A4 PDF
  static Future<Uint8List> buildStockValuationAndLedgerPdf({
    required List<RawMaterialModel> rawMaterials,
    required List<ProductModel> products,
    required List<StockMovementModel> movements,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final rawVal = rawMaterials.fold<double>(0, (s, r) => s + r.stockValue);
    double finVal = 0;
    for (final p in products) {
      for (final pk in p.packs) {
        finVal += pk.finishedStock * pk.unitCogs;
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'STOCK VALUATION & MOVEMENT LEDGER',
            rightMeta: 'Closing Value: ${m(rawVal + finVal)}',
          ),
          _kvLine('Raw Material Valuation:', m(rawVal)),
          _kvLine('Finished Goods Valuation:', m(finVal)),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Type', align: pw.TextAlign.left),
                _th('Item', align: pw.TextAlign.left),
                _th('Dir', align: pw.TextAlign.center),
                _th('Qty', align: pw.TextAlign.right),
                _th('Value', align: pw.TextAlign.right),
                _th('Source', align: pw.TextAlign.left),
              ]),
              ...movements.take(250).map((mv) => pw.TableRow(children: [
                    _td(df.format(mv.date)),
                    _td(mv.itemType),
                    _td('${mv.itemName}${mv.packLabel.isNotEmpty ? " (${mv.packLabel})" : ""}'),
                    _td(mv.direction, align: pw.TextAlign.center, bold: true),
                    _td('${mv.qty} ${mv.unit}', align: pw.TextAlign.right),
                    _td(m(mv.totalValue), align: pw.TextAlign.right),
                    _td(mv.sourceType),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 9. Cash & Bank Passbook Statement A4 PDF
  static Future<Uint8List> buildCashBankPassbookPdf({
    required List<AccountBalanceSummary> summaries,
    required String accountName,
    required List<PassbookRow> passbookRows,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final totalFunds = summaries.fold<double>(0, (s, a) => s + a.currentBalance);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'CASH & BANK PASSBOOK STATEMENT',
            rightMeta: 'Total Liquid Funds: ${m(totalFunds)}',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Account', align: pw.TextAlign.left),
                _th('Opening', align: pw.TextAlign.right),
                _th('Inflows', align: pw.TextAlign.right),
                _th('Outflows', align: pw.TextAlign.right),
                _th('Current Balance', align: pw.TextAlign.right),
              ]),
              ...summaries.map((s) => pw.TableRow(children: [
                    _td(s.account.name, bold: true),
                    _td(m(s.account.openingBalance), align: pw.TextAlign.right),
                    _td(m(s.orderReceipts + s.otherIncome + s.contraIn), align: pw.TextAlign.right),
                    _td(m(s.expenses + s.purchasePayments + s.payrollOutflows + s.contraOut), align: pw.TextAlign.right),
                    _td(m(s.currentBalance), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text('Passbook Movements: $accountName',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Particulars', align: pw.TextAlign.left),
                _th('Credit (+)', align: pw.TextAlign.right),
                _th('Debit (-)', align: pw.TextAlign.right),
                _th('Balance', align: pw.TextAlign.right),
              ]),
              ...passbookRows.take(250).map((r) => pw.TableRow(children: [
                    _td(df.format(r.date)),
                    _td('${r.title}\n${r.subtitle}'),
                    _td(r.delta > 0 ? m(r.delta) : '-', align: pw.TextAlign.right),
                    _td(r.delta < 0 ? m(r.delta.abs()) : '-', align: pw.TextAlign.right),
                    _td(m(r.runningBalance), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 10. Income & Expense Statement A4 PDF
  static Future<Uint8List> buildIncomeExpenseStatementPdf({
    required List<LedgerEntry> entries,
    required List<CashAccount> accounts,
    List<RecurringExpenseModel> recurring = const [],
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final accMap = {for (final a in accounts) a.id: a.name};
    final totInc = entries.where((e) => e.isIncome).fold<double>(0, (s, e) => s + e.amount);
    final totExp = entries.where((e) => e.isExpense).fold<double>(0, (s, e) => s + e.amount);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'INCOME & EXPENSE VOUCHER STATEMENT',
            rightMeta: 'In: ${m(totInc)} · Out: ${m(totExp)}',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Type', align: pw.TextAlign.left),
                _th('Category / Title', align: pw.TextAlign.left),
                _th('Account', align: pw.TextAlign.left),
                _th('Amount', align: pw.TextAlign.right),
              ]),
              ...entries.map((e) => pw.TableRow(children: [
                    _td(df.format(e.date)),
                    _td(e.type.toUpperCase()),
                    _td('${e.category} — ${e.title}'),
                    _td('${accMap[e.accountId] ?? e.accountId} (${e.paymentMode})'),
                    _td(m(e.amount), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
          if (recurring.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Recurring Expense Schedule (${recurring.length})',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.6),
              children: [
                pw.TableRow(children: [
                  _th('Title', align: pw.TextAlign.left),
                  _th('Frequency', align: pw.TextAlign.left),
                  _th('Next Due', align: pw.TextAlign.left),
                  _th('Amount', align: pw.TextAlign.right),
                ]),
                ...recurring.map((r) => pw.TableRow(children: [
                      _td('${r.title} (${r.category})'),
                      _td(r.frequency.toUpperCase()),
                      _td(df.format(r.nextDueDate)),
                      _td(m(r.amount), align: pw.TextAlign.right, bold: true),
                    ])),
              ],
            ),
          ],
        ],
      ),
    );
    return pdf.save();
  }

  /// 11. Monthly Payroll Register & Advances Summary A4 PDF
  static Future<Uint8List> buildPayrollRegisterPdf({
    required String monthKey,
    required List<StaffSummary> staffSummaries,
    required List<PayrollRunModel> runs,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    String m(double v) => _money(v, fonts.supportsRupee);
    final totNet = runs.fold<double>(0, (s, r) => s + r.netPayable);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'MONTHLY PAYROLL REGISTER ($monthKey)',
            rightMeta: '${runs.length} Staff · Net ${m(totNet)}',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Staff', align: pw.TextAlign.left),
                _th('Base', align: pw.TextAlign.right),
                _th('OT/Bonus', align: pw.TextAlign.right),
                _th('Deductions', align: pw.TextAlign.right),
                _th('Adv Cut', align: pw.TextAlign.right),
                _th('Net Payable', align: pw.TextAlign.right),
                _th('Status', align: pw.TextAlign.center),
              ]),
              ...runs.map((r) => pw.TableRow(children: [
                    _td('${r.staffName} (${r.staffRole})'),
                    _td(m(r.baseSalary), align: pw.TextAlign.right),
                    _td(m(r.overtimeBonus), align: pw.TextAlign.right),
                    _td(m(r.deductions), align: pw.TextAlign.right),
                    _td(m(r.advanceDeducted), align: pw.TextAlign.right),
                    _td(m(r.netPayable), align: pw.TextAlign.right, bold: true),
                    _td(r.status.toUpperCase(), align: pw.TextAlign.center),
                  ])),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text('Staff Advance Balances',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Staff', align: pw.TextAlign.left),
                _th('Advances Given', align: pw.TextAlign.right),
                _th('Recovered + Payroll', align: pw.TextAlign.right),
                _th('Pending Balance', align: pw.TextAlign.right),
              ]),
              ...staffSummaries.map((st) => pw.TableRow(children: [
                    _td(st.staff.name),
                    _td(m(st.advancesGiven), align: pw.TextAlign.right),
                    _td(m(st.advancesRecovered + st.payrollAdvanceDeducted), align: pw.TextAlign.right),
                    _td(m(st.pendingAdvanceBalance), align: pw.TextAlign.right, bold: true),
                  ])),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 12. Analytics, Expiry Alerts & Audit Trail A4 PDF
  static Future<Uint8List> buildAnalyticsAndAuditPdf({
    required List<SkuProfitabilityRow> skuRows,
    required List<PaymentChannelSplitRow> paymentSplit,
    required List<BatchExpiryAlert> expiryAlerts,
    required List<ReorderSuggestion> reorderSuggestions,
    required List<AuditLogEntry> auditLogs,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final dtFmt = DateFormat('dd MMM yy HH:mm');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'SKU ANALYTICS, ALERTS & AUDIT TRAIL',
            rightMeta: '${skuRows.length} SKUs · ${auditLogs.length} Audit Logs',
          ),
          pw.Text('SKU Profitability',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.SizedBox(height: 4),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Product / Pack', align: pw.TextAlign.left),
                _th('Units', align: pw.TextAlign.right),
                _th('Sales', align: pw.TextAlign.right),
                _th('COGS', align: pw.TextAlign.right),
                _th('Profit', align: pw.TextAlign.right),
                _th('Margin', align: pw.TextAlign.right),
              ]),
              ...skuRows.map((r) => pw.TableRow(children: [
                    _td('${r.productName} (${r.packLabel})'),
                    _td('${r.unitsSold}', align: pw.TextAlign.right),
                    _td(m(r.grossSales), align: pw.TextAlign.right),
                    _td(m(r.totalCogs), align: pw.TextAlign.right),
                    _td(m(r.grossProfit), align: pw.TextAlign.right, bold: true),
                    _td('${r.marginPercent.toStringAsFixed(1)}%', align: pw.TextAlign.right),
                  ])),
            ],
          ),
          if (paymentSplit.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Payment Channel Split',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.6),
              children: [
                pw.TableRow(children: [
                  _th('Mode', align: pw.TextAlign.left),
                  _th('Orders', align: pw.TextAlign.right),
                  _th('Collected', align: pw.TextAlign.right),
                ]),
                ...paymentSplit.map((p) => pw.TableRow(children: [
                      _td(p.mode),
                      _td('${p.orderCount}', align: pw.TextAlign.right),
                      _td(m(p.collectedAmount), align: pw.TextAlign.right, bold: true),
                    ])),
              ],
            ),
          ],
          if (auditLogs.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('Recent Audit Trail (${auditLogs.length})',
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _black)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.6),
              children: [
                pw.TableRow(children: [
                  _th('Time', align: pw.TextAlign.left),
                  _th('Actor (Role)', align: pw.TextAlign.left),
                  _th('Action', align: pw.TextAlign.left),
                  _th('Summary', align: pw.TextAlign.left),
                ]),
                ...auditLogs.take(150).map((a) => pw.TableRow(children: [
                      _td(dtFmt.format(a.timestamp)),
                      _td('${a.actorEmail} (${a.actorRole})'),
                      _td(a.action, bold: true),
                      _td(a.summary),
                    ])),
              ],
            ),
          ],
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
          color: _black,
          fontSize: 8.2,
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
          color: _black,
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
              style: pw.TextStyle(
                  fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _black)),
          pw.Expanded(
            child: pw.Text(v,
                style: const pw.TextStyle(fontSize: 8.5, color: _black)),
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
              color: _black,
              fontSize: fontSize,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: _black,
              fontSize: fontSize,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // -------------------- Phase 11 Sale/Purchase Vouchers & Thermal POS PDFs --------------------

  static String _saleDocTitle(String docType) {
    switch (docType) {
      case SaleDocumentModel.typeProforma:
        return 'PROFORMA INVOICE';
      case SaleDocumentModel.typeSaleOrder:
        return 'SALE ORDER';
      case SaleDocumentModel.typeDeliveryChallan:
        return 'DELIVERY CHALLAN';
      default:
        return 'SALE DOCUMENT';
    }
  }

  /// A4 Proforma Invoice / Sale Order / Delivery Challan PDF using the unified commercial layout.
  static Future<Uint8List> buildSaleDocumentPdf({
    required SaleDocumentModel doc,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final malCache = <String, _RenderedTextImg>{};
    final sellerTitle = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    final sellerAddr = _formatSellerAddress(profile);
    final df = DateFormat('dd/MM/yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final hidePrices = doc.isDeliveryChallan && doc.hidePriceOnChallan;

    await _warmCommercialProfileCache(
        malCache, fonts, profile, sellerTitle, sellerAddr);
    await _warmCache(malCache, fonts, [
      (text: doc.customerName, fontSize: 10.2, bold: true, maxWidth: 270, align: pw.TextAlign.left),
      (text: doc.address, fontSize: 8.6, bold: false, maxWidth: 270, align: pw.TextAlign.left),
      for (final item in doc.items)
        (
          text: '${item.productName} (${item.packLabel})',
          fontSize: 8.2,
          bold: false,
          maxWidth: hidePrices ? 260 : 200,
          align: pw.TextAlign.left,
        ),
    ]);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );
    final totalQty = doc.items.fold<int>(0, (s, i) => s + i.quantity);
    final courierLabel = profile.courierName.trim().isNotEmpty
        ? '${profile.courierName.trim()} Courier Charges'
        : 'Delivery Charges';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        build: (_) => [
          _buildCommercialHeader(
            profile: profile,
            fonts: fonts,
            malCache: malCache,
            docTitle: _saleDocTitle(doc.docType),
          ),
          _buildCommercialMetaRibbon(
            leftLabel: 'Doc No.:',
            leftValue: doc.displayDocNumber,
            centerLabel: 'Date:',
            centerValue: df.format(doc.docDate),
            rightLabel: doc.isDeliveryChallan ? 'Dispatch Date:' : 'Due Date:',
            rightValue: df.format(doc.dueDate),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      doc.isDeliveryChallan ? 'CONSIGNEE / DELIVER TO' : 'BILL TO',
                      style: pw.TextStyle(
                        fontSize: 8.4,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    _pdfText(
                      doc.customerName,
                      fonts: fonts,
                      malCache: malCache,
                      fontSize: 10.2,
                      bold: true,
                      maxWidth: 270,
                    ),
                    if (doc.phone.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 1.5),
                        child: pw.Text(
                          'Mobile: ${doc.phone}',
                          style: const pw.TextStyle(fontSize: 8.6, color: _black),
                        ),
                      ),
                    if (doc.address.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: _pdfText(
                          doc.address,
                          fonts: fonts,
                          malCache: malCache,
                          fontSize: 8.6,
                          maxWidth: 270,
                        ),
                      ),
                    if (doc.customerGstin.trim().isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(
                          'GSTIN: ${doc.customerGstin.trim().toUpperCase()}',
                          style: pw.TextStyle(
                            fontSize: 8.2,
                            fontWeight: pw.FontWeight.bold,
                            color: _black,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (doc.sourceDocNumber.isNotEmpty)
                      pw.Text(
                        'Source Ref: ${doc.sourceDocNumber}',
                        style: const pw.TextStyle(fontSize: 8.2, color: _mutedInk),
                      ),
                    if (doc.isDeliveryChallan && doc.transporterName.isNotEmpty)
                      pw.Text(
                        'Transporter: ${doc.transporterName}',
                        style: const pw.TextStyle(fontSize: 8.2, color: _black),
                      ),
                    if (doc.isDeliveryChallan && doc.vehicleNumber.isNotEmpty)
                      pw.Text(
                        'Vehicle No: ${doc.vehicleNumber}',
                        style: pw.TextStyle(
                          fontSize: 8.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                    if (!doc.isDeliveryChallan)
                      pw.Text(
                        'Pricing Tier: ${doc.pricingTier.toUpperCase()}',
                        style: const pw.TextStyle(fontSize: 8.0, color: _mutedInk),
                      ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Table(
            border: const pw.TableBorder(
              top: pw.BorderSide(color: _black, width: 1.2),
              bottom: pw.BorderSide(color: _black, width: 1.2),
              horizontalInside: pw.BorderSide(color: _subtleRule, width: 0.45),
            ),
            columnWidths: hidePrices
                ? const {
                    0: pw.FixedColumnWidth(26),
                    1: pw.FlexColumnWidth(4),
                    2: pw.FixedColumnWidth(64),
                    3: pw.FixedColumnWidth(50),
                  }
                : const {
                    0: pw.FixedColumnWidth(22),
                    1: pw.FlexColumnWidth(3),
                    2: pw.FixedColumnWidth(46),
                    3: pw.FixedColumnWidth(32),
                    4: pw.FixedColumnWidth(58),
                    5: pw.FixedColumnWidth(44),
                    6: pw.FixedColumnWidth(64),
                  },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _black, width: 1.2),
                  ),
                ),
                children: hidePrices
                    ? [
                        _commercialTh('#'),
                        _commercialTh('ITEMS', align: pw.TextAlign.left),
                        _commercialTh('HSN'),
                        _commercialTh('QTY.'),
                      ]
                    : [
                        _commercialTh('#'),
                        _commercialTh('ITEMS', align: pw.TextAlign.left),
                        _commercialTh('HSN'),
                        _commercialTh('QTY.'),
                        _commercialTh('RATE', align: pw.TextAlign.right),
                        _commercialTh('GST%', align: pw.TextAlign.right),
                        _commercialTh('AMOUNT', align: pw.TextAlign.right),
                      ],
              ),
              ...doc.items.asMap().entries.map((e) {
                final it = e.value;
                return pw.TableRow(
                  children: hidePrices
                      ? [
                          _commercialTd('${e.key + 1}',
                              align: pw.TextAlign.center),
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 4, vertical: 5.5),
                            child: _pdfText(
                              '${it.productName} (${it.packLabel})',
                              fonts: fonts,
                              malCache: malCache,
                              fontSize: 8.2,
                              maxWidth: 260,
                            ),
                          ),
                          _commercialTd(it.hsnCode.isEmpty ? '-' : it.hsnCode,
                              align: pw.TextAlign.center),
                          _commercialTd('${it.quantity}',
                              align: pw.TextAlign.center, bold: true),
                        ]
                      : [
                          _commercialTd('${e.key + 1}',
                              align: pw.TextAlign.center),
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 4, vertical: 5.5),
                            child: _pdfText(
                              '${it.productName} (${it.packLabel})',
                              fonts: fonts,
                              malCache: malCache,
                              fontSize: 8.2,
                              maxWidth: 200,
                            ),
                          ),
                          _commercialTd(it.hsnCode.isEmpty ? '-' : it.hsnCode,
                              align: pw.TextAlign.center),
                          _commercialTd('${it.quantity}',
                              align: pw.TextAlign.center),
                          _commercialTd(m(it.unitPrice),
                              align: pw.TextAlign.right),
                          _commercialTd('${it.gstPercent.toStringAsFixed(0)}%',
                              align: pw.TextAlign.right),
                          _commercialTd(m(it.lineSubtotal),
                              align: pw.TextAlign.right, bold: true),
                        ],
                );
              }),
            ],
          ),
          pw.Container(height: 1.8, color: _black),
          pw.Container(
            color: _ribbonFill,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    hidePrices ? 'TOTAL QUANTITY' : 'SUBTOTAL',
                    style: pw.TextStyle(
                      fontSize: 8.6,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ),
                pw.SizedBox(
                  width: 52,
                  child: pw.Text(
                    '$totalQty',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 8.6,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                ),
                if (!hidePrices)
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      m(doc.subtotal),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: 8.8,
                        fontWeight: pw.FontWeight.bold,
                        color: _black,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 52,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 16),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (!hidePrices) ...[
                        _buildCommercialBankBlock(
                          profile: profile,
                          fonts: fonts,
                          malCache: malCache,
                        ),
                        if (doc.docType == SaleDocumentModel.typeProforma)
                          _buildCommercialQrBlock(
                            profile: profile,
                            amount: doc.totalAmount,
                            note: 'Proforma ${doc.displayDocNumber}',
                            trRef: doc.displayDocNumber,
                          ),
                      ],
                      _buildCommercialTermsBlock(
                        profile: profile,
                        fonts: fonts,
                        malCache: malCache,
                        extraNote: hidePrices
                            ? '${doc.notes.trim().isNotEmpty ? "${doc.notes.trim()} · " : ""}Delivery Challan issued for goods movement only (Prices hidden).'
                            : doc.notes,
                      ),
                    ],
                  ),
                ),
              ),
              pw.Expanded(
                flex: 48,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (!hidePrices) ...[
                      _totalRow('Taxable Value', m(doc.taxableSubtotal),
                          fontSize: 8.8),
                      if (doc.totalTax > 0)
                        _totalRow('Total GST', m(doc.totalTax), fontSize: 8.8),
                      if (doc.discountAmount > 0)
                        _totalRow('Discount', '-${m(doc.discountAmount)}',
                            fontSize: 8.8),
                      _totalRow(
                        courierLabel,
                        doc.deliveryCharge <= 0
                            ? 'FREE'
                            : m(doc.deliveryCharge),
                        fontSize: 8.8,
                      ),
                      pw.Divider(color: _subtleRule, thickness: 0.7),
                      _totalRow(
                        'Total Amount',
                        m(doc.totalAmount),
                        bold: true,
                        fontSize: 10.5,
                      ),
                      pw.SizedBox(height: 8),
                      pw.Text(
                        'Total Amount (in words)',
                        style: pw.TextStyle(
                          fontSize: 8.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                        textAlign: pw.TextAlign.right,
                      ),
                      pw.SizedBox(height: 1.5),
                      pw.Text(
                        _amountInWords(doc.totalAmount),
                        style: const pw.TextStyle(fontSize: 8.4, color: _black),
                        textAlign: pw.TextAlign.right,
                      ),
                    ] else ...[
                      pw.Text(
                        'Receiver Signature',
                        style: pw.TextStyle(
                          fontSize: 8.6,
                          fontWeight: pw.FontWeight.bold,
                          color: _black,
                        ),
                      ),
                      pw.SizedBox(height: 28),
                      pw.Container(width: 140, height: 0.7, color: _subtleRule),
                    ],
                    pw.SizedBox(height: 18),
                    _buildCommercialSignatureBlock(
                      profile: profile,
                      fonts: fonts,
                      malCache: malCache,
                      sellerTitle: sellerTitle,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// Sale Documents Register A4 PDF.
  static Future<Uint8List> buildSaleDocumentsRegisterPdf({
    required String docType,
    required List<SaleDocumentModel> docs,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final tot = docs.fold<double>(0, (s, d) => s + d.totalAmount);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: '${_saleDocTitle(docType)} REGISTER',
            rightMeta: '${docs.length} documents',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Doc No', align: pw.TextAlign.left),
                _th('Customer', align: pw.TextAlign.left),
                _th('Items', align: pw.TextAlign.center),
                _th('Status', align: pw.TextAlign.center),
                _th('Amount', align: pw.TextAlign.right),
              ]),
              ...docs.map((d) => pw.TableRow(children: [
                    _td(df.format(d.docDate)),
                    _td(d.displayDocNumber, bold: true),
                    _td(d.customerName),
                    _td('${d.items.length}', align: pw.TextAlign.center),
                    _td(d.status, align: pw.TextAlign.center),
                    _td(m(d.totalAmount), align: pw.TextAlign.right, bold: true),
                  ])),
              pw.TableRow(children: [
                _td('TOTAL', bold: true),
                _td('${docs.length}', bold: true),
                _td(''),
                _td(''),
                _td(''),
                _td(m(tot), align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// A4 Purchase Order PDF.
  static Future<Uint8List> buildPurchaseOrderPdf({
    required PurchaseOrderModel po,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _reportHeader(
              profile: profile,
              reportTitle: 'PURCHASE ORDER',
              rightMeta: 'PO No: ${po.displayPoNumber} · ${df.format(po.poDate)}',
            ),
            _kvLine('Vendor / Supplier:', po.supplierName),
            if (po.supplierGstin.isNotEmpty)
              _kvLine('Supplier GSTIN:', po.supplierGstin),
            _kvLine('Expected Delivery:', df.format(po.expectedDate)),
            _kvLine('Status:', po.status),
            pw.SizedBox(height: 8),
            pw.Table(
              border: pw.TableBorder.all(color: _black, width: 0.7),
              children: [
                pw.TableRow(children: [
                  _th('Item', align: pw.TextAlign.left),
                  _th('HSN', align: pw.TextAlign.center),
                  _th('Qty', align: pw.TextAlign.right),
                  _th('Rate', align: pw.TextAlign.right),
                  _th('Taxable', align: pw.TextAlign.right),
                  _th('GST', align: pw.TextAlign.right),
                  _th('Total', align: pw.TextAlign.right),
                ]),
                ...po.items.map((it) => pw.TableRow(children: [
                      _td(it.itemName),
                      _td(it.hsnCode, align: pw.TextAlign.center),
                      _td('${it.qty} ${it.unit}', align: pw.TextAlign.right),
                      _td(m(it.rate), align: pw.TextAlign.right),
                      _td(m(it.taxableAmount), align: pw.TextAlign.right),
                      _td(m(it.taxAmount), align: pw.TextAlign.right),
                      _td(m(it.lineTotal), align: pw.TextAlign.right, bold: true),
                    ])),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 230,
                child: pw.Column(
                  children: [
                    _totalRow('Subtotal Taxable', m(po.subtotalTaxable)),
                    if (po.isInterState)
                      _totalRow('IGST', m(po.igstTotal))
                    else ...[
                      _totalRow('CGST', m(po.cgstTotal)),
                      _totalRow('SGST', m(po.sgstTotal)),
                    ],
                    if (po.otherCharges > 0)
                      _totalRow('Freight / Charges', m(po.otherCharges)),
                    pw.Divider(color: _black, thickness: 1),
                    _totalRow('PO Grand Total', m(po.grandTotal),
                        bold: true, fontSize: 11),
                  ],
                ),
              ),
            ),
            if (po.notes.trim().isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Text('Terms / Notes: ${po.notes.trim()}',
                  style: const pw.TextStyle(fontSize: 8.5, color: _black)),
            ],
            pw.Spacer(),
            pw.Divider(color: _black, thickness: 0.7),
            pw.Text('Authorized Signatory',
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                    fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _black)),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// Purchase Orders Register A4 PDF.
  static Future<Uint8List> buildPurchaseOrdersRegisterPdf({
    required List<PurchaseOrderModel> pos,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final tot = pos.fold<double>(0, (s, p) => s + p.grandTotal);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: 'PURCHASE ORDER REGISTER',
            rightMeta: '${pos.length} POs',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('PO No', align: pw.TextAlign.left),
                _th('Supplier', align: pw.TextAlign.left),
                _th('Expected', align: pw.TextAlign.left),
                _th('Status', align: pw.TextAlign.center),
                _th('Grand Total', align: pw.TextAlign.right),
              ]),
              ...pos.map((p) => pw.TableRow(children: [
                    _td(df.format(p.poDate)),
                    _td(p.displayPoNumber, bold: true),
                    _td(p.supplierName),
                    _td(df.format(p.expectedDate)),
                    _td(p.status, align: pw.TextAlign.center),
                    _td(m(p.grandTotal), align: pw.TextAlign.right, bold: true),
                  ])),
              pw.TableRow(children: [
                _td('TOTAL', bold: true),
                _td('${pos.length}', bold: true),
                _td(''),
                _td(''),
                _td(''),
                _td(m(tot), align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// A4 Payment Receipt (Payment-In) or Payment Advice (Payment-Out) PDF.
  static Future<Uint8List> buildPaymentVoucherPdf({
    required PaymentVoucherModel voucher,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final title = voucher.isPaymentIn
        ? 'PAYMENT RECEIPT (PAYMENT-IN)'
        : 'PAYMENT ADVICE (PAYMENT-OUT)';

    final voucherQr = voucher.isPaymentIn
        ? _pdfQrBox(
            profile,
            note: 'Payment Ref ${voucher.displayVoucherNumber}',
            trRef: voucher.displayVoucherNumber,
            size: 56,
          )
        : null;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _reportHeader(
              profile: profile,
              reportTitle: title,
              rightMeta:
                  'Voucher: ${voucher.displayVoucherNumber} · ${df.format(voucher.date)}',
            ),
            _kvLine(
                voucher.isPaymentIn ? 'Received From:' : 'Paid To:',
                voucher.partyName),
            if (voucher.partyPhone.isNotEmpty)
              _kvLine('Phone:', voucher.partyPhone),
            if (voucher.partyGstin.isNotEmpty)
              _kvLine('Party GSTIN:', voucher.partyGstin),
            _kvLine('Payment Mode:', voucher.paymentMode),
            if (voucher.referenceNo.isNotEmpty)
              _kvLine('Reference / UTR:', voucher.referenceNo),
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _black, width: 0.9),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    voucher.isPaymentIn
                        ? 'Total Amount Received'
                        : 'Total Amount Paid',
                    style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _black),
                  ),
                  pw.Text(
                    m(voucher.totalAmount),
                    style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: _black),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            if (voucher.allocations.isNotEmpty) ...[
              pw.Text(
                'Bill-by-Bill Settlement Breakdown:',
                style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _black),
              ),
              pw.SizedBox(height: 4),
              pw.Table(
                border: pw.TableBorder.all(color: _black, width: 0.6),
                children: [
                  pw.TableRow(children: [
                    _th('Bill / Invoice No', align: pw.TextAlign.left),
                    _th('Bill Date', align: pw.TextAlign.left),
                    _th('Bill Total', align: pw.TextAlign.right),
                    _th('Settled Amount', align: pw.TextAlign.right),
                  ]),
                  ...voucher.allocations.map((a) => pw.TableRow(children: [
                        _td(a.billNumber, bold: true),
                        _td(df.format(a.billDate)),
                        _td(m(a.billTotal), align: pw.TextAlign.right),
                        _td(m(a.allocatedAmount),
                            align: pw.TextAlign.right, bold: true),
                      ])),
                ],
              ),
              pw.SizedBox(height: 8),
            ],
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 220,
                child: pw.Column(
                  children: [
                    _totalRow('Allocated to Bills', m(voucher.allocatedAmount)),
                    _totalRow(
                        'Unallocated / Advance', m(voucher.advanceAmount)),
                  ],
                ),
              ),
            ),
            if (voucher.notes.trim().isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Text('Notes: ${voucher.notes.trim()}',
                  style: const pw.TextStyle(fontSize: 8.5, color: _black)),
            ],
            pw.Spacer(),
            if (voucherQr != null) ...[
              pw.Align(alignment: pw.Alignment.centerLeft, child: voucherQr),
              pw.SizedBox(height: 8),
            ],
            pw.Divider(color: _black, thickness: 0.7),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Party Signature',
                    style: const pw.TextStyle(fontSize: 8.2, color: _black)),
                pw.Text('Authorized Signatory',
                    style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _black)),
              ],
            ),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// Payment Vouchers Register A4 PDF.
  static Future<Uint8List> buildPaymentVouchersRegisterPdf({
    required String voucherType,
    required List<PaymentVoucherModel> vouchers,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
    );
    final df = DateFormat('dd MMM yy');
    String m(double v) => _money(v, fonts.supportsRupee);
    final tot = vouchers.fold<double>(0, (s, v) => s + v.totalAmount);
    final isIn = voucherType == PaymentVoucherModel.typeIn;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        build: (_) => [
          _reportHeader(
            profile: profile,
            reportTitle: isIn ? 'PAYMENT-IN REGISTER' : 'PAYMENT-OUT REGISTER',
            rightMeta: '${vouchers.length} vouchers',
          ),
          pw.Table(
            border: pw.TableBorder.all(color: _black, width: 0.6),
            children: [
              pw.TableRow(children: [
                _th('Date', align: pw.TextAlign.left),
                _th('Voucher No', align: pw.TextAlign.left),
                _th('Party', align: pw.TextAlign.left),
                _th('Mode', align: pw.TextAlign.center),
                _th('Allocated', align: pw.TextAlign.right),
                _th('Advance', align: pw.TextAlign.right),
                _th('Total', align: pw.TextAlign.right),
              ]),
              ...vouchers.map((v) => pw.TableRow(children: [
                    _td(df.format(v.date)),
                    _td(v.displayVoucherNumber, bold: true),
                    _td(v.partyName),
                    _td(v.paymentMode, align: pw.TextAlign.center),
                    _td(m(v.allocatedAmount), align: pw.TextAlign.right),
                    _td(m(v.advanceAmount), align: pw.TextAlign.right),
                    _td(m(v.totalAmount), align: pw.TextAlign.right, bold: true),
                  ])),
              pw.TableRow(children: [
                _td('TOTAL', bold: true),
                _td('${vouchers.length}', bold: true),
                _td(''),
                _td(''),
                _td(''),
                _td(''),
                _td(m(tot), align: pw.TextAlign.right, bold: true),
              ]),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }

  /// 58mm / 80mm Thermal POS Receipt PDF.
  static Future<Uint8List> buildThermalPosReceiptPdf({
    required OrderModel order,
    required BusinessProfile profile,
    int paperWidthMm = 80,
  }) async {
    final fonts = await _loadFonts();
    final is58 = paperWidthMm <= 60;
    final pageW = (is58 ? 58.0 : 80.0) * PdfPageFormat.mm;
    final splitCount = order.paymentBreakdown.length;
    final thermalLogo = _pdfLogoBox(profile, size: is58 ? 24 : 30);
    final thermalQr = _pdfQrBox(
      profile,
      amount: order.balanceDue > 0.01 ? order.balanceDue : null,
      note: 'Bill ${order.displayInvoiceNumber}',
      trRef: order.displayInvoiceNumber,
      size: is58 ? 50 : 62,
      compact: true,
    );
    final extraLines =
        (profile.gstin.isNotEmpty ? 14.0 : 0.0) +
        splitCount * 12.0 +
        (thermalLogo != null ? 32.0 : 0.0) +
        (thermalQr != null ? (is58 ? 82.0 : 96.0) : 0.0);
    final pageH =
        (250.0 + order.items.length * 26.0 + extraLines).clamp(260.0, 2400.0);
    final margin = is58 ? 5.0 : 8.0;
    final fTitle = is58 ? 10.0 : 12.0;
    final fBody = is58 ? 7.2 : 8.2;
    final fSmall = is58 ? 6.5 : 7.4;

    final sellerTitle = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();
    final df = DateFormat('dd/MM/yy hh:mm a');
    String m(double v) => _money(v, fonts.supportsRupee);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(pageW, pageH, marginAll: margin),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (thermalLogo != null) ...[
              pw.Center(child: thermalLogo),
              pw.SizedBox(height: 3),
            ],
            pw.Text(
              sellerTitle.toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: fTitle,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
            if (profile.businessAddress.trim().isNotEmpty)
              pw.Text(
                profile.businessAddress.trim().replaceAll('\n', ', '),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: fSmall, color: _black),
              ),
            if (profile.gstin.trim().isNotEmpty)
              pw.Text(
                'GSTIN: ${profile.gstin.trim().toUpperCase()}',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: fSmall, color: _black),
              ),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Bill: ${order.displayInvoiceNumber}',
                    style: pw.TextStyle(
                        fontSize: fBody,
                        fontWeight: pw.FontWeight.bold,
                        color: _black)),
                pw.Text(df.format(order.createdAt),
                    style: pw.TextStyle(fontSize: fSmall, color: _black)),
              ],
            ),
            pw.Text(
              'Customer: ${order.customerName}${order.phone.isNotEmpty ? " (${order.phone})" : ""}',
              style: pw.TextStyle(fontSize: fBody, color: _black),
            ),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            pw.Row(
              children: [
                pw.Expanded(
                  flex: 4,
                  child: pw.Text('Item',
                      style: pw.TextStyle(
                          fontSize: fSmall,
                          fontWeight: pw.FontWeight.bold,
                          color: _black)),
                ),
                pw.SizedBox(
                  width: is58 ? 20 : 26,
                  child: pw.Text('Qty',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                          fontSize: fSmall,
                          fontWeight: pw.FontWeight.bold,
                          color: _black)),
                ),
                pw.SizedBox(
                  width: is58 ? 40 : 48,
                  child: pw.Text('Amt',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                          fontSize: fSmall,
                          fontWeight: pw.FontWeight.bold,
                          color: _black)),
                ),
              ],
            ),
            pw.SizedBox(height: 3),
            ...order.items.map((it) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 3),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            flex: 4,
                            child: pw.Text(
                              '${it.productName} (${it.packLabel})',
                              style: pw.TextStyle(fontSize: fBody, color: _black),
                            ),
                          ),
                          pw.SizedBox(
                            width: is58 ? 20 : 26,
                            child: pw.Text('${it.quantity}',
                                textAlign: pw.TextAlign.center,
                                style: pw.TextStyle(fontSize: fBody, color: _black)),
                          ),
                          pw.SizedBox(
                            width: is58 ? 40 : 48,
                            child: pw.Text(m(it.lineSubtotal),
                                textAlign: pw.TextAlign.right,
                                style: pw.TextStyle(
                                    fontSize: fBody,
                                    fontWeight: pw.FontWeight.bold,
                                    color: _black)),
                          ),
                        ],
                      ),
                      pw.Text(
                        '  @ ${m(it.unitPrice)}${it.gstPercent > 0 ? " · GST ${it.gstPercent.toStringAsFixed(0)}%" : ""}',
                        style: pw.TextStyle(fontSize: fSmall, color: _black),
                      ),
                    ],
                  ),
                )),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            if (order.taxableSubtotal > 0)
              _totalRow('Taxable', m(order.taxableSubtotal), fontSize: fSmall),
            if (order.totalTax > 0)
              _totalRow('GST Total', m(order.totalTax), fontSize: fSmall),
            if (order.discountAmount > 0)
              _totalRow('Discount', '-${m(order.discountAmount)}', fontSize: fSmall),
            if (order.deliveryCharge > 0)
              _totalRow('Delivery', m(order.deliveryCharge), fontSize: fSmall),
            pw.Divider(color: _black, thickness: 0.8),
            _totalRow('GRAND TOTAL', m(order.totalAmount),
                bold: true, fontSize: fTitle),
            _totalRow('Paid (${order.paymentMode})', m(order.effectivePaidAmount),
                fontSize: fBody),
            if (order.paymentBreakdown.isNotEmpty)
              ...order.paymentBreakdown.entries.map((e) => _totalRow(
                    '  ${e.key}',
                    m(e.value),
                    fontSize: fSmall,
                  )),
            if (order.balanceDue > 0.01)
              _totalRow('Balance Due', m(order.balanceDue),
                  bold: true, fontSize: fBody),
            if (thermalQr != null) ...[
              pw.SizedBox(height: 6),
              pw.Center(child: thermalQr),
            ],
            pw.SizedBox(height: 6),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            pw.Text(
              'Thank you for your business!',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  fontSize: fBody,
                  fontWeight: pw.FontWeight.bold,
                  color: _black),
            ),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// 58mm / 80mm Thermal Payment Receipt / Advice PDF.
  static Future<Uint8List> buildThermalPaymentVoucherPdf({
    required PaymentVoucherModel voucher,
    required BusinessProfile profile,
    int paperWidthMm = 80,
  }) async {
    final fonts = await _loadFonts();
    final is58 = paperWidthMm <= 60;
    final pageW = (is58 ? 58.0 : 80.0) * PdfPageFormat.mm;
    final thermalLogo = _pdfLogoBox(profile, size: is58 ? 22 : 28);
    final thermalQr = voucher.isPaymentIn
        ? _pdfQrBox(
            profile,
            note: 'Payment ${voucher.displayVoucherNumber}',
            trRef: voucher.displayVoucherNumber,
            size: is58 ? 48 : 58,
            compact: true,
          )
        : null;
    final pageH = (210.0 +
            voucher.allocations.length * 14.0 +
            (thermalLogo != null ? 30.0 : 0.0) +
            (thermalQr != null ? (is58 ? 78.0 : 90.0) : 0.0))
        .clamp(220.0, 1400.0);
    final margin = is58 ? 5.0 : 8.0;
    final fTitle = is58 ? 10.0 : 12.0;
    final fBody = is58 ? 7.2 : 8.2;
    final fSmall = is58 ? 6.5 : 7.4;

    final sellerTitle = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();
    final df = DateFormat('dd MMM yyyy');
    String m(double v) => _money(v, fonts.supportsRupee);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(pageW, pageH, marginAll: margin),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (thermalLogo != null) ...[
              pw.Center(child: thermalLogo),
              pw.SizedBox(height: 3),
            ],
            pw.Text(
              sellerTitle.toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  fontSize: fTitle,
                  fontWeight: pw.FontWeight.bold,
                  color: _black),
            ),
            pw.Text(
              voucher.isPaymentIn ? 'PAYMENT RECEIPT' : 'PAYMENT VOUCHER',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                  fontSize: fBody,
                  fontWeight: pw.FontWeight.bold,
                  color: _black),
            ),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            _totalRow('Voucher:', voucher.displayVoucherNumber, fontSize: fBody),
            _totalRow('Date:', df.format(voucher.date), fontSize: fSmall),
            _totalRow('Party:', voucher.partyName, fontSize: fBody),
            _totalRow('Mode:', voucher.paymentMode, fontSize: fSmall),
            if (voucher.referenceNo.isNotEmpty)
              _totalRow('Ref:', voucher.referenceNo, fontSize: fSmall),
            pw.Divider(color: _black, thickness: 0.7, borderStyle: pw.BorderStyle.dashed),
            if (voucher.allocations.isNotEmpty) ...[
              pw.Text('Adjusted Bills:',
                  style: pw.TextStyle(
                      fontSize: fSmall,
                      fontWeight: pw.FontWeight.bold,
                      color: _black)),
              ...voucher.allocations.map((a) => _totalRow(
                    '  ${a.billNumber}',
                    m(a.allocatedAmount),
                    fontSize: fSmall,
                  )),
              pw.Divider(color: _black, thickness: 0.6),
            ],
            _totalRow(
              voucher.isPaymentIn ? 'RECEIVED' : 'PAID',
              m(voucher.totalAmount),
              bold: true,
              fontSize: fTitle,
            ),
            if (voucher.advanceAmount > 0)
              _totalRow('On Account / Advance', m(voucher.advanceAmount),
                  fontSize: fSmall),
            if (thermalQr != null) ...[
              pw.SizedBox(height: 6),
              pw.Center(child: thermalQr),
            ],
            pw.SizedBox(height: 8),
            pw.Text('Thank you',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: fSmall, color: _black)),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  /// A4 Inter-Unit Stock Transfer & Dispatch Slip PDF.
  static Future<Uint8List> buildStockTransferSlipPdf({
    required StockTransferModel transfer,
    required BusinessProfile profile,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.regular,
        bold: fonts.bold,
        fontFallback: fonts.fallback,
      ),
    );
    final df = DateFormat('dd MMM yyyy, hh:mm a');
    final sellerTitle = profile.brandName.trim().isNotEmpty
        ? profile.brandName.trim()
        : profile.legalName.trim();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    sellerTitle.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  if (profile.gstin.trim().isNotEmpty)
                    pw.Text(
                      'GSTIN: ${profile.gstin.trim()}',
                      style: const pw.TextStyle(fontSize: 9, color: _black),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'STOCK TRANSFER SLIP',
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  pw.Text(
                    'No: ${transfer.transferNumber.isNotEmpty ? transfer.transferNumber : transfer.id}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: _black,
                    ),
                  ),
                  pw.Text(
                    'Date: ${df.format(transfer.createdAt)}',
                    style: const pw.TextStyle(fontSize: 9, color: _black),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.7),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('FROM UNIT',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(transfer.fromUnitName,
                          style: pw.TextStyle(
                              fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('TO UNIT',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(transfer.toUnitName,
                          style: pw.TextStyle(
                              fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('STATUS',
                          style: pw.TextStyle(
                              fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(transfer.status.toUpperCase(),
                          style: pw.TextStyle(
                              fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (transfer.vehicleOrCourier.trim().isNotEmpty ||
              transfer.driverName.trim().isNotEmpty ||
              transfer.createdByEmail.trim().isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              'Vehicle/Courier: ${transfer.vehicleOrCourier}${transfer.driverName.isNotEmpty ? " · Driver: ${transfer.driverName}" : ""}${transfer.createdByEmail.isNotEmpty ? " · By: ${transfer.createdByEmail}" : ""}',
              style: const pw.TextStyle(fontSize: 9.5, color: _black),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle:
                pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.grey200),
            headers: ['#', 'Item & Pack', 'Dispatched', 'Received', 'Shortage'],
            data: transfer.items.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final it = entry.value;
              return [
                '$idx',
                '${it.productName} (${it.packLabel})',
                it.dispatchedQty.toStringAsFixed(0),
                it.receivedQty.toStringAsFixed(0),
                it.shortageQty.toStringAsFixed(0),
              ];
            }).toList(),
          ),
          if (transfer.notes.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Notes: ${transfer.notes.trim()}',
                style: const pw.TextStyle(fontSize: 9.5)),
          ],
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Dispatched Signatory: __________________',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Received Signatory: __________________',
                  style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    return pdf.save();
  }
}

