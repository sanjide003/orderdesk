import 'package:cloud_firestore/cloud_firestore.dart';

class BusinessUnitModel {
  final String id;
  final String name;
  final String code;
  final String unitType; // 'main_office' | 'production' | 'retail' | 'wholesale' | 'distributor'
  final String defaultPriceTier; // 'retail' | 'wholesale' | 'distributor'
  final String linkedCustomerId;
  final String phone;
  final String gstin;
  final String address;
  final String pincode;
  final String district;
  final String state;
  final double creditLimit;
  final int paymentTermsDays;
  final bool canPlaceOrders;
  final bool active;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  static const List<String> unitTypes = [
    'main_office',
    'production',
    'retail',
    'wholesale',
    'distributor',
  ];

  static const List<String> channelUnitTypes = [
    'retail',
    'wholesale',
    'distributor',
  ];

  const BusinessUnitModel({
    required this.id,
    required this.name,
    this.code = '',
    this.unitType = 'retail',
    this.defaultPriceTier = 'retail',
    this.linkedCustomerId = '',
    this.phone = '',
    this.gstin = '',
    this.address = '',
    this.pincode = '',
    this.district = '',
    this.state = '',
    this.creditLimit = 0,
    this.paymentTermsDays = 0,
    this.canPlaceOrders = true,
    this.active = true,
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isChannelUnit => channelUnitTypes.contains(unitType);
  bool get isInternalUnit => unitType == 'main_office' || unitType == 'production';
  String get channelType => channelTypeForUnitType(unitType);

  static String channelTypeForUnitType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'retail':
        return 'retail';
      case 'wholesale':
        return 'wholesale';
      case 'distributor':
        return 'distributor';
      default:
        return 'direct';
    }
  }

  static String defaultTierForUnitType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'wholesale':
        return 'wholesale';
      case 'distributor':
        return 'distributor';
      default:
        return 'retail';
    }
  }

  static List<BusinessUnitModel> defaultStartupUnits({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return [
      BusinessUnitModel(
        id: 'unit_hq',
        name: 'Main Office',
        code: 'HQ',
        unitType: 'main_office',
        defaultPriceTier: 'retail',
        canPlaceOrders: false,
        active: true,
        createdAt: ts,
      ),
      BusinessUnitModel(
        id: 'unit_prod',
        name: 'Production Unit',
        code: 'PROD-01',
        unitType: 'production',
        defaultPriceTier: 'retail',
        canPlaceOrders: false,
        active: true,
        createdAt: ts,
      ),
    ];
  }

  BusinessUnitModel copyWith({
    String? id,
    String? name,
    String? code,
    String? unitType,
    String? defaultPriceTier,
    String? linkedCustomerId,
    String? phone,
    String? gstin,
    String? address,
    String? pincode,
    String? district,
    String? state,
    double? creditLimit,
    int? paymentTermsDays,
    bool? canPlaceOrders,
    bool? active,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return BusinessUnitModel(
      id: id ?? this.id,
      name: name ?? this.name,
      code: code ?? this.code,
      unitType: unitType ?? this.unitType,
      defaultPriceTier: defaultPriceTier ?? this.defaultPriceTier,
      linkedCustomerId: linkedCustomerId ?? this.linkedCustomerId,
      phone: phone ?? this.phone,
      gstin: gstin ?? this.gstin,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      district: district ?? this.district,
      state: state ?? this.state,
      creditLimit: creditLimit ?? this.creditLimit,
      paymentTermsDays: paymentTermsDays ?? this.paymentTermsDays,
      canPlaceOrders: canPlaceOrders ?? this.canPlaceOrders,
      active: active ?? this.active,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory BusinessUnitModel.fromMap(String id, Map<String, dynamic> map) {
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

    final rawType = ((map['unitType'] ?? 'retail') as String).trim().toLowerCase();
    final normalizedType = unitTypes.contains(rawType) ? rawType : 'retail';
    final rawTier = ((map['defaultPriceTier'] ?? '') as String).trim().toLowerCase();
    final normalizedTier = (rawTier == 'retail' || rawTier == 'wholesale' || rawTier == 'distributor')
        ? rawTier
        : defaultTierForUnitType(normalizedType);

    return BusinessUnitModel(
      id: id,
      name: (map['name'] ?? '') as String,
      code: (map['code'] ?? '') as String,
      unitType: normalizedType,
      defaultPriceTier: normalizedTier,
      linkedCustomerId: (map['linkedCustomerId'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      gstin: (map['gstin'] ?? '') as String,
      address: (map['address'] ?? '') as String,
      pincode: (map['pincode'] ?? '') as String,
      district: (map['district'] ?? '') as String,
      state: (map['state'] ?? '') as String,
      creditLimit: ((map['creditLimit'] ?? 0) as num).toDouble(),
      paymentTermsDays: (map['paymentTermsDays'] ?? 0) as int,
      canPlaceOrders: map['canPlaceOrders'] is bool
          ? map['canPlaceOrders'] as bool
          : channelUnitTypes.contains(normalizedType),
      active: map['active'] is bool ? map['active'] as bool : true,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: parseDate(map['createdAt']),
      deletedAt: parseOptDate(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'code': code,
        'unitType': unitType,
        'defaultPriceTier': defaultPriceTier,
        'linkedCustomerId': linkedCustomerId,
        'phone': phone,
        'gstin': gstin,
        'address': address,
        'pincode': pincode,
        'district': district,
        'state': state,
        'creditLimit': creditLimit,
        'paymentTermsDays': paymentTermsDays,
        'canPlaceOrders': canPlaceOrders,
        'active': active,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}
