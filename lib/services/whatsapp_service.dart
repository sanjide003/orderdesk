import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/business_profile.dart';
import '../widgets/brand_media_widgets.dart';
import 'file_export_bridge.dart';
import 'firestore_service.dart';
import 'media_file_cache_stub.dart'
    if (dart.library.io) 'media_file_cache_io.dart';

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
  static String _preloadedSig = '';
  static Uint8List? _cachedLogoBytes;
  static Uint8List? _cachedUniversalQrBytes;
  static Uint8List? _cachedCombinedUniversalBytes;
  static Uint8List? _fallbackAssetLogoBytes;

  static String _profileSignature(BusinessProfile profile) =>
      '${profile.brandLogoBase64.hashCode}_${profile.paymentQrBase64.hashCode}_${profile.upiId.trim()}_${profile.paymentQrMode}_${profile.brandName.trim()}';

  static String normalizePhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.length == 10) return '91$digits';
    return digits;
  }

  static Future<Uint8List?> _loadFallbackLogoBytes() async {
    if (_fallbackAssetLogoBytes != null &&
        _fallbackAssetLogoBytes!.isNotEmpty) {
      return _fallbackAssetLogoBytes;
    }
    try {
      final bd = await rootBundle.load('assets/images/app_logo.png');
      final bytes = bd.buffer.asUint8List();
      if (bytes.isNotEmpty) {
        _fallbackAssetLogoBytes = bytes;
        return bytes;
      }
    } catch (_) {}
    return null;
  }

  /// Pre-renders and caches Brand Logo, Universal Payment QR, and Combined Card on disk
  /// so WhatsApp sharing opens instantaneously with zero encoding delay.
  static Future<void> preloadProfileMedia(BusinessProfile profile) async {
    final sig = _profileSignature(profile);
    if (sig == _preloadedSig) return;
    _preloadedSig = sig;
    _cachedLogoBytes = null;
    _cachedUniversalQrBytes = null;
    _cachedCombinedUniversalBytes = null;

    final rawLogo = profile.brandLogoBytes;
    if (rawLogo != null && rawLogo.isNotEmpty) {
      final safeLogo = BrandMediaHelper.ensureShareableImageBytes(rawLogo);
      _cachedLogoBytes = safeLogo;
      final fmt = BrandMediaHelper.detectImageFormat(safeLogo);
      await MediaFileCachePlatform.warmFile(
        bytes: safeLogo,
        cacheKey: 'logo_${sig.hashCode}',
        filename: 'Brand_Logo.${fmt.ext}',
      );
    }

    final resolved = profile.resolvePaymentQr(amount: null);
    Uint8List? qrBytes;
    if (resolved.isCustomImage && resolved.customImageBytes != null) {
      qrBytes = BrandMediaHelper.ensureShareableImageBytes(
        resolved.customImageBytes!,
      );
    } else if (resolved.upiUri.isNotEmpty) {
      qrBytes = BrandMediaHelper.generateQrPngBytes(resolved.upiUri);
    }
    if (qrBytes != null && qrBytes.isNotEmpty) {
      _cachedUniversalQrBytes = qrBytes;
      final fmt = BrandMediaHelper.detectImageFormat(qrBytes);
      await MediaFileCachePlatform.warmFile(
        bytes: qrBytes,
        cacheKey: 'qr_univ_${sig.hashCode}',
        filename: 'Payment_QR.${fmt.ext}',
      );
    }

    if (_cachedLogoBytes != null && _cachedUniversalQrBytes != null) {
      final combined = BrandMediaHelper.composeLogoAndQrCardPng(
        logoBytes: _cachedLogoBytes!,
        qrBytes: _cachedUniversalQrBytes!,
      );
      if (combined.isNotEmpty) {
        _cachedCombinedUniversalBytes = combined;
        await MediaFileCachePlatform.warmFile(
          bytes: combined,
          cacheKey: 'card_univ_${sig.hashCode}',
          filename: 'Brand_Payment_QR.png',
        );
      }
    }
  }

  static Uint8List? _resolveQrBytes(
    BusinessProfile profile, {
    double? amount,
    String? note,
    String? trRef,
  }) {
    final sig = _profileSignature(profile);
    final hasAmount = amount != null && amount > 0.009;
    final hasRef = (trRef ?? '').trim().isNotEmpty || (note ?? '').trim().isNotEmpty;
    if (!hasAmount &&
        !hasRef &&
        sig == _preloadedSig &&
        _cachedUniversalQrBytes != null) {
      return _cachedUniversalQrBytes;
    }
    final resolved = profile.resolvePaymentQr(
      amount: amount,
      note: note,
      trRef: trRef,
    );
    if (resolved.isCustomImage && resolved.customImageBytes != null) {
      return BrandMediaHelper.ensureShareableImageBytes(
        resolved.customImageBytes!,
      );
    }
    if (resolved.upiUri.isNotEmpty) {
      return BrandMediaHelper.generateQrPngBytes(resolved.upiUri);
    }
    return null;
  }

  /// Resolves image attachments (Payment QR, Brand Logo, or unified Branded Card PNG)
  /// with exact MIME/extensions and cache keys ready for OS Share Sheet.
  static List<ShareMediaAttachment> buildMediaAttachments({
    required BusinessProfile profile,
    bool includePaymentQr = false,
    bool includeBrandLogo = false,
    double? amount,
    String? note,
    String? trRef,
    Uint8List? fallbackLogoBytes,
  }) {
    final sig = _profileSignature(profile);
    Uint8List? qrBytes = includePaymentQr
        ? _resolveQrBytes(profile, amount: amount, note: note, trRef: trRef)
        : null;

    Uint8List? logoBytes;
    if (includeBrandLogo) {
      if (sig == _preloadedSig && _cachedLogoBytes != null) {
        logoBytes = _cachedLogoBytes;
      } else if (profile.hasCustomLogo && profile.brandLogoBytes != null) {
        logoBytes = BrandMediaHelper.ensureShareableImageBytes(
          profile.brandLogoBytes!,
        );
      } else if (fallbackLogoBytes != null && fallbackLogoBytes.isNotEmpty) {
        logoBytes = BrandMediaHelper.ensureShareableImageBytes(
          fallbackLogoBytes,
        );
      }
    }

    final slug = (trRef ?? 'pay')
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final safeSlug = slug.isEmpty ? 'pay' : slug;

    // When both Brand Logo and Payment QR are requested, combine them into one crisp
    // single-image PNG card so Android WhatsApp preserves both the image AND text caption!
    if (logoBytes != null &&
        logoBytes.isNotEmpty &&
        qrBytes != null &&
        qrBytes.isNotEmpty) {
      final hasAmount = amount != null && amount > 0.009;
      final useCachedCombined = !hasAmount &&
          (trRef ?? '').trim().isEmpty &&
          sig == _preloadedSig &&
          _cachedCombinedUniversalBytes != null;
      final cardBytes = useCachedCombined
          ? _cachedCombinedUniversalBytes!
          : BrandMediaHelper.composeLogoAndQrCardPng(
              logoBytes: logoBytes,
              qrBytes: qrBytes,
            );
      return [
        ShareMediaAttachment(
          bytes: cardBytes,
          filename: 'Brand_Payment_QR_$safeSlug.png',
          mimeType: 'image/png',
          cacheKey: useCachedCombined
              ? 'card_univ_${sig.hashCode}'
              : 'card_${sig.hashCode}_${safeSlug}_${amount?.toStringAsFixed(0) ?? "u"}',
        ),
      ];
    }

    final attachments = <ShareMediaAttachment>[];
    if (qrBytes != null && qrBytes.isNotEmpty) {
      final fmt = BrandMediaHelper.detectImageFormat(qrBytes);
      final hasAmount = amount != null && amount > 0.009;
      attachments.add(
        ShareMediaAttachment(
          bytes: qrBytes,
          filename: 'UPI_QR_$safeSlug.${fmt.ext}',
          mimeType: fmt.mimeType,
          cacheKey: !hasAmount && sig == _preloadedSig
              ? 'qr_univ_${sig.hashCode}'
              : 'qr_${sig.hashCode}_${safeSlug}_${amount?.toStringAsFixed(0) ?? "u"}',
        ),
      );
    }

    if (logoBytes != null && logoBytes.isNotEmpty) {
      final fmt = BrandMediaHelper.detectImageFormat(logoBytes);
      attachments.add(
        ShareMediaAttachment(
          bytes: logoBytes,
          filename: 'Brand_Logo.${fmt.ext}',
          mimeType: fmt.mimeType,
          cacheKey: 'logo_${sig.hashCode}',
        ),
      );
    }
    return attachments;
  }

  /// Sends via OS Share Sheet with pre-cached file-backed PNG/JPEG + formatted caption
  /// when media is present, otherwise falls back cleanly to direct WhatsApp chat URL.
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
    Uint8List? fallbackLogo;
    if (attachBrandLogo && !profile.hasCustomLogo) {
      fallbackLogo = await _loadFallbackLogoBytes();
    }

    final media = buildMediaAttachments(
      profile: profile,
      includePaymentQr: attachPaymentQr,
      includeBrandLogo: attachBrandLogo,
      amount: qrAmount,
      note: qrNote,
      trRef: qrTrRef,
      fallbackLogoBytes: fallbackLogo,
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
