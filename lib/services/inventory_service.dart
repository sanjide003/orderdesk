import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';

class BatchIngredientCheck {
  final BomIngredient ingredient;
  final RawMaterialModel? rawMaterial;
  final double requiredInRawUnit;
  final double availableInRawUnit;
  final double shortageInRawUnit;
  final double unitCost;
  final double totalCost;
  final bool unitCompatible;

  const BatchIngredientCheck({
    required this.ingredient,
    required this.rawMaterial,
    required this.requiredInRawUnit,
    required this.availableInRawUnit,
    required this.shortageInRawUnit,
    required this.unitCost,
    required this.totalCost,
    required this.unitCompatible,
  });

  bool get hasShortage => rawMaterial == null || shortageInRawUnit > 0.0001;
}

class BatchPlanPreview {
  final List<BatchIngredientCheck> checks;
  final List<ConsumedIngredientSnapshot> consumedSnapshots;
  final double rawCostTotal;
  final double overheadCostTotal;
  final double totalBatchCost;
  final double unitCogs;
  final bool hasAnyShortage;

  const BatchPlanPreview({
    required this.checks,
    required this.consumedSnapshots,
    required this.rawCostTotal,
    required this.overheadCostTotal,
    required this.totalBatchCost,
    required this.unitCogs,
    required this.hasAnyShortage,
  });
}

class StockShortageWarning {
  final String productId;
  final String productName;
  final String packLabel;
  final double requiredDelta;
  final double availableStock;
  final double shortageQty;

  const StockShortageWarning({
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.requiredDelta,
    required this.availableStock,
    required this.shortageQty,
  });
}

class InventoryValuationSummary {
  final int rawMaterialCount;
  final int lowStockRawCount;
  final double rawStockValue;
  final int finishedPackCount;
  final double finishedStockUnits;
  final double finishedStockValue;
  final int lowStockFinishedCount;
  final double promoSampleCost;

  const InventoryValuationSummary({
    required this.rawMaterialCount,
    required this.lowStockRawCount,
    required this.rawStockValue,
    required this.finishedPackCount,
    required this.finishedStockUnits,
    required this.finishedStockValue,
    required this.lowStockFinishedCount,
    required this.promoSampleCost,
  });

  double get totalInventoryValue =>
      ((rawStockValue + finishedStockValue) * 100).roundToDouble() / 100.0;
}

class InventoryService {
  static double _r2(double v) => (v * 100).roundToDouble() / 100.0;
  static double _r4(double v) => (v * 10000).roundToDouble() / 10000.0;

  static bool areUnitsCompatible(String fromUnit, String toUnit) {
    final a = fromUnit.trim().toLowerCase();
    final b = toUnit.trim().toLowerCase();
    if (a == b) return true;
    if ((a == 'kg' || a == 'g') && (b == 'kg' || b == 'g')) return true;
    if ((a == 'litre' || a == 'l' || a == 'ml') &&
        (b == 'litre' || b == 'l' || b == 'ml')) {
      return true;
    }
    return false;
  }

  /// Converts [qty] from [fromUnit] into [toUnit] for compatible metric units.
  static double convertUnitQty(double qty, String fromUnit, String toUnit) {
    final a = fromUnit.trim().toLowerCase();
    final b = toUnit.trim().toLowerCase();
    if (a == b) return qty;
    if (a == 'g' && b == 'kg') return qty / 1000.0;
    if (a == 'kg' && b == 'g') return qty * 1000.0;
    if (a == 'ml' && (b == 'litre' || b == 'l')) return qty / 1000.0;
    if ((a == 'litre' || a == 'l') && b == 'ml') return qty * 1000.0;
    if ((a == 'l' && b == 'litre') || (a == 'litre' && b == 'l')) return qty;
    return qty;
  }

  /// Computes updated weighted average cost per raw unit on stock receipt.
  static double computeWeightedAverageCost({
    required double currentStock,
    required double currentAvgCost,
    required double addedQty,
    required double addedUnitCost,
  }) {
    if (addedQty <= 0) return currentAvgCost;
    if (currentStock <= 0) return _r2(addedUnitCost);
    final totalQty = currentStock + addedQty;
    if (totalQty <= 0) return _r2(addedUnitCost);
    final totalValue =
        (currentStock * currentAvgCost) + (addedQty * addedUnitCost);
    return _r2(totalValue / totalQty);
  }

