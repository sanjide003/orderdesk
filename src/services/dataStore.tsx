import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { User, onAuthStateChanged, signInWithEmailAndPassword, signOut as fbSignOut } from 'firebase/auth';
import {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  onSnapshot,
  orderBy,
  query,
  runTransaction,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';
import {
  AuditLogEntry,
  BusinessProfile,
  BusinessUnitModel,
  CashAccount,
  CreditDebitNoteModel,
  CustomerModel,
  DeliveryMode,
  DeliveryRouteModel,
  DeliveryRules,
  DocumentSeriesConfig,
  LedgerEntry,
  MessageLogEntry,
  OrderItem,
  OrderModel,
  PaymentVoucherModel,
  PayrollRunModel,
  ProductBomModel,
  ProductModel,
  ProductPack,
  ProductionBatchModel,
  ProductionRequestModel,
  PurchaseModel,
  PurchaseOrderModel,
  QuotationModel,
  RawMaterialModel,
  RecurringExpense,
  RouteCollectionModel,
  SaleDocumentModel,
  StaffAdvanceModel,
  StaffModel,
  StaffRoleAccess,
  StockMovementModel,
  StockTransferModel,
  SupplierModel,
  TemplateModel,
  VOUCHER_SERIES_DEFAULTS,
  VoucherTypeKey,
  buildOrderPackSummary,
  colorIntToHexCss,
  createDefaultBusinessProfile,
  createDefaultBusinessUnits,
  createDefaultCashAccounts,
  formatDocumentSeriesNumber,
  getEffectiveDueDate,
  isStockTriggerStatus,
  normalizePhoneDigits,
  packStockForUnit,
  phonesMatch,
  resolveLegacyOrderStatuses,
} from '../types/models';
import {
  auth,
  db,
  provisionStaffFirebaseLogin,
  testFirestoreServerConnection,
} from './firebaseClient';
import { computeWeightedAverageCost } from './inventoryService';
import {
  LAKFA_SEED_DELIVERY_RULES,
  LAKFA_SEED_PRODUCTS,
  LAKFA_SEED_PROFILE,
  LAKFA_SEED_TEMPLATES,
} from './lakfaSeedData';

const r2 = (v: number) => Math.round(v * 100) / 100;
const LOCAL_STORAGE_KEY = 'orderdesk_local_workspace_v1';

export function parseDate(val: unknown, fallback: Date = new Date()): Date {
  if (!val) return fallback;
  if (val instanceof Date) return val;
  if (typeof val === 'object' && val !== null && 'toDate' in val && typeof (val as { toDate: () => Date }).toDate === 'function') {
    return (val as { toDate: () => Date }).toDate();
  }
  if (typeof val === 'string' || typeof val === 'number') {
    const d = new Date(val);
    if (!Number.isNaN(d.getTime())) return d;
  }
  return fallback;
}

export function parseOptDate(val: unknown): Date | null {
  if (!val) return null;
  if (val instanceof Date) return val;
  if (typeof val === 'object' && val !== null && 'toDate' in val && typeof (val as { toDate: () => Date }).toDate === 'function') {
    return (val as { toDate: () => Date }).toDate();
  }
  if (typeof val === 'string' || typeof val === 'number') {
    const d = new Date(val);
    if (!Number.isNaN(d.getTime())) return d;
  }
  return null;
}

function serializeDatesForFirestore<T>(obj: T): T {
  if (obj === null || obj === undefined) return obj;
  if (obj instanceof Date) return Timestamp.fromDate(obj) as unknown as T;
  if (Array.isArray(obj)) return obj.map(serializeDatesForFirestore) as unknown as T;
  if (typeof obj === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(obj as Record<string, unknown>)) {
      if (v !== undefined) out[k] = serializeDatesForFirestore(v);
    }
    return out as T;
  }
  return obj;
}

function serializeForJson(obj: unknown): unknown {
  if (obj === null || obj === undefined) return obj;
  if (obj instanceof Date) return obj.toISOString();
  if (typeof obj === 'object' && 'toDate' in (obj as Record<string, unknown>)) {
    return (obj as { toDate: () => Date }).toDate().toISOString();
  }
  if (Array.isArray(obj)) return obj.map(serializeForJson);
  if (typeof obj === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(obj as Record<string, unknown>)) {
      if (v !== undefined) out[k] = serializeForJson(v);
    }
    return out;
  }
  return obj;
}

function normalizeProfileFromDoc(data: Record<string, unknown> | undefined): BusinessProfile {
  if (!data) return createDefaultBusinessProfile();
  const base = createDefaultBusinessProfile();
  const rawSeries = (data.documentSeries as Record<string, Partial<DocumentSeriesConfig>> | undefined) || {};
  const mergedSeries = { ...base.documentSeries };
  for (const k of Object.keys(VOUCHER_SERIES_DEFAULTS) as VoucherTypeKey[]) {
    mergedSeries[k] = { ...VOUCHER_SERIES_DEFAULTS[k], ...(rawSeries[k] || {}) };
  }
  if (!rawSeries.sale_invoice && data.invoicePrefix) {
    mergedSeries.sale_invoice = {
      ...mergedSeries.sale_invoice,
      prefix: String(data.invoicePrefix),
      nextNumber: Number(data.nextInvoiceNumber) || 1,
    };
  }
  return {
    ...base,
    ...(data as Partial<BusinessProfile>),
    lockedUntilDate: parseOptDate(data.lockedUntilDate),
    documentSeries: mergedSeries,
    pinnedTabs: Array.isArray(data.pinnedTabs)
      ? data.pinnedTabs.map(String)
      : base.pinnedTabs,
    customFields: Array.isArray(data.customFields)
      ? (data.customFields as BusinessProfile['customFields'])
      : base.customFields,
    whatsappMediaUrls:
      (data.whatsappMediaUrls as Record<string, string>) || base.whatsappMediaUrls,
    defaultDueDays:
      typeof data.defaultDueDays === 'number' ? data.defaultDueDays : base.defaultDueDays,
    primaryColorHex:
      typeof data.primaryColorHex === 'number' ? data.primaryColorHex : base.primaryColorHex,
  };
}

function normalizeOrderFromDoc(id: string, d: Record<string, unknown>): OrderModel {
  const totalAmount = Number(d.totalAmount) || 0;
  const legacy = resolveLegacyOrderStatuses(
    String(d.status || 'New Inquiry'),
    String(d.paymentStatus || ''),
    Number(d.paidAmount) || 0,
    totalAmount,
  );
  const createdAt = parseDate(d.createdAt);
  const items: OrderItem[] = Array.isArray(d.items)
    ? d.items.map((x: Record<string, unknown>) => ({
        productId: String(x.productId || ''),
        productName: String(x.productName || ''),
        packLabel: String(x.packLabel || ''),
        quantity: Number(x.quantity) || 1,
        unitPrice: Number(x.unitPrice) || 0,
        deliveryPerUnit: Number(x.deliveryPerUnit) || 0,
        hsnCode: String(x.hsnCode || ''),
        gstPercent: Number(x.gstPercent) || 0,
        gstInclusive: x.gstInclusive !== false,
        taxableAmount: Number(x.taxableAmount) || 0,
        taxAmount: Number(x.taxAmount) || 0,
      }))
    : [];
  const deductedItems: OrderItem[] = Array.isArray(d.stockDeductedItems)
    ? d.stockDeductedItems.map((x: Record<string, unknown>) => ({
        productId: String(x.productId || ''),
        productName: String(x.productName || ''),
        packLabel: String(x.packLabel || ''),
        quantity: Number(x.quantity) || 1,
        unitPrice: Number(x.unitPrice) || 0,
        deliveryPerUnit: Number(x.deliveryPerUnit) || 0,
        hsnCode: String(x.hsnCode || ''),
        gstPercent: Number(x.gstPercent) || 0,
        gstInclusive: x.gstInclusive !== false,
        taxableAmount: Number(x.taxableAmount) || 0,
        taxAmount: Number(x.taxAmount) || 0,
      }))
    : [];
  return {
    id,
    customerId: String(d.customerId || ''),
    customerName: String(d.customerName || ''),
    phone: String(d.phone || ''),
    address: String(d.address || ''),
    pincode: String(d.pincode || ''),
    placeOfSupply: String(d.placeOfSupply || ''),
    customerGstin: String(d.customerGstin || ''),
    isInterState: Boolean(d.isInterState),
    isPromotional: Boolean(d.isPromotional),
    isRto: Boolean(d.isRto),
    rtoLossCharge: Number(d.rtoLossCharge) || 0,
    rtoAt: parseOptDate(d.rtoAt),
    invoiceNumber: String(d.invoiceNumber || ''),
    orderNumber: String(d.orderNumber || `ORD-${id.slice(0, 6).toUpperCase()}`),
    items,
    packSummary: String(d.packSummary || buildOrderPackSummary(items)),
    subtotal: Number(d.subtotal) || 0,
    discountPercent: Number(d.discountPercent) || 0,
    discountAmount: Number(d.discountAmount) || 0,
    taxableSubtotal: Number(d.taxableSubtotal) || 0,
    totalTax: Number(d.totalTax) || 0,
    exclusiveTaxAdded: Number(d.exclusiveTaxAdded) || 0,
    deliveryCharge: Number(d.deliveryCharge) || 0,
    totalAmount,
    paidAmount: legacy.paidAmount,
    paymentBreakdown: (d.paymentBreakdown as Record<string, number>) || {},
    paymentStatus: legacy.paymentStatus,
    paymentMode: String(d.paymentMode || 'UPI'),
    upiRefId: String(d.upiRefId || ''),
    upiTransactionUtr: String(d.upiTransactionUtr || ''),
    upiVerifyStatus: String(d.upiVerifyStatus || 'none'),
    upiVerifiedAt: parseOptDate(d.upiVerifiedAt),
    codRemitted: Boolean(d.codRemitted),
    codRemittedAt: parseOptDate(d.codRemittedAt),
    voucherAllocatedAmount: Number(d.voucherAllocatedAmount) || 0,
    sourceDocType: String(d.sourceDocType || ''),
    sourceDocId: String(d.sourceDocId || ''),
    sourceDocNumber: String(d.sourceDocNumber || ''),
    unitId: String(d.unitId || 'unit_main'),
    unitName: String(d.unitName || 'Main Production & Head Office'),
    channelType: (String(d.channelType || 'direct') as OrderModel['channelType']),
    approvalStatus: (String(d.approvalStatus || 'approved') as OrderModel['approvalStatus']),
    requestedByEmail: String(d.requestedByEmail || ''),
    approvedByEmail: String(d.approvedByEmail || ''),
    approvedAt: parseOptDate(d.approvedAt),
    dueDate: parseOptDate(d.dueDate),
    routeId: String(d.routeId || ''),
    routeName: String(d.routeName || ''),
    salesmanId: String(d.salesmanId || ''),
    salesmanName: String(d.salesmanName || ''),
    status: legacy.status,
    trackingId: String(d.trackingId || ''),
    notes: String(d.notes || ''),
    stockDeducted: Boolean(d.stockDeducted),
    stockDeductedUnitId: String(d.stockDeductedUnitId || d.unitId || 'unit_main'),
    stockDeductedItems: deductedItems,
    isDeleted: Boolean(d.isDeleted),
    deletedAt: parseOptDate(d.deletedAt),
    createdAt,
    paidAt: parseOptDate(d.paidAt),
    dispatchedAt: parseOptDate(d.dispatchedAt),
  };
}

function normalizeProductFromDoc(id: string, d: Record<string, unknown>): ProductModel {
  const packs: ProductPack[] = Array.isArray(d.packs)
    ? d.packs.map((x: Record<string, unknown>) => ({
        label: String(x.label || ''),
        price: Number(x.price) || 0,
        wholesalePrice: Number(x.wholesalePrice) || 0,
        distributorPrice: Number(x.distributorPrice) || 0,
        wholesaleMinQty: Number(x.wholesaleMinQty) || 10,
        barcode: String(x.barcode || ''),
        taxNote: String(x.taxNote || ''),
        deliveryCharge: Number(x.deliveryCharge) || 0,
        unitCogs: Number(x.unitCogs) || 0,
        finishedStock: Number(x.finishedStock) || 0,
        branchStocks: (x.branchStocks as Record<string, number>) || {},
      }))
    : [];
  return {
    id,
    name: String(d.name || ''),
    origin: String(d.origin || ''),
    active: d.active !== false,
    isDeleted: Boolean(d.isDeleted),
    deletedAt: parseOptDate(d.deletedAt),
    hsnCode: String(d.hsnCode || '2103'),
    gstPercent: Number(d.gstPercent) || 5,
    gstInclusive: d.gstInclusive !== false,
    packs,
    highlights: Array.isArray(d.highlights) ? d.highlights.map(String) : [],
  };
}

export interface WorkspaceSnapshot {
  profile: BusinessProfile;
  deliveryRules: DeliveryRules;
  products: ProductModel[];
  customers: CustomerModel[];
  orders: OrderModel[];
  quotations: QuotationModel[];
  creditDebitNotes: CreditDebitNoteModel[];
  templates: TemplateModel[];
  suppliers: SupplierModel[];
  purchases: PurchaseModel[];
  rawMaterials: RawMaterialModel[];
  boms: ProductBomModel[];
  productionBatches: ProductionBatchModel[];
  stockMovements: StockMovementModel[];
  cashAccounts: CashAccount[];
  ledgerEntries: LedgerEntry[];
  recurringExpenses: RecurringExpense[];
  staff: StaffModel[];
  staffAdvances: StaffAdvanceModel[];
  payrollRuns: PayrollRunModel[];
  staffRoles: StaffRoleAccess[];
  auditLogs: AuditLogEntry[];
  businessUnits: BusinessUnitModel[];
  saleDocuments: SaleDocumentModel[];
  purchaseOrders: PurchaseOrderModel[];
  paymentVouchers: PaymentVoucherModel[];
  stockTransfers: StockTransferModel[];
  productionRequests: ProductionRequestModel[];
  deliveryRoutes: DeliveryRouteModel[];
  routeCollections: RouteCollectionModel[];
  messageLogs: MessageLogEntry[];
}

