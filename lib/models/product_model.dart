import 'package:cloud_firestore/cloud_firestore.dart';

class ProductPack {
  final String label;
  final double mrp;
  final double price;
  final double wholesalePrice;
  final double distributorPrice;
  final int wholesaleMinQty;
  final String taxNote;
  final double deliveryCharge;
  final double finishedStock;
  final double unitCogs;
  final Map<String, double> branchStocks;
  final String barcode;

  const ProductPack({
    required this.label,
    this.mrp = 0,
    required this.price,
    this.wholesalePrice = 0,
    this.distributorPrice = 0,
    this.wholesaleMinQty = 1,
    this.taxNote = '',
    this.deliveryCharge = 0,
    this.finishedStock = 0,
    this.unitCogs = 0,
    this.branchStocks = const {},
    this.barcode = '',
  });

  double stockForUnit(String? unitId) {
    final key = unitId?.trim() ?? '';
    if (key.isEmpty || branchStocks.isEmpty) return finishedStock;
    return branchStocks[key] ?? finishedStock;
  }

  /// Returns exact branch-level stock allocated to [unitId] (0 if unallocated when branchStocks is active).
  double exactBranchStock(String unitId) {
    final key = unitId.trim();
    if (key.isEmpty) return finishedStock;
    if (branchStocks.containsKey(key)) return branchStocks[key]!;
    return branchStocks.isEmpty ? finishedStock : 0.0;
  }

  double effectivePriceFor(String tier, {int quantity = 1}) {
    final normalized = tier.trim().toLowerCase();
    if (normalized == 'distributor' && distributorPrice > 0) {
      return distributorPrice;
    }
    if ((normalized == 'wholesale' ||
            (wholesaleMinQty > 1 && quantity >= wholesaleMinQty)) &&
        wholesalePrice > 0) {
      return wholesalePrice;
    }
    return price;
  }

  ProductPack copyWith({
    String? label,
    double? mrp,
    double? price,
    double? wholesalePrice,
    double? distributorPrice,
    int? wholesaleMinQty,
    String? taxNote,
    double? deliveryCharge,
    double? finishedStock,
    double? unitCogs,
    Map<String, double>? branchStocks,
    String? barcode,
  }) {
    return ProductPack(
      label: label ?? this.label,
      mrp: mrp ?? this.mrp,
      price: price ?? this.price,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      distributorPrice: distributorPrice ?? this.distributorPrice,
      wholesaleMinQty: wholesaleMinQty ?? this.wholesaleMinQty,
      taxNote: taxNote ?? this.taxNote,
      deliveryCharge: deliveryCharge ?? this.deliveryCharge,
      finishedStock: finishedStock ?? this.finishedStock,
      unitCogs: unitCogs ?? this.unitCogs,
      branchStocks: branchStocks ?? this.branchStocks,
      barcode: barcode ?? this.barcode,
    );
  }

  static Map<String, double> _parseBranchStocks(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, double>{};
    for (final entry in raw.entries) {
      final k = '${entry.key}'.trim();
      final v = entry.value;
      if (k.isNotEmpty && v is num) {
        out[k] = v.toDouble();
      }
    }
    return out;
  }

