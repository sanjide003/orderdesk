import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/template_model.dart';
import 'package:orderdesk/services/template_engine.dart';
import 'package:orderdesk/services/whatsapp_service.dart';
import 'package:orderdesk/widgets/brand_media_widgets.dart';

void main() {
  // Minimal 1x1 PNG sample encoded as base64 for media attachment tests.
  const tinyPngBase64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2ScAAAAASUVORK5CYII=';

  BusinessProfile makeProfile({
    String upiId = 'lakfa@okaxis',
    String paymentQrMode = 'auto_upi',
    String paymentQrBase64 = '',
    String brandLogoBase64 = tinyPngBase64,
  }) {
    return BusinessProfile(
      brandName: 'Lakfa Foods',
      tagline: 'Pure Quality',
      phone: '9876543210',
      website: 'https://lakfa.in',
      instagramHandle: '@lakfafoods',
      instagramUrl: 'https://instagram.com/lakfafoods',
      reviewUrl: 'https://g.page/lakfa',
      courierName: 'DTDC',
      trackingUrl: 'https://dtdc.in',
      paymentBankLabel: 'SBI',
      upiId: upiId,
      upiPayeeName: 'Lakfa Foods',
      paymentQrMode: paymentQrMode,
      paymentQrBase64: paymentQrBase64,
      brandLogoBase64: brandLogoBase64,
    );
  }

  group('Template media variables & search filtering', () {
    test('exposes {{brand_logo}} and {{payment_qr}} in available variables',
        () {
      final profile = makeProfile();
      final vars = TemplateEngine.allAvailableVariables(profile);
      expect(vars, contains('{{brand_logo}}'));
      expect(vars, contains('{{payment_qr}}'));
      expect(vars.indexOf('{{brand_logo}}'), lessThan(3));
      expect(vars.indexOf('{{payment_qr}}'), lessThan(3));
    });

    test('filterVariables matches substrings and friendly keywords', () {
      final profile = makeProfile();
      final vars = TemplateEngine.allAvailableVariables(profile);

      final qrMatches = TemplateEngine.filterVariables(vars, 'qr');
      expect(qrMatches, contains('{{payment_qr}}'));
      expect(qrMatches, contains('{{upi_pay_link}}'));

      final logoMatches = TemplateEngine.filterVariables(vars, 'logo');
      expect(logoMatches, contains('{{brand_logo}}'));

      final gstMatches = TemplateEngine.filterVariables(vars, 'gst');
      expect(gstMatches, contains('{{gstin}}'));
      expect(gstMatches, contains('{{tax_amount}}'));
    });

    test('detects media tokens and renders cleanly without raw braces', () {
      final profile = makeProfile();
      const raw =
          '{{brand_logo}}\nHello *{{customer_name}}*,\nPlease scan QR to pay {{total_amount}}.\n{{payment_qr}}';

      expect(TemplateEngine.hasBrandLogoPlaceholder(raw), true);
      expect(TemplateEngine.hasPaymentQrPlaceholder(raw), true);

      final rendered = TemplateEngine.render(
        templateBody: raw,
        profile: profile,
        products: const [],
        customerName: 'Amina',
        totalAmount: 550,
        balanceDue: 550,
        invoiceNumber: 'INV-101',
      );
      expect(rendered.contains('{{brand_logo}}'), false);
      expect(rendered.contains('{{payment_qr}}'), false);
      expect(rendered.contains('Amina'), true);
      expect(rendered.contains('lakfa@okaxis'), true);
    });

    test('buildOrderStatusMessage enables media attachment flags', () {
      final profile = makeProfile();
      final tpl = TemplateModel(
        id: 't_pay',
        order: 1,
        title: 'Payment',
        stage: 'payment',
        bodyEn: '{{brand_logo}}Hi {{customer_name}}, pay {{total_amount}} {{payment_qr}}',
        bodyMl: '{{brand_logo}}ഹലോ {{customer_name}}, {{total_amount}} {{payment_qr}}',
        bodyManglish: '{{brand_logo}}Hi {{customer_name}}, {{total_amount}} {{payment_qr}}',
      );

      final built = TemplateEngine.buildOrderStatusMessage(
        profile: profile,
        products: const [],
        templates: [tpl],
        lang: 'en',
        orderStatus: 'Pending',
        paymentStatus: 'Pending',
        paymentMode: 'UPI / Online',
        orderItems: const [],
        subtotal: 500,
        deliveryCharge: 50,
        totalAmount: 550,
        balanceDue: 550,
        customerName: 'Nadia',
        customerPhone: '9876543210',
        customerAddress: 'Calicut',
        invoiceNumber: 'INV-202',
        packSummary: '1x Pack',
      );

      expect(built.stage, 'payment');
      expect(built.includePaymentQr, true);
      expect(built.includeBrandLogo, true);
      expect(built.message.contains('{{brand_logo}}'), false);
      expect(built.message.contains('{{payment_qr}}'), false);
    });
  });

  group('Universal QR vs order-level QR & media attachment builder', () {
    test('universal preview QR omits fixed am param while order bill sets am',
        () {
      final profile = makeProfile();
      final universal = profile.resolvePaymentQr(amount: null);
      expect(universal.amount, isNull);
      expect(universal.upiUri.contains('upi://pay?'), true);
      expect(universal.upiUri.contains('&am='), false);

      final orderQr = profile.resolvePaymentQr(
        amount: 750,
        note: 'Invoice INV-750',
        trRef: 'INV-750',
      );
      expect(orderQr.amount, 750);
      expect(orderQr.upiUri.contains('am=750.00'), true);
    });

    test(
        'detects image formats, composes combined Logo+QR card, and attaches fallback logo',
        () {
      final profile = makeProfile();
      final qrPng = BrandMediaHelper.generateQrPngBytes(
        profile.resolvePaymentQr(amount: 450).upiUri,
      );
      expect(qrPng.length, greaterThan(8));
      expect(BrandMediaHelper.isPngBytes(qrPng), true);
      expect(BrandMediaHelper.detectImageFormat(qrPng).ext, 'png');
      expect(BrandMediaHelper.detectImageFormat(qrPng).mimeType, 'image/png');

      final rawLogo = Uint8List.fromList(base64Decode(tinyPngBase64));

      // Both Logo + QR => single combined crisp PNG card so WhatsApp keeps image & caption
      final combinedFiles = WhatsAppService.buildMediaAttachments(
        profile: profile,
        includePaymentQr: true,
        includeBrandLogo: true,
        amount: 450,
        trRef: 'INV-009',
      );
      expect(combinedFiles.length, 1);
      expect(combinedFiles[0].filename, 'Brand_Payment_QR_INV-009.png');
      expect(combinedFiles[0].mimeType, 'image/png');
      expect(BrandMediaHelper.isPngBytes(combinedFiles[0].bytes), true);

      // QR only
      final qrOnly = WhatsAppService.buildMediaAttachments(
        profile: profile,
        includePaymentQr: true,
        includeBrandLogo: false,
        amount: 450,
        trRef: 'INV-010',
      );
      expect(qrOnly.length, 1);
      expect(qrOnly[0].filename, 'UPI_QR_INV-010.png');
      expect(qrOnly[0].mimeType, 'image/png');

      // Fallback logo when profile has no uploaded logo
      final noCustomLogoProfile = makeProfile(brandLogoBase64: '');
      final logoFallback = WhatsAppService.buildMediaAttachments(
        profile: noCustomLogoProfile,
        includePaymentQr: false,
        includeBrandLogo: true,
        fallbackLogoBytes: rawLogo,
      );
      expect(logoFallback.length, 1);
      expect(logoFallback[0].filename, 'Brand_Logo.png');
      expect(logoFallback[0].bytes, equals(rawLogo));
    });
  });
}
