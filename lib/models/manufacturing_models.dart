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

class RawMaterialModel {
  final String id;
  final String name;
  final String sku;
  final String unit; // 'kg' | 'g' | 'litre' | 'ml' | 'pcs' | 'box' | 'bag'
  final double currentStock;
  final double minStockAlert;
  final double weightedAvgCost;
  final String hsnCode;
  final double gstPercent;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  static const List<String> commonUnits = [
    'kg',
    'g',
    'litre',
    'ml',
    'pcs',
    'box',
    'bag',
  ];

  const RawMaterialModel({
    required this.id,
    required this.name,
    this.sku = '',
    this.unit = 'kg',
    this.currentStock = 0,
    this.minStockAlert = 0,
    this.weightedAvgCost = 0,
    this.hsnCode = '',
    this.gstPercent = 5,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isLowStock => minStockAlert > 0 && currentStock <= minStockAlert;

  double get stockValue =>
      (currentStock > 0 ? currentStock : 0.0) * weightedAvgCost;

  factory RawMaterialModel.fromMap(String id, Map<String, dynamic> map) {
    return RawMaterialModel(
      id: id,
      name: (map['name'] ?? '') as String,
      sku: (map['sku'] ?? '') as String,
      unit: (map['unit'] ?? 'kg') as String,
      currentStock: ((map['currentStock'] ?? 0) as num).toDouble(),
      minStockAlert: ((map['minStockAlert'] ?? 0) as num).toDouble(),
      weightedAvgCost: ((map['weightedAvgCost'] ?? 0) as num).toDouble(),
      hsnCode: (map['hsnCode'] ?? '') as String,
      gstPercent: ((map['gstPercent'] ?? 5) as num).toDouble(),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _parseOptDt(map['deletedAt']),
      createdAt: _parseDt(map['createdAt']),
      updatedAt: _parseDt(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'sku': sku,
        'unit': unit,
        'currentStock': currentStock,
        'minStockAlert': minStockAlert,
        'weightedAvgCost': weightedAvgCost,
        'hsnCode': hsnCode,
        'gstPercent': gstPercent,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  RawMaterialModel copyWith({
    String? id,
    String? name,
    String? sku,
    String? unit,
    double? currentStock,
    double? minStockAlert,
    double? weightedAvgCost,
    String? hsnCode,
    double? gstPercent,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return RawMaterialModel(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      unit: unit ?? this.unit,
      currentStock: currentStock ?? this.currentStock,
      minStockAlert: minStockAlert ?? this.minStockAlert,
      weightedAvgCost: weightedAvgCost ?? this.weightedAvgCost,
      hsnCode: hsnCode ?? this.hsnCode,
      gstPercent: gstPercent ?? this.gstPercent,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class BomIngredient {
  final String rawMaterialId;
  final String rawMaterialName;
  final double qtyRequired;
  final String unit;

  const BomIngredient({
    required this.rawMaterialId,
    required this.rawMaterialName,
    required this.qtyRequired,
    required this.unit,
  });

  factory BomIngredient.fromMap(Map<String, dynamic> map) {
    return BomIngredient(
      rawMaterialId: (map['rawMaterialId'] ?? '') as String,
      rawMaterialName: (map['rawMaterialName'] ?? '') as String,
      qtyRequired: ((map['qtyRequired'] ?? 0) as num).toDouble(),
      unit: (map['unit'] ?? 'kg') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'rawMaterialId': rawMaterialId,
        'rawMaterialName': rawMaterialName,
        'qtyRequired': qtyRequired,
        'unit': unit,
      };

  BomIngredient copyWith({
    String? rawMaterialId,
    String? rawMaterialName,
    double? qtyRequired,
    String? unit,
  }) {
    return BomIngredient(
      rawMaterialId: rawMaterialId ?? this.rawMaterialId,
      rawMaterialName: rawMaterialName ?? this.rawMaterialName,
      qtyRequired: qtyRequired ?? this.qtyRequired,
      unit: unit ?? this.unit,
    );
  }
}

class ProductBomModel {
  final String id;
  final String productId;
  final String productName;
  final String packLabel;
  final double yieldQty;
  final List<BomIngredient> ingredients;
  final double overheadCostPerPack;
  final String notes;
  final DateTime updatedAt;

  const ProductBomModel({
    required this.id,
    required this.productId,
    required this.productName,
    required this.packLabel,
    this.yieldQty = 1,
    this.ingredients = const [],
    this.overheadCostPerPack = 0,
    this.notes = '',
    required this.updatedAt,
  });

  static String buildDocId(String productId, String packLabel) {
    final cleanPack = packLabel
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${productId}__${cleanPack.isEmpty ? "default" : cleanPack}';
  }

  factory ProductBomModel.fromMap(String id, Map<String, dynamic> map) {
    final rawIngs = (map['ingredients'] as List<dynamic>? ?? []);
    return ProductBomModel(
      id: id,
      productId: (map['productId'] ?? '') as String,
      productName: (map['productName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      yieldQty: ((map['yieldQty'] ?? 1) as num).toDouble(),
      ingredients: rawIngs
          .map((e) => BomIngredient.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      overheadCostPerPack:
          ((map['overheadCostPerPack'] ?? 0) as num).toDouble(),
      notes: (map['notes'] ?? '') as String,
      updatedAt: _parseDt(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'packLabel': packLabel,
        'yieldQty': yieldQty,
        'ingredients': ingredients.map((e) => e.toMap()).toList(),
        'overheadCostPerPack': overheadCostPerPack,
        'notes': notes,
        'updatedAt': Timestamp.fromDate(updatedAt),
      };

  ProductBomModel copyWith({
    String? id,
    String? productId,
    String? productName,
    String? packLabel,
    double? yieldQty,
    List<BomIngredient>? ingredients,
    double? overheadCostPerPack,
    String? notes,
    DateTime? updatedAt,
  }) {
    return ProductBomModel(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      packLabel: packLabel ?? this.packLabel,
      yieldQty: yieldQty ?? this.yieldQty,
      ingredients: ingredients ?? this.ingredients,
      overheadCostPerPack: overheadCostPerPack ?? this.overheadCostPerPack,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class ConsumedIngredientSnapshot {
  final String rawMaterialId;
  final String rawMaterialName;
  final double qtyConsumedInBaseUnit;
  final String rawUnit;
  final double bomQtyEntered;
  final String bomUnit;
  final double unitCostAtBatch;
  final double totalCost;

  const ConsumedIngredientSnapshot({
    required this.rawMaterialId,
    required this.rawMaterialName,
    required this.qtyConsumedInBaseUnit,
    required this.rawUnit,
    required this.bomQtyEntered,
    required this.bomUnit,
    required this.unitCostAtBatch,
    required this.totalCost,
  });

  factory ConsumedIngredientSnapshot.fromMap(Map<String, dynamic> map) {
    return ConsumedIngredientSnapshot(
      rawMaterialId: (map['rawMaterialId'] ?? '') as String,
      rawMaterialName: (map['rawMaterialName'] ?? '') as String,
      qtyConsumedInBaseUnit:
          ((map['qtyConsumedInBaseUnit'] ?? 0) as num).toDouble(),
      rawUnit: (map['rawUnit'] ?? 'kg') as String,
      bomQtyEntered: ((map['bomQtyEntered'] ?? 0) as num).toDouble(),
      bomUnit: (map['bomUnit'] ?? 'kg') as String,
      unitCostAtBatch: ((map['unitCostAtBatch'] ?? 0) as num).toDouble(),
      totalCost: ((map['totalCost'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'rawMaterialId': rawMaterialId,
        'rawMaterialName': rawMaterialName,
        'qtyConsumedInBaseUnit': qtyConsumedInBaseUnit,
        'rawUnit': rawUnit,
        'bomQtyEntered': bomQtyEntered,
        'bomUnit': bomUnit,
        'unitCostAtBatch': unitCostAtBatch,
        'totalCost': totalCost,
      };
}

class ProductionBatchModel {
  final String id;
  final String batchNumber;
  final DateTime productionDate;
  final DateTime? expiryDate;
  final String productId;
  final String productName;
  final String packLabel;
  final double plannedQty;
  final double producedQty;
  final double wastageQty;
  final List<ConsumedIngredientSnapshot> consumedIngredients;
  final double rawCostTotal;
  final double overheadCostTotal;
  final double unitCogs;
  final String notes;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;

  const ProductionBatchModel({
    required this.id,
    required this.batchNumber,
    required this.productionDate,
    this.expiryDate,
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.plannedQty,
    required this.producedQty,
    this.wastageQty = 0,
    this.consumedIngredients = const [],
    this.rawCostTotal = 0,
    this.overheadCostTotal = 0,
    this.unitCogs = 0,
    this.notes = '',
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
  });

  double get totalBatchCost => rawCostTotal + overheadCostTotal;

  factory ProductionBatchModel.fromMap(String id, Map<String, dynamic> map) {
    final rawConsumed = (map['consumedIngredients'] as List<dynamic>? ?? []);
    return ProductionBatchModel(
      id: id,
      batchNumber: (map['batchNumber'] ?? '') as String,
      productionDate: _parseDt(map['productionDate']),
      expiryDate: _parseOptDt(map['expiryDate']),
      productId: (map['productId'] ?? '') as String,
      productName: (map['productName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      plannedQty: ((map['plannedQty'] ?? 0) as num).toDouble(),
      producedQty: ((map['producedQty'] ?? 0) as num).toDouble(),
      wastageQty: ((map['wastageQty'] ?? 0) as num).toDouble(),
      consumedIngredients: rawConsumed
          .map((e) => ConsumedIngredientSnapshot.fromMap(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
      rawCostTotal: ((map['rawCostTotal'] ?? 0) as num).toDouble(),
      overheadCostTotal: ((map['overheadCostTotal'] ?? 0) as num).toDouble(),
      unitCogs: ((map['unitCogs'] ?? 0) as num).toDouble(),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      deletedAt: _parseOptDt(map['deletedAt']),
      createdAt: _parseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'batchNumber': batchNumber,
        'productionDate': Timestamp.fromDate(productionDate),
        'expiryDate':
            expiryDate != null ? Timestamp.fromDate(expiryDate!) : null,
        'productId': productId,
        'productName': productName,
        'packLabel': packLabel,
        'plannedQty': plannedQty,
        'producedQty': producedQty,
        'wastageQty': wastageQty,
        'consumedIngredients':
            consumedIngredients.map((e) => e.toMap()).toList(),
        'rawCostTotal': rawCostTotal,
        'overheadCostTotal': overheadCostTotal,
        'unitCogs': unitCogs,
        'notes': notes,
        'isDeleted': isDeleted,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  ProductionBatchModel copyWith({
    String? id,
    String? batchNumber,
    DateTime? productionDate,
    DateTime? expiryDate,
    String? productId,
    String? productName,
    String? packLabel,
    double? plannedQty,
    double? producedQty,
    double? wastageQty,
    List<ConsumedIngredientSnapshot>? consumedIngredients,
    double? rawCostTotal,
    double? overheadCostTotal,
    double? unitCogs,
    String? notes,
    bool? isDeleted,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) {
    return ProductionBatchModel(
      id: id ?? this.id,
      batchNumber: batchNumber ?? this.batchNumber,
      productionDate: productionDate ?? this.productionDate,
      expiryDate: expiryDate ?? this.expiryDate,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      packLabel: packLabel ?? this.packLabel,
      plannedQty: plannedQty ?? this.plannedQty,
      producedQty: producedQty ?? this.producedQty,
      wastageQty: wastageQty ?? this.wastageQty,
      consumedIngredients: consumedIngredients ?? this.consumedIngredients,
      rawCostTotal: rawCostTotal ?? this.rawCostTotal,
      overheadCostTotal: overheadCostTotal ?? this.overheadCostTotal,
      unitCogs: unitCogs ?? this.unitCogs,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class StockMovementModel {
  final String id;
  final String itemType; // 'raw' | 'finished'
  final String itemId;
  final String itemName;
  final String packLabel;
  final String direction; // 'IN' | 'OUT'
  final double qty;
  final String unit;
  final double unitCost;
  final double totalValue;
  final String
      sourceType; // 'purchase' | 'batch_raw' | 'batch_finished' | 'order_sale' | 'promo_sample' | 'adjustment'
  final String sourceId;
  final String unitId;
  final DateTime date;
  final String notes;

  const StockMovementModel({
    required this.id,
    required this.itemType,
    required this.itemId,
    required this.itemName,
    this.packLabel = '',
    required this.direction,
    required this.qty,
    required this.unit,
    this.unitCost = 0,
    this.totalValue = 0,
    required this.sourceType,
    this.sourceId = '',
    this.unitId = '',
    required this.date,
    this.notes = '',
  });

  factory StockMovementModel.fromMap(String id, Map<String, dynamic> map) {
    return StockMovementModel(
      id: id,
      itemType: (map['itemType'] ?? 'raw') as String,
      itemId: (map['itemId'] ?? '') as String,
      itemName: (map['itemName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      direction: (map['direction'] ?? 'IN') as String,
      qty: ((map['qty'] ?? 0) as num).toDouble(),
      unit: (map['unit'] ?? 'pcs') as String,
      unitCost: ((map['unitCost'] ?? 0) as num).toDouble(),
      totalValue: ((map['totalValue'] ?? 0) as num).toDouble(),
      sourceType: (map['sourceType'] ?? 'adjustment') as String,
      sourceId: (map['sourceId'] ?? '') as String,
      unitId: (map['unitId'] ?? '') as String,
      date: _parseDt(map['date']),
      notes: (map['notes'] ?? '') as String,
    );
  }

  Map<String, dynamic> toMap() => {
        'itemType': itemType,
        'itemId': itemId,
        'itemName': itemName,
        'packLabel': packLabel,
        'direction': direction,
        'qty': qty,
        'unit': unit,
        'unitCost': unitCost,
        'totalValue': totalValue,
        'sourceType': sourceType,
        'sourceId': sourceId,
        if (unitId.isNotEmpty) 'unitId': unitId,
        'date': Timestamp.fromDate(date),
        'notes': notes,
      };
}
