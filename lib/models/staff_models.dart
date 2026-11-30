import 'package:cloud_firestore/cloud_firestore.dart';

DateTime _parseDt(dynamic raw, {DateTime? fallback}) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) {
    return DateTime.tryParse(raw) ?? (fallback ?? DateTime.now());
  }
  return fallback ?? DateTime.now();
}

DateTime? _parseOptDt(dynamic raw) {
  if (raw == null) return null;
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
  return null;
}

double _r2(double v) => (v * 100).roundToDouble() / 100.0;

class StaffModel {
  final String id;
  final String name;
  final String phone;
  final String role;
  final double baseSalary; // Fixed monthly salary (INR)
  final DateTime joiningDate;
  final String upiOrBank;
  final bool active;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  static const List<String> commonRoles = [
    'Production Staff',
    'Packing & Dispatch',
    'Sales & Billing',
    'Delivery / Driver',
    'Supervisor / Manager',
    'Other',
  ];

  const StaffModel({
    required this.id,
    required this.name,
    this.phone = '',
    this.role = 'Production Staff',
    this.baseSalary = 0,
    required this.joiningDate,
    this.upiOrBank = '',
    this.active = true,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  factory StaffModel.fromMap(String id, Map<String, dynamic> map) {
    return StaffModel(
      id: id,
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      role: (map['role'] ?? 'Production Staff') as String,
      baseSalary: ((map['baseSalary'] ?? 0) as num).toDouble(),
      joiningDate: _parseDt(map['joiningDate']),
      upiOrBank: (map['upiOrBank'] ?? '') as String,
      active: (map['active'] ?? true) as bool,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _parseOptDt(map['deletedAt']),
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'role': role,
        'baseSalary': baseSalary,
        'joiningDate': Timestamp.fromDate(joiningDate),
        'upiOrBank': upiOrBank,
        'active': active,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  StaffModel copyWith({
    String? id,
    String? name,
    String? phone,
    String? role,
    double? baseSalary,
    DateTime? joiningDate,
    String? upiOrBank,
    bool? active,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return StaffModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      baseSalary: baseSalary ?? this.baseSalary,
      joiningDate: joiningDate ?? this.joiningDate,
      upiOrBank: upiOrBank ?? this.upiOrBank,
      active: active ?? this.active,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class StaffAdvanceModel {
  final String id;
  final String staffId;
  final String staffName;
  final DateTime date;
  final double amount;
  final String type; // 'given' | 'recovered'
  final bool linkToAccounts; // Deduct/add on Cash & Bank balance
  final String accountId;
  final String paymentMode;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  const StaffAdvanceModel({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.date,
    required this.amount,
    this.type = 'given',
    this.linkToAccounts = true,
    this.accountId = 'acc_cash',
    this.paymentMode = 'Cash',
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  bool get isGiven => type == 'given';
  bool get isRecovered => type == 'recovered';

  factory StaffAdvanceModel.fromMap(String id, Map<String, dynamic> map) {
    return StaffAdvanceModel(
      id: id,
      staffId: (map['staffId'] ?? '') as String,
      staffName: (map['staffName'] ?? '') as String,
      date: _parseDt(map['date']),
      amount: ((map['amount'] ?? 0) as num).toDouble(),
      type: (map['type'] ?? 'given') as String,
      linkToAccounts: (map['linkToAccounts'] ?? true) as bool,
      accountId: (map['accountId'] ?? 'acc_cash') as String,
      paymentMode: (map['paymentMode'] ?? 'Cash') as String,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _parseOptDt(map['deletedAt']),
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'staffId': staffId,
        'staffName': staffName,
        'date': Timestamp.fromDate(date),
        'amount': amount,
        'type': type,
        'linkToAccounts': linkToAccounts,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  StaffAdvanceModel copyWith({
    String? id,
    String? staffId,
    String? staffName,
    DateTime? date,
    double? amount,
    String? type,
    bool? linkToAccounts,
    String? accountId,
    String? paymentMode,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return StaffAdvanceModel(
      id: id ?? this.id,
      staffId: staffId ?? this.staffId,
      staffName: staffName ?? this.staffName,
      date: date ?? this.date,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      linkToAccounts: linkToAccounts ?? this.linkToAccounts,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class PayrollRunModel {
  final String id; // YYYY-MM_staffId
  final String monthKey; // 'YYYY-MM'
  final String staffId;
  final String staffName;
  final String staffRole;
  final double baseSalary;
  final double overtimeBonus;
  final double deductions;
  final double advanceDeducted;
  final double netPayable;
  final String status; // 'draft' | 'paid'
  final DateTime? paidAt;
  final bool linkToAccounts; // Post paid salary to Cash/Bank & P&L Expenses
  final String accountId;
  final String paymentMode;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  const PayrollRunModel({
    required this.id,
    required this.monthKey,
    required this.staffId,
    required this.staffName,
    this.staffRole = '',
    required this.baseSalary,
    this.overtimeBonus = 0,
    this.deductions = 0,
    this.advanceDeducted = 0,
    required this.netPayable,
    this.status = 'draft',
    this.paidAt,
    this.linkToAccounts = true,
    this.accountId = 'acc_bank',
    this.paymentMode = 'Bank Transfer',
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  bool get isPaid => status == 'paid';

  /// Gross earned salary before advance recovery (recognized as P&L payroll expense).
  double get earnedSalary {
    final val = _r2(baseSalary + overtimeBonus - deductions);
    return val > 0 ? val : 0.0;
  }

  static String buildDocId(String monthKey, String staffId) =>
      '${monthKey}_$staffId';

  static double computeNetPayable({
    required double baseSalary,
    double overtimeBonus = 0,
    double deductions = 0,
    double advanceDeducted = 0,
  }) {
    final net = _r2(baseSalary + overtimeBonus - deductions - advanceDeducted);
    return net > 0 ? net : 0.0;
  }

  factory PayrollRunModel.fromMap(String id, Map<String, dynamic> map) {
    final base = ((map['baseSalary'] ?? 0) as num).toDouble();
    final ot = ((map['overtimeBonus'] ?? 0) as num).toDouble();
    final ded = ((map['deductions'] ?? 0) as num).toDouble();
    final adv = ((map['advanceDeducted'] ?? 0) as num).toDouble();
    final rawNet = map['netPayable'];
    final net = rawNet != null
        ? (rawNet as num).toDouble()
        : computeNetPayable(
            baseSalary: base,
            overtimeBonus: ot,
            deductions: ded,
            advanceDeducted: adv,
          );
    return PayrollRunModel(
      id: id,
      monthKey: (map['monthKey'] ?? '') as String,
      staffId: (map['staffId'] ?? '') as String,
      staffName: (map['staffName'] ?? '') as String,
      staffRole: (map['staffRole'] ?? '') as String,
      baseSalary: base,
      overtimeBonus: ot,
      deductions: ded,
      advanceDeducted: adv,
      netPayable: net,
      status: (map['status'] ?? 'draft') as String,
      paidAt: _parseOptDt(map['paidAt']),
      linkToAccounts: (map['linkToAccounts'] ?? true) as bool,
      accountId: (map['accountId'] ?? 'acc_bank') as String,
      paymentMode: (map['paymentMode'] ?? 'Bank Transfer') as String,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _parseOptDt(map['deletedAt']),
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'monthKey': monthKey,
        'staffId': staffId,
        'staffName': staffName,
        'staffRole': staffRole,
        'baseSalary': baseSalary,
        'overtimeBonus': overtimeBonus,
        'deductions': deductions,
        'advanceDeducted': advanceDeducted,
        'netPayable': netPayable,
        'status': status,
        'paidAt': paidAt != null ? Timestamp.fromDate(paidAt!) : null,
        'linkToAccounts': linkToAccounts,
        'accountId': accountId,
        'paymentMode': paymentMode,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  PayrollRunModel copyWith({
    String? id,
    String? monthKey,
    String? staffId,
    String? staffName,
    String? staffRole,
    double? baseSalary,
    double? overtimeBonus,
    double? deductions,
    double? advanceDeducted,
    double? netPayable,
    String? status,
    DateTime? paidAt,
    bool clearPaidAt = false,
    bool? linkToAccounts,
    String? accountId,
    String? paymentMode,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return PayrollRunModel(
      id: id ?? this.id,
      monthKey: monthKey ?? this.monthKey,
      staffId: staffId ?? this.staffId,
      staffName: staffName ?? this.staffName,
      staffRole: staffRole ?? this.staffRole,
      baseSalary: baseSalary ?? this.baseSalary,
      overtimeBonus: overtimeBonus ?? this.overtimeBonus,
      deductions: deductions ?? this.deductions,
      advanceDeducted: advanceDeducted ?? this.advanceDeducted,
      netPayable: netPayable ?? this.netPayable,
      status: status ?? this.status,
      paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
      linkToAccounts: linkToAccounts ?? this.linkToAccounts,
      accountId: accountId ?? this.accountId,
      paymentMode: paymentMode ?? this.paymentMode,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
