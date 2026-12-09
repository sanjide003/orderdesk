import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';
import '../models/business_profile.dart';
import '../services/app_strings.dart';
import '../services/file_export_bridge.dart';
import '../services/ui_helpers.dart';

class BrandMediaHelper {
  /// Resizes an uploaded PNG/JPG image so it fits cleanly inside Firestore (<= ~120 KB Base64)
  /// without blurring on logos or QR scans.
  static Uint8List? encodeAndResizeImage(
    Uint8List rawBytes, {
    int maxDimension = 320,
    bool preferPng = false,
  }) {
    if (rawBytes.isEmpty) return null;
    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return null;
      img.Image processed = decoded;
      if (decoded.width > maxDimension || decoded.height > maxDimension) {
        processed = decoded.width >= decoded.height
            ? img.copyResize(
                decoded,
                width: maxDimension,
                interpolation: img.Interpolation.average,
              )
            : img.copyResize(
                decoded,
                height: maxDimension,
                interpolation: img.Interpolation.average,
              );
      }

      if (preferPng || processed.hasAlpha) {
        final pngBytes = Uint8List.fromList(img.encodePng(processed, level: 6));
        if (pngBytes.lengthInBytes <= 130000) {
          return pngBytes;
        }
      }

      // High-quality JPEG compact fallback
      final jpgBytes = Uint8List.fromList(img.encodeJpg(processed, quality: 86));
      if (jpgBytes.lengthInBytes <= 140000) {
        return jpgBytes;
      }
      return Uint8List.fromList(img.encodeJpg(processed, quality: 72));
    } catch (_) {
      return null;
    }
  }

  static String encodeBase64(Uint8List bytes) => base64Encode(bytes);

  static bool isPngBytes(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47;

  static bool isJpegBytes(Uint8List bytes) =>
      bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;

  /// Detects actual container format so WhatsApp receives an accurate extension & MIME type.
  static ({String ext, String mimeType}) detectImageFormat(Uint8List bytes) {
    if (isJpegBytes(bytes)) {
      return (ext: 'jpg', mimeType: 'image/jpeg');
    }
    return (ext: 'png', mimeType: 'image/png');
  }

  /// Ensures bytes are valid PNG or JPEG; transcodes any other format (e.g. WebP) to PNG.
  static Uint8List ensureShareableImageBytes(Uint8List bytes) {
    if (bytes.isEmpty) return bytes;
    if (isPngBytes(bytes) || isJpegBytes(bytes)) return bytes;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        return Uint8List.fromList(img.encodePng(decoded));
      }
    } catch (_) {}
    return bytes;
  }

  /// Composes a single crisp Branded Payment Card PNG containing Brand Logo + Payment QR
  /// so WhatsApp receives one unified image along with the full formatted caption text.
  static Uint8List composeLogoAndQrCardPng({
    required Uint8List logoBytes,
    required Uint8List qrBytes,
    int widthPx = 480,
  }) {
    try {
      final logoImg = img.decodeImage(logoBytes);
      final qrImg = img.decodeImage(qrBytes);
      if (qrImg == null) return ensureShareableImageBytes(qrBytes);
      if (logoImg == null) return ensureShareableImageBytes(qrBytes);

      const pad = 28;
      const topAccentH = 8;
      const maxLogoH = 92;
      const maxLogoW = 240;
      const gap = 18;
      final qrTargetSize = widthPx - pad * 2;

      final logoScale = math.min(
        maxLogoW / math.max(1, logoImg.width),
        maxLogoH / math.max(1, logoImg.height),
      );
      final resizedLogo = img.copyResize(
        logoImg,
        width: math.max(24, (logoImg.width * logoScale).round()),
        height: math.max(24, (logoImg.height * logoScale).round()),
        interpolation: img.Interpolation.average,
      );

      final resizedQr = img.copyResize(
        qrImg,
        width: qrTargetSize,
        height: qrTargetSize,
        interpolation: img.Interpolation.nearest,
      );

      final totalHeight = topAccentH +
          pad +
          resizedLogo.height +
          gap +
          resizedQr.height +
          pad;

      final canvas = img.Image(width: widthPx, height: totalHeight);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      // Subtle teal top accent stripe
      img.fillRect(
        canvas,
        x1: 0,
        y1: 0,
        x2: widthPx - 1,
        y2: topAccentH - 1,
        color: img.ColorRgb8(15, 118, 110),
      );
      // Thin soft divider below logo
      final logoX = ((widthPx - resizedLogo.width) / 2).round();
      final logoY = topAccentH + pad - 6;
      img.compositeImage(canvas, resizedLogo, dstX: logoX, dstY: logoY);

      final dividerY = logoY + resizedLogo.height + (gap ~/ 2);
      img.fillRect(
        canvas,
        x1: pad,
        y1: dividerY,
        x2: widthPx - pad - 1,
        y2: dividerY,
        color: img.ColorRgb8(226, 232, 240),
      );

      final qrY = logoY + resizedLogo.height + gap;
      img.compositeImage(canvas, resizedQr, dstX: pad, dstY: qrY);

      return Uint8List.fromList(img.encodePng(canvas));
    } catch (_) {
      return ensureShareableImageBytes(qrBytes);
    }
  }

  /// Generates a high-contrast black-on-white PNG image of any UPI / QR string.
  static Uint8List generateQrPngBytes(
    String data, {
    int sizePx = 420,
    int quietModules = 3,
  }) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qr);
    final moduleCount = qrImage.moduleCount;
    final totalModules = moduleCount + quietModules * 2;
    final moduleSize = math.max(4, (sizePx / totalModules).floor());
    final finalSize = totalModules * moduleSize;

    final canvas = img.Image(width: finalSize, height: finalSize);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    final dark = img.ColorRgb8(15, 23, 42);

    for (var row = 0; row < moduleCount; row++) {
      for (var col = 0; col < moduleCount; col++) {
        if (qrImage.isDark(row, col)) {
          final x0 = (col + quietModules) * moduleSize;
          final y0 = (row + quietModules) * moduleSize;
          img.fillRect(
            canvas,
            x1: x0,
            y1: y0,
            x2: x0 + moduleSize - 1,
            y2: y0 + moduleSize - 1,
            color: dark,
          );
        }
      }
    }
    return Uint8List.fromList(img.encodePng(canvas));
  }
}

