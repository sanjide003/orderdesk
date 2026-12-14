import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'voucher_models.dart';

class ResolvedPaymentQr {
  final bool isCustomImage;
  final Uint8List? customImageBytes;
  final String upiUri;
  final String upiId;
  final String payeeName;
  final double? amount;

  const ResolvedPaymentQr({
    required this.isCustomImage,
    this.customImageBytes,
    required this.upiUri,
    required this.upiId,
    required this.payeeName,
    this.amount,
  });

  bool get hasRenderableQr =>
      (isCustomImage &&
          customImageBytes != null &&
          customImageBytes!.isNotEmpty) ||
      upiUri.isNotEmpty;
}

class CustomProfileField {
  final String key;
  final String label;
  final String value;

  const CustomProfileField({
    required this.key,
    required this.label,
    required this.value,
  });

  static String normalizeKey(String label) {
    final cleaned = label
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'custom_field' : cleaned;
  }

  factory CustomProfileField.fromMap(Map<String, dynamic> map) {
    return CustomProfileField(
      key: (map['key'] ?? '') as String,
      label: (map['label'] ?? '') as String,
      value: (map['value'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'key': key,
        'label': label,
        'value': value,
      };
}

class BusinessProfile {
  final String brandName;
  final String legalName;
  final String tagline;
  final String phone;
  final String businessAddress;
  final String businessPincode;
  final String businessState;
  final String businessStateCode;
  final String gstin;
  final String invoicePrefix;
  final String invoiceTerms;
  final String website;
  final String instagramHandle;
  final String instagramUrl;
  final String reviewUrl;
  final String courierName;
  final String trackingUrl;
  final String paymentBankLabel;
  final String appLanguage;
  final int primaryColorHex;
  final List<CustomProfileField> customFields;

  // Brand Logo & Payment QR Code
  final String brandLogoBase64;
  final String upiId;
  final String upiPayeeName;
  final String paymentQrBase64;
  final String paymentQrMode; // 'auto_upi' | 'custom_image'
  final bool showPaymentQrOnBills;

  // ERP, Purchase & GST Configuration (Phase 3+)
  final String gstRegime; // 'regular' | 'composition'
  final String defaultPurchaseGstMode; // 'item_wise' | 'bill_level' | 'non_gst'
  final bool defaultPurchaseTaxInclusive;
  final bool autoLinkPurchaseToCashBank;
  final bool autoIncludePurchaseItcInGstr3b;
  final String defaultPurchaseAccountId;
  final String defaultPurchasePaymentMode;

  // Manufacturing & Inventory Configuration (Phase 4)
  final bool autoUpdateRawStockFromPurchases;
  final bool autoDeductStockOnOrderConfirm;
  final bool blockInsufficientStock;

  // Staff & Payroll Configuration (Phase 5)
  final bool autoLinkPayrollToCashBank;
  final String defaultPayrollAccountId;
  final String defaultPayrollPaymentMode;

  // Desktop Sidebar & Dashboard Workspace Pins
  static const List<String> defaultPinnedTabs = [
    'new_order',
    'orders',
    'bills',
    'cash_bank',
  ];
  final List<String> pinnedTabs;

  // Phase 7 & 8 Enterprise Controls
  final bool blockCreditLimitExceeded;
  final String lockedPeriodMonth; // e.g. '2026-11' prevents edits on or before month

  // Phase 11 Configurable Document Numbering Series
  final Map<String, DocumentSeriesConfig> documentSeries;
  final bool includeDateInSeries;

  // Phase 11+ Hardware Thermal Printer, Dynamic UPI Verify & Salesman Commission Settings
  final String thermalPrinterName;
  final String thermalPrinterAddress;
  final int thermalPaperWidthMm; // 58 | 80
  final bool autoPrintReceiptOnPos;
  final String upiGatewayMode; // 'manual_utr' | 'webhook_proxy'
  final String upiVerifyApiUrl;
  final String upiMerchantId;
  final double defaultSalesCommissionPercent;
  final bool autoPostCommissionToPayroll;

  // Phase 12 Commercial Invoice Identity, Bank, Due Days & Authorised Signature
  final String panNumber;
  final String businessEmail;
  final String bankAccountName;
  final String bankAccountNumber;
  final String bankIfscCode;
  final String bankNameBranch;
  final String signatureBase64;
  final int defaultDueDays;

  const BusinessProfile({
    required this.brandName,
    this.legalName = '',
    required this.tagline,
    required this.phone,
    this.businessAddress = '',
    this.businessPincode = '',
    this.businessState = '',
    this.businessStateCode = '',
    this.gstin = '',
    this.invoicePrefix = 'INV-',
    this.invoiceTerms = 'Thank you for your business!',
    required this.website,
    required this.instagramHandle,
    required this.instagramUrl,
    required this.reviewUrl,
    required this.courierName,
    required this.trackingUrl,
    required this.paymentBankLabel,
    this.appLanguage = 'en',
    this.primaryColorHex = 0xFF0F766E,
    this.customFields = const [],
    this.brandLogoBase64 = '',
    this.upiId = '',
    this.upiPayeeName = '',
    this.paymentQrBase64 = '',
    this.paymentQrMode = 'auto_upi',
    this.showPaymentQrOnBills = true,
    this.gstRegime = 'regular',
    this.defaultPurchaseGstMode = 'item_wise',
    this.defaultPurchaseTaxInclusive = false,
    this.autoLinkPurchaseToCashBank = true,
    this.autoIncludePurchaseItcInGstr3b = true,
    this.defaultPurchaseAccountId = 'acc_bank',
    this.defaultPurchasePaymentMode = 'Bank Transfer',
    this.autoUpdateRawStockFromPurchases = true,
    this.autoDeductStockOnOrderConfirm = true,
    this.blockInsufficientStock = false,
    this.autoLinkPayrollToCashBank = true,
    this.defaultPayrollAccountId = 'acc_bank',
    this.defaultPayrollPaymentMode = 'Bank Transfer',
    this.pinnedTabs = defaultPinnedTabs,
    this.blockCreditLimitExceeded = false,
    this.lockedPeriodMonth = '',
    this.documentSeries = const {},
    this.includeDateInSeries = true,
    this.thermalPrinterName = '',
    this.thermalPrinterAddress = '',
    this.thermalPaperWidthMm = 58,
    this.autoPrintReceiptOnPos = false,
    this.upiGatewayMode = 'manual_utr',
    this.upiVerifyApiUrl = '',
    this.upiMerchantId = '',
    this.defaultSalesCommissionPercent = 2.0,
    this.autoPostCommissionToPayroll = false,
    this.panNumber = '',
    this.businessEmail = '',
    this.bankAccountName = '',
    this.bankAccountNumber = '',
    this.bankIfscCode = '',
    this.bankNameBranch = '',
    this.signatureBase64 = '',
    this.defaultDueDays = 7,
  });

  static Uint8List? decodeBase64Image(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    try {
      final commaIdx = cleaned.indexOf(',');
      final payload =
          cleaned.startsWith('data:image/') && commaIdx != -1
              ? cleaned.substring(commaIdx + 1)
              : cleaned;
      final bytes = base64Decode(payload.replaceAll(RegExp(r'\s+'), ''));
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Uint8List? get brandLogoBytes => decodeBase64Image(brandLogoBase64);
  Uint8List? get paymentQrBytes => decodeBase64Image(paymentQrBase64);
  Uint8List? get signatureBytes => decodeBase64Image(signatureBase64);
  bool get hasCustomLogo => (brandLogoBytes?.isNotEmpty ?? false);
  bool get hasSignature => (signatureBytes?.isNotEmpty ?? false);
  bool get hasStructuredBankDetails =>
      bankAccountName.trim().isNotEmpty ||
      bankAccountNumber.trim().isNotEmpty ||
      bankIfscCode.trim().isNotEmpty ||
      bankNameBranch.trim().isNotEmpty;

  DateTime effectiveDueDateFor(DateTime docDate) =>
      docDate.add(Duration(days: defaultDueDays.clamp(0, 365)));

  List<String> get formattedTermsLines {
    final rawLines = invoiceTerms
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) {
      return const ['1. Thank you for your business!'];
    }
    return [
      for (int i = 0; i < rawLines.length; i++)
        RegExp(r'^\d+[.)]\s*').hasMatch(rawLines[i])
            ? rawLines[i]
            : '${i + 1}. ${rawLines[i]}',
    ];
  }
  bool get hasValidUpiId {
    final trimmed = upiId.trim();
    final atIndex = trimmed.indexOf('@');
    return atIndex > 0 && atIndex < trimmed.length - 1 && !trimmed.contains(' ');
  }

  bool get hasCustomPaymentQr => (paymentQrBytes?.isNotEmpty ?? false);
  bool get hasAnyPaymentQr => hasValidUpiId || hasCustomPaymentQr;

  String get effectivePayeeName {
    if (upiPayeeName.trim().isNotEmpty) return upiPayeeName.trim();
    if (legalName.trim().isNotEmpty) return legalName.trim();
    return brandName.trim().isEmpty ? 'Merchant' : brandName.trim();
  }

  String buildUpiUri({
    double? amount,
    String? note,
    String? trRef,
  }) {
    if (!hasValidUpiId) return '';
    final params = <String>[
      'pa=${Uri.encodeQueryComponent(upiId.trim())}',
      'pn=${Uri.encodeQueryComponent(effectivePayeeName)}',
      'cu=INR',
    ];
    if (amount != null && amount > 0.009) {
      params.add('am=${amount.toStringAsFixed(2)}');
    }
    if (note != null && note.trim().isNotEmpty) {
      final trimmedNote = note.trim();
      final clipped = trimmedNote.substring(0, math.min(trimmedNote.length, 60));
      params.add('tn=${Uri.encodeQueryComponent(clipped)}');
    }
    if (trRef != null && trRef.trim().isNotEmpty) {
      final cleanRef =
          trRef.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '');
      if (cleanRef.isNotEmpty) {
        final clippedRef = cleanRef.substring(0, math.min(cleanRef.length, 32));
        params.add('tr=${Uri.encodeQueryComponent(clippedRef)}');
      }
    }
    return 'upi://pay?${params.join('&')}';
  }

  ResolvedPaymentQr resolvePaymentQr({
    double? amount,
    String? note,
    String? trRef,
  }) {
    final customBytes = paymentQrBytes;
    final hasCustom = customBytes != null && customBytes.isNotEmpty;
    final uri = buildUpiUri(amount: amount, note: note, trRef: trRef);
    final preferCustom = paymentQrMode == 'custom_image'
        ? hasCustom
        : (!hasValidUpiId && hasCustom);
    return ResolvedPaymentQr(
      isCustomImage: preferCustom,
      customImageBytes: customBytes,
      upiUri: uri,
      upiId: upiId.trim(),
      payeeName: effectivePayeeName,
      amount: (amount != null && amount > 0.009) ? amount : null,
    );
  }

  DocumentSeriesConfig seriesFor(String typeKey) {
    final defaults = DocumentSeriesConfig.defaults(invoicePrefix: invoicePrefix);
    return documentSeries[typeKey] ??
        defaults[typeKey] ??
        const DocumentSeriesConfig(prefix: 'DOC-');
  }

  Map<String, DocumentSeriesConfig> get effectiveDocumentSeries {
    final defaults = DocumentSeriesConfig.defaults(invoicePrefix: invoicePrefix);
    return {
      for (final key in VoucherTypeKey.allKeys)
        key: documentSeries[key] ?? defaults[key]!,
    };
  }

  factory BusinessProfile.fromMap(Map<String, dynamic> map) {
    final rawCustom = (map['customFields'] as List<dynamic>? ?? []);
    final hasPinned = map.containsKey('pinnedTabs') && map['pinnedTabs'] is List;
    final parsedPinned = hasPinned
        ? (map['pinnedTabs'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList()
        : List<String>.from(defaultPinnedTabs);

    return BusinessProfile(
      brandName: (map['brandName'] ?? 'OrderDesk') as String,
      legalName: (map['legalName'] ?? '') as String,
      tagline: (map['tagline'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      businessAddress: (map['businessAddress'] ?? '') as String,
      businessPincode: (map['businessPincode'] ?? '') as String,
      businessState: (map['businessState'] ?? '') as String,
      businessStateCode: (map['businessStateCode'] ?? '') as String,
      gstin: (map['gstin'] ?? '') as String,
      invoicePrefix: (map['invoicePrefix'] ?? 'INV-') as String,
      invoiceTerms:
          (map['invoiceTerms'] ?? 'Thank you for your business!') as String,
      website: (map['website'] ?? '') as String,
      instagramHandle: (map['instagramHandle'] ?? '') as String,
      instagramUrl: (map['instagramUrl'] ?? '') as String,
      reviewUrl: (map['reviewUrl'] ?? '') as String,
      courierName: (map['courierName'] ?? 'DTDC Courier') as String,
      trackingUrl: (map['trackingUrl'] ?? '') as String,
      paymentBankLabel:
          (map['paymentBankLabel'] ?? 'UPI / Bank QR Code') as String,
      appLanguage: (map['appLanguage'] ?? 'en') as String,
      primaryColorHex: (map['primaryColorHex'] ?? 0xFF0F766E) as int,
      customFields: rawCustom
          .map((e) =>
              CustomProfileField.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      brandLogoBase64: (map['brandLogoBase64'] ?? '') as String,
      upiId: (map['upiId'] ?? '') as String,
      upiPayeeName: (map['upiPayeeName'] ?? '') as String,
      paymentQrBase64: (map['paymentQrBase64'] ?? '') as String,
      paymentQrMode: (map['paymentQrMode'] ?? 'auto_upi') as String,
      showPaymentQrOnBills: map['showPaymentQrOnBills'] is bool
          ? map['showPaymentQrOnBills'] as bool
          : true,
      gstRegime: (map['gstRegime'] ?? 'regular') as String,
      defaultPurchaseGstMode:
          (map['defaultPurchaseGstMode'] ?? 'item_wise') as String,
      defaultPurchaseTaxInclusive:
          (map['defaultPurchaseTaxInclusive'] ?? false) as bool,
      autoLinkPurchaseToCashBank:
          (map['autoLinkPurchaseToCashBank'] ?? true) as bool,
      autoIncludePurchaseItcInGstr3b:
          (map['autoIncludePurchaseItcInGstr3b'] ?? true) as bool,
      defaultPurchaseAccountId:
          (map['defaultPurchaseAccountId'] ?? 'acc_bank') as String,
      defaultPurchasePaymentMode:
          (map['defaultPurchasePaymentMode'] ?? 'Bank Transfer') as String,
      autoUpdateRawStockFromPurchases:
          (map['autoUpdateRawStockFromPurchases'] ?? true) as bool,
      autoDeductStockOnOrderConfirm:
          (map['autoDeductStockOnOrderConfirm'] ?? true) as bool,
      blockInsufficientStock:
          (map['blockInsufficientStock'] ?? false) as bool,
      autoLinkPayrollToCashBank:
          (map['autoLinkPayrollToCashBank'] ?? true) as bool,
      defaultPayrollAccountId:
          (map['defaultPayrollAccountId'] ?? 'acc_bank') as String,
      defaultPayrollPaymentMode:
          (map['defaultPayrollPaymentMode'] ?? 'Bank Transfer') as String,
      pinnedTabs: parsedPinned,
      blockCreditLimitExceeded:
          (map['blockCreditLimitExceeded'] ?? false) as bool,
      lockedPeriodMonth: (map['lockedPeriodMonth'] ?? '') as String,
      documentSeries: _parseSeriesMap(
        map['documentSeries'],
        invoicePrefix: (map['invoicePrefix'] ?? 'INV-') as String,
      ),
      includeDateInSeries: map['includeDateInSeries'] is bool
          ? map['includeDateInSeries'] as bool
          : true,
      thermalPrinterName: (map['thermalPrinterName'] ?? '') as String,
      thermalPrinterAddress: (map['thermalPrinterAddress'] ?? '') as String,
      thermalPaperWidthMm:
          ((map['thermalPaperWidthMm'] ?? 58) as num).toInt() == 80 ? 80 : 58,
      autoPrintReceiptOnPos: (map['autoPrintReceiptOnPos'] ?? false) as bool,
      upiGatewayMode: (map['upiGatewayMode'] ?? 'manual_utr') as String,
      upiVerifyApiUrl: (map['upiVerifyApiUrl'] ?? '') as String,
      upiMerchantId: (map['upiMerchantId'] ?? '') as String,
      defaultSalesCommissionPercent:
          ((map['defaultSalesCommissionPercent'] ?? 2.0) as num).toDouble(),
      autoPostCommissionToPayroll:
          (map['autoPostCommissionToPayroll'] ?? false) as bool,
      panNumber: (map['panNumber'] ?? '') as String,
      businessEmail: (map['businessEmail'] ?? '') as String,
      bankAccountName: (map['bankAccountName'] ?? '') as String,
      bankAccountNumber: (map['bankAccountNumber'] ?? '') as String,
      bankIfscCode: (map['bankIfscCode'] ?? '') as String,
      bankNameBranch: (map['bankNameBranch'] ?? '') as String,
      signatureBase64: (map['signatureBase64'] ?? '') as String,
      defaultDueDays: ((map['defaultDueDays'] ?? 7) as num).toInt().clamp(0, 365),
    );
  }

  static Map<String, DocumentSeriesConfig> _parseSeriesMap(
    dynamic raw, {
    required String invoicePrefix,
  }) {
    final defaults = DocumentSeriesConfig.defaults(invoicePrefix: invoicePrefix);
    if (raw is! Map) return defaults;
    final out = Map<String, DocumentSeriesConfig>.from(defaults);
    for (final entry in raw.entries) {
      final k = '${entry.key}';
      if (entry.value is Map) {
        out[k] = DocumentSeriesConfig.fromMap(
          Map<String, dynamic>.from(entry.value as Map),
          defaultPrefix: defaults[k]?.prefix ?? 'DOC-',
        );
      }
    }
    return out;
  }

  Map<String, dynamic> toMap() => {
        'brandName': brandName,
        'legalName': legalName,
        'tagline': tagline,
        'phone': phone,
        'businessAddress': businessAddress,
        'businessPincode': businessPincode,
        'businessState': businessState,
        'businessStateCode': businessStateCode,
        'gstin': gstin,
        'invoicePrefix': invoicePrefix,
        'invoiceTerms': invoiceTerms,
        'website': website,
        'instagramHandle': instagramHandle,
        'instagramUrl': instagramUrl,
        'reviewUrl': reviewUrl,
        'courierName': courierName,
        'trackingUrl': trackingUrl,
        'paymentBankLabel': paymentBankLabel,
        'appLanguage': appLanguage,
        'primaryColorHex': primaryColorHex,
        'customFields': customFields.map((e) => e.toMap()).toList(),
        'brandLogoBase64': brandLogoBase64,
        'upiId': upiId,
        'upiPayeeName': upiPayeeName,
        'paymentQrBase64': paymentQrBase64,
        'paymentQrMode': paymentQrMode,
        'showPaymentQrOnBills': showPaymentQrOnBills,
        'gstRegime': gstRegime,
        'defaultPurchaseGstMode': defaultPurchaseGstMode,
        'defaultPurchaseTaxInclusive': defaultPurchaseTaxInclusive,
        'autoLinkPurchaseToCashBank': autoLinkPurchaseToCashBank,
        'autoIncludePurchaseItcInGstr3b': autoIncludePurchaseItcInGstr3b,
        'defaultPurchaseAccountId': defaultPurchaseAccountId,
        'defaultPurchasePaymentMode': defaultPurchasePaymentMode,
        'autoUpdateRawStockFromPurchases': autoUpdateRawStockFromPurchases,
        'autoDeductStockOnOrderConfirm': autoDeductStockOnOrderConfirm,
        'blockInsufficientStock': blockInsufficientStock,
        'autoLinkPayrollToCashBank': autoLinkPayrollToCashBank,
        'defaultPayrollAccountId': defaultPayrollAccountId,
        'defaultPayrollPaymentMode': defaultPayrollPaymentMode,
        'pinnedTabs': pinnedTabs,
        'blockCreditLimitExceeded': blockCreditLimitExceeded,
        'lockedPeriodMonth': lockedPeriodMonth,
        'documentSeries': {
          for (final entry in effectiveDocumentSeries.entries)
            entry.key: entry.value.toMap(),
        },
        'includeDateInSeries': includeDateInSeries,
        'thermalPrinterName': thermalPrinterName,
        'thermalPrinterAddress': thermalPrinterAddress,
        'thermalPaperWidthMm': thermalPaperWidthMm,
        'autoPrintReceiptOnPos': autoPrintReceiptOnPos,
        'upiGatewayMode': upiGatewayMode,
        'upiVerifyApiUrl': upiVerifyApiUrl,
        'upiMerchantId': upiMerchantId,
        'defaultSalesCommissionPercent': defaultSalesCommissionPercent,
        'autoPostCommissionToPayroll': autoPostCommissionToPayroll,
        'panNumber': panNumber,
        'businessEmail': businessEmail,
        'bankAccountName': bankAccountName,
        'bankAccountNumber': bankAccountNumber,
        'bankIfscCode': bankIfscCode,
        'bankNameBranch': bankNameBranch,
        'signatureBase64': signatureBase64,
        'defaultDueDays': defaultDueDays,
      };

  BusinessProfile copyWith({
    String? brandName,
    String? legalName,
    String? tagline,
    String? phone,
    String? businessAddress,
    String? businessPincode,
    String? businessState,
    String? businessStateCode,
    String? gstin,
    String? invoicePrefix,
    String? invoiceTerms,
    String? website,
    String? instagramHandle,
    String? instagramUrl,
    String? reviewUrl,
    String? courierName,
    String? trackingUrl,
    String? paymentBankLabel,
    String? appLanguage,
    int? primaryColorHex,
    List<CustomProfileField>? customFields,
    String? brandLogoBase64,
    String? upiId,
    String? upiPayeeName,
    String? paymentQrBase64,
    String? paymentQrMode,
    bool? showPaymentQrOnBills,
    String? gstRegime,
    String? defaultPurchaseGstMode,
    bool? defaultPurchaseTaxInclusive,
    bool? autoLinkPurchaseToCashBank,
    bool? autoIncludePurchaseItcInGstr3b,
    String? defaultPurchaseAccountId,
    String? defaultPurchasePaymentMode,
    bool? autoUpdateRawStockFromPurchases,
    bool? autoDeductStockOnOrderConfirm,
    bool? blockInsufficientStock,
    bool? autoLinkPayrollToCashBank,
    String? defaultPayrollAccountId,
    String? defaultPayrollPaymentMode,
    List<String>? pinnedTabs,
    bool? blockCreditLimitExceeded,
    String? lockedPeriodMonth,
    Map<String, DocumentSeriesConfig>? documentSeries,
    bool? includeDateInSeries,
    String? thermalPrinterName,
    String? thermalPrinterAddress,
    int? thermalPaperWidthMm,
    bool? autoPrintReceiptOnPos,
    String? upiGatewayMode,
    String? upiVerifyApiUrl,
    String? upiMerchantId,
    double? defaultSalesCommissionPercent,
    bool? autoPostCommissionToPayroll,
    String? panNumber,
    String? businessEmail,
    String? bankAccountName,
    String? bankAccountNumber,
    String? bankIfscCode,
    String? bankNameBranch,
    String? signatureBase64,
    int? defaultDueDays,
  }) {
    return BusinessProfile(
      brandName: brandName ?? this.brandName,
      legalName: legalName ?? this.legalName,
      tagline: tagline ?? this.tagline,
      phone: phone ?? this.phone,
      businessAddress: businessAddress ?? this.businessAddress,
      businessPincode: businessPincode ?? this.businessPincode,
      businessState: businessState ?? this.businessState,
      businessStateCode: businessStateCode ?? this.businessStateCode,
      gstin: gstin ?? this.gstin,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      invoiceTerms: invoiceTerms ?? this.invoiceTerms,
      website: website ?? this.website,
      instagramHandle: instagramHandle ?? this.instagramHandle,
      instagramUrl: instagramUrl ?? this.instagramUrl,
      reviewUrl: reviewUrl ?? this.reviewUrl,
      courierName: courierName ?? this.courierName,
      trackingUrl: trackingUrl ?? this.trackingUrl,
      paymentBankLabel: paymentBankLabel ?? this.paymentBankLabel,
      appLanguage: appLanguage ?? this.appLanguage,
      primaryColorHex: primaryColorHex ?? this.primaryColorHex,
      customFields: customFields ?? this.customFields,
      brandLogoBase64: brandLogoBase64 ?? this.brandLogoBase64,
      upiId: upiId ?? this.upiId,
      upiPayeeName: upiPayeeName ?? this.upiPayeeName,
      paymentQrBase64: paymentQrBase64 ?? this.paymentQrBase64,
      paymentQrMode: paymentQrMode ?? this.paymentQrMode,
      showPaymentQrOnBills: showPaymentQrOnBills ?? this.showPaymentQrOnBills,
      gstRegime: gstRegime ?? this.gstRegime,
      defaultPurchaseGstMode:
          defaultPurchaseGstMode ?? this.defaultPurchaseGstMode,
      defaultPurchaseTaxInclusive:
          defaultPurchaseTaxInclusive ?? this.defaultPurchaseTaxInclusive,
      autoLinkPurchaseToCashBank:
          autoLinkPurchaseToCashBank ?? this.autoLinkPurchaseToCashBank,
      autoIncludePurchaseItcInGstr3b:
          autoIncludePurchaseItcInGstr3b ?? this.autoIncludePurchaseItcInGstr3b,
      defaultPurchaseAccountId:
          defaultPurchaseAccountId ?? this.defaultPurchaseAccountId,
      defaultPurchasePaymentMode:
          defaultPurchasePaymentMode ?? this.defaultPurchasePaymentMode,
      autoUpdateRawStockFromPurchases: autoUpdateRawStockFromPurchases ??
          this.autoUpdateRawStockFromPurchases,
      autoDeductStockOnOrderConfirm:
          autoDeductStockOnOrderConfirm ?? this.autoDeductStockOnOrderConfirm,
      blockInsufficientStock:
          blockInsufficientStock ?? this.blockInsufficientStock,
      autoLinkPayrollToCashBank:
          autoLinkPayrollToCashBank ?? this.autoLinkPayrollToCashBank,
      defaultPayrollAccountId:
          defaultPayrollAccountId ?? this.defaultPayrollAccountId,
      defaultPayrollPaymentMode:
          defaultPayrollPaymentMode ?? this.defaultPayrollPaymentMode,
      pinnedTabs: pinnedTabs ?? this.pinnedTabs,
      blockCreditLimitExceeded:
          blockCreditLimitExceeded ?? this.blockCreditLimitExceeded,
      lockedPeriodMonth: lockedPeriodMonth ?? this.lockedPeriodMonth,
      documentSeries: documentSeries ?? this.documentSeries,
      includeDateInSeries: includeDateInSeries ?? this.includeDateInSeries,
      thermalPrinterName: thermalPrinterName ?? this.thermalPrinterName,
      thermalPrinterAddress:
          thermalPrinterAddress ?? this.thermalPrinterAddress,
      thermalPaperWidthMm: thermalPaperWidthMm ?? this.thermalPaperWidthMm,
      autoPrintReceiptOnPos:
          autoPrintReceiptOnPos ?? this.autoPrintReceiptOnPos,
      upiGatewayMode: upiGatewayMode ?? this.upiGatewayMode,
      upiVerifyApiUrl: upiVerifyApiUrl ?? this.upiVerifyApiUrl,
      upiMerchantId: upiMerchantId ?? this.upiMerchantId,
      defaultSalesCommissionPercent:
          defaultSalesCommissionPercent ?? this.defaultSalesCommissionPercent,
      autoPostCommissionToPayroll:
          autoPostCommissionToPayroll ?? this.autoPostCommissionToPayroll,
      panNumber: panNumber ?? this.panNumber,
      businessEmail: businessEmail ?? this.businessEmail,
      bankAccountName: bankAccountName ?? this.bankAccountName,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      bankIfscCode: bankIfscCode ?? this.bankIfscCode,
      bankNameBranch: bankNameBranch ?? this.bankNameBranch,
      signatureBase64: signatureBase64 ?? this.signatureBase64,
      defaultDueDays: defaultDueDays ?? this.defaultDueDays,
    );
  }
}
