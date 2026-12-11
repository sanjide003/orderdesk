import 'package:cloud_firestore/cloud_firestore.dart';
import 'order_model.dart';
import 'purchase_models.dart';

DateTime _vParseDt(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw) ?? (fallback ?? DateTime.now());
  }
  return fallback ?? DateTime.now();
}

DateTime? _vParseOptDt(dynamic raw) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw);
  }
  return null;
}

double _vR2(double v) => (v * 100).roundToDouble() / 100.0;

class VoucherTypeKey {
  static const String saleInvoice = 'sale_invoice';
  static const String mobilePos = 'mobile_pos';
  static const String quotation = 'quotation';
  static const String proforma = 'proforma';
  static const String saleOrder = 'sale_order';
  static const String deliveryChallan = 'delivery_challan';
  static const String paymentIn = 'payment_in';
  static const String creditNote = 'credit_note';
  static const String purchaseOrder = 'purchase_order';
  static const String purchaseBill = 'purchase_bill';
  static const String paymentOut = 'payment_out';
  static const String debitNote = 'debit_note';
  static const String stockTransfer = 'stock_transfer';
  static const String productionRequest = 'production_request';

  static const List<String> allKeys = [
    saleInvoice,
    mobilePos,
    quotation,
    proforma,
    saleOrder,
    deliveryChallan,
    paymentIn,
    creditNote,
    purchaseOrder,
    purchaseBill,
    paymentOut,
    debitNote,
    stockTransfer,
    productionRequest,
  ];
}

class DocumentSeriesConfig {
  final String prefix;
  final int nextNumber;
  final int padding;
  final bool includeFy;
  final bool? includeDate; // null = follow global BusinessProfile.includeDateInSeries

  const DocumentSeriesConfig({
    required this.prefix,
    this.nextNumber = 1,
    this.padding = 4,
    this.includeFy = false,
    this.includeDate,
  });

  static String fiscalYearTag(DateTime date) {
    final fyStartYear = date.month >= 4 ? date.year : date.year - 1;
    final y1 = (fyStartYear % 100).toString().padLeft(2, '0');
    final y2 = ((fyStartYear + 1) % 100).toString().padLeft(2, '0');
    return '$y1-$y2';
  }

  static String dateCodeTag(DateTime date) {
    final yy = (date.year % 100).toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '$yy$mm$dd';
  }

  bool effectiveIncludeDate(bool globalIncludeDate) =>
      includeDate ?? globalIncludeDate;

  String format(
    int seq,
    DateTime date, {
    bool globalIncludeDate = true,
  }) {
    final cleanPrefix = prefix.trim().isEmpty ? 'DOC-' : prefix.trim();
    final safeSeq = seq < 1 ? 1 : seq;
    final padded = safeSeq.toString().padLeft(padding.clamp(1, 8), '0');
    final useDate = effectiveIncludeDate(globalIncludeDate);

    if (includeFy) {
      final base = cleanPrefix.replaceAll(RegExp(r'[-/]+$'), '');
      if (useDate) {
        return '$base/${fiscalYearTag(date)}/${dateCodeTag(date)}/$padded';
      }
      return '$base/${fiscalYearTag(date)}/$padded';
    }

    if (useDate) {
      if (cleanPrefix.endsWith('/')) {
        return '$cleanPrefix${dateCodeTag(date)}/$padded';
      }
      final base = cleanPrefix.replaceAll(RegExp(r'[-/]+$'), '');
      return '$base-${dateCodeTag(date)}-$padded';
    }

    final needsDash = !cleanPrefix.endsWith('-') && !cleanPrefix.endsWith('/');
    return needsDash ? '$cleanPrefix-$padded' : '$cleanPrefix$padded';
  }

  String preview(DateTime date, {bool globalIncludeDate = true}) =>
      format(nextNumber, date, globalIncludeDate: globalIncludeDate);

  DocumentSeriesConfig copyWith({
    String? prefix,
    int? nextNumber,
    int? padding,
    bool? includeFy,
    bool? includeDate,
    bool clearIncludeDate = false,
  }) {
    return DocumentSeriesConfig(
      prefix: prefix ?? this.prefix,
      nextNumber: nextNumber ?? this.nextNumber,
      padding: padding ?? this.padding,
      includeFy: includeFy ?? this.includeFy,
      includeDate: clearIncludeDate ? null : (includeDate ?? this.includeDate),
    );
  }