  static BatchPlanPreview previewBatchPlan({
    required ProductBomModel? bom,
    required List<RawMaterialModel> rawMaterials,
    required double plannedQty,
    required double producedQty,
    double? overheadTotalOverride,
  }) {
    if (bom == null || plannedQty <= 0) {
      final overhead = _r2(overheadTotalOverride ?? 0);
      final cogs = producedQty > 0 ? _r2(overhead / producedQty) : 0.0;
      return BatchPlanPreview(
        checks: const [],
        consumedSnapshots: const [],
        rawCostTotal: 0,
        overheadCostTotal: overhead,
        totalBatchCost: overhead,
        unitCogs: cogs,
        hasAnyShortage: false,
      );
    }

    final rawMap = <String, RawMaterialModel>{
      for (final m in rawMaterials)
        if (!m.isDeleted) m.id: m,
    };

    final yieldFactor = bom.yieldQty > 0 ? (plannedQty / bom.yieldQty) : plannedQty;
    final checks = <BatchIngredientCheck>[];
    final snapshots = <ConsumedIngredientSnapshot>[];
    double rawCostSum = 0;
    bool anyShortage = false;

    for (final ing in bom.ingredients) {
      final mat = rawMap[ing.rawMaterialId];
      final enteredQty = _r4(ing.qtyRequired * yieldFactor);
      final rawUnit = mat?.unit ?? ing.unit;
      final compatible =
          mat == null ? true : areUnitsCompatible(ing.unit, mat.unit);
      final reqInRaw =
          _r4(convertUnitQty(enteredQty, ing.unit, rawUnit));
      final avail = mat?.currentStock ?? 0.0;
      final shortage = avail >= reqInRaw ? 0.0 : _r4(reqInRaw - avail);
      final unitCost = mat?.weightedAvgCost ?? 0.0;
      final lineCost = _r2(reqInRaw * unitCost);

      if (mat == null || shortage > 0.0001) {
        anyShortage = true;
      }

      rawCostSum = _r2(rawCostSum + lineCost);
      checks.add(BatchIngredientCheck(
        ingredient: ing,
        rawMaterial: mat,
        requiredInRawUnit: reqInRaw,
        availableInRawUnit: avail,
        shortageInRawUnit: shortage,
        unitCost: unitCost,
        totalCost: lineCost,
        unitCompatible: compatible,
      ));
      snapshots.add(ConsumedIngredientSnapshot(
        rawMaterialId: ing.rawMaterialId,
        rawMaterialName: mat?.name ?? ing.rawMaterialName,
        qtyConsumedInBaseUnit: reqInRaw,
        rawUnit: rawUnit,
        bomQtyEntered: enteredQty,
        bomUnit: ing.unit,
        unitCostAtBatch: unitCost,
        totalCost: lineCost,
      ));
    }

    final overhead = _r2(
        overheadTotalOverride ?? (bom.overheadCostPerPack * plannedQty));
    final totalBatch = _r2(rawCostSum + overhead);
    final cogs = producedQty > 0 ? _r2(totalBatch / producedQty) : 0.0;

    return BatchPlanPreview(
      checks: checks,
      consumedSnapshots: snapshots,
      rawCostTotal: rawCostSum,
      overheadCostTotal: overhead,
      totalBatchCost: totalBatch,
      unitCogs: cogs,
      hasAnyShortage: anyShortage,
    );
  }

