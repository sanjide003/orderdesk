import {
  BomIngredient,
  ConsumedIngredientSnapshot,
  OrderItem,
  ProductBomModel,
  ProductModel,
  RawMaterialModel,
  StockMovementModel,
  OrderModel,
  isStockTriggerStatus,
  packStockForUnit,
} from '../types/models';

export interface BatchIngredientCheck {
  ingredient: BomIngredient;
  rawMaterial: RawMaterialModel | null;
  requiredInRawUnit: number;
  availableInRawUnit: number;
  shortageInRawUnit: number;
  unitCost: number;
  totalCost: number;
  unitCompatible: boolean;
  hasShortage: boolean;
}

export interface BatchPlanPreview {
  checks: BatchIngredientCheck[];
  consumedSnapshots: ConsumedIngredientSnapshot[];
  rawCostTotal: number;
  overheadCostTotal: number;
  totalBatchCost: number;
  unitCogs: number;
  hasAnyShortage: boolean;
}

export interface StockShortageWarning {
  productId: string;
  productName: string;
  packLabel: string;
  requiredDelta: number;
  availableStock: number;
  shortageQty: number;
}

export interface InventoryValuationSummary {
  rawMaterialCount: number;
  lowStockRawCount: number;
  rawStockValue: number;
  finishedPackCount: number;
  finishedStockUnits: number;
  finishedStockValue: number;
  lowStockFinishedCount: number;
  promoSampleCost: number;
  totalInventoryValue: number;
}

const r2 = (v: number) => Math.round(v * 100) / 100;
const r4 = (v: number) => Math.round(v * 10000) / 10000;

export function areUnitsCompatible(fromUnit: string, toUnit: string): boolean {
  const a = fromUnit.trim().toLowerCase();
  const b = toUnit.trim().toLowerCase();
  if (a === b) return true;
  if ((a === 'kg' || a === 'g') && (b === 'kg' || b === 'g')) return true;
  if ((a === 'litre' || a === 'l' || a === 'ml') && (b === 'litre' || b === 'l' || b === 'ml')) return true;
  return false;
}

export function convertUnitQty(qty: number, fromUnit: string, toUnit: string): number {
  const a = fromUnit.trim().toLowerCase();
  const b = toUnit.trim().toLowerCase();
  if (a === b) return qty;
  if (a === 'g' && b === 'kg') return qty / 1000;
  if (a === 'kg' && b === 'g') return qty * 1000;
  if (a === 'ml' && (b === 'litre' || b === 'l')) return qty / 1000;
  if ((a === 'litre' || a === 'l') && b === 'ml') return qty * 1000;
  return qty;
}

export function computeWeightedAverageCost(params: {
  currentStock: number;
  currentAvgCost: number;
  addedQty: number;
  addedUnitCost: number;
}): number {
  if (params.addedQty <= 0) return params.currentAvgCost;
  if (params.currentStock <= 0) return r2(params.addedUnitCost);
  const totalQty = params.currentStock + params.addedQty;
  if (totalQty <= 0) return r2(params.addedUnitCost);
  const totalValue = params.currentStock * params.currentAvgCost + params.addedQty * params.addedUnitCost;
  return r2(totalValue / totalQty);
}

