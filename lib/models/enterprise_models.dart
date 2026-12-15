import 'package:cloud_firestore/cloud_firestore.dart';
import 'order_model.dart';

class QuotationModel {
  final String id;
  final String quoteNumber;
  final String customerName;
  final String phone;
  final String address;
  final String pincode;
  final String district;
  final String customerGstin;
  final String placeOfSupply;
  final bool isInterState;
  final String pricingTier; // 'retail' | 'wholesale' | 'distributor'
  final List<OrderItem> items;
  final double subtotal;
  final double taxableSubtotal;
  final double totalTax;
  final double discountPercent;
  final double discountAmount;
  final double deliveryCharge;
  final double totalAmount;
  final DateTime validUntil;
  final String status; // 'Draft' | 'Sent' | 'Converted' | 'Expired'
  final String convertedOrderId;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  static const List<String> statuses = ['Draft', 'Sent', 'Converted', 'Expired'];

  const QuotationModel({
    required this.id,
    this.quoteNumber = '',
    required this.customerName,
    this.phone = '',
    this.address = '',
    this.pincode = '',
    this.district = '',
    this.customerGstin = '',
    this.placeOfSupply = '',
    this.isInterState = false,
    this.pricingTier = 'retail',
    required this.items,
    required this.subtotal,
    this.taxableSubtotal = 0,
    this.totalTax = 0,
    this.discountPercent = 0,
    this.discountAmount = 0,
    this.deliveryCharge = 0,
    required this.totalAmount,
    required this.validUntil,
    this.status = 'Draft',
    this.convertedOrderId = '',
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  String get displayQuoteNumber {
    if (quoteNumber.trim().isNotEmpty) return quoteNumber.trim();
    if (id.trim().isEmpty) return 'QTN-NEW';
    final shortId = id.length > 6 ? id.substring(0, 6).toUpperCase() : id.toUpperCase();
    return 'QTN-$shortId';
  }

  QuotationModel copyWith({
    String? id,
    String? quoteNumber,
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
    DateTime? validUntil,
    String? status,
    String? convertedOrderId,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return QuotationModel(
      id: id ?? this.id,
      quoteNumber: quoteNumber ?? this.quoteNumber,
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
      validUntil: validUntil ?? this.validUntil,
      status: status ?? this.status,
      convertedOrderId: convertedOrderId ?? this.convertedOrderId,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory QuotationModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    DateTime? parseOptDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    final rawItems = (map['items'] as List<dynamic>? ?? []);
    return QuotationModel(
      id: id,
      quoteNumber: (map['quoteNumber'] ?? '') as String,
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
      validUntil: parseDate(map['validUntil']),
      status: (map['status'] ?? 'Draft') as String,
      convertedOrderId: (map['convertedOrderId'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: parseDate(map['createdAt']),
      deletedAt: parseOptDate(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'quoteNumber': quoteNumber,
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
        'validUntil': Timestamp.fromDate(validUntil),
        'status': status,
        'convertedOrderId': convertedOrderId,
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class NoteReturnItem {
  final String itemId; // productId for credit note, rawMaterialId for debit note
  final String itemName;
  final String packLabel;
  final double qty;
  final String unit;
  final double rate;
  final double gstPercent;
  final double taxableAmount;
  final double taxAmount;
  final bool restoreToStock;

  const NoteReturnItem({
    this.itemId = '',
    required this.itemName,
    this.packLabel = '',
    required this.qty,
    this.unit = 'pcs',
    required this.rate,
    this.gstPercent = 0,
    this.taxableAmount = 0,
    this.taxAmount = 0,
    this.restoreToStock = true,
  });

  factory NoteReturnItem.fromMap(Map<String, dynamic> map) {
    return NoteReturnItem(
      itemId: (map['itemId'] ?? '') as String,
      itemName: (map['itemName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      qty: ((map['qty'] ?? 0) as num).toDouble(),
      unit: (map['unit'] ?? 'pcs') as String,
      rate: ((map['rate'] ?? 0) as num).toDouble(),
      gstPercent: ((map['gstPercent'] ?? 0) as num).toDouble(),
      taxableAmount: ((map['taxableAmount'] ?? 0) as num).toDouble(),
      taxAmount: ((map['taxAmount'] ?? 0) as num).toDouble(),
      restoreToStock: (map['restoreToStock'] ?? true) as bool,
    );
  }

  Map<String, dynamic> toMap() => {
        'itemId': itemId,
        'itemName': itemName,
        'packLabel': packLabel,
        'qty': qty,
        'unit': unit,
        'rate': rate,
        'gstPercent': gstPercent,
        'taxableAmount': taxableAmount,
        'taxAmount': taxAmount,
        'restoreToStock': restoreToStock,
      };
}

class CreditDebitNoteModel {
  final String id;
  final String noteNumber;
  final String noteType; // 'credit_note' | 'debit_note'
  final String referenceId; // orderId or purchaseId
  final String referenceNumber;
  final String partyName;
  final String partyGstin;
  final String placeOfSupply;
  final bool isInterState;
  final String reason; // 'Sales Return' | 'Damage / Defect' | 'RTO Return' | 'Rate Difference' | 'Purchase Return'
  final List<NoteReturnItem> items;
  final double subtotalTaxable;
  final double cgstTotal;
  final double sgstTotal;
  final double igstTotal;
  final double totalTax;
  final double totalAmount;
  final bool settledViaCash;
  final String accountId;
  final String paymentMode;
  final bool stockSynced;
  final DateTime date;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  static const List<String> reasons = [
    'Sales Return',
    'RTO Return',
    'Damage / Defect',
    'Rate Difference',
    'Purchase Return',
  ];

  const CreditDebitNoteModel({
    required this.id,
    required this.noteNumber,
    required this.noteType,
    this.referenceId = '',
    this.referenceNumber = '',
    required this.partyName,
    this.partyGstin = '',
    this.placeOfSupply = '',
    this.isInterState = false,
    this.reason = 'Sales Return',
    this.items = const [],
    required this.subtotalTaxable,
    this.cgstTotal = 0,
    this.sgstTotal = 0,
    this.igstTotal = 0,
    this.totalTax = 0,
    required this.totalAmount,
    this.settledViaCash = true,
    this.accountId = 'acc_bank',
    this.paymentMode = 'Bank Transfer',
    this.stockSynced = false,
    required this.date,
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isCreditNote => noteType == 'credit_note';
  bool get isDebitNote => noteType == 'debit_note';

  CreditDebitNoteModel copyWith({
    String? id,
    String? noteNumber,
    String? noteType,
    String? referenceId,
    String? referenceNumber,
    String? partyName,
    String? partyGstin,
    String? placeOfSupply,
    bool? isInterState,
    String? reason,
    List<NoteReturnItem>? items,
    double? subtotalTaxable,
    double? cgstTotal,
    double? sgstTotal,
    double? igstTotal,
    double? totalTax,
    double? totalAmount,
    bool? settledViaCash,
    String? accountId,
    String? paymentMode,
    bool? stockSynced,
    DateTime? date,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return CreditDebitNoteModel(
      id: id ?? this.id,
      noteNumber: noteNumber ?? this.noteNumber,
      noteType: noteType ?? this.noteType,
      referenceId: referenceId ?? this.referenceId,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      partyName: partyName ?? this.partyName,
      partyGstin: partyGstin ?? this.partyGstin,
      placeOfSupply: placeOfSupply ?? this.placeOfSupply,
      isInterState: isInterState ?? this.isInterState,
      reason: reason ?? this.reason,
      items: items ?? this.items,
      subtotalTaxable: subtotalTaxable ?? this.subtotalTaxable,
      cgstTotal: cgstTotal ?? this.cgstTotal,
      sgstTotal: sgstTotal ?? this.sgstTotal,
      igstTotal: igstTotal ?? this.igstTotal,
      totalTax: totalTax ?? this.totalTax,
      totalAmount: totalAmount ?? this.totalAmount,
      settledViaCash: settledViaCash ?? this.settledViaCash,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      stockSynced: stockSynced ?? this.stockSynced,
      date: date ?? this.date,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory CreditDebitNoteModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    DateTime? parseOptDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    final rawItems = (map['items'] as List<dynamic>? ?? []);
    return CreditDebitNoteModel(
      id: id,
      noteNumber: (map['noteNumber'] ?? '') as String,
      noteType: (map['noteType'] ?? 'credit_note') as String,
      referenceId: (map['referenceId'] ?? '') as String,
      referenceNumber: (map['referenceNumber'] ?? '') as String,
      partyName: (map['partyName'] ?? '') as String,
      partyGstin: (map['partyGstin'] ?? '') as String,
      placeOfSupply: (map['placeOfSupply'] ?? '') as String,
      isInterState: (map['isInterState'] ?? false) as bool,
      reason: (map['reason'] ?? 'Sales Return') as String,
      items: rawItems
          .map((e) => NoteReturnItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      subtotalTaxable: ((map['subtotalTaxable'] ?? 0) as num).toDouble(),
      cgstTotal: ((map['cgstTotal'] ?? 0) as num).toDouble(),
      sgstTotal: ((map['sgstTotal'] ?? 0) as num).toDouble(),
      igstTotal: ((map['igstTotal'] ?? 0) as num).toDouble(),
      totalTax: ((map['totalTax'] ?? 0) as num).toDouble(),
      totalAmount: ((map['totalAmount'] ?? 0) as num).toDouble(),
      settledViaCash: (map['settledViaCash'] ?? true) as bool,
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'Bank Transfer') as String,
      stockSynced: (map['stockSynced'] ?? false) as bool,
      date: parseDate(map['date']),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: parseDate(map['createdAt']),
      deletedAt: parseOptDate(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'noteNumber': noteNumber,
        'noteType': noteType,
        'referenceId': referenceId,
        'referenceNumber': referenceNumber,
        'partyName': partyName,
        'partyGstin': partyGstin,
        'placeOfSupply': placeOfSupply,
        'isInterState': isInterState,
        'reason': reason,
        'items': items.map((e) => e.toMap()).toList(),
        'subtotalTaxable': subtotalTaxable,
        'cgstTotal': cgstTotal,
        'sgstTotal': sgstTotal,
        'igstTotal': igstTotal,
        'totalTax': totalTax,
        'totalAmount': totalAmount,
        'settledViaCash': settledViaCash,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'stockSynced': stockSynced,
        'date': Timestamp.fromDate(date),
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class StaffRoleAccess {
  static const String syntheticPhoneDomain = '@orderdesk.phone';

  final String id; // lowercase authEmail (real email or synthetic phone login ID)
  final String email; // real email (empty when mobile-only)
  final String phone; // normalized digits (empty when email-only)
  final String authEmail; // Firebase Auth email used for sign-in & rules lookup
  final String name;
  final String
      role; // 'owner' | 'accountant' | 'production' | 'outlet_partner' | 'sales' | 'warehouse'
  final String unitId;
  final String unitName;
  final bool active;
  final DateTime updatedAt;

  static const List<String> roles = [
    'owner',
    'accountant',
    'production',
    'outlet_partner',
    'sales',
    'warehouse',
  ];

  static const List<String> leanStartupRoles = [
    'owner',
    'accountant',
    'production',
    'outlet_partner',
  ];

  const StaffRoleAccess({
    required this.id,
    this.email = '',
    this.phone = '',
    this.authEmail = '',
    this.name = '',
    this.role = 'sales',
    this.unitId = '',
    this.unitName = '',
    this.active = true,
    required this.updatedAt,
  });

  static String normalizeEmailId(String raw) => raw.trim().toLowerCase();

  static String normalizePhoneKey(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      return digits.substring(1);
    }
    return digits;
  }

  static bool isValidPhoneKey(String raw) {
    final digits = normalizePhoneKey(raw);
    return digits.length >= 7 && digits.length <= 15;
  }

  static bool isSyntheticPhoneEmail(String raw) =>
      raw.trim().toLowerCase().endsWith(syntheticPhoneDomain);

  static String syntheticPhoneAuthEmail(String rawPhone) {
    final p = normalizePhoneKey(rawPhone);
    if (p.length < 7) return '';
    return 'm_$p$syntheticPhoneDomain';
  }

  static String extractPhoneFromSyntheticEmail(String rawEmail) {
    final lower = rawEmail.trim().toLowerCase();
    if (!isSyntheticPhoneEmail(lower)) return '';
    var inner = lower.substring(0, lower.length - syntheticPhoneDomain.length);
    if (inner.startsWith('m_')) inner = inner.substring(2);
    return normalizePhoneKey(inner);
  }

  static String formatAuthIdentifier(String? rawEmail) {
    final clean = (rawEmail ?? '').trim();
    if (clean.isEmpty) return '';
    if (isSyntheticPhoneEmail(clean)) {
      final digits = extractPhoneFromSyntheticEmail(clean);
      return digits.isEmpty ? clean : digits;
    }
    return clean;
  }

  bool get hasRealEmail {
    final clean = email.trim().toLowerCase();
    return clean.contains('@') && !isSyntheticPhoneEmail(clean);
  }

  bool get hasPhone => normalizePhoneKey(phone).length >= 7;

  String get effectiveAuthEmail {
    final explicitAuth = authEmail.trim().toLowerCase();
    if (explicitAuth.contains('@')) return explicitAuth;
    if (hasRealEmail) return email.trim().toLowerCase();
    if (hasPhone) return syntheticPhoneAuthEmail(phone);
    return id.trim().toLowerCase();
  }

  String get displayContact {
    if (hasRealEmail && hasPhone) {
      return '${email.trim().toLowerCase()} · ${normalizePhoneKey(phone)}';
    }
    if (hasRealEmail) return email.trim().toLowerCase();
    if (hasPhone) return normalizePhoneKey(phone);
    return formatAuthIdentifier(id);
  }

  StaffRoleAccess copyWith({
    String? id,
    String? email,
    String? phone,
    String? authEmail,
    String? name,
    String? role,
    String? unitId,
    String? unitName,
    bool? active,
    DateTime? updatedAt,
  }) {
    return StaffRoleAccess(
      id: id ?? this.id,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      authEmail: authEmail ?? this.authEmail,
      name: name ?? this.name,
      role: role ?? this.role,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      active: active ?? this.active,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory StaffRoleAccess.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    final rawAuth = ((map['authEmail'] ?? '') as String).trim().toLowerCase();
    var rawEmail = ((map['email'] ?? '') as String).trim().toLowerCase();
    var rawPhone = normalizePhoneKey((map['phone'] ?? '') as String);

    if (rawEmail.isEmpty && !isSyntheticPhoneEmail(id) && id.contains('@')) {
      rawEmail = id.trim().toLowerCase();
    }
    if (isSyntheticPhoneEmail(rawEmail)) {
      if (rawPhone.isEmpty) {
        rawPhone = extractPhoneFromSyntheticEmail(rawEmail);
      }
      rawEmail = '';
    }
    if (rawPhone.isEmpty && isSyntheticPhoneEmail(id)) {
      rawPhone = extractPhoneFromSyntheticEmail(id);
    }

    final resolvedAuth = rawAuth.contains('@')
        ? rawAuth
        : (rawEmail.contains('@')
            ? rawEmail
            : (rawPhone.isNotEmpty
                ? syntheticPhoneAuthEmail(rawPhone)
                : id.trim().toLowerCase()));

    return StaffRoleAccess(
      id: id,
      email: rawEmail,
      phone: rawPhone,
      authEmail: resolvedAuth,
      name: (map['name'] ?? '') as String,
      role: roles.contains(map['role']) ? map['role'] as String : 'sales',
      unitId: (map['unitId'] ?? '') as String,
      unitName: (map['unitName'] ?? '') as String,
      active: (map['active'] ?? true) as bool,
      updatedAt: parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    final cleanEmail = hasRealEmail ? email.trim().toLowerCase() : '';
    final cleanPhone = normalizePhoneKey(phone);
    final resolvedAuth = effectiveAuthEmail;
    return {
      'email': cleanEmail,
      'phone': cleanPhone,
      'authEmail': resolvedAuth,
      'name': name,
      'role': role,
      'unitId': unitId,
      'unitName': unitName,
      'active': active,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}

class RolePermissionMatrix {
  static const Map<String, Set<String>> _allowedTabsByRole = {
    'owner': {
      'home',
      'new_order',
      'mobile_pos',
      'orders',
      'quotations_returns',
      'proforma_invoice',
      'sale_order',
      'delivery_challan',
      'payment_in',
      'sale_return',
      'customer_ledger',
      'bills',
      'products',
      'raw_materials',
      'purchases',
      'purchase_order',
      'payment_out',
      'purchase_return',
      'supplier_ledger',
      'production',
      'stock_ledger',
      'income_expense',
      'cash_bank',
      'staff_payroll',
      'gst_reports',
      'customers',
      'templates',
      'bulk_whatsapp',
      'message_logs',
      'erp_plan',
      'settings',
      'bin',
      'governance',
      'analytics_backup',
      'branch_transfers',
      'routes_commissions',
    },
    'accountant': {
      'home',
      'orders',
      'quotations_returns',
      'proforma_invoice',
      'sale_order',
      'delivery_challan',
      'payment_in',
      'sale_return',
      'customer_ledger',
      'bills',
      'products',
      'raw_materials',
      'purchases',
      'purchase_order',
      'payment_out',
      'purchase_return',
      'supplier_ledger',
      'stock_ledger',
      'income_expense',
      'cash_bank',
      'staff_payroll',
      'gst_reports',
      'customers',
      'erp_plan',
      'analytics_backup',
      'branch_transfers',
      'routes_commissions',
    },
    'sales': {
      'home',
      'new_order',
      'mobile_pos',
      'orders',
      'quotations_returns',
      'proforma_invoice',
      'sale_order',
      'delivery_challan',
      'payment_in',
      'sale_return',
      'customer_ledger',
      'bills',
      'products',
      'customers',
      'templates',
      'bulk_whatsapp',
      'message_logs',
      'erp_plan',
      'branch_transfers',
      'routes_commissions',
    },
    'warehouse': {
      'home',
      'orders',
      'sale_order',
      'delivery_challan',
      'purchase_order',
      'bills',
      'products',
      'raw_materials',
      'production',
      'stock_ledger',
      'quotations_returns',
      'sale_return',
      'purchase_return',
      'erp_plan',
      'branch_transfers',
    },
    'production': {
      'home',
      'orders',
      'sale_order',
      'delivery_challan',
      'purchase_order',
      'bills',
      'products',
      'raw_materials',
      'production',
      'stock_ledger',
      'quotations_returns',
      'sale_return',
      'purchase_return',
      'erp_plan',
      'branch_transfers',
    },
    'outlet_partner': {
      'outlet_portal',
    },
  };

  static bool isDisabledOrUnassigned(String role) {
    final normalized = role.trim().toLowerCase();
    return normalized == 'disabled' || normalized == 'unassigned';
  }

  static bool isOutletPartner(String role) =>
      role.trim().toLowerCase() == 'outlet_partner';

  static bool canApproveOutletOrders(String role) {
    final normalized = role.trim().toLowerCase();
    return normalized == 'owner' || normalized == 'accountant';
  }

  static bool canManageBusinessUnits(String role) {
    final normalized = role.trim().toLowerCase();
    return normalized == 'owner' || normalized == 'accountant';
  }

  static bool canAccessTab(String role, String keyId) {
    final normalized = role.trim().toLowerCase();
    if (isDisabledOrUnassigned(normalized)) return false;
    final set = _allowedTabsByRole[normalized] ?? _allowedTabsByRole['owner']!;
    return set.contains(keyId);
  }

  static bool canManageGovernance(String role) =>
      role.trim().toLowerCase() == 'owner';

  static bool canDeletePermanent(String role) =>
      role.trim().toLowerCase() == 'owner';

  static StaffRoleAccess? findRoleAssignment({
    required String? userEmail,
    required List<StaffRoleAccess> roleAssignments,
  }) {
    final normalized = (userEmail ?? '').trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final r in roleAssignments) {
      if (r.id.trim().toLowerCase() == normalized ||
          r.effectiveAuthEmail == normalized ||
          (r.hasRealEmail && r.email.trim().toLowerCase() == normalized)) {
        return r;
      }
    }
    return null;
  }

  static String resolveUserRole({
    required String? userEmail,
    required List<StaffRoleAccess> roleAssignments,
  }) {
    if (roleAssignments.isEmpty) return 'owner';
    final normalized = (userEmail ?? '').trim().toLowerCase();
    if (normalized.isEmpty) return 'owner';
    for (final r in roleAssignments) {
      if (r.id.trim().toLowerCase() == normalized ||
          r.effectiveAuthEmail == normalized ||
          (r.hasRealEmail && r.email.trim().toLowerCase() == normalized)) {
        return r.active ? r.role : 'disabled';
      }
    }
    final hasActiveOwner =
        roleAssignments.any((r) => r.active && r.role == 'owner');
    return hasActiveOwner ? 'unassigned' : 'owner';
  }
}

class AuditLogEntry {
  final String id;
  final String actorEmail;
  final String actorRole;
  final String action;
  final String entityType;
  final String entityId;
  final String summary;
  final DateTime timestamp;

  const AuditLogEntry({
    required this.id,
    required this.actorEmail,
    required this.actorRole,
    required this.action,
    required this.entityType,
    this.entityId = '',
    required this.summary,
    required this.timestamp,
  });

  factory AuditLogEntry.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    return AuditLogEntry(
      id: id,
      actorEmail: (map['actorEmail'] ?? '') as String,
      actorRole: (map['actorRole'] ?? 'owner') as String,
      action: (map['action'] ?? '') as String,
      entityType: (map['entityType'] ?? '') as String,
      entityId: (map['entityId'] ?? '') as String,
      summary: (map['summary'] ?? '') as String,
      timestamp: parseDate(map['timestamp']),
    );
  }

  Map<String, dynamic> toMap() => {
        'actorEmail': actorEmail,
        'actorRole': actorRole,
        'action': action,
        'entityType': entityType,
        'entityId': entityId,
        'summary': summary,
        'timestamp': Timestamp.fromDate(timestamp),
      };
}

class RecurringExpenseModel {
  final String id;
  final String title;
  final String category;
  final double amount;
  final double gstAmount;
  final double gstRate;
  final String partyName;
  final String frequency; // 'monthly' | 'quarterly' | 'yearly'
  final int dueDay; // 1..28
  final DateTime nextDueDate;
  final int remindDaysBefore;
  final String accountId;
  final String paymentMode;
  final bool active;
  final DateTime? lastPaidAt;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  static const List<String> frequencies = ['monthly', 'quarterly', 'yearly'];

  const RecurringExpenseModel({
    required this.id,
    required this.title,
    this.category = 'Rent & Utilities',
    required this.amount,
    this.gstAmount = 0,
    this.gstRate = 0,
    this.partyName = '',
    this.frequency = 'monthly',
    this.dueDay = 5,
    required this.nextDueDate,
    this.remindDaysBefore = 3,
    this.accountId = 'acc_bank',
    this.paymentMode = 'Bank Transfer',
    this.active = true,
    this.lastPaidAt,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  bool isDueOrUpcoming(DateTime asOf) {
    if (!active || isDeleted) return false;
    final dayEnd = DateTime(asOf.year, asOf.month, asOf.day, 23, 59, 59);
    final window = dayEnd.add(Duration(days: remindDaysBefore));
    return !nextDueDate.isAfter(window);
  }

  bool isOverdue(DateTime asOf) {
    if (!active || isDeleted) return false;
    final todayStart = DateTime(asOf.year, asOf.month, asOf.day);
    return nextDueDate.isBefore(todayStart);
  }

  DateTime computeNextCycleDate() {
    final safeDay = dueDay.clamp(1, 28);
    if (frequency == 'quarterly') {
      return DateTime(nextDueDate.year, nextDueDate.month + 3, safeDay);
    }
    if (frequency == 'yearly') {
      return DateTime(nextDueDate.year + 1, nextDueDate.month, safeDay);
    }
    return DateTime(nextDueDate.year, nextDueDate.month + 1, safeDay);
  }

  RecurringExpenseModel copyWith({
    String? id,
    String? title,
    String? category,
    double? amount,
    double? gstAmount,
    double? gstRate,
    String? partyName,
    String? frequency,
    int? dueDay,
    DateTime? nextDueDate,
    int? remindDaysBefore,
    String? accountId,
    String? paymentMode,
    bool? active,
    DateTime? lastPaidAt,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return RecurringExpenseModel(
      id: id ?? this.id,
      title: title ?? this.title,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      gstAmount: gstAmount ?? this.gstAmount,
      gstRate: gstRate ?? this.gstRate,
      partyName: partyName ?? this.partyName,
      frequency: frequency ?? this.frequency,
      dueDay: dueDay ?? this.dueDay,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      active: active ?? this.active,
      lastPaidAt: lastPaidAt ?? this.lastPaidAt,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory RecurringExpenseModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
      return DateTime.now();
    }

    DateTime? parseOptDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    final rawFreq = (map['frequency'] ?? 'monthly') as String;
    return RecurringExpenseModel(
      id: id,
      title: (map['title'] ?? '') as String,
      category: (map['category'] ?? 'Rent & Utilities') as String,
      amount: ((map['amount'] ?? 0) as num).toDouble(),
      gstAmount: ((map['gstAmount'] ?? 0) as num).toDouble(),
      gstRate: ((map['gstRate'] ?? 0) as num).toDouble(),
      partyName: (map['partyName'] ?? '') as String,
      frequency: frequencies.contains(rawFreq) ? rawFreq : 'monthly',
      dueDay: ((map['dueDay'] ?? 5) as num).toInt().clamp(1, 28),
      nextDueDate: parseDate(map['nextDueDate']),
      remindDaysBefore: ((map['remindDaysBefore'] ?? 3) as num).toInt(),
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'Bank Transfer') as String,
      active: (map['active'] ?? true) as bool,
      lastPaidAt: parseOptDate(map['lastPaidAt']),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: parseOptDate(map['deletedAt']),
      createdAt: parseDate(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'category': category,
        'amount': amount,
        'gstAmount': gstAmount,
        'gstRate': gstRate,
        'partyName': partyName,
        'frequency': frequency,
        'dueDay': dueDay,
        'nextDueDate': Timestamp.fromDate(nextDueDate),
        'remindDaysBefore': remindDaysBefore,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'active': active,
        'lastPaidAt':
            lastPaidAt != null ? Timestamp.fromDate(lastPaidAt!) : null,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

class CodReconciliationRow {
  final String rawTrackingId;
  final String rawOrderRef;
  final String rawPhone;
  final double csvAmount;
  final String csvStatus;
  final OrderModel? matchedOrder;
  final String matchStatus; // 'matched' | 'amount_mismatch' | 'already_settled' | 'unmatched'

  const CodReconciliationRow({
    this.rawTrackingId = '',
    this.rawOrderRef = '',
    this.rawPhone = '',
    required this.csvAmount,
    this.csvStatus = '',
    this.matchedOrder,
    required this.matchStatus,
  });

  String get status => matchStatus;

  String get trackingOrRef => rawTrackingId.isNotEmpty
      ? rawTrackingId
      : (rawOrderRef.isNotEmpty ? rawOrderRef : rawPhone);
}