  factory ProductPack.fromMap(Map<String, dynamic> map) {
    return ProductPack(
      label: (map['label'] ?? '') as String,
      mrp: ((map['mrp'] ?? 0) as num).toDouble(),
      price: ((map['price'] ?? 0) as num).toDouble(),
      wholesalePrice: ((map['wholesalePrice'] ?? 0) as num).toDouble(),
      distributorPrice: ((map['distributorPrice'] ?? 0) as num).toDouble(),
      wholesaleMinQty: (map['wholesaleMinQty'] ?? 1) as int,
      taxNote: (map['taxNote'] ?? '') as String,
      deliveryCharge: ((map['deliveryCharge'] ?? 0) as num).toDouble(),
      finishedStock: ((map['finishedStock'] ?? 0) as num).toDouble(),
      unitCogs: ((map['unitCogs'] ?? 0) as num).toDouble(),
      branchStocks: _parseBranchStocks(map['branchStocks']),
      barcode: (map['barcode'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'label': label,
        'mrp': mrp,
        'price': price,
        'wholesalePrice': wholesalePrice,
        'distributorPrice': distributorPrice,
        'wholesaleMinQty': wholesaleMinQty,
        'taxNote': taxNote,
        'deliveryCharge': deliveryCharge,
        'finishedStock': finishedStock,
        'unitCogs': unitCogs,
        if (branchStocks.isNotEmpty) 'branchStocks': branchStocks,
        if (barcode.trim().isNotEmpty) 'barcode': barcode.trim(),
      };
}

class ProductModel {
  final String id;
  final String name;
  final String origin;
  final bool active;
  final String hsnCode;
  final double gstPercent;
  final bool gstInclusive;
  final List<ProductPack> packs;
  final List<String> highlights;
  final String posterCaptionMl;
  final String posterCaptionEn;
  final String posterCaptionManglish;
  final bool isDeleted;
  final DateTime? deletedAt;

  const ProductModel({
    required this.id,
    required this.name,
    this.origin = '',
    this.active = true,
    this.hsnCode = '',
    this.gstPercent = 0,
    this.gstInclusive = true,
    required this.packs,
    this.highlights = const [],
    this.posterCaptionMl = '',
    this.posterCaptionEn = '',
    this.posterCaptionManglish = '',
    this.isDeleted = false,
    this.deletedAt,
  });

  ProductModel copyWith({
    String? id,
    String? name,
    String? origin,
    bool? active,
    String? hsnCode,
    double? gstPercent,
    bool? gstInclusive,
    List<ProductPack>? packs,
    List<String>? highlights,
    String? posterCaptionMl,
    String? posterCaptionEn,
    String? posterCaptionManglish,
    bool? isDeleted,
    DateTime? deletedAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      name: name ?? this.name,
      origin: origin ?? this.origin,
      active: active ?? this.active,
      hsnCode: hsnCode ?? this.hsnCode,
      gstPercent: gstPercent ?? this.gstPercent,
      gstInclusive: gstInclusive ?? this.gstInclusive,
      packs: packs ?? this.packs,
      highlights: highlights ?? this.highlights,
      posterCaptionMl: posterCaptionMl ?? this.posterCaptionMl,
      posterCaptionEn: posterCaptionEn ?? this.posterCaptionEn,
      posterCaptionManglish:
          posterCaptionManglish ?? this.posterCaptionManglish,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory ProductModel.fromMap(String id, Map<String, dynamic> map) {
    final rawPacks = (map['packs'] as List<dynamic>? ?? []);
    final rawHighlights = (map['highlights'] as List<dynamic>? ?? []);
    final legacyCaption = (map['posterCaption'] ?? '') as String;
    DateTime? parseOptDate(dynamic v) {
      if (v is Timestamp) return v.toDate();
      if (v is String) return DateTime.tryParse(v);
      return null;
    }

    return ProductModel(
      id: id,
      name: (map['name'] ?? '') as String,
      origin: (map['origin'] ?? '') as String,
      active: (map['active'] ?? true) as bool,
      hsnCode: (map['hsnCode'] ?? '') as String,
      gstPercent: ((map['gstPercent'] ?? 0) as num).toDouble(),
      gstInclusive: (map['gstInclusive'] ?? true) as bool,
      packs: rawPacks
          .map((e) => ProductPack.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      highlights: rawHighlights.map((e) => e.toString()).toList(),
      posterCaptionMl: (map['posterCaptionMl'] ?? legacyCaption) as String,
      posterCaptionEn: (map['posterCaptionEn'] ?? '') as String,
      posterCaptionManglish: (map['posterCaptionManglish'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: parseOptDate(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'origin': origin,
        'active': active,
        'hsnCode': hsnCode,
        'gstPercent': gstPercent,
        'gstInclusive': gstInclusive,
        'packs': packs.map((e) => e.toMap()).toList(),
        'highlights': highlights,
        'posterCaptionMl': posterCaptionMl,
        'posterCaptionEn': posterCaptionEn,
        'posterCaptionManglish': posterCaptionManglish,
        'isDeleted': isDeleted,
        'deletedAt':
            deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}