export function previewBatchPlan(params: {
  bom: ProductBomModel | null;
  rawMaterials: RawMaterialModel[];
  plannedQty: number;
  producedQty: number;
  overheadTotalOverride?: number | null;
}): BatchPlanPreview {
  const { bom, rawMaterials, plannedQty, producedQty, overheadTotalOverride } = params;
  if (!bom || plannedQty <= 0) {
    const overhead = r2(overheadTotalOverride ?? 0);
    const cogs = producedQty > 0 ? r2(overhead / producedQty) : 0;
    return {
      checks: [],
      consumedSnapshots: [],
      rawCostTotal: 0,
      overheadCostTotal: overhead,
      totalBatchCost: overhead,
      unitCogs: cogs,
      hasAnyShortage: false,
    };
  }
  const rawMap = new Map<string, RawMaterialModel>();
  for (const m of rawMaterials) if (!m.isDeleted) rawMap.set(m.id, m);

  const yieldFactor = bom.yieldQty > 0 ? plannedQty / bom.yieldQty : plannedQty;
  const checks: BatchIngredientCheck[] = [];
  const snapshots: ConsumedIngredientSnapshot[] = [];
  let rawCostSum = 0;
  let anyShortage = false;

  for (const ing of bom.ingredients) {
    const mat = rawMap.get(ing.rawMaterialId) ?? null;
    const enteredQty = r4(ing.qtyRequired * yieldFactor);
    const rawUnit = mat?.unit ?? ing.unit;
    const compatible = mat ? areUnitsCompatible(ing.unit, mat.unit) : true;
    const reqInRaw = r4(convertUnitQty(enteredQty, ing.unit, rawUnit));
    const avail = mat?.currentStock ?? 0;
    const shortage = avail >= reqInRaw ? 0 : r4(reqInRaw - avail);
    const unitCost = mat?.weightedAvgCost ?? 0;
    const lineCost = r2(reqInRaw * unitCost);
    const hasShort = !mat || shortage > 0.0001;
    if (hasShort) anyShortage = true;
    rawCostSum = r2(rawCostSum + lineCost);

    checks.push({
      ingredient: ing,
      rawMaterial: mat,
      requiredInRawUnit: reqInRaw,
      availableInRawUnit: avail,
      shortageInRawUnit: shortage,
      unitCost,
      totalCost: lineCost,
      unitCompatible: compatible,
      hasShortage: hasShort,
    });
    snapshots.push({
      rawMaterialId: ing.rawMaterialId,
      rawMaterialName: mat?.name ?? ing.rawMaterialName,
      qtyConsumedInBaseUnit: reqInRaw,
      rawUnit,
      bomQtyEntered: enteredQty,
      bomUnit: ing.unit,
      unitCostAtBatch: unitCost,
      totalCost: lineCost,
    });
  }

  const overhead = r2(overheadTotalOverride ?? bom.overheadCostPerPack * plannedQty);
  const totalBatch = r2(rawCostSum + overhead);
  const cogs = producedQty > 0 ? r2(totalBatch / producedQty) : 0;
  return {
    checks,
    consumedSnapshots: snapshots,
    rawCostTotal: rawCostSum,
    overheadCostTotal: overhead,
    totalBatchCost: totalBatch,
    unitCogs: cogs,
    hasAnyShortage: anyShortage,
  };
}

export function checkOrderStockShortages(params: {
  targetStatus: string;
  isDeleted: boolean;
  targetItems: OrderItem[];
  products: ProductModel[];
  previouslyDeducted?: boolean;
  previousDeductedItems?: OrderItem[];
  autoDeductEnabled?: boolean;
  isApprovedOrder?: boolean;
  unitId?: string;
}): StockShortageWarning[] {
  if (!(params.autoDeductEnabled ?? true)) return [];
  const shouldDeduct =
    !params.isDeleted && (params.isApprovedOrder ?? true) && isStockTriggerStatus(params.targetStatus);
  if (!shouldDeduct) return [];

  const prevByKey = new Map<string, number>();
  if (params.previouslyDeducted && params.previousDeductedItems) {
    for (const it of params.previousDeductedItems) {
      const k = `${it.productId}__${it.packLabel.trim().toLowerCase()}`;
      prevByKey.set(k, (prevByKey.get(k) ?? 0) + it.quantity);
    }
  }
  const nextByKey = new Map<string, number>();
  const itemMeta = new Map<string, OrderItem>();
  for (const it of params.targetItems) {
    if (!it.productId.trim()) continue;
    const k = `${it.productId}__${it.packLabel.trim().toLowerCase()}`;
    nextByKey.set(k, (nextByKey.get(k) ?? 0) + it.quantity);
    itemMeta.set(k, it);
  }
  const prodMap = new Map<string, ProductModel>();
  for (const p of params.products) if (!p.isDeleted) prodMap.set(p.id, p);

  const warnings: StockShortageWarning[] = [];
  for (const [k, nextQty] of nextByKey.entries()) {
    const delta = nextQty - (prevByKey.get(k) ?? 0);
    if (delta <= 0) continue;
    const meta = itemMeta.get(k)!;
    const prod = prodMap.get(meta.productId);
    if (!prod) continue;
    const pack = prod.packs.find(
      (pk) => pk.label.trim().toLowerCase() === meta.packLabel.trim().toLowerCase(),
    );
    if (!pack) continue;
    const available = packStockForUnit(pack, params.unitId);
    if (available < delta) {
      warnings.push({
        productId: prod.id,
        productName: prod.name,
        packLabel: pack.label,
        requiredDelta: delta,
        availableStock: available,
        shortageQty: r2(delta - available),
      });
    }
  }
  return warnings;
}

