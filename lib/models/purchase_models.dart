import 'package:cloud_firestore/cloud_firestore.dart';

DateTime _parseDt(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw) ?? (fallback ?? DateTime.now());
  }
  return fallback ?? DateTime.now();
}

double _r2(double v) => (v * 100).roundToDouble() / 100.0;

class SupplierModel {
  final String id;
  final String name;
  final String phone;
  final String gstin;
  final String pincode;
  final String state;
  final String stateCode;
  final String address;
  final double openingPayable;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  const SupplierModel({
    required this.id,
    required this.name,
    this.phone = '',
    this.gstin = '',
    this.pincode = '',
    this.state = '',
    this.stateCode = '',
    this.address = '',
    this.openingPayable = 0,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  factory SupplierModel.fromMap(String id, Map<String, dynamic> map) {
    return SupplierModel(
      id: id,
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      gstin: (map['gstin'] ?? '') as String,
      pincode: (map['pincode'] ?? '') as String,
      state: (map['state'] ?? '') as String,
      stateCode: (map['stateCode'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      openingPayable: ((map['openingPayable'] ?? 0) as num).toDouble(),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt:
          map['deletedAt'] != null ? _parseDt(map['deletedAt']) : null,
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'gstin': gstin,
        'pincode': pincode,
        'state': state,
        'stateCode': stateCode,
        'address': address,
        'openingPayable': openingPayable,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  SupplierModel copyWith({
    String? id,
    String? name,
    String? phone,
    String? gstin,
    String? pincode,
    String? state,
    String? stateCode,
    String? address,
    double? openingPayable,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return SupplierModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      gstin: gstin ?? this.gstin,
      pincode: pincode ?? this.pincode,
      state: state ?? this.state,
      stateCode: stateCode ?? this.stateCode,
      address: address ?? this.address,
      openingPayable: openingPayable ?? this.openingPayable,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class PurchaseItem {
  final String itemName;
  final String rawMaterialId;
  final String hsnCode;
  final double qty;
  final String unit;
  final double rate;
  final double gstPercent;
  final bool gstInclusive;
  final double taxableAmount;
  final double taxAmount;
  final double lineTotal;

  static const List<String> commonUnits = [
    'kg',
    'g',
    'litre',
    'ml',
    'pcs',
    'box',
    'bag',
  ];

  static const List<double> commonGstRates = [0, 5, 12, 18, 28];

  const PurchaseItem({
    required this.itemName,
    this.rawMaterialId = '',
    this.hsnCode = '',
    required this.qty,
    this.unit = 'kg',
    required this.rate,
    this.gstPercent = 0,
    this.gstInclusive = false,
    this.taxableAmount = 0,
    this.taxAmount = 0,
    this.lineTotal = 0,
  });

  factory PurchaseItem.fromMap(Map<String, dynamic> map) {
    return PurchaseItem(
      itemName: (map['itemName'] ?? '') as String,
      rawMaterialId: (map['rawMaterialId'] ?? '') as String,
      hsnCode: (map['hsnCode'] ?? '') as String,
      qty: ((map['qty'] ?? 0) as num).toDouble(),
      unit: (map['unit'] ?? 'kg') as String,
      rate: ((map['rate'] ?? 0) as num).toDouble(),
      gstPercent: ((map['gstPercent'] ?? 0) as num).toDouble(),
      gstInclusive: (map['gstInclusive'] ?? false) as bool,
      taxableAmount: ((map['taxableAmount'] ?? 0) as num).toDouble(),
      taxAmount: ((map['taxAmount'] ?? 0) as num).toDouble(),
      lineTotal: ((map['lineTotal'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'itemName': itemName,
        'rawMaterialId': rawMaterialId,
        'hsnCode': hsnCode,
        'qty': qty,
        'unit': unit,
        'rate': rate,
        'gstPercent': gstPercent,
        'gstInclusive': gstInclusive,
        'taxableAmount': taxableAmount,
        'taxAmount': taxAmount,
        'lineTotal': lineTotal,
      };

  PurchaseItem copyWith({
    String? itemName,
    String? rawMaterialId,
    String? hsnCode,
    double? qty,
    String? unit,
    double? rate,
    double? gstPercent,
    bool? gstInclusive,
    double? taxableAmount,
    double? taxAmount,
    double? lineTotal,
  }) {
    return PurchaseItem(
      itemName: itemName ?? this.itemName,
      rawMaterialId: rawMaterialId ?? this.rawMaterialId,
      hsnCode: hsnCode ?? this.hsnCode,
      qty: qty ?? this.qty,
      unit: unit ?? this.unit,
      rate: rate ?? this.rate,
      gstPercent: gstPercent ?? this.gstPercent,
      gstInclusive: gstInclusive ?? this.gstInclusive,
      taxableAmount: taxableAmount ?? this.taxableAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      lineTotal: lineTotal ?? this.lineTotal,
    );
  }
}

class PurchasePayment {
  final String id;
  final double amount;
  final DateTime date;
  final String accountId;
  final String paymentMode;
  final String notes;
  final String voucherId;

  const PurchasePayment({
    required this.id,
    required this.amount,
    required this.date,
    required this.accountId,
    this.paymentMode = 'Bank Transfer',
    this.notes = '',
    this.voucherId = '',
  });

  factory PurchasePayment.fromMap(Map<String, dynamic> map) {
    return PurchasePayment(
      id: (map['id'] ?? '') as String,
      amount: ((map['amount'] ?? 0) as num).toDouble(),
      date: _parseDt(map['date']),
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'Bank Transfer') as String,
      notes: (map['notes'] ?? '') as String,
      voucherId: (map['voucherId'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount,
        'date': Timestamp.fromDate(date),
        'accountId': accountId,
        'paymentMode': paymentMode,
        'notes': notes,
        'voucherId': voucherId,
      };
}

class PurchaseModel {
  final String id;
  final String supplierId;
  final String supplierName;
  final String supplierGstin;
  final String billNumber;
  final DateTime billDate;
  final String placeOfSupply;
  final bool isInterState;
  final String gstMode; // 'item_wise' | 'bill_level' | 'non_gst'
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
  final String paymentStatus; // 'Paid' | 'Partial' | 'Unpaid'
  final double paidAmount;
  final String accountId;
  final String paymentMode;
  final List<PurchasePayment> payments;
  final String sourcePoId;
  final String sourcePoNumber;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  static const List<String> gstModes = ['item_wise', 'bill_level', 'non_gst'];
  static const List<String> paymentStatuses = ['Paid', 'Partial', 'Unpaid'];

  const PurchaseModel({
    required this.id,
    this.supplierId = '',
    required this.supplierName,
    this.supplierGstin = '',
    required this.billNumber,
    required this.billDate,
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
    this.paymentStatus = 'Paid',
    this.paidAmount = 0,
    this.accountId = 'acc_bank',
    this.paymentMode = 'Bank Transfer',
    this.payments = const [],
    this.sourcePoId = '',
    this.sourcePoNumber = '',
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  double get balanceDue {
    final diff = _r2(grandTotal - paidAmount);
    return diff > 0.01 ? diff : 0.0;
  }

  bool get isEligibleItc => gstMode != 'non_gst' && totalTax > 0;

  String get itemsSummary => items
      .map((e) => '${e.itemName} (${e.qty.toStringAsFixed(e.qty == e.qty.roundToDouble() ? 0 : 2)} ${e.unit})')
      .join(', ');

  static PurchaseModel calculateAndBuild({
    String id = '',
    required String supplierId,
    required String supplierName,
    String supplierGstin = '',
    required String billNumber,
    required DateTime billDate,
    String placeOfSupply = '',
    bool isInterState = false,
    required String gstMode,
    double billGstPercent = 0,
    bool billGstInclusive = false,
    required List<PurchaseItem> items,
    double otherCharges = 0,
    required String paymentStatus,
    double requestedPaidAmount = 0,
    required String accountId,
    required String paymentMode,
    List<PurchasePayment>? existingPayments,
    String sourcePoId = '',
    String sourcePoNumber = '',
    String notes = '',
    DateTime? createdAt,
  }) {
    final computedItems = <PurchaseItem>[];
    double taxableSum = 0;
    double taxSum = 0;

    if (gstMode == 'item_wise') {
      for (final raw in items) {
        final gross = _r2(raw.qty * raw.rate);
        double taxable;
        double tax;
        double lineTotal;
        if (raw.gstPercent > 0) {
          if (raw.gstInclusive) {
            taxable = _r2(gross / (1 + raw.gstPercent / 100.0));
            tax = _r2(gross - taxable);
            lineTotal = gross;
          } else {
            taxable = gross;
            tax = _r2(taxable * (raw.gstPercent / 100.0));
            lineTotal = _r2(taxable + tax);
          }
        } else {
          taxable = gross;
          tax = 0;
          lineTotal = gross;
        }
        taxableSum = _r2(taxableSum + taxable);
        taxSum = _r2(taxSum + tax);
        computedItems.add(raw.copyWith(
          taxableAmount: taxable,
          taxAmount: tax,
          lineTotal: lineTotal,
        ));
      }
    } else if (gstMode == 'bill_level') {
      double rawSum = 0;
      for (final raw in items) {
        final gross = _r2(raw.qty * raw.rate);
        rawSum = _r2(rawSum + gross);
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
          taxableSum = _r2(rawSum / (1 + billGstPercent / 100.0));
          taxSum = _r2(rawSum - taxableSum);
        } else {
          taxableSum = rawSum;
          taxSum = _r2(rawSum * (billGstPercent / 100.0));
        }
      } else {
        taxableSum = rawSum;
        taxSum = 0;
      }
    } else {
      // non_gst
      for (final raw in items) {
        final gross = _r2(raw.qty * raw.rate);
        taxableSum = _r2(taxableSum + gross);
        computedItems.add(raw.copyWith(
          gstPercent: 0,
          taxableAmount: gross,
          taxAmount: 0,
          lineTotal: gross,
        ));
      }
      taxSum = 0;
    }

    final cgst = isInterState ? 0.0 : _r2(taxSum / 2);
    final sgst = isInterState ? 0.0 : _r2(taxSum - cgst);
    final igst = isInterState ? taxSum : 0.0;
    final grand = _r2(taxableSum + taxSum + otherCharges);

    double finalPaid;
    String finalStatus = paymentStatus;
    if (paymentStatus == 'Paid') {
      finalPaid = grand;
    } else if (paymentStatus == 'Unpaid') {
      finalPaid = 0;
    } else {
      finalPaid = requestedPaidAmount.clamp(0.0, grand);
      if (finalPaid >= grand && grand > 0) {
        finalStatus = 'Paid';
      } else if (finalPaid <= 0) {
        finalStatus = 'Unpaid';
      }
    }

    List<PurchasePayment> resolvedPayments =
        List<PurchasePayment>.from(existingPayments ?? const []);
    if (resolvedPayments.isEmpty && finalPaid > 0) {
      resolvedPayments = [
        PurchasePayment(
          id: 'pay_${billDate.millisecondsSinceEpoch}',
          amount: finalPaid,
          date: billDate,
          accountId: accountId,
          paymentMode: paymentMode,
          notes: 'Initial bill payment',
        ),
      ];
    }

    return PurchaseModel(
      id: id,
      supplierId: supplierId,
      supplierName: supplierName,
      supplierGstin: supplierGstin.toUpperCase(),
      billNumber: billNumber,
      billDate: billDate,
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
      otherCharges: _r2(otherCharges),
      grandTotal: grand,
      paymentStatus: finalStatus,
      paidAmount: _r2(finalPaid),
      accountId: accountId,
      paymentMode: paymentMode,
      payments: resolvedPayments,
      sourcePoId: sourcePoId,
      sourcePoNumber: sourcePoNumber,
      notes: notes,
      createdAt: createdAt ?? DateTime.now(),
    );
  }

  factory PurchaseModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    final rawPayments = (map['payments'] as List<dynamic>? ?? []);
    return PurchaseModel(
      id: id,
      supplierId: (map['supplierId'] ?? '') as String,
      supplierName: (map['supplierName'] ?? '') as String,
      supplierGstin: (map['supplierGstin'] ?? '') as String,
      billNumber: (map['billNumber'] ?? '') as String,
      billDate: _parseDt(map['billDate']),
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
      paymentStatus: (map['paymentStatus'] ?? 'Paid') as String,
      paidAmount: ((map['paidAmount'] ?? 0) as num).toDouble(),
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'Bank Transfer') as String,
      payments: rawPayments
          .map((e) =>
              PurchasePayment.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      sourcePoId: (map['sourcePoId'] ?? '') as String,
      sourcePoNumber: (map['sourcePoNumber'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt:
          map['deletedAt'] != null ? _parseDt(map['deletedAt']) : null,
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'supplierId': supplierId,
        'supplierName': supplierName,
        'supplierGstin': supplierGstin,
        'billNumber': billNumber,
        'billDate': Timestamp.fromDate(billDate),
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
        'paymentStatus': paymentStatus,
        'paidAmount': paidAmount,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'payments': payments.map((e) => e.toMap()).toList(),
        'sourcePoId': sourcePoId,
        'sourcePoNumber': sourcePoNumber,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  PurchaseModel copyWith({
    String? id,
    String? supplierId,
    String? supplierName,
    String? supplierGstin,
    String? billNumber,
    DateTime? billDate,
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
    String? paymentStatus,
    double? paidAmount,
    String? accountId,
    String? paymentMode,
    List<PurchasePayment>? payments,
    String? sourcePoId,
    String? sourcePoNumber,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return PurchaseModel(
      id: id ?? this.id,
      supplierId: supplierId ?? this.supplierId,
      supplierName: supplierName ?? this.supplierName,
      supplierGstin: supplierGstin ?? this.supplierGstin,
      billNumber: billNumber ?? this.billNumber,
      billDate: billDate ?? this.billDate,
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
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paidAmount: paidAmount ?? this.paidAmount,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      payments: payments ?? this.payments,
      sourcePoId: sourcePoId ?? this.sourcePoId,
      sourcePoNumber: sourcePoNumber ?? this.sourcePoNumber,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
