import 'package:cloud_firestore/cloud_firestore.dart';

class OrderItem {
  final String productId;
  final String productName;
  final String packLabel;
  final double unitPrice;
  final double packDeliveryCharge;
  final int quantity;
  final String hsnCode;
  final double gstPercent;
  final bool gstInclusive;
  final double taxableAmount;
  final double taxAmount;

  const OrderItem({
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.unitPrice,
    required this.packDeliveryCharge,
    required this.quantity,
    this.hsnCode = '',
    this.gstPercent = 0,
    this.gstInclusive = true,
    this.taxableAmount = 0,
    this.taxAmount = 0,
  });

  double get lineSubtotal => unitPrice * quantity;
  double get lineDelivery => packDeliveryCharge * quantity;

  OrderItem copyWith({
    String? productId,
    String? productName,
    String? packLabel,
    double? unitPrice,
    double? packDeliveryCharge,
    int? quantity,
    String? hsnCode,
    double? gstPercent,
    bool? gstInclusive,
    double? taxableAmount,
    double? taxAmount,
  }) {
    return OrderItem(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      packLabel: packLabel ?? this.packLabel,
      unitPrice: unitPrice ?? this.unitPrice,
      packDeliveryCharge: packDeliveryCharge ?? this.packDeliveryCharge,
      quantity: quantity ?? this.quantity,
      hsnCode: hsnCode ?? this.hsnCode,
      gstPercent: gstPercent ?? this.gstPercent,
      gstInclusive: gstInclusive ?? this.gstInclusive,
      taxableAmount: taxableAmount ?? this.taxableAmount,
      taxAmount: taxAmount ?? this.taxAmount,
    );
  }

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    return OrderItem(
      productId: (map['productId'] ?? '') as String,
      productName: (map['productName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      unitPrice: ((map['unitPrice'] ?? 0) as num).toDouble(),
      packDeliveryCharge: ((map['packDeliveryCharge'] ?? 0) as num).toDouble(),
      quantity: (map['quantity'] ?? 1) as int,
      hsnCode: (map['hsnCode'] ?? '') as String,
      gstPercent: ((map['gstPercent'] ?? 0) as num).toDouble(),
      gstInclusive: (map['gstInclusive'] ?? true) as bool,
      taxableAmount: ((map['taxableAmount'] ?? 0) as num).toDouble(),
      taxAmount: ((map['taxAmount'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'packLabel': packLabel,
        'unitPrice': unitPrice,
        'packDeliveryCharge': packDeliveryCharge,
        'quantity': quantity,
        'hsnCode': hsnCode,
        'gstPercent': gstPercent,
        'gstInclusive': gstInclusive,
        'taxableAmount': taxableAmount,
        'taxAmount': taxAmount,
      };
}

class OrderModel {
  final String id;
  final String customerName;
  final String phone;
  final String address;
  final String pincode;
  final String district;
  final String customerGstin;
  final String placeOfSupply;
  final bool isInterState;
  final String invoiceNumber;
  final List<OrderItem> items;
  final double subtotal;
  final double taxableSubtotal;
  final double totalTax;
  final double discountPercent;
  final double discountAmount;
  final double deliveryCharge;
  final double totalAmount;
  final String status;
  final String paymentStatus;
  final String paymentMode;
  final double paidAmount;
  final DateTime? paidAt;
  final String trackingId;
  final String notes;
  final bool reviewSent;
  final bool isPromotional;
  final bool stockDeducted;
  final List<OrderItem> stockDeductedItems;
  final String pricingTier;
  final String quotationId;
  final double rtoLossCharge;
  final bool codRemitted;
  final bool isPosOrder;
  final String sourceDocId;
  final String sourceDocType;
  final String sourceChallanId;
  final Map<String, double> paymentBreakdown;
  final double voucherAllocatedAmount;
  final String unitId;
  final String unitName;
  final String channelType; // 'direct' | 'retail' | 'wholesale' | 'distributor'
  final String approvalStatus; // 'approved' | 'pending_approval' | 'rejected'
  final String submittedByEmail;
  final String upiRefId;
  final String upiTransactionUtr;
  final String upiVerificationStatus; // 'unverified' | 'utr_verified' | 'gateway_verified'
  final DateTime? upiVerifiedAt;
  final String routeId;
  final String routeName;
  final String salesmanId;
  final String salesmanName;
  final double commissionAmount;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? dueDate;
  final DateTime? dispatchedAt;
  final DateTime? deletedAt;

  static const List<String> channelTypes = [
    'direct',
    'retail',
    'wholesale',
    'distributor',
  ];

  static const List<String> approvalStatuses = [
    'approved',
    'pending_approval',
    'rejected',
  ];

  static const List<String> statuses = [
    'New Inquiry',
    'Address Received',
    'Confirmed',
    'Dispatched',
    'Delivered',
    'Review Sent',
    'RTO',
  ];

  static bool isStockTriggerStatus(String status) {
    return status == 'Confirmed' ||
        status == 'Dispatched' ||
        status == 'Delivered' ||
        status == 'Review Sent';
  }

  static const List<String> paymentStatuses = [
    'Pending',
    'Paid',
    'Partial',
  ];

  static const List<String> paymentModes = [
    'Cash',
    'UPI',
    'Card/Swipe',
    'Bank Transfer',
    'COD',
  ];

  const OrderModel({
    required this.id,
    required this.customerName,
    required this.phone,
    this.address = '',
    this.pincode = '',
    this.district = '',
    this.customerGstin = '',
    this.placeOfSupply = '',
    this.isInterState = false,
    this.invoiceNumber = '',
    required this.items,
    required this.subtotal,
    this.taxableSubtotal = 0,
    this.totalTax = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    required this.deliveryCharge,
    required this.totalAmount,
    this.status = 'New Inquiry',
    this.paymentStatus = 'Pending',
    this.paymentMode = '',
    this.paidAmount = 0,
    this.paidAt,
    this.trackingId = '',
    this.notes = '',
    this.reviewSent = false,
    this.isPromotional = false,
    this.stockDeducted = false,
    this.stockDeductedItems = const [],
    this.pricingTier = 'retail',
    this.quotationId = '',
    this.rtoLossCharge = 0,
    this.codRemitted = false,
    this.isPosOrder = false,
    this.sourceDocId = '',
    this.sourceDocType = '',
    this.sourceChallanId = '',
    this.paymentBreakdown = const {},
    this.voucherAllocatedAmount = 0,
    this.unitId = '',
    this.unitName = '',
    this.channelType = 'direct',
    this.approvalStatus = 'approved',
    this.submittedByEmail = '',
    this.upiRefId = '',
    this.upiTransactionUtr = '',
    this.upiVerificationStatus = 'unverified',
    this.upiVerifiedAt,
    this.routeId = '',
    this.routeName = '',
    this.salesmanId = '',
    this.salesmanName = '',
    this.commissionAmount = 0,
    this.isDeleted = false,
    required this.createdAt,
    this.dueDate,
    this.dispatchedAt,
    this.deletedAt,
  });

  DateTime resolveDueDate(int defaultDueDays) =>
      dueDate ?? createdAt.add(Duration(days: defaultDueDays.clamp(0, 365)));

  String get displayInvoiceNumber {
    if (invoiceNumber.trim().isNotEmpty) return invoiceNumber.trim();
    final cleanId = id.trim();
    if (cleanId.isEmpty) return 'INV-NEW';
    final shortId =
        cleanId.length > 6 ? cleanId.substring(0, 6).toUpperCase() : cleanId.toUpperCase();
    return 'INV-$shortId';
  }

  bool get isRto => status == 'RTO';
  bool get isCodOrder => paymentMode.trim().toLowerCase() == 'cod';
  bool get isPendingApproval => approvalStatus == 'pending_approval';
  bool get isRejectedOrder => approvalStatus == 'rejected';
  bool get isApprovedOrder => !isPendingApproval && !isRejectedOrder;
  bool get isOutletOrder => channelType != 'direct' || unitId.isNotEmpty;

  bool get isReviewDue {
    if (reviewSent || isRto || dispatchedAt == null) return false;
    return DateTime.now().difference(dispatchedAt!).inDays >= 4;
  }

  bool get isPaid => !isPromotional && !isRto && paymentStatus == 'Paid';
  bool get isPartialPaid => !isPromotional && !isRto && paymentStatus == 'Partial';
  bool get isPaymentPending => !isPromotional && !isRto && paymentStatus != 'Paid';
  bool get isPaidOrBeyond => !isPromotional && !isRto && paymentStatus == 'Paid';
  bool get needsGstBill => !isPromotional && !isRto;

  double get effectivePaidAmount {
    if (isPromotional || isRto) return 0.0;
    if (paymentStatus == 'Paid') {
      return paidAmount > 0 ? paidAmount : totalAmount;
    }
    if (paymentStatus == 'Partial') {
      return paidAmount.clamp(0.0, totalAmount);
    }
    return 0.0;
  }

  double get balanceDue => (isPromotional || isRto)
      ? 0.0
      : (totalAmount - effectivePaidAmount).clamp(0.0, totalAmount);

  String get itemsSummary =>
      items.map((e) => '${e.productName} (${e.packLabel}) x${e.quantity}').join(', ');

  OrderModel copyWith({
    String? id,
    String? customerName,
    String? phone,
    String? address,
    String? pincode,
    String? district,
    String? customerGstin,
    String? placeOfSupply,
    bool? isInterState,
    String? invoiceNumber,
    List<OrderItem>? items,
    double? subtotal,
    double? taxableSubtotal,
    double? totalTax,
    double? discountPercent,
    double? discountAmount,
    double? deliveryCharge,
    double? totalAmount,
    String? status,
    String? paymentStatus,
    String? paymentMode,
    double? paidAmount,
    DateTime? paidAt,
    String? trackingId,
    String? notes,
    bool? reviewSent,
    bool? isPromotional,
    bool? stockDeducted,
    List<OrderItem>? stockDeductedItems,
    String? pricingTier,
    String? quotationId,
    double? rtoLossCharge,
    bool? codRemitted,
    bool? isPosOrder,
    String? sourceDocId,
    String? sourceDocType,
    String? sourceChallanId,
    Map<String, double>? paymentBreakdown,
    double? voucherAllocatedAmount,
    String? unitId,
    String? unitName,
    String? channelType,
    String? approvalStatus,
    String? submittedByEmail,
    String? upiRefId,
    String? upiTransactionUtr,
    String? upiVerificationStatus,
    DateTime? upiVerifiedAt,
    String? routeId,
    String? routeName,
    String? salesmanId,
    String? salesmanName,
    double? commissionAmount,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? dueDate,
    DateTime? dispatchedAt,
    DateTime? deletedAt,
  }) {
    return OrderModel(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      district: district ?? this.district,
      customerGstin: customerGstin ?? this.customerGstin,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      isInterState: isInterState ?? this.isInterState,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      items: items ?? this.items,
      subtotal: subtotal ?? this.subtotal,
      taxableSubtotal: taxableSubtotal ?? this.taxableSubtotal,
      totalTax: totalTax ?? this.totalTax,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      deliveryCharge: deliveryCharge ?? this.deliveryCharge,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentMode: paymentMode ?? this.paymentMode,
      paidAmount: paidAmount ?? this.paidAmount,
      paidAt: paidAt ?? this.paidAt,
      trackingId: trackingId ?? this.trackingId,
      notes: notes ?? this.notes,
      reviewSent: reviewSent ?? this.reviewSent,
      isPromotional: isPromotional ?? this.isPromotional,
      stockDeducted: stockDeducted ?? this.stockDeducted,
      stockDeductedItems: stockDeductedItems ?? this.stockDeductedItems,
      pricingTier: pricingTier ?? this.pricingTier,
      quotationId: quotationId ?? this.quotationId,
      rtoLossCharge: rtoLossCharge ?? this.rtoLossCharge,
      codRemitted: codRemitted ?? this.codRemitted,
      isPosOrder: isPosOrder ?? this.isPosOrder,
      sourceDocId: sourceDocId ?? this.sourceDocId,
      sourceDocType: sourceDocType ?? this.sourceDocType,
      sourceChallanId: sourceChallanId ?? this.sourceChallanId,
      paymentBreakdown: paymentBreakdown ?? this.paymentBreakdown,
      voucherAllocatedAmount:
          voucherAllocatedAmount ?? this.voucherAllocatedAmount,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      channelType: channelType ?? this.channelType,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      submittedByEmail: submittedByEmail ?? this.submittedByEmail,
      upiRefId: upiRefId ?? this.upiRefId,
      upiTransactionUtr: upiTransactionUtr ?? this.upiTransactionUtr,
      upiVerificationStatus:
          upiVerificationStatus ?? this.upiVerificationStatus,
      upiVerifiedAt: upiVerifiedAt ?? this.upiVerifiedAt,
      routeId: routeId ?? this.routeId,
      routeName: routeName ?? this.routeName,
      salesmanId: salesmanId ?? this.salesmanId,
      salesmanName: salesmanName ?? this.salesmanName,
      commissionAmount: commissionAmount ?? this.commissionAmount,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      dueDate: dueDate ?? this.dueDate,
      dispatchedAt: dispatchedAt ?? this.dispatchedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  static (String status, String paymentStatus, double paidAmount)
      resolveLegacyStatuses({
    required String rawStatus,
    String? rawPaymentStatus,
    double? rawPaidAmount,
    required double totalAmount,
  }) {
    String resolvedStatus;
    String resolvedPayment;
    double resolvedPaidAmt;

    if (rawPaymentStatus == null || rawPaymentStatus.trim().isEmpty) {
      if (rawStatus == 'Paid') {
        resolvedStatus = 'Confirmed';
        resolvedPayment = 'Paid';
        resolvedPaidAmt = rawPaidAmount ?? totalAmount;
      } else if (rawStatus == 'Payment Pending') {
        resolvedStatus = 'Address Received';
        resolvedPayment = 'Pending';
        resolvedPaidAmt = 0;
      } else if (rawStatus == 'Dispatched' ||
          rawStatus == 'Delivered' ||
          rawStatus == 'Review Sent') {
        resolvedStatus = rawStatus;
        resolvedPayment = 'Paid';
        resolvedPaidAmt = rawPaidAmount ?? totalAmount;
      } else {
        resolvedStatus =
            statuses.contains(rawStatus) ? rawStatus : 'New Inquiry';
        resolvedPayment = 'Pending';
        resolvedPaidAmt = 0;
      }
    } else {
      resolvedPayment = paymentStatuses.contains(rawPaymentStatus)
          ? rawPaymentStatus
          : 'Pending';
      if (rawStatus == 'Paid') {
        resolvedStatus = 'Confirmed';
      } else if (rawStatus == 'Payment Pending') {
        resolvedStatus = 'Address Received';
      } else {
        resolvedStatus =
            statuses.contains(rawStatus) ? rawStatus : 'New Inquiry';
      }
      if (resolvedPayment == 'Paid') {
        resolvedPaidAmt = (rawPaidAmount != null && rawPaidAmount > 0)
            ? rawPaidAmount
            : totalAmount;
      } else if (resolvedPayment == 'Partial') {
        resolvedPaidAmt = (rawPaidAmount ?? 0).clamp(0.0, totalAmount);
      } else {
        resolvedPaidAmt = 0;
      }
    }

    return (resolvedStatus, resolvedPayment, resolvedPaidAmt);
  }

  factory OrderModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    final total = ((map['totalAmount'] ?? 0) as num).toDouble();
    final rawStatus = (map['status'] ?? 'New Inquiry') as String;
    final rawPaymentStatus = map['paymentStatus'] as String?;
    final rawPaidAmt = map['paidAmount'] != null
        ? (map['paidAmount'] as num).toDouble()
        : null;

    final (resolvedStatus, resolvedPayment, resolvedPaidAmt) =
        resolveLegacyStatuses(
      rawStatus: rawStatus,
      rawPaymentStatus: rawPaymentStatus,
      rawPaidAmount: rawPaidAmt,
      totalAmount: total,
    );

    final rawChannel = ((map['channelType'] ?? 'direct') as String).trim().toLowerCase();
    final rawApproval =
        ((map['approvalStatus'] ?? 'approved') as String).trim().toLowerCase();

    return OrderModel(
      id: id,
      customerName: (map['customerName'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      pincode: (map['pincode'] ?? '') as String,
      district: (map['district'] ?? '') as String,
      customerGstin: (map['customerGstin'] ?? '') as String,
      placeOfSupply: (map['placeOfSupply'] ?? '') as String,
      isInterState: (map['isInterState'] ?? false) as bool,
      invoiceNumber: (map['invoiceNumber'] ?? '') as String,
      items: rawItems
          .map((e) => OrderItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      subtotal: ((map['subtotal'] ?? 0) as num).toDouble(),
      taxableSubtotal: ((map['taxableSubtotal'] ?? 0) as num).toDouble(),
      totalTax: ((map['totalTax'] ?? 0) as num).toDouble(),
      discountPercent: ((map['discountPercent'] ?? 0) as num).toDouble(),
      discountAmount: ((map['discountAmount'] ?? 0) as num).toDouble(),
      deliveryCharge: ((map['deliveryCharge'] ?? 0) as num).toDouble(),
      totalAmount: total,
      status: resolvedStatus,
      paymentStatus: resolvedPayment,
      paymentMode: (map['paymentMode'] ?? '') as String,
      paidAmount: resolvedPaidAmt,
      paidAt: map['paidAt'] != null ? parseDate(map['paidAt']) : null,
      trackingId: (map['trackingId'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      reviewSent: (map['reviewSent'] ?? false) as bool,
      isPromotional: (map['isPromotional'] ?? false) as bool,
      stockDeducted: (map['stockDeducted'] ?? false) as bool,
      stockDeductedItems: (map['stockDeductedItems'] as List<dynamic>? ?? [])
          .map((e) => OrderItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      pricingTier: (map['pricingTier'] ?? 'retail') as String,
      quotationId: (map['quotationId'] ?? '') as String,
      rtoLossCharge: ((map['rtoLossCharge'] ?? 0) as num).toDouble(),
      codRemitted: (map['codRemitted'] ?? false) as bool,
      isPosOrder: (map['isPosOrder'] ?? false) as bool,
      sourceDocId: (map['sourceDocId'] ?? '') as String,
      sourceDocType: (map['sourceDocType'] ?? '') as String,
      sourceChallanId: (map['sourceChallanId'] ?? '') as String,
      paymentBreakdown: _parseBreakdown(map['paymentBreakdown']),
      voucherAllocatedAmount:
          ((map['voucherAllocatedAmount'] ?? 0) as num).toDouble(),
      unitId: (map['unitId'] ?? '') as String,
      unitName: (map['unitName'] ?? '') as String,
      channelType: channelTypes.contains(rawChannel) ? rawChannel : 'direct',
      approvalStatus:
          approvalStatuses.contains(rawApproval) ? rawApproval : 'approved',
      submittedByEmail: (map['submittedByEmail'] ?? '') as String,
      upiRefId: (map['upiRefId'] ?? '') as String,
      upiTransactionUtr: (map['upiTransactionUtr'] ?? '') as String,
      upiVerificationStatus:
          (map['upiVerificationStatus'] ?? 'unverified') as String,
      upiVerifiedAt: map['upiVerifiedAt'] != null
          ? parseDate(map['upiVerifiedAt'])
          : null,
      routeId: (map['routeId'] ?? '') as String,
      routeName: (map['routeName'] ?? '') as String,
      salesmanId: (map['salesmanId'] ?? '') as String,
      salesmanName: (map['salesmanName'] ?? '') as String,
      commissionAmount: ((map['commissionAmount'] ?? 0) as num).toDouble(),
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: parseDate(map['createdAt']),
      dueDate: map['dueDate'] != null ? parseDate(map['dueDate']) : null,
      dispatchedAt:
          map['dispatchedAt'] != null ? parseDate(map['dispatchedAt']) : null,
      deletedAt:
          map['deletedAt'] != null ? parseDate(map['deletedAt']) : null,
    );
  }

  static Map<String, double> _parseBreakdown(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, double>{};
    for (final entry in raw.entries) {
      final val = entry.value;
      if (val is num && val > 0) {
        out['${entry.key}'] = val.toDouble();
      }
    }
    return out;
  }

  Map<String, dynamic> toMap() => {
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'pincode': pincode,
        'district': district,
        'customerGstin': customerGstin,
        'placeOfSupply': placeOfSupply,
        'isInterState': isInterState,
        'invoiceNumber': invoiceNumber,
        'items': items.map((e) => e.toMap()).toList(),
        'subtotal': subtotal,
        'taxableSubtotal': taxableSubtotal,
        'totalTax': totalTax,
        'discountPercent': discountPercent,
        'discountAmount': discountAmount,
        'deliveryCharge': deliveryCharge,
        'totalAmount': totalAmount,
        'status': status,
        'paymentStatus': paymentStatus,
        'paymentMode': paymentMode,
        'paidAmount': paidAmount,
        'paidAt': paidAt != null ? Timestamp.fromDate(paidAt!) : null,
        'trackingId': trackingId,
        'notes': notes,
        'reviewSent': reviewSent,
        'isPromotional': isPromotional,
        'stockDeducted': stockDeducted,
        'stockDeductedItems':
            stockDeductedItems.map((e) => e.toMap()).toList(),
        'pricingTier': pricingTier,
        'quotationId': quotationId,
        'rtoLossCharge': rtoLossCharge,
        'codRemitted': codRemitted,
        'isPosOrder': isPosOrder,
        'sourceDocId': sourceDocId,
        'sourceDocType': sourceDocType,
        'sourceChallanId': sourceChallanId,
        'paymentBreakdown': paymentBreakdown,
        'voucherAllocatedAmount': voucherAllocatedAmount,
        'unitId': unitId,
        'unitName': unitName,
        'channelType': channelType,
        'approvalStatus': approvalStatus,
        'submittedByEmail': submittedByEmail,
        if (upiRefId.isNotEmpty) 'upiRefId': upiRefId,
        if (upiTransactionUtr.isNotEmpty)
          'upiTransactionUtr': upiTransactionUtr,
        if (upiVerificationStatus != 'unverified')
          'upiVerificationStatus': upiVerificationStatus,
        if (upiVerifiedAt != null)
          'upiVerifiedAt': Timestamp.fromDate(upiVerifiedAt!),
        if (routeId.isNotEmpty) 'routeId': routeId,
        if (routeName.isNotEmpty) 'routeName': routeName,
        if (salesmanId.isNotEmpty) 'salesmanId': salesmanId,
        if (salesmanName.isNotEmpty) 'salesmanName': salesmanName,
        if (commissionAmount > 0) 'commissionAmount': commissionAmount,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        if (dueDate != null) 'dueDate': Timestamp.fromDate(dueDate!),
        'dispatchedAt':
            dispatchedAt != null ? Timestamp.fromDate(dispatchedAt!) : null,
        'deletedAt':
            deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}