function createSeedWorkspace(): WorkspaceSnapshot {
  return {
    profile: LAKFA_SEED_PROFILE,
    deliveryRules: LAKFA_SEED_DELIVERY_RULES,
    products: LAKFA_SEED_PRODUCTS,
    customers: [],
    orders: [],
    quotations: [],
    creditDebitNotes: [],
    templates: LAKFA_SEED_TEMPLATES,
    suppliers: [],
    purchases: [],
    rawMaterials: [],
    boms: [],
    productionBatches: [],
    stockMovements: [],
    cashAccounts: createDefaultCashAccounts(),
    ledgerEntries: [],
    recurringExpenses: [],
    staff: [],
    staffAdvances: [],
    payrollRuns: [],
    staffRoles: [],
    auditLogs: [],
    businessUnits: createDefaultBusinessUnits(),
    saleDocuments: [],
    purchaseOrders: [],
    paymentVouchers: [],
    stockTransfers: [],
    productionRequests: [],
    deliveryRoutes: [],
    routeCollections: [],
    messageLogs: [],
  };
}

function hydrateWorkspaceFromJson(raw: Record<string, unknown>): WorkspaceSnapshot {
  const seed = createSeedWorkspace();
  const hydrateList = <T,>(arr: unknown, mapper: (item: Record<string, unknown>) => T): T[] =>
    Array.isArray(arr) ? arr.map((x) => mapper(x as Record<string, unknown>)) : [];

  return {
    profile: normalizeProfileFromDoc(raw.profile as Record<string, unknown>),
    deliveryRules: (raw.deliveryRules as DeliveryRules) || seed.deliveryRules,
    products: hydrateList(raw.products, (d) => normalizeProductFromDoc(String(d.id || ''), d)),
    customers: hydrateList(raw.customers, (d) => ({
      ...(d as unknown as CustomerModel),
      creditLimit: Number(d.creditLimit) || 0,
      paymentTermDays: Number(d.paymentTermDays) || 0,
      totalOrders: Number(d.totalOrders) || 0,
      totalSpent: Number(d.totalSpent) || 0,
      lastOrderAt: parseOptDate(d.lastOrderAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    orders: hydrateList(raw.orders, (d) => normalizeOrderFromDoc(String(d.id || ''), d)),
    quotations: hydrateList(raw.quotations, (d) => ({
      ...(d as unknown as QuotationModel),
      validUntil: parseDate(d.validUntil),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    creditDebitNotes: hydrateList(raw.creditDebitNotes, (d) => ({
      ...(d as unknown as CreditDebitNoteModel),
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    templates: Array.isArray(raw.templates) && raw.templates.length > 0 ? (raw.templates as TemplateModel[]) : seed.templates,
    suppliers: hydrateList(raw.suppliers, (d) => ({
      ...(d as unknown as SupplierModel),
      openingPayable: Number(d.openingPayable) || 0,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    purchases: hydrateList(raw.purchases, (d) => ({
      ...(d as unknown as PurchaseModel),
      billDate: parseDate(d.billDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
      payments: Array.isArray(d.payments)
        ? d.payments.map((p: Record<string, unknown>) => ({ ...(p as unknown as PurchaseModel['payments'][0]), date: parseDate(p.date) }))
        : [],
    })),
    rawMaterials: hydrateList(raw.rawMaterials, (d) => ({
      ...(d as unknown as RawMaterialModel),
      currentStock: Number(d.currentStock) || 0,
      weightedAvgCost: Number(d.weightedAvgCost) || 0,
      reorderLevel: Number(d.reorderLevel) || 0,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    boms: hydrateList(raw.boms, (d) => ({
      ...(d as unknown as ProductBomModel),
      deletedAt: parseOptDate(d.deletedAt),
      updatedAt: parseDate(d.updatedAt),
    })),
    productionBatches: hydrateList(raw.productionBatches, (d) => ({
      ...(d as unknown as ProductionBatchModel),
      mfgDate: parseDate(d.mfgDate),
      expiryDate: parseOptDate(d.expiryDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    stockMovements: hydrateList(raw.stockMovements, (d) => ({
      ...(d as unknown as StockMovementModel),
      date: parseDate(d.date),
      createdAt: parseDate(d.createdAt),
    })),
    cashAccounts:
      Array.isArray(raw.cashAccounts) && raw.cashAccounts.length > 0
        ? hydrateList(raw.cashAccounts, (d) => ({
            ...(d as unknown as CashAccount),
            openingBalance: Number(d.openingBalance) || 0,
            deletedAt: parseOptDate(d.deletedAt),
            createdAt: parseDate(d.createdAt),
          }))
        : seed.cashAccounts,
    ledgerEntries: hydrateList(raw.ledgerEntries, (d) => ({
      ...(d as unknown as LedgerEntry),
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    recurringExpenses: hydrateList(raw.recurringExpenses, (d) => ({
      ...(d as unknown as RecurringExpense),
      lastPostedAt: parseOptDate(d.lastPostedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    staff: hydrateList(raw.staff, (d) => ({
      ...(d as unknown as StaffModel),
      joinedAt: parseDate(d.joinedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    staffAdvances: hydrateList(raw.staffAdvances, (d) => ({
      ...(d as unknown as StaffAdvanceModel),
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    payrollRuns: hydrateList(raw.payrollRuns, (d) => ({
      ...(d as unknown as PayrollRunModel),
      paidAt: parseOptDate(d.paidAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    staffRoles: hydrateList(raw.staffRoles, (d) => ({
      ...(d as unknown as StaffRoleAccess),
      updatedAt: parseDate(d.updatedAt),
    })),
    auditLogs: hydrateList(raw.auditLogs, (d) => ({
      ...(d as unknown as AuditLogEntry),
      timestamp: parseDate(d.timestamp),
    })),
    businessUnits:
      Array.isArray(raw.businessUnits) && raw.businessUnits.length > 0
        ? hydrateList(raw.businessUnits, (d) => ({
            ...(d as unknown as BusinessUnitModel),
            deletedAt: parseOptDate(d.deletedAt),
            createdAt: parseDate(d.createdAt),
          }))
        : seed.businessUnits,
    saleDocuments: hydrateList(raw.saleDocuments, (d) => ({
      ...(d as unknown as SaleDocumentModel),
      docDate: parseDate(d.docDate),
      dueDate: parseOptDate(d.dueDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    purchaseOrders: hydrateList(raw.purchaseOrders, (d) => ({
      ...(d as unknown as PurchaseOrderModel),
      poDate: parseDate(d.poDate),
      expectedDate: parseOptDate(d.expectedDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    paymentVouchers: hydrateList(raw.paymentVouchers, (d) => ({
      ...(d as unknown as PaymentVoucherModel),
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    stockTransfers: hydrateList(raw.stockTransfers, (d) => ({
      ...(d as unknown as StockTransferModel),
      transferDate: parseDate(d.transferDate),
      dispatchedAt: parseOptDate(d.dispatchedAt),
      receivedAt: parseOptDate(d.receivedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    productionRequests: hydrateList(raw.productionRequests, (d) => ({
      ...(d as unknown as ProductionRequestModel),
      requestDate: parseDate(d.requestDate),
      neededByDate: parseOptDate(d.neededByDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    deliveryRoutes: hydrateList(raw.deliveryRoutes, (d) => ({
      ...(d as unknown as DeliveryRouteModel),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    routeCollections: hydrateList(raw.routeCollections, (d) => ({
      ...(d as unknown as RouteCollectionModel),
      date: parseDate(d.date),
      settledAt: parseOptDate(d.settledAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    })),
    messageLogs: hydrateList(raw.messageLogs, (d) => ({
      ...(d as unknown as MessageLogEntry),
      sentAt: parseDate(d.sentAt),
    })),
  };
}

export interface DataStoreContextValue extends WorkspaceSnapshot {
  user: User | null;
  authReady: boolean;
  isDemoMode: boolean;
  syncStatus: 'cloud' | 'local' | 'error';
  syncError: string | null;
  activeEmail: string;
  myRoleDoc: StaffRoleAccess | null;
  effectiveRole: string;
  assignedUnit: BusinessUnitModel | null;
  toast: { message: string; isError: boolean } | null;
  showToast: (message: string, isError?: boolean) => void;
  signInFirebase: (email: string, password: string) => Promise<void>;
  enterDemoWorkspace: () => void;
  signOut: () => Promise<void>;

  // Profile & Settings
  saveBusinessProfile: (profile: BusinessProfile) => Promise<void>;
  updateAppLanguage: (lang: 'en' | 'ml') => Promise<void>;
  updatePrimaryColor: (colorHex: number) => Promise<void>;
  togglePinnedTab: (keyId: string) => Promise<void>;
  saveDeliveryRules: (rules: DeliveryRules) => Promise<void>;
  allocateNextVoucherNumber: (type: VoucherTypeKey, date?: Date) => Promise<string>;
  seedInitialData: () => Promise<void>;
  factoryResetErp: () => Promise<void>;
  exportFullBackupJson: () => string;
  importFullBackupJson: (jsonText: string) => Promise<void>;

  // Core CRUD + Business Operations
  saveProduct: (product: ProductModel) => Promise<string>;
  adjustProductUnitStock: (params: {
    productId: string;
    packLabel: string;
    unitId: string;
    unitName: string;
    newQty: number;
    reason?: string;
  }) => Promise<void>;
  softDeleteProduct: (id: string) => Promise<void>;
  restoreProduct: (id: string) => Promise<void>;
  permanentlyDeleteProduct: (id: string) => Promise<void>;

  saveCustomer: (customer: CustomerModel) => Promise<string>;
  upsertCustomerContact: (params: {
    name?: string;
    phone: string;
    address?: string;
    pincode?: string;
    state?: string;
    gstin?: string;
    notes?: string;
  }) => Promise<{ id: string; created: boolean; customer: CustomerModel }>;
  upsertCustomerFromOrder: (params: {
    name: string;
    phone: string;
    address: string;
    pincode: string;
    state?: string;
    gstin?: string;
    orderAmount?: number;
  }) => Promise<string>;
  softDeleteCustomer: (id: string) => Promise<void>;
  restoreCustomer: (id: string) => Promise<void>;
  permanentlyDeleteCustomer: (id: string) => Promise<void>;

  saveOrder: (order: OrderModel, allocateInvoice?: boolean) => Promise<string>;
  updateOrderStatus: (params: {
    orderId: string;
    status: string;
    paymentStatus?: string;
    paidAmount?: number;
    trackingId?: string;
    paymentMode?: string;
    upiRefId?: string;
    upiTransactionUtr?: string;
    upiVerifyStatus?: string;
  }) => Promise<void>;
  markOrderRto: (orderId: string, lossCharge: number) => Promise<void>;
  approveOutletOrder: (orderId: string, approve: boolean) => Promise<void>;
  softDeleteOrder: (id: string) => Promise<void>;
  restoreOrder: (id: string) => Promise<void>;
  permanentlyDeleteOrder: (id: string) => Promise<void>;

  saveTemplate: (tpl: TemplateModel) => Promise<void>;
  deleteTemplate: (id: string) => Promise<void>;
  logMessage: (entry: Omit<MessageLogEntry, 'id' | 'sentAt'>) => Promise<void>;

  // Sale Documents & Quotations & Notes & Vouchers
  saveQuotation: (q: QuotationModel) => Promise<string>;
  convertQuotationToOrder: (q: QuotationModel) => Promise<string>;
  softDeleteQuotation: (id: string) => Promise<void>;

  saveSaleDocument: (docItem: SaleDocumentModel) => Promise<string>;
  convertSaleDocumentToOrder: (docItem: SaleDocumentModel) => Promise<string>;
  softDeleteSaleDocument: (id: string) => Promise<void>;

  saveCreditDebitNote: (note: CreditDebitNoteModel) => Promise<string>;
  softDeleteCreditDebitNote: (id: string) => Promise<void>;

  savePaymentVoucher: (pv: PaymentVoucherModel) => Promise<string>;
  softDeletePaymentVoucher: (id: string) => Promise<void>;

  // Purchase & Inventory & Manufacturing
  saveSupplier: (s: SupplierModel) => Promise<string>;
  softDeleteSupplier: (id: string) => Promise<void>;
  savePurchase: (p: PurchaseModel) => Promise<string>;
  recordPurchasePayment: (purchaseId: string, payment: PurchaseModel['payments'][0]) => Promise<void>;
  softDeletePurchase: (id: string) => Promise<void>;
  savePurchaseOrder: (po: PurchaseOrderModel) => Promise<string>;
  convertPurchaseOrderToBill: (po: PurchaseOrderModel) => Promise<string>;
  softDeletePurchaseOrder: (id: string) => Promise<void>;

  saveRawMaterial: (rm: RawMaterialModel) => Promise<string>;
  adjustRawMaterialStock: (id: string, delta: number, notes: string) => Promise<void>;
  softDeleteRawMaterial: (id: string) => Promise<void>;

  saveProductBom: (bom: ProductBomModel) => Promise<string>;
  softDeleteProductBom: (id: string) => Promise<void>;
  saveProductionBatch: (batch: ProductionBatchModel) => Promise<string>;
  softDeleteProductionBatch: (id: string) => Promise<void>;

  // Branch Transfers & Production Requests
  saveStockTransfer: (t: StockTransferModel, dispatchNow?: boolean) => Promise<string>;
  dispatchStockTransfer: (id: string) => Promise<void>;
  receiveStockTransfer: (id: string) => Promise<void>;
  cancelStockTransfer: (id: string) => Promise<void>;
  saveProductionRequest: (req: ProductionRequestModel) => Promise<string>;
  updateProductionRequestStatus: (id: string, status: ProductionRequestModel['status']) => Promise<void>;

  // Routes & Collections
  saveDeliveryRoute: (r: DeliveryRouteModel) => Promise<string>;
  softDeleteDeliveryRoute: (id: string) => Promise<void>;
  saveRouteCollection: (col: RouteCollectionModel, settleNow?: boolean) => Promise<string>;
  settleRouteCollection: (id: string) => Promise<void>;

  // Accounting & Payroll
  saveCashAccount: (acc: CashAccount) => Promise<string>;
  softDeleteCashAccount: (id: string) => Promise<void>;
  saveLedgerEntry: (e: LedgerEntry) => Promise<string>;
  softDeleteLedgerEntry: (id: string) => Promise<void>;
  saveRecurringExpense: (re: RecurringExpense) => Promise<string>;
  postRecurringExpense: (re: RecurringExpense) => Promise<void>;
  softDeleteRecurringExpense: (id: string) => Promise<void>;

  saveStaff: (st: StaffModel) => Promise<string>;
  softDeleteStaff: (id: string) => Promise<void>;
  saveStaffAdvance: (adv: StaffAdvanceModel) => Promise<string>;
  softDeleteStaffAdvance: (id: string) => Promise<void>;
  savePayrollRun: (run: PayrollRunModel) => Promise<string>;
  markPayrollPaid: (runId: string, accountId: string, paymentMode: string) => Promise<void>;
  softDeletePayrollRun: (id: string) => Promise<void>;

  // Governance & Units
  saveBusinessUnit: (unit: BusinessUnitModel) => Promise<string>;
  softDeleteBusinessUnit: (id: string) => Promise<void>;
  saveStaffRoleAccess: (access: StaffRoleAccess) => Promise<string>;
  createStaffAuthLogin: (params: {
    email: string;
    password: string;
    displayName: string;
    role: StaffRoleAccess['role'];
    unitId: string;
    unitName: string;
  }) => Promise<void>;
  deleteStaffRoleAccess: (id: string) => Promise<void>;
  logAudit: (action: string, entityType: string, entityId: string, summary: string) => Promise<void>;
}

const DataStoreContext = createContext<DataStoreContextValue | null>(null);

const uid = (prefix = 'id') =>
  `${prefix}_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`;

const loadLocalOrSeedWorkspace = (): WorkspaceSnapshot => {
  if (typeof window !== 'undefined') {
    try {
      const saved = window.localStorage.getItem(LOCAL_STORAGE_KEY);
      if (saved) return hydrateWorkspaceFromJson(JSON.parse(saved));
    } catch {
      // Ignore parse failure
    }
  }
  return createSeedWorkspace();
};

export const DataStoreProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<User | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [isDemoMode, setIsDemoMode] = useState<boolean>(() => {
    return typeof window !== 'undefined' && window.localStorage.getItem('orderdesk_demo_active') === '1';
  });
  const [syncError, setSyncError] = useState<string | null>(null);

  const [state, setState] = useState<WorkspaceSnapshot>(() => loadLocalOrSeedWorkspace());

  const stateRef = useRef(state);
  stateRef.current = state;

  const inFlightPromisesRef = useRef<Map<string, Promise<unknown>>>(new Map());
  const runSingleFlight = useCallback(<T,>(key: string, fn: () => Promise<T>): Promise<T> => {
    const existing = inFlightPromisesRef.current.get(key) as Promise<T> | undefined;
    if (existing) return existing;
    const p = fn().finally(() => {
      inFlightPromisesRef.current.delete(key);
    });
    inFlightPromisesRef.current.set(key, p);
    return p;
  }, []);

  const [toast, setToast] = useState<{ message: string; isError: boolean } | null>(null);
  const toastTimer = useRef<number | null>(null);
  const showToast = useCallback((message: string, isError = false) => {
    setToast({ message, isError });
    if (toastTimer.current) window.clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToast(null), 3600);
  }, []);

  // Sync CSS primary color variable cleanly
  useEffect(() => {
    const hex = colorIntToHexCss(state.profile.primaryColorHex || 0xff0f766e);
    document.documentElement.style.setProperty('--od-primary', hex);
  }, [state.profile.primaryColorHex]);

  // Persist demo workspace locally
  useEffect(() => {
    if (!user && isDemoMode && typeof window !== 'undefined') {
      try {
        window.localStorage.setItem(LOCAL_STORAGE_KEY, JSON.stringify(serializeForJson(state)));
      } catch {
        // Ignore quota errors
      }
    }
  }, [state, user, isDemoMode]);

  // Firebase Auth listener
  useEffect(() => {
    const unsub = onAuthStateChanged(auth, (fbUser) => {
      setUser(fbUser);
      setAuthReady(true);
      if (fbUser) {
        setIsDemoMode(false);
        window.localStorage.removeItem('orderdesk_demo_active');
      }
    });
    return () => unsub();
  }, []);

  // Live Firestore subscriptions when signed in
  useEffect(() => {
    if (!user) {
      setSyncError(null);
      return;
    }
    const unsubs: Array<() => void> = [];
    setSyncError(null);

    void testFirestoreServerConnection().then((res) => {
      if (!res.ok && !res.offline && res.error) {
        setSyncError(`Cloud sync warning: ${res.error}`);
      }
    });

    const handleSnapErr = (source: string, err: unknown) => {
      const msg = err instanceof Error ? err.message : String(err);
      console.error(`Firestore listener error (${source}):`, msg);
      setSyncError(`Cloud sync issue (${source}): ${msg}`);
    };

    unsubs.push(
      onSnapshot(
        doc(db, 'settings', 'business_profile'),
        (snap) => {
          setSyncError(null);
          if (snap.exists()) {
            setState((prev) => ({ ...prev, profile: normalizeProfileFromDoc(snap.data()) }));
          }
        },
        (err) => handleSnapErr('business_profile', err),
      ),
    );
    unsubs.push(
      onSnapshot(
        doc(db, 'settings', 'delivery_rules'),
        (snap) => {
          if (snap.exists()) {
            const d = snap.data();
            setState((prev) => ({
              ...prev,
              deliveryRules: {
                mode: (d.mode as DeliveryMode) || 'per_pack',
                flatCharge: Number(d.flatCharge) || 50,
                freeThresholdAmount: Number(d.freeThresholdAmount) || 1000,
                belowThresholdCharge: Number(d.belowThresholdCharge) || 50,
              },
            }));
          }
        },
        (err) => handleSnapErr('delivery_rules', err),
      ),
    );

    const watchColl = <K extends keyof WorkspaceSnapshot>(
      collName: string,
      key: K,
      mapper: (id: string, data: Record<string, unknown>) => unknown,
      orderField?: string,
      orderDir: 'asc' | 'desc' = 'desc',
    ) => {
      const ref = orderField
        ? query(collection(db, collName), orderBy(orderField, orderDir))
        : collection(db, collName);
      unsubs.push(
        onSnapshot(
          ref,
          (snap) => {
            const items = snap.docs.map((d) => mapper(d.id, d.data()));
            setState((prev) => ({ ...prev, [key]: items }));
          },
          (err) => {
            // Fallback unordered if index is missing
            if (orderField) {
              unsubs.push(
                onSnapshot(
                  collection(db, collName),
                  (snap) => {
                    const items = snap.docs.map((d) => mapper(d.id, d.data()));
                    setState((prev) => ({ ...prev, [key]: items }));
                  },
                  (fallbackErr) => handleSnapErr(collName, fallbackErr),
                ),
              );
            } else {
              handleSnapErr(collName, err);
            }
          },
        ),
      );
    };

    watchColl('products', 'products', (id, d) => normalizeProductFromDoc(id, d));
    watchColl('customers', 'customers', (id, d) => ({
      ...(d as unknown as CustomerModel),
      id,
      creditLimit: Number(d.creditLimit) || 0,
      paymentTermDays: Number(d.paymentTermDays) || 0,
      totalOrders: Number(d.totalOrders) || 0,
      totalSpent: Number(d.totalSpent) || 0,
      lastOrderAt: parseOptDate(d.lastOrderAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('orders', 'orders', normalizeOrderFromDoc, 'createdAt', 'desc');
    watchColl('quotations', 'quotations', (id, d) => ({
      ...(d as unknown as QuotationModel),
      id,
      validUntil: parseDate(d.validUntil),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('credit_debit_notes', 'creditDebitNotes', (id, d) => ({
      ...(d as unknown as CreditDebitNoteModel),
      id,
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('templates', 'templates', (id, d) => ({ ...(d as unknown as TemplateModel), id }), 'order', 'asc');
    watchColl('suppliers', 'suppliers', (id, d) => ({
      ...(d as unknown as SupplierModel),
      id,
      openingPayable: Number(d.openingPayable) || 0,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('purchases', 'purchases', (id, d) => ({
      ...(d as unknown as PurchaseModel),
      id,
      billDate: parseDate(d.billDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
      payments: Array.isArray(d.payments)
        ? d.payments.map((p: Record<string, unknown>) => ({ ...(p as unknown as PurchaseModel['payments'][0]), date: parseDate(p.date) }))
        : [],
    }));
    watchColl('raw_materials', 'rawMaterials', (id, d) => ({
      ...(d as unknown as RawMaterialModel),
      id,
      currentStock: Number(d.currentStock) || 0,
      weightedAvgCost: Number(d.weightedAvgCost) || 0,
      reorderLevel: Number(d.reorderLevel) || 0,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('product_boms', 'boms', (id, d) => ({
      ...(d as unknown as ProductBomModel),
      id,
      deletedAt: parseOptDate(d.deletedAt),
      updatedAt: parseDate(d.updatedAt),
    }));
    watchColl('production_batches', 'productionBatches', (id, d) => ({
      ...(d as unknown as ProductionBatchModel),
      id,
      mfgDate: parseDate(d.mfgDate),
      expiryDate: parseOptDate(d.expiryDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('stock_movements', 'stockMovements', (id, d) => ({
      ...(d as unknown as StockMovementModel),
      id,
      date: parseDate(d.date),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('cash_accounts', 'cashAccounts', (id, d) => ({
      ...(d as unknown as CashAccount),
      id,
      openingBalance: Number(d.openingBalance) || 0,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('ledger_entries', 'ledgerEntries', (id, d) => ({
      ...(d as unknown as LedgerEntry),
      id,
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('recurring_expenses', 'recurringExpenses', (id, d) => ({
      ...(d as unknown as RecurringExpense),
      id,
      lastPostedAt: parseOptDate(d.lastPostedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('staff', 'staff', (id, d) => ({
      ...(d as unknown as StaffModel),
      id,
      joinedAt: parseDate(d.joinedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('staff_advances', 'staffAdvances', (id, d) => ({
      ...(d as unknown as StaffAdvanceModel),
      id,
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('payroll_runs', 'payrollRuns', (id, d) => ({
      ...(d as unknown as PayrollRunModel),
      id,
      paidAt: parseOptDate(d.paidAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('staff_roles', 'staffRoles', (id, d) => ({
      ...(d as unknown as StaffRoleAccess),
      id,
      updatedAt: parseDate(d.updatedAt),
    }));
    watchColl('audit_logs', 'auditLogs', (id, d) => ({
      ...(d as unknown as AuditLogEntry),
      id,
      timestamp: parseDate(d.timestamp),
    }));
    watchColl('business_units', 'businessUnits', (id, d) => ({
      ...(d as unknown as BusinessUnitModel),
      id,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('sale_documents', 'saleDocuments', (id, d) => ({
      ...(d as unknown as SaleDocumentModel),
      id,
      docDate: parseDate(d.docDate),
      dueDate: parseOptDate(d.dueDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('purchase_orders', 'purchaseOrders', (id, d) => ({
      ...(d as unknown as PurchaseOrderModel),
      id,
      poDate: parseDate(d.poDate),
      expectedDate: parseOptDate(d.expectedDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('payment_vouchers', 'paymentVouchers', (id, d) => ({
      ...(d as unknown as PaymentVoucherModel),
      id,
      date: parseDate(d.date),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('stock_transfers', 'stockTransfers', (id, d) => ({
      ...(d as unknown as StockTransferModel),
      id,
      transferDate: parseDate(d.transferDate),
      dispatchedAt: parseOptDate(d.dispatchedAt),
      receivedAt: parseOptDate(d.receivedAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('production_requests', 'productionRequests', (id, d) => ({
      ...(d as unknown as ProductionRequestModel),
      id,
      requestDate: parseDate(d.requestDate),
      neededByDate: parseOptDate(d.neededByDate),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('delivery_routes', 'deliveryRoutes', (id, d) => ({
      ...(d as unknown as DeliveryRouteModel),
      id,
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('route_collections', 'routeCollections', (id, d) => ({
      ...(d as unknown as RouteCollectionModel),
      id,
      date: parseDate(d.date),
      settledAt: parseOptDate(d.settledAt),
      deletedAt: parseOptDate(d.deletedAt),
      createdAt: parseDate(d.createdAt),
    }));
    watchColl('message_logs', 'messageLogs', (id, d) => ({
      ...(d as unknown as MessageLogEntry),
      id,
      sentAt: parseDate(d.sentAt),
    }));

    return () => unsubs.forEach((u) => u());
  }, [user]);

  const isCloud = Boolean(user);
  const activeEmail = user?.email?.toLowerCase().trim() || (isDemoMode ? 'owner@orderdesk.local' : '');

  const myRoleDoc = useMemo(() => {
    if (!activeEmail) return null;
    return state.staffRoles.find((r) => r.email.trim().toLowerCase() === activeEmail) ?? null;
  }, [activeEmail, state.staffRoles]);

  const effectiveRole = useMemo(() => {
    if (isDemoMode) return 'owner';
    if (!myRoleDoc) {
      // First-time owner / unconfigured staffRoles grants owner access matching Flutter behavior
      return state.staffRoles.length === 0 ? 'owner' : 'unassigned';
    }
    if (!myRoleDoc.active) return 'disabled';
    return myRoleDoc.role;
  }, [isDemoMode, myRoleDoc, state.staffRoles.length]);

  const assignedUnit = useMemo(() => {
    if (!myRoleDoc?.unitId) return null;
    return state.businessUnits.find((u) => u.id === myRoleDoc.unitId && !u.isDeleted) ?? null;
  }, [myRoleDoc, state.businessUnits]);

  const logAudit = useCallback(
    async (action: string, entityType: string, entityId: string, summary: string) => {
      const entry: AuditLogEntry = {
        id: uid('aud'),
        action,
        entityType,
        entityId,
        summary,
        userEmail: activeEmail || 'system',
        timestamp: new Date(),
      };
      if (isCloud) {
        await setDoc(doc(db, 'audit_logs', entry.id), serializeDatesForFirestore(entry)).catch(() => undefined);
      } else {
        setState((prev) => ({ ...prev, auditLogs: [entry, ...prev.auditLogs].slice(0, 300) }));
      }
    },
    [activeEmail, isCloud],
  );

  // Generic local + cloud collection upserter
  const upsertRecord = useCallback(
    async <K extends keyof WorkspaceSnapshot, T extends { id: string }>(
      collName: string,
      stateKey: K,
      item: T,
    ): Promise<string> => {
      const id = item.id || uid(collName.slice(0, 3));
      const payload = { ...item, id };
      try {
        if (isCloud) {
          await setDoc(doc(db, collName, id), serializeDatesForFirestore(payload));
        } else {
          setState((prev) => {
            const list = prev[stateKey] as Array<{ id: string }>;
            const idx = list.findIndex((x) => x.id === id);
            const next = idx >= 0 ? list.map((x, i) => (i === idx ? payload : x)) : [payload, ...list];
            return { ...prev, [stateKey]: next };
          });
        }
        return id;
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        showToast(`Cloud save failed (${collName}): ${msg}`, true);
        throw err;
      }
    },
    [isCloud, showToast],
  );

  const softDeleteRecord = useCallback(
    async <K extends keyof WorkspaceSnapshot>(collName: string, stateKey: K, id: string) => {
      const now = new Date();
      try {
        if (isCloud) {
          await updateDoc(doc(db, collName, id), { isDeleted: true, deletedAt: Timestamp.fromDate(now) });
        } else {
          setState((prev) => ({
            ...prev,
            [stateKey]: (prev[stateKey] as Array<{ id: string }>).map((x) =>
              x.id === id ? { ...x, isDeleted: true, deletedAt: now } : x,
            ),
          }));
        }
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        showToast(`Delete failed (${collName}): ${msg}`, true);
        throw err;
      }
    },
    [isCloud, showToast],
  );

  const signInFirebase = useCallback(async (email: string, password: string) => {
    await signInWithEmailAndPassword(auth, email.trim(), password);
  }, []);

  const enterDemoWorkspace = useCallback(() => {
    if (typeof window !== 'undefined') {
      window.localStorage.setItem('orderdesk_demo_active', '1');
    }
    setState(loadLocalOrSeedWorkspace());
    setIsDemoMode(true);
  }, []);

  const signOut = useCallback(async () => {
    if (typeof window !== 'undefined') {
      window.localStorage.removeItem('orderdesk_demo_active');
    }
    setIsDemoMode(false);
    setSyncError(null);
    if (auth.currentUser) await fbSignOut(auth);
    setState(loadLocalOrSeedWorkspace());
  }, []);

  const saveBusinessProfile = useCallback(
    async (profile: BusinessProfile) => {
      if (isCloud) {
        await setDoc(doc(db, 'settings', 'business_profile'), serializeDatesForFirestore(profile));
      } else {
        setState((prev) => ({ ...prev, profile }));
      }
    },
    [isCloud],
  );

  const updateAppLanguage = useCallback(
    async (lang: 'en' | 'ml') => {
      const next = { ...stateRef.current.profile, appLanguage: lang };
      await saveBusinessProfile(next);
    },
    [saveBusinessProfile],
  );

  const updatePrimaryColor = useCallback(
    async (colorHex: number) => {
      const next = { ...stateRef.current.profile, primaryColorHex: colorHex };
      await saveBusinessProfile(next);
    },
    [saveBusinessProfile],
  );

  const togglePinnedTab = useCallback(
    async (keyId: string) => {
      const cur = stateRef.current.profile.pinnedTabs;
      const nextTabs = cur.includes(keyId) ? cur.filter((x) => x !== keyId) : [...cur, keyId];
      await saveBusinessProfile({ ...stateRef.current.profile, pinnedTabs: nextTabs });
    },
    [saveBusinessProfile],
  );

  const saveDeliveryRules = useCallback(
    async (rules: DeliveryRules) => {
      if (isCloud) {
        await setDoc(doc(db, 'settings', 'delivery_rules'), rules);
      } else {
        setState((prev) => ({ ...prev, deliveryRules: rules }));
      }
    },
    [isCloud],
  );

  const allocateNextVoucherNumber = useCallback(
    async (type: VoucherTypeKey, date: Date = new Date()): Promise<string> => {
      if (isCloud) {
        return runTransaction(db, async (tx) => {
          const ref = doc(db, 'settings', 'business_profile');
          const snap = await tx.get(ref);
          const profile = normalizeProfileFromDoc(snap.exists() ? snap.data() : undefined);
          const cfg = profile.documentSeries[type] ?? VOUCHER_SERIES_DEFAULTS[type];
          const formatted = formatDocumentSeriesNumber(cfg, date);
          const nextSeries = {
            ...profile.documentSeries,
            [type]: { ...cfg, nextNumber: cfg.nextNumber + 1 },
          };
          tx.set(
            ref,
            serializeDatesForFirestore({
              ...profile,
              documentSeries: nextSeries,
              nextInvoiceNumber:
                type === 'sale_invoice' ? cfg.nextNumber + 1 : profile.nextInvoiceNumber,
            }),
          );
          return formatted;
        });
      }
      const profile = stateRef.current.profile;
      const cfg = profile.documentSeries[type] ?? VOUCHER_SERIES_DEFAULTS[type];
      const formatted = formatDocumentSeriesNumber(cfg, date);
      const nextProfile: BusinessProfile = {
        ...profile,
        nextInvoiceNumber: type === 'sale_invoice' ? cfg.nextNumber + 1 : profile.nextInvoiceNumber,
        documentSeries: {
          ...profile.documentSeries,
          [type]: { ...cfg, nextNumber: cfg.nextNumber + 1 },
        },
      };
      setState((prev) => ({ ...prev, profile: nextProfile }));
      return formatted;
    },
    [isCloud],
  );

  // Delta-based Finished Goods Stock Sync (matching Dart syncOrderFinishedStock)
  const applyFinishedStockDeltas = useCallback(
    async (params: {
      unitId: string;
      unitName: string;
      deltas: Map<string, { productId: string; productName: string; packLabel: string; delta: number }>;
      sourceType: string;
      sourceId: string;
      notes: string;
    }) => {
      if (params.deltas.size === 0) return;
      const products = [...stateRef.current.products];
      const movements: StockMovementModel[] = [];

      for (const item of params.deltas.values()) {
        if (item.delta === 0) continue;
        const pIdx = products.findIndex((p) => p.id === item.productId);
        if (pIdx < 0) continue;
        const prod = products[pIdx];
        const nextPacks = prod.packs.map((pk) => {
          if (pk.label.trim().toLowerCase() !== item.packLabel.trim().toLowerCase()) return pk;
          const prevUnit = packStockForUnit(pk, params.unitId);
          const nextUnit = Math.max(0, r2(prevUnit + item.delta));
          const nextBranch = { ...pk.branchStocks, [params.unitId || 'unit_main']: nextUnit };
          const totalFinished =
            Object.keys(nextBranch).length > 0
              ? Object.values(nextBranch).reduce((s, v) => s + v, 0)
              : Math.max(0, r2(pk.finishedStock + item.delta));
          return { ...pk, finishedStock: totalFinished, branchStocks: nextBranch };
        });
        products[pIdx] = { ...prod, packs: nextPacks };

        const matchedPack = prod.packs.find(
          (pk) => pk.label.trim().toLowerCase() === item.packLabel.trim().toLowerCase(),
        );
        const unitCost = matchedPack?.unitCogs ?? 0;
        const qtyAbs = Math.abs(item.delta);
        movements.push({
          id: uid('mv'),
          itemType: 'finished',
          itemId: item.productId,
          itemName: item.productName,
          packLabel: item.packLabel,
          unit: 'pack',
          unitId: params.unitId || 'unit_main',
          unitName: params.unitName || 'Main Production & Head Office',
          direction: item.delta < 0 ? 'OUT' : 'IN',
          qty: qtyAbs,
          unitCost,
          totalValue: r2(qtyAbs * unitCost),
          sourceType: params.sourceType,
          sourceId: params.sourceId,
          notes: params.notes,
          date: new Date(),
          createdAt: new Date(),
        });
      }

      if (isCloud) {
        const batch = writeBatch(db);
        for (const p of products) {
          batch.set(doc(db, 'products', p.id), serializeDatesForFirestore(p));
        }
        for (const m of movements) {
          batch.set(doc(db, 'stock_movements', m.id), serializeDatesForFirestore(m));
        }
        await batch.commit();
      } else {
        setState((prev) => ({
          ...prev,
          products,
          stockMovements: [...movements, ...prev.stockMovements],
        }));
      }
    },
    [isCloud],
  );

  const upsertCustomerContact = useCallback(
    async (params: {
      name?: string;
      phone: string;
      address?: string;
      pincode?: string;
      state?: string;
      gstin?: string;
      notes?: string;
    }): Promise<{ id: string; created: boolean; customer: CustomerModel }> => {
      const cleanPhone = params.phone.trim();
      const cleanName = (params.name || '').trim();
      const normKey = normalizePhoneDigits(cleanPhone) || cleanName.toLowerCase();
      return runSingleFlight(`cust_contact_${normKey}`, async () => {
        const existing = stateRef.current.customers.find((c) => {
          if (c.isDeleted) return false;
          if (cleanPhone && phonesMatch(c.phone, cleanPhone)) return true;
          if (!cleanPhone && cleanName && c.name.trim().toLowerCase() === cleanName.toLowerCase()) return true;
          return false;
        });
        const now = new Date();
        if (existing) {
          const existingIsPhonePlaceholder =
            !existing.name.trim() ||
            phonesMatch(existing.name, existing.phone) ||
            existing.name.trim() === existing.phone.trim();
          const nextName =
            cleanName && (!existingIsPhonePlaceholder ? existing.name : true)
              ? existingIsPhonePlaceholder
                ? cleanName
                : existing.name
              : existing.name || cleanPhone;
          const updated: CustomerModel = {
            ...existing,
            name: nextName,
            phone: cleanPhone || existing.phone,
            address: params.address?.trim() || existing.address,
            pincode: params.pincode?.trim() || existing.pincode,
            state: params.state?.trim() || existing.state,
            gstin: params.gstin?.trim() || existing.gstin,
            notes: params.notes?.trim() || existing.notes,
          };
          const id = await upsertRecord('customers', 'customers', updated);
          return { id, created: false, customer: { ...updated, id } };
        }
        const created: CustomerModel = {
          id: uid('cust'),
          name: cleanName || cleanPhone,
          phone: cleanPhone,
          address: params.address?.trim() || '',
          pincode: params.pincode?.trim() || '',
          state: params.state?.trim() || '',
          gstin: params.gstin?.trim() || '',
          creditLimit: 0,
          paymentTermDays: 0,
          notes: params.notes?.trim() || '',
          isDeleted: false,
          deletedAt: null,
          totalOrders: 0,
          totalSpent: 0,
          lastOrderAt: null,
          createdAt: now,
        };
        const id = await upsertRecord('customers', 'customers', created);
        return { id, created: true, customer: { ...created, id } };
      });
    },
    [runSingleFlight, upsertRecord],
  );

  const upsertCustomerFromOrder = useCallback(
    async (params: {
      name: string;
      phone: string;
      address: string;
      pincode: string;
      state?: string;
      gstin?: string;
      orderAmount?: number;
    }): Promise<string> => {
      const cleanName = params.name.trim();
      const cleanPhone = params.phone.trim();
      const existing = stateRef.current.customers.find((c) => {
        if (c.isDeleted) return false;
        if (cleanPhone && phonesMatch(c.phone, cleanPhone)) return true;
        return cleanName.length > 0 && c.name.trim().toLowerCase() === cleanName.toLowerCase();
      });
      const now = new Date();
      if (existing) {
        const existingIsPhonePlaceholder =
          !existing.name.trim() ||
          phonesMatch(existing.name, existing.phone) ||
          existing.name.trim() === existing.phone.trim();
        const resolvedName =
          cleanName || (existingIsPhonePlaceholder ? existing.name || cleanPhone : existing.name);
        const updated: CustomerModel = {
          ...existing,
          name: resolvedName,
          phone: cleanPhone || existing.phone,
          address: params.address.trim() || existing.address,
          pincode: params.pincode.trim() || existing.pincode,
          state: params.state?.trim() || existing.state,
          gstin: params.gstin?.trim() || existing.gstin,
          totalOrders: existing.totalOrders + 1,
          totalSpent: r2(existing.totalSpent + (params.orderAmount ?? 0)),
          lastOrderAt: now,
        };
        return upsertRecord('customers', 'customers', updated);
      }
      const created: CustomerModel = {
        id: uid('cust'),
        name: cleanName || cleanPhone,
        phone: cleanPhone,
        address: params.address.trim(),
        pincode: params.pincode.trim(),
        state: params.state?.trim() || '',
        gstin: params.gstin?.trim() || '',
        creditLimit: 0,
        paymentTermDays: 0,
        notes: '',
        isDeleted: false,
        deletedAt: null,
        totalOrders: 1,
        totalSpent: params.orderAmount ?? 0,
        lastOrderAt: now,
        createdAt: now,
      };
      return upsertRecord('customers', 'customers', created);
    },
    [upsertRecord],
  );

  const saveOrder = useCallback(
    async (orderInput: OrderModel, allocateInvoice = true): Promise<string> => {
      const lockKey = orderInput.id ? `order_edit_${orderInput.id}` : `order_new_${orderInput.orderNumber || 'create'}`;
      return runSingleFlight(lockKey, async () => {
      const id = orderInput.id || uid('ord');
      const existing = stateRef.current.orders.find((o) => o.id === id) ?? null;
      let invoiceNumber = orderInput.invoiceNumber.trim();
      if (!invoiceNumber && allocateInvoice && !orderInput.isPromotional) {
        invoiceNumber = await allocateNextVoucherNumber(
          orderInput.orderNumber.startsWith('POS') ? 'mobile_pos' : 'sale_invoice',
          orderInput.createdAt,
        );
      }
      const dueDate =
        orderInput.dueDate ?? getEffectiveDueDate(stateRef.current.profile, orderInput.createdAt);

      const shouldDeduct =
        stateRef.current.profile.autoDeductStockOnConfirm &&
        !orderInput.isDeleted &&
        !orderInput.isRto &&
        orderInput.approvalStatus === 'approved' &&
        isStockTriggerStatus(orderInput.status);

      const prevDeducted = existing?.stockDeducted ? existing.stockDeductedItems : [];
      const prevUnitId = existing?.stockDeductedUnitId || existing?.unitId || 'unit_main';
      const targetUnitId = orderInput.unitId || 'unit_main';

      const deltas = new Map<
        string,
        { productId: string; productName: string; packLabel: string; delta: number }
      >();

      // If unit changed and previously deducted, refund previous unit first
      if (existing?.stockDeducted && prevUnitId !== targetUnitId) {
        const refundMap = new Map<
          string,
          { productId: string; productName: string; packLabel: string; delta: number }
        >();
        for (const it of prevDeducted) {
          const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
          const prev = refundMap.get(k);
          refundMap.set(k, {
            productId: it.productId,
            productName: it.productName,
            packLabel: it.packLabel,
            delta: (prev?.delta ?? 0) + it.quantity,
          });
        }
        await applyFinishedStockDeltas({
          unitId: prevUnitId,
          unitName: existing.unitName,
          deltas: refundMap,
          sourceType: 'order_adjust',
          sourceId: id,
          notes: `Unit swap refund for ${invoiceNumber || orderInput.orderNumber}`,
        });
        for (const it of shouldDeduct ? orderInput.items : []) {
          if (!it.productId) continue;
          const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
          const prev = deltas.get(k);
          deltas.set(k, {
            productId: it.productId,
            productName: it.productName,
            packLabel: it.packLabel,
            delta: (prev?.delta ?? 0) - it.quantity,
          });
        }
      } else {
        const prevMap = new Map<string, number>();
        for (const it of prevDeducted) {
          const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
          prevMap.set(k, (prevMap.get(k) ?? 0) + it.quantity);
        }
        const nextMap = new Map<string, { item: OrderItem; qty: number }>();
        if (shouldDeduct) {
          for (const it of orderInput.items) {
            if (!it.productId) continue;
            const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
            const cur = nextMap.get(k);
            nextMap.set(k, { item: it, qty: (cur?.qty ?? 0) + it.quantity });
          }
        }
        const allKeys = new Set([...prevMap.keys(), ...nextMap.keys()]);
        for (const k of allKeys) {
          const diff = (prevMap.get(k) ?? 0) - (nextMap.get(k)?.qty ?? 0);
          if (diff !== 0) {
            const refItem =
              nextMap.get(k)?.item ??
              prevDeducted.find((x) => `${x.productId}__${x.packLabel.toLowerCase()}` === k)!;
            deltas.set(k, {
              productId: refItem.productId,
              productName: refItem.productName,
              packLabel: refItem.packLabel,
              delta: diff,
            });
          }
        }
      }

      if (deltas.size > 0) {
        await applyFinishedStockDeltas({
          unitId: targetUnitId,
          unitName: orderInput.unitName,
          deltas,
          sourceType: orderInput.isPromotional ? 'promo_sample' : 'order_sale',
          sourceId: id,
          notes: `Order ${invoiceNumber || orderInput.orderNumber}`,
        });
      }

      const finalOrder: OrderModel = {
        ...orderInput,
        id,
        invoiceNumber,
        dueDate,
        packSummary: orderInput.packSummary || buildOrderPackSummary(orderInput.items),
        stockDeducted: shouldDeduct,
        stockDeductedUnitId: targetUnitId,
        stockDeductedItems: shouldDeduct ? [...orderInput.items] : [],
      };
      await upsertRecord('orders', 'orders', finalOrder);
      if (!existing && (orderInput.customerName.trim() || orderInput.phone.trim())) {
        await upsertCustomerFromOrder({
          name: orderInput.customerName,
          phone: orderInput.phone,
          address: orderInput.address,
          pincode: orderInput.pincode,
          state: orderInput.placeOfSupply,
          gstin: orderInput.customerGstin,
          orderAmount: orderInput.totalAmount,
        });
      }
      return id;
      });
    },
    [allocateNextVoucherNumber, applyFinishedStockDeltas, runSingleFlight, upsertCustomerFromOrder, upsertRecord],
  );

  const updateOrderStatus = useCallback(
    async (params: {
      orderId: string;
      status: string;
      paymentStatus?: string;
      paidAmount?: number;
      trackingId?: string;
      paymentMode?: string;
      upiRefId?: string;
      upiTransactionUtr?: string;
      upiVerifyStatus?: string;
    }) => {
      const existing = stateRef.current.orders.find((o) => o.id === params.orderId);
      if (!existing) return;
      const now = new Date();
      const payStatus = params.paymentStatus ?? existing.paymentStatus;
      const paidAmt =
        params.paidAmount !== undefined
          ? params.paidAmount
          : payStatus === 'Paid'
            ? existing.totalAmount
            : payStatus === 'Unpaid'
              ? 0
              : existing.paidAmount;
      const updated: OrderModel = {
        ...existing,
        status: params.status,
        paymentStatus: payStatus,
        paidAmount: paidAmt,
        trackingId: params.trackingId ?? existing.trackingId,
        paymentMode: params.paymentMode ?? existing.paymentMode,
        upiRefId: params.upiRefId ?? existing.upiRefId,
        upiTransactionUtr: params.upiTransactionUtr ?? existing.upiTransactionUtr,
        upiVerifyStatus: params.upiVerifyStatus ?? existing.upiVerifyStatus,
        upiVerifiedAt:
          params.upiVerifyStatus === 'verified' ? now : existing.upiVerifiedAt,
        paidAt: payStatus === 'Paid' ? existing.paidAt ?? now : existing.paidAt,
        dispatchedAt:
          params.status === 'Dispatched' ? existing.dispatchedAt ?? now : existing.dispatchedAt,
      };
      await saveOrder(updated, false);
    },
    [saveOrder],
  );

  const markOrderRto = useCallback(
    async (orderId: string, lossCharge: number) => {
      const existing = stateRef.current.orders.find((o) => o.id === orderId);
      if (!existing) return;
      await saveOrder(
        {
          ...existing,
          isRto: true,
          rtoLossCharge: lossCharge,
          rtoAt: new Date(),
        },
        false,
      );
    },
    [saveOrder],
  );

  const approveOutletOrder = useCallback(
    async (orderId: string, approve: boolean) => {
      const existing = stateRef.current.orders.find((o) => o.id === orderId);
      if (!existing) return;
      await saveOrder(
        {
          ...existing,
          approvalStatus: approve ? 'approved' : 'rejected',
          approvedByEmail: activeEmail,
          approvedAt: new Date(),
        },
        approve,
      );
      await logAudit(
        approve ? 'APPROVE_ORDER' : 'REJECT_ORDER',
        'order',
        orderId,
        `${approve ? 'Approved' : 'Rejected'} ${existing.unitName} order ${existing.orderNumber}`,
      );
    },
    [activeEmail, logAudit, saveOrder],
  );

  const softDeleteOrder = useCallback(
    async (id: string) => {
      const existing = stateRef.current.orders.find((o) => o.id === id);
      if (!existing) return;
      await saveOrder({ ...existing, isDeleted: true, deletedAt: new Date() }, false);
    },
    [saveOrder],
  );

  const restoreOrder = useCallback(
    async (id: string) => {
      const existing = stateRef.current.orders.find((o) => o.id === id);
      if (!existing) return;
      await saveOrder({ ...existing, isDeleted: false, deletedAt: null }, false);
    },
    [saveOrder],
  );

  const permanentlyDeleteOrder = useCallback(
    async (id: string) => {
      if (isCloud) await deleteDoc(doc(db, 'orders', id));
      else setState((prev) => ({ ...prev, orders: prev.orders.filter((o) => o.id !== id) }));
    },
    [isCloud],
  );

  const adjustProductUnitStock = useCallback(
    async (params: {
      productId: string;
      packLabel: string;
      unitId: string;
      unitName: string;
      newQty: number;
      reason?: string;
    }) => {
      const prod = stateRef.current.products.find((p) => p.id === params.productId);
      if (!prod) return;
      const pk = prod.packs.find(
        (x) => x.label.trim().toLowerCase() === params.packLabel.trim().toLowerCase(),
      );
      if (!pk) return;
      const cur = packStockForUnit(pk, params.unitId);
      const delta = r2(params.newQty - cur);
      if (delta === 0) return;
      const map = new Map([
        [
          `${prod.id}__${pk.label.toLowerCase()}`,
          { productId: prod.id, productName: prod.name, packLabel: pk.label, delta },
        ],
      ]);
      await applyFinishedStockDeltas({
        unitId: params.unitId,
        unitName: params.unitName,
        deltas: map,
        sourceType: 'manual_adjust',
        sourceId: prod.id,
        notes: params.reason || 'Manual unit stock adjustment',
      });
    },
    [applyFinishedStockDeltas],
  );

  // Sale Documents (Proforma, Sale Order, Delivery Challan)
  const saveSaleDocument = useCallback(
    async (docInput: SaleDocumentModel): Promise<string> => {
      const id = docInput.id || uid('sdoc');
      let docNumber = docInput.docNumber.trim();
      if (!docNumber) {
        docNumber = await allocateNextVoucherNumber(docInput.docType, docInput.docDate);
      }
      const existing = stateRef.current.saleDocuments.find((x) => x.id === id);
      const isChallan = docInput.docType === 'delivery_challan';
      const shouldDeduct =
        isChallan && !docInput.isDeleted && docInput.status !== 'Cancelled';

      if (isChallan) {
        const prevMap = new Map<string, number>();
        for (const it of existing?.stockDeducted ? existing.stockDeductedItems : []) {
          const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
          prevMap.set(k, (prevMap.get(k) ?? 0) + it.quantity);
        }
        const nextMap = new Map<string, { item: OrderItem; qty: number }>();
        if (shouldDeduct) {
          for (const it of docInput.items) {
            if (!it.productId) continue;
            const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
            const cur = nextMap.get(k);
            nextMap.set(k, { item: it, qty: (cur?.qty ?? 0) + it.quantity });
          }
        }
        const deltas = new Map<
          string,
          { productId: string; productName: string; packLabel: string; delta: number }
        >();
        for (const k of new Set([...prevMap.keys(), ...nextMap.keys()])) {
          const diff = (prevMap.get(k) ?? 0) - (nextMap.get(k)?.qty ?? 0);
          if (diff !== 0) {
            const refItem =
              nextMap.get(k)?.item ??
              existing!.stockDeductedItems.find(
                (x) => `${x.productId}__${x.packLabel.toLowerCase()}` === k,
              )!;
            deltas.set(k, {
              productId: refItem.productId,
              productName: refItem.productName,
              packLabel: refItem.packLabel,
              delta: diff,
            });
          }
        }
        if (deltas.size > 0) {
          await applyFinishedStockDeltas({
            unitId: 'unit_main',
            unitName: 'Main Production & Head Office',
            deltas,
            sourceType: 'delivery_challan',
            sourceId: id,
            notes: `Challan ${docNumber}`,
          });
        }
      }

      const finalDoc: SaleDocumentModel = {
        ...docInput,
        id,
        docNumber,
        stockDeducted: shouldDeduct,
        stockDeductedItems: shouldDeduct ? [...docInput.items] : [],
      };
      await upsertRecord('sale_documents', 'saleDocuments', finalDoc);
      return id;
    },
    [allocateNextVoucherNumber, applyFinishedStockDeltas, upsertRecord],
  );

  const convertSaleDocumentToOrder = useCallback(
    async (sdoc: SaleDocumentModel): Promise<string> => {
      const ordId = await saveOrder(
        {
          id: '',
          customerId: sdoc.customerId,
          customerName: sdoc.customerName,
          phone: sdoc.phone,
          address: sdoc.address,
          pincode: sdoc.pincode,
          placeOfSupply: sdoc.placeOfSupply,
          customerGstin: sdoc.customerGstin,
          isInterState: sdoc.isInterState,
          isPromotional: false,
          isRto: false,
          rtoLossCharge: 0,
          rtoAt: null,
          invoiceNumber: '',
          orderNumber: `ORD-${Date.now().toString(36).slice(-5).toUpperCase()}`,
          items: sdoc.items,
          packSummary: buildOrderPackSummary(sdoc.items),
          subtotal: sdoc.subtotal,
          discountPercent: sdoc.discountPercent,
          discountAmount: sdoc.discountAmount,
          taxableSubtotal: sdoc.taxableSubtotal,
          totalTax: sdoc.totalTax,
          exclusiveTaxAdded: sdoc.exclusiveTaxAdded,
          deliveryCharge: sdoc.deliveryCharge,
          totalAmount: sdoc.totalAmount,
          paidAmount: 0,
          paymentBreakdown: {},
          paymentStatus: 'Unpaid',
          paymentMode: 'UPI',
          upiRefId: '',
          upiTransactionUtr: '',
          upiVerifyStatus: 'none',
          upiVerifiedAt: null,
          codRemitted: false,
          codRemittedAt: null,
          voucherAllocatedAmount: 0,
          sourceDocType: sdoc.docType,
          sourceDocId: sdoc.id,
          sourceDocNumber: sdoc.docNumber,
          unitId: 'unit_main',
          unitName: 'Main Production & Head Office',
          channelType: 'direct',
          approvalStatus: 'approved',
          requestedByEmail: activeEmail,
          approvedByEmail: activeEmail,
          approvedAt: new Date(),
          dueDate: getEffectiveDueDate(stateRef.current.profile, new Date()),
          routeId: '',
          routeName: '',
          salesmanId: '',
          salesmanName: '',
          status: 'Payment Pending',
          trackingId: '',
          notes: `Converted from ${sdoc.docNumber}. ${sdoc.notes}`.trim(),
          stockDeducted: false,
          stockDeductedUnitId: 'unit_main',
          stockDeductedItems: [],
          isDeleted: false,
          deletedAt: null,
          createdAt: new Date(),
          paidAt: null,
          dispatchedAt: null,
        },
        true,
      );
      await saveSaleDocument({
        ...sdoc,
        status: 'Converted',
        linkedOrderId: ordId,
      });
      return ordId;
    },
    [activeEmail, saveOrder, saveSaleDocument],
  );

  // Quotations
  const saveQuotation = useCallback(
    async (q: QuotationModel): Promise<string> => {
      const id = q.id || uid('qt');
      const quoteNumber = q.quoteNumber.trim() || (await allocateNextVoucherNumber('quotation', q.createdAt));
      return upsertRecord('quotations', 'quotations', { ...q, id, quoteNumber });
    },
    [allocateNextVoucherNumber, upsertRecord],
  );

  const convertQuotationToOrder = useCallback(
    async (q: QuotationModel): Promise<string> => {
      const ordId = await saveOrder(
        {
          id: '',
          customerId: q.customerId,
          customerName: q.customerName,
          phone: q.phone,
          address: q.address,
          pincode: q.pincode,
          placeOfSupply: q.placeOfSupply,
          customerGstin: q.customerGstin,
          isInterState: q.isInterState,
          isPromotional: false,
          isRto: false,
          rtoLossCharge: 0,
          rtoAt: null,
          invoiceNumber: '',
          orderNumber: `ORD-${Date.now().toString(36).slice(-5).toUpperCase()}`,
          items: q.items,
          packSummary: buildOrderPackSummary(q.items),
          subtotal: q.subtotal,
          discountPercent: q.discountPercent,
          discountAmount: q.discountAmount,
          taxableSubtotal: q.taxableSubtotal,
          totalTax: q.totalTax,
          exclusiveTaxAdded: q.exclusiveTaxAdded,
          deliveryCharge: q.deliveryCharge,
          totalAmount: q.totalAmount,
          paidAmount: 0,
          paymentBreakdown: {},
          paymentStatus: 'Unpaid',
          paymentMode: 'UPI',
          upiRefId: '',
          upiTransactionUtr: '',
          upiVerifyStatus: 'none',
          upiVerifiedAt: null,
          codRemitted: false,
          codRemittedAt: null,
          voucherAllocatedAmount: 0,
          sourceDocType: 'quotation',
          sourceDocId: q.id,
          sourceDocNumber: q.quoteNumber,
          unitId: 'unit_main',
          unitName: 'Main Production & Head Office',
          channelType: 'direct',
          approvalStatus: 'approved',
          requestedByEmail: activeEmail,
          approvedByEmail: activeEmail,
          approvedAt: new Date(),
          dueDate: getEffectiveDueDate(stateRef.current.profile, new Date()),
          routeId: '',
          routeName: '',
          salesmanId: '',
          salesmanName: '',
          status: 'Payment Pending',
          trackingId: '',
          notes: `Converted from ${q.quoteNumber}. ${q.notes}`.trim(),
          stockDeducted: false,
          stockDeductedUnitId: 'unit_main',
          stockDeductedItems: [],
          isDeleted: false,
          deletedAt: null,
          createdAt: new Date(),
          paidAt: null,
          dispatchedAt: null,
        },
        true,
      );
      await saveQuotation({ ...q, status: 'Converted', convertedOrderId: ordId });
      return ordId;
    },
    [activeEmail, saveOrder, saveQuotation],
  );

  // Credit / Debit Notes with stock restock
  const saveCreditDebitNote = useCallback(
    async (noteInput: CreditDebitNoteModel): Promise<string> => {
      const id = noteInput.id || uid('cdn');
      const noteNumber =
        noteInput.noteNumber.trim() ||
        (await allocateNextVoucherNumber(
          noteInput.noteType === 'credit_note' ? 'credit_note' : 'debit_note',
          noteInput.date,
        ));
      let stockAdjusted = noteInput.stockAdjusted;
      if (noteInput.restockItems && !noteInput.stockAdjusted && !noteInput.isDeleted) {
        const deltas = new Map<
          string,
          { productId: string; productName: string; packLabel: string; delta: number }
        >();
        for (const it of noteInput.items) {
          if (it.itemType === 'finished' && it.itemId) {
            const sign = noteInput.noteType === 'credit_note' ? 1 : -1;
            const k = `${it.itemId}__${it.packLabel.toLowerCase()}`;
            const cur = deltas.get(k);
            deltas.set(k, {
              productId: it.itemId,
              productName: it.name,
              packLabel: it.packLabel,
              delta: (cur?.delta ?? 0) + it.qty * sign,
            });
          }
        }
        if (deltas.size > 0) {
          await applyFinishedStockDeltas({
            unitId: 'unit_main',
            unitName: 'Main Production & Head Office',
            deltas,
            sourceType: noteInput.noteType,
            sourceId: id,
            notes: `${noteInput.noteType === 'credit_note' ? 'Sale Return' : 'Purchase Return'} ${noteNumber}`,
          });
        }
        stockAdjusted = true;
      }
      await upsertRecord('credit_debit_notes', 'creditDebitNotes', {
        ...noteInput,
        id,
        noteNumber,
        stockAdjusted,
      });
      return id;
    },
    [allocateNextVoucherNumber, applyFinishedStockDeltas, upsertRecord],
  );

  // Payment Vouchers with bill allocations
  const savePaymentVoucher = useCallback(
    async (pvInput: PaymentVoucherModel): Promise<string> => {
      const id = pvInput.id || uid('pv');
      const voucherNumber =
        pvInput.voucherNumber.trim() ||
        (await allocateNextVoucherNumber(
          pvInput.voucherType === 'payment_in' ? 'payment_in' : 'payment_out',
          pvInput.date,
        ));
      const pv: PaymentVoucherModel = { ...pvInput, id, voucherNumber };
      await upsertRecord('payment_vouchers', 'paymentVouchers', pv);

      // Apply allocations to Orders or Purchases
      for (const alloc of pv.allocations) {
        if (alloc.allocatedAmount <= 0) continue;
        if (pv.voucherType === 'payment_in') {
          const ord = stateRef.current.orders.find((o) => o.id === alloc.targetId);
          if (ord) {
            const nextPaid = r2(Math.min(ord.totalAmount, ord.paidAmount + alloc.allocatedAmount));
            const nextAlloc = r2(ord.voucherAllocatedAmount + alloc.allocatedAmount);
            const nextPayStatus =
              nextPaid >= ord.totalAmount - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
            await saveOrder(
              {
                ...ord,
                paidAmount: nextPaid,
                voucherAllocatedAmount: nextAlloc,
                paymentStatus: nextPayStatus,
                status: nextPayStatus === 'Paid' && ord.status === 'Payment Pending' ? 'Paid' : ord.status,
                paidAt: nextPayStatus === 'Paid' ? ord.paidAt ?? new Date() : ord.paidAt,
              },
              false,
            );
          }
        } else {
          const pur = stateRef.current.purchases.find((p) => p.id === alloc.targetId);
          if (pur) {
            const nextPaid = r2(Math.min(pur.grandTotal, pur.paidAmount + alloc.allocatedAmount));
            const nextAlloc = r2(pur.voucherAllocatedAmount + alloc.allocatedAmount);
            const nextPayStatus: PurchaseModel['paymentStatus'] =
              nextPaid >= pur.grandTotal - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
            await upsertRecord('purchases', 'purchases', {
              ...pur,
              paidAmount: nextPaid,
              voucherAllocatedAmount: nextAlloc,
              paymentStatus: nextPayStatus,
            });
          }
        }
      }
      return id;
    },
    [allocateNextVoucherNumber, saveOrder, upsertRecord],
  );

  const softDeletePaymentVoucher = useCallback(
    async (id: string) => {
      const pv = stateRef.current.paymentVouchers.find((v) => v.id === id);
      if (!pv || pv.isDeleted) return;
      for (const alloc of pv.allocations) {
        if (pv.voucherType === 'payment_in') {
          const ord = stateRef.current.orders.find((o) => o.id === alloc.targetId);
          if (ord) {
            const nextPaid = Math.max(0, r2(ord.paidAmount - alloc.allocatedAmount));
            const nextAlloc = Math.max(0, r2(ord.voucherAllocatedAmount - alloc.allocatedAmount));
            const nextPayStatus = nextPaid >= ord.totalAmount - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
            await saveOrder(
              { ...ord, paidAmount: nextPaid, voucherAllocatedAmount: nextAlloc, paymentStatus: nextPayStatus },
              false,
            );
          }
        } else {
          const pur = stateRef.current.purchases.find((p) => p.id === alloc.targetId);
          if (pur) {
            const nextPaid = Math.max(0, r2(pur.paidAmount - alloc.allocatedAmount));
            const nextAlloc = Math.max(0, r2(pur.voucherAllocatedAmount - alloc.allocatedAmount));
            const nextPayStatus: PurchaseModel['paymentStatus'] =
              nextPaid >= pur.grandTotal - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
            await upsertRecord('purchases', 'purchases', {
              ...pur,
              paidAmount: nextPaid,
              voucherAllocatedAmount: nextAlloc,
              paymentStatus: nextPayStatus,
            });
          }
        }
      }
      await softDeleteRecord('payment_vouchers', 'paymentVouchers', id);
    },
    [saveOrder, softDeleteRecord, upsertRecord],
  );

  // Purchases & Raw Material Stock Sync
  const savePurchase = useCallback(
    async (purInput: PurchaseModel): Promise<string> => {
      const id = purInput.id || uid('pur');
      const billNumber =
        purInput.billNumber.trim() || (await allocateNextVoucherNumber('purchase_bill', purInput.billDate));
      let stockSynced = purInput.stockSynced;
      if (!stockSynced && !purInput.isDeleted) {
        const nextRaws = [...stateRef.current.rawMaterials];
        const mvs: StockMovementModel[] = [];
        for (const it of purInput.items) {
          if (!it.rawMaterialId || it.qty <= 0) continue;
          const idx = nextRaws.findIndex((r) => r.id === it.rawMaterialId);
          if (idx < 0) continue;
          const mat = nextRaws[idx];
          const newAvg = computeWeightedAverageCost({
            currentStock: mat.currentStock,
            currentAvgCost: mat.weightedAvgCost,
            addedQty: it.qty,
            addedUnitCost: it.unitRate,
          });
          nextRaws[idx] = {
            ...mat,
            currentStock: r2(mat.currentStock + it.qty),
            weightedAvgCost: newAvg,
          };
          mvs.push({
            id: uid('mv'),
            itemType: 'raw',
            itemId: mat.id,
            itemName: mat.name,
            packLabel: '',
            unit: mat.unit,
            unitId: 'unit_main',
            unitName: 'Main Production & Head Office',
            direction: 'IN',
            qty: it.qty,
            unitCost: it.unitRate,
            totalValue: r2(it.qty * it.unitRate),
            sourceType: 'purchase',
            sourceId: id,
            notes: `Purchase ${billNumber} (${purInput.supplierName})`,
            date: purInput.billDate,
            createdAt: new Date(),
          });
        }
        if (isCloud) {
          const batch = writeBatch(db);
          for (const rm of nextRaws) batch.set(doc(db, 'raw_materials', rm.id), serializeDatesForFirestore(rm));
          for (const m of mvs) batch.set(doc(db, 'stock_movements', m.id), serializeDatesForFirestore(m));
          await batch.commit();
        } else {
          setState((prev) => ({
            ...prev,
            rawMaterials: nextRaws,
            stockMovements: [...mvs, ...prev.stockMovements],
          }));
        }
        stockSynced = true;
      }
      await upsertRecord('purchases', 'purchases', { ...purInput, id, billNumber, stockSynced });
      return id;
    },
    [allocateNextVoucherNumber, isCloud, upsertRecord],
  );

  const recordPurchasePayment = useCallback(
    async (purchaseId: string, payment: PurchaseModel['payments'][0]) => {
      const pur = stateRef.current.purchases.find((p) => p.id === purchaseId);
      if (!pur) return;
      const payments = [...pur.payments, payment];
      const nextPaid = r2(Math.min(pur.grandTotal, pur.paidAmount + payment.amount));
      const nextStatus: PurchaseModel['paymentStatus'] =
        nextPaid >= pur.grandTotal - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
      await upsertRecord('purchases', 'purchases', {
        ...pur,
        payments,
        paidAmount: nextPaid,
        paymentStatus: nextStatus,
      });
    },
    [upsertRecord],
  );

  const savePurchaseOrder = useCallback(
    async (po: PurchaseOrderModel): Promise<string> => {
      const id = po.id || uid('po');
      const poNumber = po.poNumber.trim() || (await allocateNextVoucherNumber('purchase_order', po.poDate));
      return upsertRecord('purchase_orders', 'purchaseOrders', { ...po, id, poNumber });
    },
    [allocateNextVoucherNumber, upsertRecord],
  );

  const convertPurchaseOrderToBill = useCallback(
    async (po: PurchaseOrderModel): Promise<string> => {
      const billId = await savePurchase({
        id: '',
        supplierId: po.supplierId,
        supplierName: po.supplierName,
        supplierGstin: po.supplierGstin,
        supplierState: po.supplierState,
        billNumber: '',
        billDate: new Date(),
        isInterState: po.isInterState,
        isEligibleItc: true,
        items: po.items,
        subtotalTaxable: po.subtotalTaxable,
        cgstTotal: po.cgstTotal,
        sgstTotal: po.sgstTotal,
        igstTotal: po.igstTotal,
        otherCharges: po.otherCharges,
        grandTotal: po.grandTotal,
        paidAmount: 0,
        paymentStatus: 'Unpaid',
        accountId: 'acc_bank',
        paymentMode: 'Bank Transfer',
        payments: [],
        voucherAllocatedAmount: 0,
        stockSynced: false,
        notes: `Converted from PO ${po.poNumber}`,
        isDeleted: false,
        deletedAt: null,
        createdAt: new Date(),
      });
      await savePurchaseOrder({ ...po, status: 'Converted', convertedPurchaseId: billId });
      return billId;
    },
    [savePurchase, savePurchaseOrder],
  );

  const adjustRawMaterialStock = useCallback(
    async (id: string, delta: number, notes: string) => {
      const mat = stateRef.current.rawMaterials.find((m) => m.id === id);
      if (!mat || delta === 0) return;
      const nextStock = Math.max(0, r2(mat.currentStock + delta));
      await upsertRecord('raw_materials', 'rawMaterials', { ...mat, currentStock: nextStock });
      const mv: StockMovementModel = {
        id: uid('mv'),
        itemType: 'raw',
        itemId: mat.id,
        itemName: mat.name,
        packLabel: '',
        unit: mat.unit,
        unitId: 'unit_main',
        unitName: 'Main Production & Head Office',
        direction: delta >= 0 ? 'IN' : 'OUT',
        qty: Math.abs(delta),
        unitCost: mat.weightedAvgCost,
        totalValue: r2(Math.abs(delta) * mat.weightedAvgCost),
        sourceType: 'manual_adjust',
        sourceId: mat.id,
        notes,
        date: new Date(),
        createdAt: new Date(),
      };
      await upsertRecord('stock_movements', 'stockMovements', mv);
    },
    [upsertRecord],
  );

  const saveProductionBatch = useCallback(
    async (batchInput: ProductionBatchModel): Promise<string> => {
      const id = batchInput.id || uid('bat');
      let stockSynced = batchInput.stockSynced;
      if (!stockSynced && !batchInput.isDeleted) {
        const nextRaws = [...stateRef.current.rawMaterials];
        const mvs: StockMovementModel[] = [];
        for (const snap of batchInput.consumedIngredients) {
          const idx = nextRaws.findIndex((r) => r.id === snap.rawMaterialId);
          if (idx >= 0) {
            const mat = nextRaws[idx];
            nextRaws[idx] = {
              ...mat,
              currentStock: Math.max(0, r2(mat.currentStock - snap.qtyConsumedInBaseUnit)),
            };
          }
          mvs.push({
            id: uid('mv'),
            itemType: 'raw',
            itemId: snap.rawMaterialId,
            itemName: snap.rawMaterialName,
            packLabel: '',
            unit: snap.rawUnit,
            unitId: 'unit_main',
            unitName: 'Main Production & Head Office',
            direction: 'OUT',
            qty: snap.qtyConsumedInBaseUnit,
            unitCost: snap.unitCostAtBatch,
            totalValue: snap.totalCost,
            sourceType: 'production_raw',
            sourceId: id,
            notes: `Batch ${batchInput.batchCode} (${batchInput.productName})`,
            date: batchInput.mfgDate,
            createdAt: new Date(),
          });
        }

        const nextProds = [...stateRef.current.products];
        const pIdx = nextProds.findIndex((p) => p.id === batchInput.productId);
        if (pIdx >= 0) {
          const prod = nextProds[pIdx];
          nextProds[pIdx] = {
            ...prod,
            packs: prod.packs.map((pk) => {
              if (pk.label.trim().toLowerCase() !== batchInput.packLabel.trim().toLowerCase()) {
                return pk;
              }
              const prevMain = packStockForUnit(pk, 'unit_main');
              const nextMain = r2(prevMain + batchInput.producedQty);
              const nextBranch = { ...pk.branchStocks, unit_main: nextMain };
              return {
                ...pk,
                unitCogs: batchInput.unitCogs > 0 ? batchInput.unitCogs : pk.unitCogs,
                finishedStock: Object.values(nextBranch).reduce((s, v) => s + v, 0),
                branchStocks: nextBranch,
              };
            }),
          };
          mvs.push({
            id: uid('mv'),
            itemType: 'finished',
            itemId: prod.id,
            itemName: prod.name,
            packLabel: batchInput.packLabel,
            unit: 'pack',
            unitId: 'unit_main',
            unitName: 'Main Production & Head Office',
            direction: 'IN',
            qty: batchInput.producedQty,
            unitCost: batchInput.unitCogs,
            totalValue: r2(batchInput.producedQty * batchInput.unitCogs),
            sourceType: 'production_fg',
            sourceId: id,
            notes: `Produced Batch ${batchInput.batchCode}`,
            date: batchInput.mfgDate,
            createdAt: new Date(),
          });
        }

        if (isCloud) {
          const batch = writeBatch(db);
          for (const rm of nextRaws) batch.set(doc(db, 'raw_materials', rm.id), serializeDatesForFirestore(rm));
          for (const pr of nextProds) batch.set(doc(db, 'products', pr.id), serializeDatesForFirestore(pr));
          for (const mv of mvs) batch.set(doc(db, 'stock_movements', mv.id), serializeDatesForFirestore(mv));
          await batch.commit();
        } else {
          setState((prev) => ({
            ...prev,
            rawMaterials: nextRaws,
            products: nextProds,
            stockMovements: [...mvs, ...prev.stockMovements],
          }));
        }
        stockSynced = true;
      }
      await upsertRecord('production_batches', 'productionBatches', {
        ...batchInput,
        id,
        stockSynced,
      });
      return id;
    },
    [isCloud, upsertRecord],
  );

  // Stock Transfers
  const dispatchStockTransfer = useCallback(
    async (id: string) => {
      const tr = stateRef.current.stockTransfers.find((t) => t.id === id);
      if (!tr || tr.sourceDeducted || tr.status === 'cancelled') return;
      const deltas = new Map<
        string,
        { productId: string; productName: string; packLabel: string; delta: number }
      >();
      for (const it of tr.items) {
        const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
        const prev = deltas.get(k);
        deltas.set(k, {
          productId: it.productId,
          productName: it.productName,
          packLabel: it.packLabel,
          delta: (prev?.delta ?? 0) - it.qty,
        });
      }
      await applyFinishedStockDeltas({
        unitId: tr.fromUnitId,
        unitName: tr.fromUnitName,
        deltas,
        sourceType: 'stock_transfer_out',
        sourceId: tr.id,
        notes: `Transfer Out ${tr.transferNumber} → ${tr.toUnitName}`,
      });
      await upsertRecord('stock_transfers', 'stockTransfers', {
        ...tr,
        status: 'dispatched',
        sourceDeducted: true,
        dispatchedAt: new Date(),
      });
      if (tr.linkedRequestId) {
        const req = stateRef.current.productionRequests.find((r) => r.id === tr.linkedRequestId);
        if (req) await upsertRecord('production_requests', 'productionRequests', { ...req, status: 'dispatched' });
      }
    },
    [applyFinishedStockDeltas, upsertRecord],
  );

  const receiveStockTransfer = useCallback(
    async (id: string) => {
      const tr = stateRef.current.stockTransfers.find((t) => t.id === id);
      if (!tr || tr.destinationCredited || tr.status === 'cancelled') return;
      if (!tr.sourceDeducted) await dispatchStockTransfer(id);
      const deltas = new Map<
        string,
        { productId: string; productName: string; packLabel: string; delta: number }
      >();
      for (const it of tr.items) {
        const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
        const prev = deltas.get(k);
        deltas.set(k, {
          productId: it.productId,
          productName: it.productName,
          packLabel: it.packLabel,
          delta: (prev?.delta ?? 0) + it.qty,
        });
      }
      await applyFinishedStockDeltas({
        unitId: tr.toUnitId,
        unitName: tr.toUnitName,
        deltas,
        sourceType: 'stock_transfer_in',
        sourceId: tr.id,
        notes: `Transfer In ${tr.transferNumber} ← ${tr.fromUnitName}`,
      });
      await upsertRecord('stock_transfers', 'stockTransfers', {
        ...tr,
        status: 'received',
        sourceDeducted: true,
        destinationCredited: true,
        receivedAt: new Date(),
      });
      if (tr.linkedRequestId) {
        const req = stateRef.current.productionRequests.find((r) => r.id === tr.linkedRequestId);
        if (req) await upsertRecord('production_requests', 'productionRequests', { ...req, status: 'received' });
      }
    },
    [applyFinishedStockDeltas, dispatchStockTransfer, upsertRecord],
  );

  const saveStockTransfer = useCallback(
    async (trInput: StockTransferModel, dispatchNow = false): Promise<string> => {
      const id = trInput.id || uid('stn');
      const transferNumber =
        trInput.transferNumber.trim() ||
        (await allocateNextVoucherNumber('stock_transfer', trInput.transferDate));
      await upsertRecord('stock_transfers', 'stockTransfers', {
        ...trInput,
        id,
        transferNumber,
        createdByEmail: trInput.createdByEmail || activeEmail,
      });
      if (dispatchNow) {
        await dispatchStockTransfer(id);
      }
      return id;
    },
    [activeEmail, allocateNextVoucherNumber, dispatchStockTransfer, upsertRecord],
  );

  const cancelStockTransfer = useCallback(
    async (id: string) => {
      const tr = stateRef.current.stockTransfers.find((t) => t.id === id);
      if (!tr || tr.status === 'received' || tr.status === 'cancelled') return;
      if (tr.sourceDeducted) {
        const refund = new Map<
          string,
          { productId: string; productName: string; packLabel: string; delta: number }
        >();
        for (const it of tr.items) {
          const k = `${it.productId}__${it.packLabel.toLowerCase()}`;
          refund.set(k, {
            productId: it.productId,
            productName: it.productName,
            packLabel: it.packLabel,
            delta: (refund.get(k)?.delta ?? 0) + it.qty,
          });
        }
        await applyFinishedStockDeltas({
          unitId: tr.fromUnitId,
          unitName: tr.fromUnitName,
          deltas: refund,
          sourceType: 'stock_transfer_cancel',
          sourceId: tr.id,
          notes: `Cancelled Transfer ${tr.transferNumber}`,
        });
      }
      await upsertRecord('stock_transfers', 'stockTransfers', {
        ...tr,
        status: 'cancelled',
        sourceDeducted: false,
      });
    },
    [applyFinishedStockDeltas, upsertRecord],
  );

  const saveProductionRequest = useCallback(
    async (req: ProductionRequestModel): Promise<string> => {
      const id = req.id || uid('prq');
      const requestNumber =
        req.requestNumber.trim() ||
        (await allocateNextVoucherNumber('production_request', req.requestDate));
      return upsertRecord('production_requests', 'productionRequests', {
        ...req,
        id,
        requestNumber,
        requestedByEmail: req.requestedByEmail || activeEmail,
      });
    },
    [activeEmail, allocateNextVoucherNumber, upsertRecord],
  );

  const saveRouteCollection = useCallback(
    async (col: RouteCollectionModel, settleNow = false): Promise<string> => {
      const id = col.id || uid('rcol');
      const finalCol: RouteCollectionModel = {
        ...col,
        id,
        settledToAccount: settleNow ? true : col.settledToAccount,
        settledAt: settleNow ? new Date() : col.settledAt,
      };
      await upsertRecord('route_collections', 'routeCollections', finalCol);
      if (settleNow && col.orderId && !col.settledToAccount) {
        const ord = stateRef.current.orders.find((o) => o.id === col.orderId);
        if (ord) {
          const nextPaid = r2(Math.min(ord.totalAmount, ord.paidAmount + col.amount));
          const nextStatus = nextPaid >= ord.totalAmount - 0.01 ? 'Paid' : nextPaid > 0 ? 'Partial' : 'Unpaid';
          await saveOrder(
            {
              ...ord,
              paidAmount: nextPaid,
              paymentStatus: nextStatus,
              paidAt: nextStatus === 'Paid' ? ord.paidAt ?? new Date() : ord.paidAt,
            },
            false,
          );
        }
      }
      return id;
    },
    [saveOrder, upsertRecord],
  );

  const settleRouteCollection = useCallback(
    async (id: string) => {
      const col = stateRef.current.routeCollections.find((c) => c.id === id);
      if (!col || col.settledToAccount) return;
      await saveRouteCollection(col, true);
    },
    [saveRouteCollection],
  );

  const postRecurringExpense = useCallback(
    async (re: RecurringExpense) => {
      const now = new Date();
      await upsertRecord('ledger_entries', 'ledgerEntries', {
        id: uid('led'),
        type: 'expense',
        category: re.category,
        title: re.title,
        amount: re.amount,
        accountId: re.accountId,
        toAccountId: '',
        paymentMode: re.paymentMode,
        partyName: '',
        partyGstin: '',
        hasGstInput: re.hasGstInput,
        gstAmount: re.gstAmount,
        referenceNo: `REC-${now.toISOString().slice(0, 7)}`,
        notes: re.notes || 'Auto-posted recurring expense',
        date: now,
        recurringId: re.id,
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      });
      await upsertRecord('recurring_expenses', 'recurringExpenses', { ...re, lastPostedAt: now });
    },
    [upsertRecord],
  );

  const markPayrollPaid = useCallback(
    async (runId: string, accountId: string, paymentMode: string) => {
      const run = stateRef.current.payrollRuns.find((r) => r.id === runId);
      if (!run) return;
      await upsertRecord('payroll_runs', 'payrollRuns', {
        ...run,
        status: 'Paid',
        accountId,
        paymentMode,
        paidAt: new Date(),
      });
    },
    [upsertRecord],
  );

  const createStaffAuthLogin = useCallback(
    async (params: {
      email: string;
      password: string;
      displayName: string;
      role: StaffRoleAccess['role'];
      unitId: string;
      unitName: string;
    }) => {
      if (isCloud) {
        await provisionStaffFirebaseLogin(params.email, params.password);
      }
      const id = params.email.trim().toLowerCase().replace(/[^a-z0-9]/g, '_');
      await upsertRecord('staff_roles', 'staffRoles', {
        id,
        email: params.email.trim().toLowerCase(),
        displayName: params.displayName.trim(),
        role: params.role,
        unitId: params.unitId,
        unitName: params.unitName,
        active: true,
        notes: 'Provisioned via Governance Console',
        updatedAt: new Date(),
      });
      await logAudit('CREATE_STAFF_LOGIN', 'staff_role', id, `Created ${params.role} login for ${params.email}`);
    },
    [isCloud, logAudit, upsertRecord],
  );

  const seedInitialData = useCallback(async () => {
    const seed = createSeedWorkspace();
    if (isCloud) {
      const batch = writeBatch(db);
      batch.set(doc(db, 'settings', 'business_profile'), serializeDatesForFirestore(seed.profile));
      batch.set(doc(db, 'settings', 'delivery_rules'), seed.deliveryRules);
      for (const p of seed.products) batch.set(doc(db, 'products', p.id), serializeDatesForFirestore(p));
      for (const t of seed.templates) batch.set(doc(db, 'templates', t.id), t);
      for (const a of seed.cashAccounts) batch.set(doc(db, 'cash_accounts', a.id), serializeDatesForFirestore(a));
      for (const u of seed.businessUnits) batch.set(doc(db, 'business_units', u.id), serializeDatesForFirestore(u));
      await batch.commit();
    } else {
      setState(seed);
    }
  }, [isCloud]);

  const factoryResetErp = useCallback(async () => {
    const fresh = createSeedWorkspace();
    if (isCloud) {
      const colls = [
        'products',
        'customers',
        'orders',
        'quotations',
        'credit_debit_notes',
        'suppliers',
        'purchases',
        'raw_materials',
        'product_boms',
        'production_batches',
        'stock_movements',
        'ledger_entries',
        'recurring_expenses',
        'staff',
        'staff_advances',
        'payroll_runs',
        'sale_documents',
        'purchase_orders',
        'payment_vouchers',
        'stock_transfers',
        'production_requests',
        'delivery_routes',
        'route_collections',
        'message_logs',
      ];
      for (const cName of colls) {
        const snap = await getDocs(collection(db, cName));
        const batch = writeBatch(db);
        snap.docs.forEach((d) => batch.delete(d.ref));
        await batch.commit();
      }
      await seedInitialData();
    } else {
      setState(fresh);
    }
    await logAudit('FACTORY_RESET', 'system', 'erp', 'Reset ERP transactional data');
  }, [isCloud, logAudit, seedInitialData]);

  const exportFullBackupJson = useCallback(() => {
    return JSON.stringify(
      {
        exportedAt: new Date().toISOString(),
        app: 'OrderDesk',
        version: 'web-2.0',
        data: serializeForJson(stateRef.current),
      },
      null,
      2,
    );
  }, []);

  const importFullBackupJson = useCallback(
    async (jsonText: string) => {
      const parsed = JSON.parse(jsonText);
      const raw = parsed.data ? parsed.data : parsed;
      const hydrated = hydrateWorkspaceFromJson(raw);
      if (isCloud) {
        await setDoc(doc(db, 'settings', 'business_profile'), serializeDatesForFirestore(hydrated.profile));
        await setDoc(doc(db, 'settings', 'delivery_rules'), hydrated.deliveryRules);
        const listPairs: Array<[string, Array<{ id: string }>]> = [
          ['products', hydrated.products],
          ['customers', hydrated.customers],
          ['orders', hydrated.orders],
          ['quotations', hydrated.quotations],
          ['credit_debit_notes', hydrated.creditDebitNotes],
          ['templates', hydrated.templates],
          ['suppliers', hydrated.suppliers],
          ['purchases', hydrated.purchases],
          ['raw_materials', hydrated.rawMaterials],
          ['product_boms', hydrated.boms],
          ['production_batches', hydrated.productionBatches],
          ['stock_movements', hydrated.stockMovements],
          ['cash_accounts', hydrated.cashAccounts],
          ['ledger_entries', hydrated.ledgerEntries],
          ['recurring_expenses', hydrated.recurringExpenses],
          ['staff', hydrated.staff],
          ['staff_advances', hydrated.staffAdvances],
          ['payroll_runs', hydrated.payrollRuns],
          ['staff_roles', hydrated.staffRoles],
          ['business_units', hydrated.businessUnits],
          ['sale_documents', hydrated.saleDocuments],
          ['purchase_orders', hydrated.purchaseOrders],
          ['payment_vouchers', hydrated.paymentVouchers],
          ['stock_transfers', hydrated.stockTransfers],
          ['production_requests', hydrated.productionRequests],
          ['delivery_routes', hydrated.deliveryRoutes],
          ['route_collections', hydrated.routeCollections],
        ];
        for (const [collName, items] of listPairs) {
          for (let i = 0; i < items.length; i += 400) {
            const batch = writeBatch(db);
            for (const it of items.slice(i, i + 400)) {
              batch.set(doc(db, collName, it.id), serializeDatesForFirestore(it));
            }
            await batch.commit();
          }
        }
      } else {
        setState(hydrated);
      }
    },
    [isCloud],
  );

  // Auto-seed cloud database if owner logs in to empty project
  useEffect(() => {
    if (!user) return;
    getDoc(doc(db, 'settings', 'business_profile')).then((snap) => {
      if (!snap.exists()) {
        seedInitialData().catch(() => undefined);
      }
    });
  }, [user, seedInitialData]);

  const value: DataStoreContextValue = {
    ...state,
    user,
    authReady,
    isDemoMode,
    syncStatus: user ? (syncError ? 'error' : 'cloud') : 'local',
    syncError,
    activeEmail,
    myRoleDoc,
    effectiveRole,
    assignedUnit,
    toast,
    showToast,
    signInFirebase,
    enterDemoWorkspace,
    signOut,
    saveBusinessProfile,
    updateAppLanguage,
    updatePrimaryColor,
    togglePinnedTab,
    saveDeliveryRules,
    allocateNextVoucherNumber,
    seedInitialData,
    factoryResetErp,
    exportFullBackupJson,
    importFullBackupJson,

    saveProduct: (p) => upsertRecord('products', 'products', { ...p, id: p.id || uid('prod') }),
    adjustProductUnitStock,
    softDeleteProduct: (id) => softDeleteRecord('products', 'products', id),
    restoreProduct: async (id) => {
      const p = stateRef.current.products.find((x) => x.id === id);
      if (p) await upsertRecord('products', 'products', { ...p, isDeleted: false, deletedAt: null });
    },
    permanentlyDeleteProduct: async (id) => {
      if (isCloud) await deleteDoc(doc(db, 'products', id));
      else setState((prev) => ({ ...prev, products: prev.products.filter((x) => x.id !== id) }));
    },

    saveCustomer: (c) =>
      upsertRecord('customers', 'customers', {
        ...c,
        id: c.id || uid('cust'),
        name: c.name.trim() || c.phone.trim(),
      }),
    upsertCustomerContact,
    upsertCustomerFromOrder,
    softDeleteCustomer: (id) => softDeleteRecord('customers', 'customers', id),
    restoreCustomer: async (id) => {
      const c = stateRef.current.customers.find((x) => x.id === id);
      if (c) await upsertRecord('customers', 'customers', { ...c, isDeleted: false, deletedAt: null });
    },
    permanentlyDeleteCustomer: async (id) => {
      if (isCloud) await deleteDoc(doc(db, 'customers', id));
      else setState((prev) => ({ ...prev, customers: prev.customers.filter((x) => x.id !== id) }));
    },

    saveOrder,
    updateOrderStatus,
    markOrderRto,
    approveOutletOrder,
    softDeleteOrder,
    restoreOrder,
    permanentlyDeleteOrder,

    saveTemplate: async (t) => {
      await upsertRecord('templates', 'templates', t);
    },
    deleteTemplate: async (id) => {
      if (isCloud) await deleteDoc(doc(db, 'templates', id));
      else setState((prev) => ({ ...prev, templates: prev.templates.filter((t) => t.id !== id) }));
    },
    logMessage: async (entry) => {
      await upsertRecord('message_logs', 'messageLogs', { ...entry, id: uid('msg'), sentAt: new Date() });
    },

    saveQuotation,
    convertQuotationToOrder,
    softDeleteQuotation: (id) => softDeleteRecord('quotations', 'quotations', id),
    saveSaleDocument,
    convertSaleDocumentToOrder,
    softDeleteSaleDocument: (id) => softDeleteRecord('sale_documents', 'saleDocuments', id),
    saveCreditDebitNote,
    softDeleteCreditDebitNote: (id) => softDeleteRecord('credit_debit_notes', 'creditDebitNotes', id),
    savePaymentVoucher,
    softDeletePaymentVoucher,

    saveSupplier: (s) => upsertRecord('suppliers', 'suppliers', { ...s, id: s.id || uid('sup') }),
    softDeleteSupplier: (id) => softDeleteRecord('suppliers', 'suppliers', id),
    savePurchase,
    recordPurchasePayment,
    softDeletePurchase: (id) => softDeleteRecord('purchases', 'purchases', id),
    savePurchaseOrder,
    convertPurchaseOrderToBill,
    softDeletePurchaseOrder: (id) => softDeleteRecord('purchase_orders', 'purchaseOrders', id),

    saveRawMaterial: (rm) => upsertRecord('raw_materials', 'rawMaterials', { ...rm, id: rm.id || uid('rm') }),
    adjustRawMaterialStock,
    softDeleteRawMaterial: (id) => softDeleteRecord('raw_materials', 'rawMaterials', id),
    saveProductBom: (bom) => upsertRecord('product_boms', 'boms', { ...bom, id: bom.id || uid('bom') }),
    softDeleteProductBom: (id) => softDeleteRecord('product_boms', 'boms', id),
    saveProductionBatch,
    softDeleteProductionBatch: (id) => softDeleteRecord('production_batches', 'productionBatches', id),

    saveStockTransfer,
    dispatchStockTransfer,
    receiveStockTransfer,
    cancelStockTransfer,
    saveProductionRequest,
    updateProductionRequestStatus: async (id, status) => {
      const req = stateRef.current.productionRequests.find((r) => r.id === id);
      if (req) await upsertRecord('production_requests', 'productionRequests', { ...req, status });
    },

    saveDeliveryRoute: (r) => upsertRecord('delivery_routes', 'deliveryRoutes', { ...r, id: r.id || uid('rt') }),
    softDeleteDeliveryRoute: (id) => softDeleteRecord('delivery_routes', 'deliveryRoutes', id),
    saveRouteCollection,
    settleRouteCollection,

    saveCashAccount: (a) => upsertRecord('cash_accounts', 'cashAccounts', { ...a, id: a.id || uid('acc') }),
    softDeleteCashAccount: (id) => softDeleteRecord('cash_accounts', 'cashAccounts', id),
    saveLedgerEntry: (e) => upsertRecord('ledger_entries', 'ledgerEntries', { ...e, id: e.id || uid('led') }),
    softDeleteLedgerEntry: (id) => softDeleteRecord('ledger_entries', 'ledgerEntries', id),
    saveRecurringExpense: (re) => upsertRecord('recurring_expenses', 'recurringExpenses', { ...re, id: re.id || uid('rec') }),
    postRecurringExpense,
    softDeleteRecurringExpense: (id) => softDeleteRecord('recurring_expenses', 'recurringExpenses', id),

    saveStaff: (st) => upsertRecord('staff', 'staff', { ...st, id: st.id || uid('stf') }),
    softDeleteStaff: (id) => softDeleteRecord('staff', 'staff', id),
    saveStaffAdvance: (adv) => upsertRecord('staff_advances', 'staffAdvances', { ...adv, id: adv.id || uid('adv') }),
    softDeleteStaffAdvance: (id) => softDeleteRecord('staff_advances', 'staffAdvances', id),
    savePayrollRun: (run) => upsertRecord('payroll_runs', 'payrollRuns', { ...run, id: run.id || uid('pay') }),
    markPayrollPaid,
    softDeletePayrollRun: (id) => softDeleteRecord('payroll_runs', 'payrollRuns', id),

    saveBusinessUnit: (u) => upsertRecord('business_units', 'businessUnits', { ...u, id: u.id || uid('unit') }),
    softDeleteBusinessUnit: (id) => softDeleteRecord('business_units', 'businessUnits', id),
    saveStaffRoleAccess: (acc) =>
      upsertRecord('staff_roles', 'staffRoles', {
        ...acc,
        id: acc.id || acc.email.trim().toLowerCase().replace(/[^a-z0-9]/g, '_'),
      }),
    createStaffAuthLogin,
    deleteStaffRoleAccess: async (id) => {
      if (isCloud) await deleteDoc(doc(db, 'staff_roles', id));
      else setState((prev) => ({ ...prev, staffRoles: prev.staffRoles.filter((x) => x.id !== id) }));
    },
    logAudit,
  };

  return <DataStoreContext.Provider value={value}>{children}</DataStoreContext.Provider>;
};

export function useDataStore(): DataStoreContextValue {
  const ctx = useContext(DataStoreContext);
  if (!ctx) throw new Error('useDataStore must be used inside DataStoreProvider');
  return ctx;
}