  factory DocumentSeriesConfig.fromMap(
    Map<String, dynamic> map, {
    required String defaultPrefix,
  }) {
    return DocumentSeriesConfig(
      prefix: (map['prefix'] ?? defaultPrefix) as String,
      nextNumber: ((map['nextNumber'] ?? 1) as num).toInt().clamp(1, 9999999),
      padding: ((map['padding'] ?? 4) as num).toInt().clamp(2, 8),
      includeFy: (map['includeFy'] ?? false) as bool,
      includeDate:
          map['includeDate'] is bool ? map['includeDate'] as bool : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'prefix': prefix,
        'nextNumber': nextNumber,
        'padding': padding,
        'includeFy': includeFy,
        if (includeDate != null) 'includeDate': includeDate,
      };

  static Map<String, DocumentSeriesConfig> defaults({
    String invoicePrefix = 'INV-',
  }) {
    final cleanInv =
        invoicePrefix.trim().isEmpty ? 'INV-' : invoicePrefix.trim();
    return {
      VoucherTypeKey.saleInvoice: DocumentSeriesConfig(prefix: cleanInv),
      VoucherTypeKey.mobilePos: const DocumentSeriesConfig(prefix: 'POS-'),
      VoucherTypeKey.quotation: const DocumentSeriesConfig(prefix: 'QTN-'),
      VoucherTypeKey.proforma: const DocumentSeriesConfig(prefix: 'PI-'),
      VoucherTypeKey.saleOrder: const DocumentSeriesConfig(prefix: 'SO-'),
      VoucherTypeKey.deliveryChallan: const DocumentSeriesConfig(prefix: 'DC-'),
      VoucherTypeKey.paymentIn: const DocumentSeriesConfig(prefix: 'PAYIN-'),
      VoucherTypeKey.creditNote: const DocumentSeriesConfig(prefix: 'CN-'),
      VoucherTypeKey.purchaseOrder: const DocumentSeriesConfig(prefix: 'PO-'),
      VoucherTypeKey.purchaseBill: const DocumentSeriesConfig(prefix: 'PB-'),
      VoucherTypeKey.paymentOut: const DocumentSeriesConfig(prefix: 'PAYOUT-'),
      VoucherTypeKey.debitNote: const DocumentSeriesConfig(prefix: 'DN-'),
      VoucherTypeKey.stockTransfer: const DocumentSeriesConfig(prefix: 'STN-'),
      VoucherTypeKey.productionRequest: const DocumentSeriesConfig(prefix: 'PRQ-'),
    };
  }
}

class SaleDocumentModel {
  static const String typeProforma = 'proforma';
  static const String typeSaleOrder = 'sale_order';
  static const String typeDeliveryChallan = 'delivery_challan';

  static const List<String> statuses = [
    'Open',
    'Dispatched',
    'Converted',
    'Cancelled',
  ];

