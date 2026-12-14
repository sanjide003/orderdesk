import 'package:cloud_firestore/cloud_firestore.dart';

class CashAccount {
  final String id;
  final String name;
  final String accountType; // 'cash', 'bank', 'upi'
  final double openingBalance;
  final List<String> linkedPaymentModes;
  final bool isDefault;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  static const List<String> accountTypes = ['cash', 'bank', 'upi'];

  const CashAccount({
    required this.id,
    required this.name,
    this.accountType = 'bank',
    this.openingBalance = 0,
    this.linkedPaymentModes = const [],
    this.isDefault = false,
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  static List<CashAccount> defaultAccounts() {
    final baseDate = DateTime(2026, 1, 1);
    return [
      CashAccount(
        id: 'acc_cash',
        name: 'Cash-in-Hand',
        accountType: 'cash',
        openingBalance: 0,
        linkedPaymentModes: const ['Cash', 'COD'],
        isDefault: true,
        createdAt: baseDate,
      ),
      CashAccount(
        id: 'acc_upi',
        name: 'UPI / Merchant',
        accountType: 'upi',
        openingBalance: 0,
        linkedPaymentModes: const ['UPI'],
        isDefault: true,
        createdAt: baseDate,
      ),
      CashAccount(
        id: 'acc_bank',
        name: 'Main Bank Account',
        accountType: 'bank',
        openingBalance: 0,
        linkedPaymentModes: const ['Bank Transfer', 'Card/Swipe'],
        isDefault: true,
        createdAt: baseDate,
      ),
    ];
  }

  factory CashAccount.fromMap(String id, Map<String, dynamic> map) {
    final created = map['createdAt'];
    final deleted = map['deletedAt'];
    final rawModes = map['linkedPaymentModes'] as List<dynamic>? ?? [];
    final rawType = (map['accountType'] ?? 'bank') as String;
    return CashAccount(
      id: id,
      name: (map['name'] ?? '') as String,
      accountType: accountTypes.contains(rawType) ? rawType : 'bank',
      openingBalance: (map['openingBalance'] ?? 0).toDouble(),
      linkedPaymentModes: rawModes.map((e) => '$e').toList(),
      isDefault: map['isDefault'] == true,
      isDeleted: map['isDeleted'] == true,
      deletedAt: deleted is Timestamp ? deleted.toDate() : null,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'accountType': accountType,
        'openingBalance': openingBalance,
        'linkedPaymentModes': linkedPaymentModes,
        'isDefault': isDefault,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  CashAccount copyWith({
    String? id,
    String? name,
    String? accountType,
    double? openingBalance,
    List<String>? linkedPaymentModes,
    bool? isDefault,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return CashAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      accountType: accountType ?? this.accountType,
      openingBalance: openingBalance ?? this.openingBalance,
      linkedPaymentModes: linkedPaymentModes ?? this.linkedPaymentModes,
      isDefault: isDefault ?? this.isDefault,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class LedgerEntry {
  final String id;
  final String type; // 'income', 'expense', 'contra'
  final String category;
  final String title;
  final double amount;
  final double gstAmount;
  final double gstRate;
  final String invoiceOrBillNo;
  final String partyName;
  final String accountId;
  final String toAccountId; // used when type == 'contra'
  final String paymentMode;
  final DateTime date;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  static const List<String> entryTypes = ['expense', 'income', 'contra'];

  static const List<String> expenseCategories = [
    'Courier & Shipping',
    'Packaging Material',
    'Raw Materials',
    'Rent & Utilities',
    'Electricity & Fuel',
    'Marketing & Ads',
    'Staff & Wages',
    'Equipment & Repairs',
    'Other Expense',
  ];

  static const List<String> incomeCategories = [
    'Wholesale / Offline Sale',
    'Bank Interest / Cashback',
    'Scrap / By-product Sale',
    'Owner Capital Added',
    'Other Income',
  ];

  const LedgerEntry({
    required this.id,
    this.type = 'expense',
    required this.category,
    required this.title,
    required this.amount,
    this.gstAmount = 0,
    this.gstRate = 0,
    this.invoiceOrBillNo = '',
    this.partyName = '',
    this.accountId = 'acc_cash',
    this.toAccountId = '',
    this.paymentMode = 'Cash',
    required this.date,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  bool get isIncome => type == 'income';
  bool get isExpense => type == 'expense';
  bool get isContra => type == 'contra';

  factory LedgerEntry.fromMap(String id, Map<String, dynamic> map) {
    final dt = map['date'];
    final created = map['createdAt'];
    final deleted = map['deletedAt'];
    final rawType = (map['type'] ?? 'expense') as String;
    return LedgerEntry(
      id: id,
      type: entryTypes.contains(rawType) ? rawType : 'expense',
      category: (map['category'] ?? 'Other Expense') as String,
      title: (map['title'] ?? '') as String,
      amount: (map['amount'] ?? 0).toDouble(),
      gstAmount: (map['gstAmount'] ?? 0).toDouble(),
      gstRate: (map['gstRate'] ?? 0).toDouble(),
      invoiceOrBillNo: (map['invoiceOrBillNo'] ?? '') as String,
      partyName: (map['partyName'] ?? '') as String,
      accountId: (map['accountId'] ?? 'acc_cash') as String,
      toAccountId: (map['toAccountId'] ?? '') as String,
      paymentMode: (map['paymentMode'] ?? 'Cash') as String,
      date: dt is Timestamp ? dt.toDate() : DateTime.now(),
      notes: (map['notes'] ?? '') as String,
      isDeleted: map['isDeleted'] == true,
      deletedAt: deleted is Timestamp ? deleted.toDate() : null,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'type': type,
        'category': category,
        'title': title,
        'amount': amount,
        'gstAmount': gstAmount,
        'gstRate': gstRate,
        'invoiceOrBillNo': invoiceOrBillNo,
        'partyName': partyName,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'paymentMode': paymentMode,
        'date': Timestamp.fromDate(date),
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  LedgerEntry copyWith({
    String? id,
    String? type,
    String? category,
    String? title,
    double? amount,
    double? gstAmount,
    double? gstRate,
    String? invoiceOrBillNo,
    String? partyName,
    String? accountId,
    String? toAccountId,
    String? paymentMode,
    DateTime? date,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return LedgerEntry(
      id: id ?? this.id,
      type: type ?? this.type,
      category: category ?? this.category,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      gstAmount: gstAmount ?? this.gstAmount,
      gstRate: gstRate ?? this.gstRate,
      invoiceOrBillNo: invoiceOrBillNo ?? this.invoiceOrBillNo,
      partyName: partyName ?? this.partyName,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      paymentMode: paymentMode ?? this.paymentMode,
      date: date ?? this.date,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
