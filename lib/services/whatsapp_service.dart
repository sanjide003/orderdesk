import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/business_profile.dart';
import '../widgets/brand_media_widgets.dart';
import 'file_export_bridge.dart';
import 'firestore_service.dart';

class WhatsAppLogMeta {
  final String recipientName;
  final String orderId;
  final String customerId;
  final String templateId;
  final String templateTitle;
  final String stage;
  final String lang;
  final String mode;

  const WhatsAppLogMeta({
    this.recipientName = '',
    this.orderId = '',
    this.customerId = '',
    this.templateId = '',
    this.templateTitle = '',
    this.stage = '',
    this.lang = '',
    this.mode = 'direct',
  });
}

class WhatsAppService {
  static String normalizePhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.length == 10) return '91$digits';
    return digits;
  }

  /// Resolves PNG image attachments (Payment QR and/or Brand Logo) ready for OS Share Sheet.
  static List<ShareMediaAttachment> buildMediaAttachments({
    required BusinessProfile profile,
    bool includePaymentQr = false,
    bool includeBrandLogo = false,
    double? amount,
    String? note,
    String? trRef,
  }) {
    final attachments = <ShareMediaAttachment>[];
    if (includePaymentQr) {
      final resolved = profile.resolvePaymentQr(
        amount: amount,
        note: note,
        trRef: trRef,
      );
      Uint8List? qrBytes;
      if (resolved.isCustomImage && resolved.customImageBytes != null) {
        qrBytes = resolved.customImageBytes!;
      } else if (resolved.upiUri.isNotEmpty) {
        qrBytes = BrandMediaHelper.generateQrPngBytes(resolved.upiUri);
      }
      if (qrBytes != null && qrBytes.isNotEmpty) {
        final slug = (trRef ?? 'pay')
            .trim()
            .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')
            .replaceAll(RegExp(r'_+'), '_');
        final safeSlug = slug.isEmpty ? 'pay' : slug;
        attachments.add(
          ShareMediaAttachment(
            bytes: qrBytes,
            filename: 'UPI_QR_$safeSlug.png',
            mimeType: 'image/png',
          ),
        );
      }
    }

    if (includeBrandLogo && profile.hasCustomLogo) {
      final logoBytes = profile.brandLogoBytes;
      if (logoBytes != null && logoBytes.isNotEmpty) {
        attachments.add(
          ShareMediaAttachment(
            bytes: logoBytes,
            filename: 'Brand_Logo.png',
            mimeType: 'image/png',
          ),
        );
      }
    }
    return attachments;
  }

  /// Sends via OS Share Sheet with QR/Logo PNG + formatted caption when media is present,
  /// otherwise falls back cleanly to direct WhatsApp chat URL.
  static Future<bool> sendOrderMessage({
    required String phone,
    required String message,
    required BusinessProfile profile,
    bool attachPaymentQr = false,
    bool attachBrandLogo = false,
    double? qrAmount,
    String? qrNote,
    String? qrTrRef,
    WhatsAppLogMeta? logMeta,
    bool logWhenEmptyPhone = false,
  }) async {
    final media = buildMediaAttachments(
      profile: profile,
      includePaymentQr: attachPaymentQr,
      includeBrandLogo: attachBrandLogo,
      amount: qrAmount,
      note: qrNote,
      trRef: qrTrRef,
    );

    if (media.isEmpty) {
      return openDirectChat(
        phone: phone,
        message: message,
        logMeta: logMeta,
        logWhenEmptyPhone: logWhenEmptyPhone,
      );
    }

    final shared = await FileExportBridge.shareMultipleFilesWithText(
      attachments: media,
      message: message,
      title: qrNote ?? profile.brandName,
    );

    final normalized = normalizePhone(phone);
    if (shared &&
        logMeta != null &&
        (normalized.isNotEmpty || logWhenEmptyPhone)) {
      try {
        await FirestoreService().logMessageSend(
          phone: phone,
          recipientName: logMeta.recipientName,
          orderId: logMeta.orderId,
          customerId: logMeta.customerId,
          templateId: logMeta.templateId,
          templateTitle: logMeta.templateTitle,
          stage: logMeta.stage,
          lang: logMeta.lang,
          messagePreview: message,
          mode: '${logMeta.mode}_media',
        );
      } catch (_) {
        // Non-fatal: logging failure must never block sharing.
      }
    }
    return shared;
  }

  static Future<bool> openDirectChat({
    required String phone,
    required String message,
    WhatsAppLogMeta? logMeta,
    bool logWhenEmptyPhone = false,
  }) async {
    final normalized = normalizePhone(phone);
    final encoded = Uri.encodeComponent(message);
    final url = normalized.isNotEmpty
        ? 'https://wa.me/$normalized?text=$encoded'
        : 'https://wa.me/?text=$encoded';
    final launched =
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (launched &&
        logMeta != null &&
        (normalized.isNotEmpty || logWhenEmptyPhone)) {
      try {
        await FirestoreService().logMessageSend(
          phone: phone,
          recipientName: logMeta.recipientName,
          orderId: logMeta.orderId,
          customerId: logMeta.customerId,
          templateId: logMeta.templateId,
          templateTitle: logMeta.templateTitle,
          stage: logMeta.stage,
          lang: logMeta.lang,
          messagePreview: message,
          mode: logMeta.mode,
        );
      } catch (_) {
        // Non-fatal: logging failure must never block opening WhatsApp.
      }
    }
    return launched;
  }

  static Future<bool> callPhone(String rawPhone) async {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return false;
    return launchUrl(Uri.parse('tel:$digits'));
  }

  static Future<void> copyMessage(String message) async {
    await Clipboard.setData(ClipboardData(text: message));
  }

  static Future<void> shareMessage(String message) async {
    await SharePlus.instance.share(ShareParams(text: message));
  }
}