  final String id;
  final String docNumber;
  final String docType; // 'proforma' | 'sale_order' | 'delivery_challan'
  final String customerId;
  final String customerName;
  final String phone;
  final String address;
  final String pincode;
  final String district;
  final String customerGstin;
  final String placeOfSupply;
  final bool isInterState;
  final String pricingTier;
  final List<OrderItem> items;
  final double subtotal;
  final double taxableSubtotal;
  final double totalTax;
  final double discountPercent;
  final double discountAmount;
  final double deliveryCharge;
  final double totalAmount;
  final DateTime docDate;
  final DateTime dueDate;
  final String status; // 'Open' | 'Dispatched' | 'Converted' | 'Cancelled'
  final bool stockDeducted;
  final List<OrderItem> stockDeductedItems;
  final String sourceDocId;
  final String sourceDocType;
  final String sourceDocNumber;
  final String convertedToDocId;
  final String convertedToDocNumber;
  final String convertedToType;
  final String vehicleNumber;
  final String transporterName;
  final bool hidePriceOnChallan;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const SaleDocumentModel({
    required this.id,
    this.docNumber = '',
    required this.docType,
    this.customerId = '',
    required this.customerName,
    this.phone = '',
    this.address = '',
    this.pincode = '',
    this.district = '',
    this.customerGstin = '',
    this.placeOfSupply = '',
    this.isInterState = false,
    this.pricingTier = 'retail',
    this.items = const [],
    this.subtotal = 0,
    this.taxableSubtotal = 0,
    this.totalTax = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.deliveryCharge = 0,
    required this.totalAmount,
    required this.docDate,
    required this.dueDate,
    this.status = 'Open',
    this.stockDeducted = false,
    this.stockDeductedItems = const [],
    this.sourceDocId = '',
    this.sourceDocType = '',
    this.sourceDocNumber = '',
    this.convertedToDocId = '',
    this.convertedToDocNumber = '',
    this.convertedToType = '',
    this.vehicleNumber = '',
    this.transporterName = '',
    this.hidePriceOnChallan = false,
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isProforma => docType == typeProforma;
  bool get isSaleOrder => docType == typeSaleOrder;
  bool get isDeliveryChallan => docType == typeDeliveryChallan;

  String get defaultPrefix {
    switch (docType) {
      case typeProforma:
        return 'PI';
      case typeSaleOrder:
        return 'SO';
      case typeDeliveryChallan:
        return 'DC';
      default:
        return 'DOC';
    }
  }

  String get displayDocNumber {
    if (docNumber.trim().isNotEmpty) return docNumber.trim();
    if (id.trim().isEmpty) return '$defaultPrefix-NEW';
    final shortId =
        id.length > 6 ? id.substring(0, 6).toUpperCase() : id.toUpperCase();
    return '$defaultPrefix-$shortId';
  }

  String get itemsSummary =>
      items.map((e) => '${e.productName} (${e.packLabel}) x${e.quantity}').join(', ');

  SaleDocumentModel copyWith({
    String? id,
    String? docNumber,
    String? docType,
    String? customerId,
    String? customerName,
    String? phone,
    String? address,
    String? pincode,
    String? district,
    String? customerGstin,
    String? placeOfSupply,
    bool? isInterState,
    String? pricingTier,
    List<OrderItem>? items,
    double? subtotal,
    double? taxableSubtotal,
    double? totalTax,
    double? discountPercent,
    double? discountAmount,
    double? deliveryCharge,
    double? totalAmount,
    DateTime? docDate,
    DateTime? dueDate,
    String? status,
    bool? stockDeducted,
    List<OrderItem>? stockDeductedItems,
    String? sourceDocId,
    String? sourceDocType,
    String? sourceDocNumber,
    String? convertedToDocId,
    String? convertedToDocNumber,
    String? convertedToType,
    String? vehicleNumber,
    String? transporterName,
    bool? hidePriceOnChallan,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return SaleDocumentModel(
      id: id ?? this.id,
      docNumber: docNumber ?? this.docNumber,
      docType: docType ?? this.docType,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      district: district ?? this.district,
      customerGstin: customerGstin ?? this.customerGstin,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      isInterState: isInterState ?? this.isInterState,
      pricingTier: pricingTier ?? this.pricingTier,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      taxableSubtotal: taxableSubtotal ?? this.taxableSubtotal,
      totalTax: totalTax ?? this.totalTax,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      deliveryCharge: deliveryCharge ?? this.deliveryCharge,
      totalAmount: totalAmount ?? this.totalAmount,
      docDate: docDate ?? this.docDate,
      dueDate: dueDate ?? this.dueDate,
      status: status ?? this.status,
      stockDeducted: stockDeducted ?? this.stockDeducted,
      stockDeductedItems: stockDeductedItems ?? this.stockDeductedItems,
      sourceDocId: sourceDocId ?? this.sourceDocId,
      sourceDocType: sourceDocType ?? this.sourceDocType,
      sourceDocNumber: sourceDocNumber ?? this.sourceDocNumber,
      convertedToDocId: convertedToDocId ?? this.convertedToDocId,
      convertedToDocNumber: convertedToDocNumber ?? this.convertedToDocNumber,
      convertedToType: convertedToType ?? this.convertedToType,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      transporterName: transporterName ?? this.transporterName,
      hidePriceOnChallan: hidePriceOnChallan ?? this.hidePriceOnChallan,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory SaleDocumentModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    final rawDeducted = (map['stockDeductedItems'] as List<dynamic>? ?? []);
    return SaleDocumentModel(
      id: id,
      docNumber: (map['docNumber'] ?? '') as String,
      docType: (map['docType'] ?? typeSaleOrder) as String,
      customerId: (map['customerId'] ?? '') as String,
      customerName: (map['customerName'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      pincode: (map['pincode'] ?? '') as String,
      district: (map['district'] ?? '') as String,
      customerGstin: (map['customerGstin'] ?? '') as String,
      placeOfSupply: (map['placeOfSupply'] ?? '') as String,
      isInterState: (map['isInterState'] ?? false) as bool,
      pricingTier: (map['pricingTier'] ?? 'retail') as String,
      items: rawItems
          .map((e) => OrderItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      subtotal: ((map['subtotal'] ?? 0) as num).toDouble(),
      taxableSubtotal: ((map['taxableSubtotal'] ?? 0) as num).toDouble(),
      totalTax: ((map['totalTax'] ?? 0) as num).toDouble(),
      discountPercent: ((map['discountPercent'] ?? 0) as num).toDouble(),
      discountAmount: ((map['discountAmount'] ?? 0) as num).toDouble(),
      deliveryCharge: ((map['deliveryCharge'] ?? 0) as num).toDouble(),
      totalAmount: ((map['totalAmount'] ?? 0) as num).toDouble(),
      docDate: _vParseDt(map['docDate'], fallback: _vParseDt(map['createdAt'])),
      dueDate: _vParseDt(map['dueDate']),
      status: (map['status'] ?? 'Open') as String,
      stockDeducted: (map['stockDeducted'] ?? false) as bool,
      stockDeductedItems: rawDeducted
          .map((e) => OrderItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      sourceDocId: (map['sourceDocId'] ?? '') as String,
      sourceDocType: (map['sourceDocType'] ?? '') as String,
      sourceDocNumber: (map['sourceDocNumber'] ?? '') as String,
      convertedToDocId: (map['convertedToDocId'] ?? '') as String,
      convertedToDocNumber: (map['convertedToDocNumber'] ?? '') as String,
      convertedToType: (map['convertedToType'] ?? '') as String,
      vehicleNumber: (map['vehicleNumber'] ?? '') as String,
      transporterName: (map['transporterName'] ?? '') as String,
      hidePriceOnChallan: (map['hidePriceOnChallan'] ?? false) as bool,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _vParseDt(map['createdAt']),
      deletedAt: _vParseOptDt(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'docNumber': docNumber,
        'docType': docType,
        'customerId': customerId,
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'pincode': pincode,
        'district': district,
        'customerGstin': customerGstin,
        'placeOfSupply': placeOfSupply,
        'isInterState': isInterState,
        'pricingTier': pricingTier,
        'items': items.map((e) => e.toMap()).toList(),
        'subtotal': subtotal,
        'taxableSubtotal': taxableSubtotal,
        'totalTax': totalTax,
        'discountPercent': discountPercent,
        'discountAmount': discountAmount,
        'deliveryCharge': deliveryCharge,
        'totalAmount': totalAmount,
        'docDate': Timestamp.fromDate(docDate),
        'dueDate': Timestamp.fromDate(dueDate),
        'status': status,
        'stockDeducted': stockDeducted,
        'stockDeductedItems':
            stockDeductedItems.map((e) => e.toMap()).toList(),
        'sourceDocId': sourceDocId,
        'sourceDocType': sourceDocType,
        'sourceDocNumber': sourceDocNumber,
        'convertedToDocId': convertedToDocId,
        'convertedToDocNumber': convertedToDocNumber,
        'convertedToType': convertedToType,
        'vehicleNumber': vehicleNumber,
        'transporterName': transporterName,
        'hidePriceOnChallan': hidePriceOnChallan,
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class PurchaseOrderModel {
  static const List<String> statuses = [
    'Open',
    'Converted',
    'Cancelled',
  ];

  final String id;
  final String poNumber;
  final String supplierId;
  final String supplierName;
  final String supplierGstin;
  final DateTime poDate;
  final DateTime expectedDate;
  final String placeOfSupply;
  final bool isInterState;
  final String gstMode;
  final double billGstPercent;
  final bool billGstInclusive;
  final List<PurchaseItem> items;
  final double subtotalTaxable;
  final double cgstTotal;
  final double sgstTotal;
  final double igstTotal;
  final double totalTax;
  final double otherCharges;
  final double grandTotal;
  final String status; // 'Open' | 'Converted' | 'Cancelled'
  final String convertedPurchaseId;
  final String convertedBillNumber;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  const PurchaseOrderModel({
    required this.id,
    required this.poNumber,
    this.supplierId = '',
    required this.supplierName,
    this.supplierGstin = '',
    required this.poDate,
    required this.expectedDate,
    this.placeOfSupply = '',
    this.isInterState = false,
    this.gstMode = 'item_wise',
    this.billGstPercent = 0,
    this.billGstInclusive = false,
    this.items = const [],
    this.subtotalTaxable = 0,
    this.cgstTotal = 0,
    this.sgstTotal = 0,
    this.igstTotal = 0,
    this.totalTax = 0,
    this.otherCharges = 0,
    this.grandTotal = 0,
    this.status = 'Open',
    this.convertedPurchaseId = '',
    this.convertedBillNumber = '',
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  String get displayPoNumber {
    if (poNumber.trim().isNotEmpty) return poNumber.trim();
    if (id.trim().isEmpty) return 'PO-NEW';
    final shortId =
        id.length > 6 ? id.substring(0, 6).toUpperCase() : id.toUpperCase();
    return 'PO-$shortId';
  }

  String get itemsSummary => items
      .map((e) =>
          '${e.itemName} (${e.qty.toStringAsFixed(e.qty == e.qty.roundToDouble() ? 0 : 2)} ${e.unit})')
      .join(', ');

  static PurchaseOrderModel calculateAndBuild({
    String id = '',
    required String poNumber,
    required String supplierId,
    required String supplierName,
    String supplierGstin = '',
    required DateTime poDate,
    required DateTime expectedDate,
    String placeOfSupply = '',
    bool isInterState = false,
    required String gstMode,
    double billGstPercent = 0,
    bool billGstInclusive = false,
    required List<PurchaseItem> items,
    double otherCharges = 0,
    String status = 'Open',
    String convertedPurchaseId = '',
    String convertedBillNumber = '',
    String notes = '',
    DateTime? createdAt,
  }) {
    final computedItems = <PurchaseItem>[];
    double taxableSum = 0;
    double taxSum = 0;

    if (gstMode == 'item_wise') {
      for (final raw in items) {
        final gross = _vR2(raw.qty * raw.rate);
        double taxable;
        double tax;
        double lineTotal;
        if (raw.gstPercent > 0) {
          if (raw.gstInclusive) {
            taxable = _vR2(gross / (1 + raw.gstPercent / 100.0));
            tax = _vR2(gross - taxable);
            lineTotal = gross;
          } else {
            taxable = gross;
            tax = _vR2(taxable * (raw.gstPercent / 100.0));
            lineTotal = _vR2(taxable + tax);
          }
        } else {
          taxable = gross;
          tax = 0;
          lineTotal = gross;
        }
        taxableSum = _vR2(taxableSum + taxable);
        taxSum = _vR2(taxSum + tax);
        computedItems.add(raw.copyWith(
          taxableAmount: taxable,
          taxAmount: tax,
          lineTotal: lineTotal,
        ));
      }
    } else if (gstMode == 'bill_level') {
      double rawSum = 0;
      for (final raw in items) {
        final gross = _vR2(raw.qty * raw.rate);
        rawSum = _vR2(rawSum + gross);
        computedItems.add(raw.copyWith(
          gstPercent: billGstPercent,
          gstInclusive: billGstInclusive,
          taxableAmount: gross,
          taxAmount: 0,
          lineTotal: gross,
        ));
      }
      if (billGstPercent > 0 && rawSum > 0) {
        if (billGstInclusive) {
          taxableSum = _vR2(rawSum / (1 + billGstPercent / 100.0));
          taxSum = _vR2(rawSum - taxableSum);
        } else {
          taxableSum = rawSum;
          taxSum = _vR2(rawSum * (billGstPercent / 100.0));
        }
      } else {
        taxableSum = rawSum;
      }
    } else {
      for (final raw in items) {
        final gross = _vR2(raw.qty * raw.rate);
        taxableSum = _vR2(taxableSum + gross);
        computedItems.add(raw.copyWith(
          gstPercent: 0,
          taxableAmount: gross,
          taxAmount: 0,
          lineTotal: gross,
        ));
      }
    }

    final cgst = isInterState ? 0.0 : _vR2(taxSum / 2);
    final sgst = isInterState ? 0.0 : _vR2(taxSum - cgst);
    final igst = isInterState ? taxSum : 0.0;
    final grand = _vR2(taxableSum + taxSum + otherCharges);

    return PurchaseOrderModel(
      id: id,
      poNumber: poNumber,
      supplierId: supplierId,
      supplierName: supplierName,
      supplierGstin: supplierGstin.toUpperCase(),
      poDate: poDate,
      expectedDate: expectedDate,
      placeOfSupply: placeOfSupply,
      isInterState: isInterState,
      gstMode: gstMode,
      billGstPercent: billGstPercent,
      billGstInclusive: billGstInclusive,
      items: computedItems,
      subtotalTaxable: taxableSum,
      cgstTotal: cgst,
      sgstTotal: sgst,
      igstTotal: igst,
      totalTax: taxSum,
      otherCharges: _vR2(otherCharges),
      grandTotal: grand,
      status: status,
      convertedPurchaseId: convertedPurchaseId,
      convertedBillNumber: convertedBillNumber,
      notes: notes,
      createdAt: createdAt ?? DateTime.now(),
    );
  }

  PurchaseOrderModel copyWith({
    String? id,
    String? poNumber,
    String? supplierId,
    String? supplierName,
    String? supplierGstin,
    DateTime? poDate,
    DateTime? expectedDate,
    String? placeOfSupply,
    bool? isInterState,
    String? gstMode,
    double? billGstPercent,
    bool? billGstInclusive,
    List<PurchaseItem>? items,
    double? subtotalTaxable,
    double? cgstTotal,
    double? sgstTotal,
    double? igstTotal,
    double? totalTax,
    double? otherCharges,
    double? grandTotal,
    String? status,
    String? convertedPurchaseId,
    String? convertedBillNumber,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return PurchaseOrderModel(
      id: id ?? this.id,
      poNumber: poNumber ?? this.poNumber,
      supplierId: supplierId ?? this.supplierId,
      supplierName: supplierName ?? this.supplierName,
      supplierGstin: supplierGstin ?? this.supplierGstin,
      poDate: poDate ?? this.poDate,
      expectedDate: expectedDate ?? this.expectedDate,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      isInterState: isInterState ?? this.isInterState,
      gstMode: gstMode ?? this.gstMode,
      billGstPercent: billGstPercent ?? this.billGstPercent,
      billGstInclusive: billGstInclusive ?? this.billGstInclusive,
      items: items ?? this.items,
      subtotalTaxable: subtotalTaxable ?? this.subtotalTaxable,
      cgstTotal: cgstTotal ?? this.cgstTotal,
      sgstTotal: sgstTotal ?? this.sgstTotal,
      igstTotal: igstTotal ?? this.igstTotal,
      totalTax: totalTax ?? this.totalTax,
      otherCharges: otherCharges ?? this.otherCharges,
      grandTotal: grandTotal ?? this.grandTotal,
      status: status ?? this.status,
      convertedPurchaseId: convertedPurchaseId ?? this.convertedPurchaseId,
      convertedBillNumber: convertedBillNumber ?? this.convertedBillNumber,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory PurchaseOrderModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    return PurchaseOrderModel(
      id: id,
      poNumber: (map['poNumber'] ?? '') as String,
      supplierId: (map['supplierId'] ?? '') as String,
      supplierName: (map['supplierName'] ?? '') as String,
      supplierGstin: (map['supplierGstin'] ?? '') as String,
      poDate: _vParseDt(map['poDate']),
      expectedDate: _vParseDt(map['expectedDate']),
      placeOfSupply: (map['placeOfSupply'] ?? '') as String,
      isInterState: (map['isInterState'] ?? false) as bool,
      gstMode: (map['gstMode'] ?? 'item_wise') as String,
      billGstPercent: ((map['billGstPercent'] ?? 0) as num).toDouble(),
      billGstInclusive: (map['billGstInclusive'] ?? false) as bool,
      items: rawItems
          .map((e) => PurchaseItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      subtotalTaxable: ((map['subtotalTaxable'] ?? 0) as num).toDouble(),
      cgstTotal: ((map['cgstTotal'] ?? 0) as num).toDouble(),
      sgstTotal: ((map['sgstTotal'] ?? 0) as num).toDouble(),
      igstTotal: ((map['igstTotal'] ?? 0) as num).toDouble(),
      totalTax: ((map['totalTax'] ?? 0) as num).toDouble(),
      otherCharges: ((map['otherCharges'] ?? 0) as num).toDouble(),
      grandTotal: ((map['grandTotal'] ?? 0) as num).toDouble(),
      status: (map['status'] ?? 'Open') as String,
      convertedPurchaseId: (map['convertedPurchaseId'] ?? '') as String,
      convertedBillNumber: (map['convertedBillNumber'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _vParseOptDt(map['deletedAt']),
      createdAt: _vParseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'poNumber': poNumber,
        'supplierId': supplierId,
        'supplierName': supplierName,
        'supplierGstin': supplierGstin,
        'poDate': Timestamp.fromDate(poDate),
        'expectedDate': Timestamp.fromDate(expectedDate),
        'placeOfSupply': placeOfSupply,
        'isInterState': isInterState,
        'gstMode': gstMode,
        'billGstPercent': billGstPercent,
        'billGstInclusive': billGstInclusive,
        'items': items.map((e) => e.toMap()).toList(),
        'subtotalTaxable': subtotalTaxable,
        'cgstTotal': cgstTotal,
        'sgstTotal': sgstTotal,
        'igstTotal': igstTotal,
        'totalTax': totalTax,
        'otherCharges': otherCharges,
        'grandTotal': grandTotal,
        'status': status,
        'convertedPurchaseId': convertedPurchaseId,
        'convertedBillNumber': convertedBillNumber,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

class PaymentAllocation {
  final String billId;
  final String billNumber;
  final DateTime billDate;
  final double billTotal;
  final double allocatedAmount;

  const PaymentAllocation({
    required this.billId,
    required this.billNumber,
    required this.billDate,
    required this.billTotal,
    required this.allocatedAmount,
  });

  factory PaymentAllocation.fromMap(Map<String, dynamic> map) {
    return PaymentAllocation(
      billId: (map['billId'] ?? '') as String,
      billNumber: (map['billNumber'] ?? '') as String,
      billDate: _vParseDt(map['billDate']),
      billTotal: ((map['billTotal'] ?? 0) as num).toDouble(),
      allocatedAmount: ((map['allocatedAmount'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'billId': billId,
        'billNumber': billNumber,
        'billDate': Timestamp.fromDate(billDate),
        'billTotal': billTotal,
        'allocatedAmount': allocatedAmount,
      };
}

class PaymentVoucherModel {
  static const String typeIn = 'payment_in';
  static const String typeOut = 'payment_out';

  static const List<String> paymentModes = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Cheque',
    'Card/Swipe',
  ];

  final String id;
  final String voucherNumber;
  final String voucherType; // 'payment_in' | 'payment_out'
  final DateTime date;
  final String partyId;
  final String partyName;
  final String partyPhone;
  final String partyGstin;
  final String accountId;
  final String paymentMode;
  final String referenceNo;
  final double totalAmount;
  final double allocatedAmount;
  final double advanceAmount;
  final List<PaymentAllocation> allocations;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const PaymentVoucherModel({
    required this.id,
    required this.voucherNumber,
    required this.voucherType,
    required this.date,
    this.partyId = '',
    required this.partyName,
    this.partyPhone = '',
    this.partyGstin = '',
    this.accountId = 'acc_bank',
    this.paymentMode = 'UPI',
    this.referenceNo = '',
    required this.totalAmount,
    this.allocatedAmount = 0,
    this.advanceAmount = 0,
    this.allocations = const [],
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isPaymentIn => voucherType == typeIn;
  bool get isPaymentOut => voucherType == typeOut;

  String get displayVoucherNumber {
    if (voucherNumber.trim().isNotEmpty) return voucherNumber.trim();
    final pfx = isPaymentIn ? 'PAYIN' : 'PAYOUT';
    if (id.trim().isEmpty) return '$pfx-NEW';
    final shortId =
        id.length > 6 ? id.substring(0, 6).toUpperCase() : id.toUpperCase();
    return '$pfx-$shortId';
  }

  /// Allocates [totalPayment] FIFO across oldest unpaid bills first.
  static List<PaymentAllocation> allocateFifo({
    required double totalPayment,
    required List<({String id, String number, DateTime date, double total, double balanceDue})>
        unpaidBills,
  }) {
    final sorted = List.of(unpaidBills)
      ..sort((a, b) => a.date.compareTo(b.date));
    double remaining = _vR2(totalPayment);
    final result = <PaymentAllocation>[];
    for (final b in sorted) {
      if (remaining <= 0.009) break;
      if (b.balanceDue <= 0.009) continue;
      final apply = remaining >= b.balanceDue ? b.balanceDue : remaining;
      final rounded = _vR2(apply);
      if (rounded > 0) {
        result.add(PaymentAllocation(
          billId: b.id,
          billNumber: b.number,
          billDate: b.date,
          billTotal: b.total,
          allocatedAmount: rounded,
        ));
        remaining = _vR2(remaining - rounded);
      }
    }
    return result;
  }

  PaymentVoucherModel copyWith({
    String? id,
    String? voucherNumber,
    String? voucherType,
    DateTime? date,
    String? partyId,
    String? partyName,
    String? partyPhone,
    String? partyGstin,
    String? accountId,
    String? paymentMode,
    String? referenceNo,
    double? totalAmount,
    double? allocatedAmount,
    double? advanceAmount,
    List<PaymentAllocation>? allocations,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return PaymentVoucherModel(
      id: id ?? this.id,
      voucherNumber: voucherNumber ?? this.voucherNumber,
      voucherType: voucherType ?? this.voucherType,
      date: date ?? this.date,
      partyId: partyId ?? this.partyId,
      partyName: partyName ?? this.partyName,
      partyPhone: partyPhone ?? this.partyPhone,
      partyGstin: partyGstin ?? this.partyGstin,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      referenceNo: referenceNo ?? this.referenceNo,
      totalAmount: totalAmount ?? this.totalAmount,
      allocatedAmount: allocatedAmount ?? this.allocatedAmount,
      advanceAmount: advanceAmount ?? this.advanceAmount,
      allocations: allocations ?? this.allocations,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory PaymentVoucherModel.fromMap(String id, Map<String, dynamic> map) {
    final rawAllocs = (map['allocations'] as List<dynamic>? ?? []);
    return PaymentVoucherModel(
      id: id,
      voucherNumber: (map['voucherNumber'] ?? '') as String,
      voucherType: (map['voucherType'] ?? typeIn) as String,
      date: _vParseDt(map['date']),
      partyId: (map['partyId'] ?? '') as String,
      partyName: (map['partyName'] ?? '') as String,
      partyPhone: (map['partyPhone'] ?? '') as String,
      partyGstin: (map['partyGstin'] ?? '') as String,
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'UPI') as String,
      referenceNo: (map['referenceNo'] ?? '') as String,
      totalAmount: ((map['totalAmount'] ?? 0) as num).toDouble(),
      allocatedAmount: ((map['allocatedAmount'] ?? 0) as num).toDouble(),
      advanceAmount: ((map['advanceAmount'] ?? 0) as num).toDouble(),
      allocations: rawAllocs
          .map((e) =>
              PaymentAllocation.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _vParseDt(map['createdAt']),
      deletedAt: _vParseOptDt(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'voucherNumber': voucherNumber,
        'voucherType': voucherType,
        'date': Timestamp.fromDate(date),
        'partyId': partyId,
        'partyName': partyName,
        'partyPhone': partyPhone,
        'partyGstin': partyGstin,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'referenceNo': referenceNo,
        'totalAmount': totalAmount,
        'allocatedAmount': allocatedAmount,
        'advanceAmount': advanceAmount,
        'allocations': allocations.map((e) => e.toMap()).toList(),
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}
