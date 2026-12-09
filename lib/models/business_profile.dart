import 'voucher_models.dart';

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
  });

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
    );
  }
}