class BusinessLogoAvatar extends StatelessWidget {
  final BusinessProfile? profile;
  final double size;
  final double radius;
  final BoxFit fit;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;

  const BusinessLogoAvatar({
    super.key,
    required this.profile,
    this.size = 40,
    this.radius = 10,
    this.fit = BoxFit.contain,
    this.backgroundColor,
    this.padding = const EdgeInsets.all(4),
  });

  @override
  Widget build(BuildContext context) {
    final logoBytes = profile?.brandLogoBytes;
    final Widget imageWidget = (logoBytes != null && logoBytes.isNotEmpty)
        ? Image.memory(
            logoBytes,
            width: size,
            height: size,
            fit: fit,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => Image.asset(
              'assets/images/app_logo.png',
              width: size,
              height: size,
              fit: fit,
            ),
          )
        : Image.asset(
            'assets/images/app_logo.png',
            width: size,
            height: size,
            fit: fit,
          );

    return Container(
      width: size,
      height: size,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(math.max(0, radius - 3)),
        child: imageWidget,
      ),
    );
  }
}

class UpiQrCodeWidget extends StatelessWidget {
  final String data;
  final double size;
  final Color foregroundColor;

  const UpiQrCodeWidget({
    super.key,
    required this.data,
    this.size = 164,
    this.foregroundColor = const Color(0xFF0F172A),
  });

  @override
  Widget build(BuildContext context) {
    if (data.trim().isEmpty) {
      return SizedBox(width: size, height: size);
    }
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: CustomPaint(
        painter: _QrCodePainter(
          data: data,
          foregroundColor: foregroundColor,
        ),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  final String data;
  final Color foregroundColor;

  _QrCodePainter({
    required this.data,
    required this.foregroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qr);
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill;

    final cellW = size.width / count;
    final cellH = size.height / count;

    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (qrImage.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(
              c * cellW,
              r * cellH,
              cellW + 0.35,
              cellH + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.foregroundColor != foregroundColor;
}

class PaymentQrCard extends StatelessWidget {
  final BusinessProfile profile;
  final double? amount;
  final String? note;
  final String? trRef;
  final AppStrings s;
  final double qrSize;
  final bool compact;

  const PaymentQrCard({
    super.key,
    required this.profile,
    required this.s,
    this.amount,
    this.note,
    this.trRef,
    this.qrSize = 152,
    this.compact = false,
  });

  Future<void> _shareQrImage(
    BuildContext context,
    ResolvedPaymentQr resolved,
  ) async {
    Uint8List? bytes;
    if (resolved.isCustomImage && resolved.customImageBytes != null) {
      bytes = resolved.customImageBytes!;
    } else if (resolved.upiUri.isNotEmpty) {
      bytes = BrandMediaHelper.generateQrPngBytes(resolved.upiUri);
    }
    if (bytes == null || bytes.isEmpty) return;

    final refSlug = (trRef ?? 'pay')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final amountPrefix = resolved.amount != null
        ? 'Pay ₹${resolved.amount!.toStringAsFixed(2)} to '
        : 'Pay ';
    await FileExportBridge.shareFileBytes(
      bytes: bytes,
      filename: 'UPI_QR_$refSlug.png',
      mimeType: 'image/png',
      textPreview: resolved.upiUri.isNotEmpty
          ? '$amountPrefix${resolved.payeeName} via UPI: ${resolved.upiId}\n${resolved.upiUri}'
          : '$amountPrefix${resolved.payeeName}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = profile.resolvePaymentQr(
      amount: amount,
      note: note,
      trRef: trRef,
    );
    if (!resolved.hasRenderableQr) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.qr_code_2_rounded,
                  size: 18, color: Color(0xFF0F766E)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.t('scan_and_pay_upi'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              if (resolved.amount != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '₹${resolved.amount!.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (resolved.isCustomImage && resolved.customImageBytes != null)
            Container(
              width: qrSize,
              height: qrSize,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Image.memory(
                resolved.customImageBytes!,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              ),
            )
          else
            UpiQrCodeWidget(
              data: resolved.upiUri,
              size: qrSize,
            ),
          const SizedBox(height: 8),
          Text(
            resolved.payeeName,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: Color(0xFF1E293B),
            ),
            textAlign: TextAlign.center,
          ),
          if (resolved.upiId.isNotEmpty)
            SelectableText(
              'UPI ID: ${resolved.upiId}',
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF475569),
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              if (resolved.upiId.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: resolved.upiId));
                    if (context.mounted) {
                      UiHelpers.showFeedback(
                        context,
                        s.t('upi_copied'),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: Text(s.t('copy_upi_id')),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              FilledButton.tonalIcon(
                onPressed: () => _shareQrImage(context, resolved),
                icon: const Icon(Icons.share_rounded, size: 15),
                label: Text(s.t('share_qr_btn')),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