export function buildInventorySummary(params: {
  rawMaterials: RawMaterialModel[];
  products: ProductModel[];
  orders?: OrderModel[];
  movements?: StockMovementModel[];
  promoStart?: Date | null;
  promoEnd?: Date | null;
}): InventoryValuationSummary {
  const activeRaw = params.rawMaterials.filter((m) => !m.isDeleted);
  let lowRaw = 0;
  let rawVal = 0;
  for (const m of activeRaw) {
    if (m.reorderLevel > 0 && m.currentStock <= m.reorderLevel) lowRaw++;
    if (m.currentStock > 0) rawVal = r2(rawVal + m.currentStock * m.weightedAvgCost);
  }

  let packCount = 0;
  let lowFinished = 0;
  let finUnits = 0;
  let finVal = 0;
  const packCogsLookup = new Map<string, number>();

  for (const p of params.products) {
    if (p.isDeleted) continue;
    for (const pk of p.packs) {
      packCount++;
      const key = `${p.id}__${pk.label.trim().toLowerCase()}`;
      packCogsLookup.set(key, pk.unitCogs);
      if (pk.finishedStock <= 5) lowFinished++;
      if (pk.finishedStock > 0) {
        finUnits = r2(finUnits + pk.finishedStock);
        finVal = r2(finVal + pk.finishedStock * pk.unitCogs);
      }
    }
  }

  const inRange = (dt: Date) => {
    if (params.promoStart) {
      const s = new Date(
        params.promoStart.getFullYear(),
        params.promoStart.getMonth(),
        params.promoStart.getDate(),
      );
      if (dt < s) return false;
    }
    if (params.promoEnd) {
      const e = new Date(
        params.promoEnd.getFullYear(),
        params.promoEnd.getMonth(),
        params.promoEnd.getDate(),
        23,
        59,
        59,
        999,
      );
      if (dt > e) return false;
    }
    return true;
  };

  let promoCost = 0;
  const movementPromoOrderIds = new Set<string>();
  for (const mv of params.movements ?? []) {
    if (mv.sourceType === 'promo_sample' && inRange(mv.date)) {
      const signed = mv.direction === 'OUT' ? mv.totalValue : -mv.totalValue;
      promoCost = r2(promoCost + signed);
      if (mv.sourceId) movementPromoOrderIds.add(mv.sourceId);
    }
  }
  for (const o of params.orders ?? []) {
    if (o.isDeleted || !o.isPromotional || !inRange(o.createdAt)) continue;
    if (movementPromoOrderIds.has(o.id)) continue;
    for (const item of o.items) {
      const key = `${item.productId}__${item.packLabel.trim().toLowerCase()}`;
      const cogs = packCogsLookup.get(key) ?? 0;
      promoCost = r2(promoCost + item.quantity * cogs);
    }
  }
  if (promoCost < 0) promoCost = 0;

  return {
    rawMaterialCount: activeRaw.length,
    lowStockRawCount: lowRaw,
    rawStockValue: rawVal,
    finishedPackCount: packCount,
    finishedStockUnits: finUnits,
    finishedStockValue: finVal,
    lowStockFinishedCount: lowFinished,
    promoSampleCost: promoCost,
    totalInventoryValue: r2(rawVal + finVal),
  };
}