  /// Checks whether confirming/saving an order with [targetItems] and [targetStatus]
  /// would cause insufficient finished pack stock given previously deducted [previousDeductedItems].
  static List<StockShortageWarning> checkOrderStockShortages({
    required String targetStatus,
    required bool isDeleted,
    required List<OrderItem> targetItems,
    required List<ProductModel> products,
    bool previouslyDeducted = false,
    List<OrderItem> previousDeductedItems = const [],
    bool autoDeductEnabled = true,
    bool isApprovedOrder = true,
    String unitId = '',
  }) {
    if (!autoDeductEnabled) return const [];
    final shouldDeduct = !isDeleted &&
        isApprovedOrder &&
        OrderModel.isStockTriggerStatus(targetStatus);
    if (!shouldDeduct) return const [];

    final prevByKey = <String, int>{};
    if (previouslyDeducted) {
      for (final item in previousDeductedItems) {
        final key = '${item.productId}__${item.packLabel.trim().toLowerCase()}';
        prevByKey[key] = (prevByKey[key] ?? 0) + item.quantity;
      }
    }

    final nextByKey = <String, int>{};
    final itemMeta = <String, OrderItem>{};
    for (final item in targetItems) {
      if (item.productId.trim().isEmpty) continue;
      final key = '${item.productId}__${item.packLabel.trim().toLowerCase()}';
      nextByKey[key] = (nextByKey[key] ?? 0) + item.quantity;
      itemMeta[key] = item;
    }

    final prodMap = <String, ProductModel>{
      for (final p in products)
        if (!p.isDeleted) p.id: p,
    };

    final warnings = <StockShortageWarning>[];
    for (final entry in nextByKey.entries) {
      final delta = entry.value - (prevByKey[entry.key] ?? 0);
      if (delta <= 0) continue;
      final meta = itemMeta[entry.key]!;
      final prod = prodMap[meta.productId];
      if (prod == null) continue;
      final packMatch = prod.packs.where(
        (pk) =>
            pk.label.trim().toLowerCase() ==
            meta.packLabel.trim().toLowerCase(),
      );
      if (packMatch.isEmpty) continue;
      final available = packMatch.first.stockForUnit(unitId);
      if (available < delta) {
        warnings.add(StockShortageWarning(
          productId: prod.id,
          productName: prod.name,
          packLabel: packMatch.first.label,
          requiredDelta: delta.toDouble(),
          availableStock: available,
          shortageQty: _r2(delta - available),
        ));
      }
    }
    return warnings;
  }

  static InventoryValuationSummary buildInventorySummary({
    required List<RawMaterialModel> rawMaterials,
    required List<ProductModel> products,
    List<OrderModel> orders = const [],
    List<StockMovementModel> movements = const [],
    DateTime? promoStart,
    DateTime? promoEnd,
  }) {
    final activeRaw = rawMaterials.where((m) => !m.isDeleted).toList();
    int lowRaw = 0;
    double rawVal = 0;
    for (final m in activeRaw) {
      if (m.isLowStock) lowRaw++;
      if (m.currentStock > 0) {
        rawVal = _r2(rawVal + m.stockValue);
      }
    }

    int packCount = 0;
    int lowFinished = 0;
    double finUnits = 0;
    double finVal = 0;
    final packCogsLookup = <String, double>{};

    for (final p in products) {
      if (p.isDeleted) continue;
      for (final pk in p.packs) {
        packCount++;
        final key = '${p.id}__${pk.label.trim().toLowerCase()}';
        packCogsLookup[key] = pk.unitCogs;
        if (pk.finishedStock <= 5) lowFinished++;
        if (pk.finishedStock > 0) {
          finUnits = _r2(finUnits + pk.finishedStock);
          finVal = _r2(finVal + (pk.finishedStock * pk.unitCogs));
        }
      }
    }

    double promoCost = 0;
    final movementPromoOrderIds = <String>{};
    bool inRange(DateTime dt) {
      if (promoStart != null) {
        final sDay =
            DateTime(promoStart.year, promoStart.month, promoStart.day);
        if (dt.isBefore(sDay)) return false;
      }
      if (promoEnd != null) {
        final eEnd = DateTime(
            promoEnd.year, promoEnd.month, promoEnd.day, 23, 59, 59, 999);
        if (dt.isAfter(eEnd)) return false;
      }
      return true;
    }

    for (final mv in movements) {
      if (mv.sourceType == 'promo_sample' && inRange(mv.date)) {
        final signed = mv.direction == 'OUT' ? mv.totalValue : -mv.totalValue;
        promoCost = _r2(promoCost + signed);
        if (mv.sourceId.isNotEmpty) movementPromoOrderIds.add(mv.sourceId);
      }
    }

    // Fallback for any promotional order whose cost wasn't recorded via movement yet
    for (final o in orders) {
      if (o.isDeleted || !o.isPromotional || !inRange(o.createdAt)) continue;
      if (movementPromoOrderIds.contains(o.id)) continue;
      for (final item in o.items) {
        final key = '${item.productId}__${item.packLabel.trim().toLowerCase()}';
        final cogs = packCogsLookup[key] ?? 0.0;
        promoCost = _r2(promoCost + (item.quantity * cogs));
      }
    }
    if (promoCost < 0) promoCost = 0;

    return InventoryValuationSummary(
      rawMaterialCount: activeRaw.length,
      lowStockRawCount: lowRaw,
      rawStockValue: rawVal,
      finishedPackCount: packCount,
      finishedStockUnits: finUnits,
      finishedStockValue: finVal,
      lowStockFinishedCount: lowFinished,
      promoSampleCost: promoCost,
    );
  }
}
