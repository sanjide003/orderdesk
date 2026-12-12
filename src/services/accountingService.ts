import {
  BusinessProfile,
  CashAccount,
  CreditDebitNoteModel,
  CustomerModel,
  LedgerEntry,
  OrderModel,
  PaymentVoucherModel,
  PayrollRunModel,
  ProductModel,
  ProductionBatchModel,
  PurchaseModel,
  RawMaterialModel,
  StaffAdvanceModel,
  StaffModel,
  StockMovementModel,
  SupplierModel,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
  getOrderEffectivePaidAmount,
  orderItemLineSubtotal,
} from '../types/models';
import { buildInventorySummary } from './inventoryService';
import { stateCodeForState, verifyInterStateSupply } from './pincodeService';

const r2 = (v: number) => Math.round(v * 100) / 100;

export function isWithinDateRange(dt: Date, start?: Date | null, end?: Date | null): boolean {
  if (start) {
    const sDay = new Date(start.getFullYear(), start.getMonth(), start.getDate());
    if (dt < sDay) return false;
  }
  if (end) {
    const eEnd = new Date(end.getFullYear(), end.getMonth(), end.getDate(), 23, 59, 59, 999);
    if (dt > eEnd) return false;
  }
  return true;
}

export interface AccountBalanceSummary {
  account: CashAccount;
  orderReceipts: number;
  otherIncome: number;
  expenses: number;
  purchasePayments: number;
  payrollOutflows: number;
  noteRefundsNet: number;
  contraIn: number;
  contraOut: number;
  currentBalance: number;
}

export interface PassbookRow {
  date: Date;
  title: string;
  subtitle: string;
  sourceType: string;
  delta: number;
  runningBalance: number;
}

export interface PnlSummary {
  billableOrdersCount: number;
  promoOrdersCount: number;
  rtoOrdersCount: number;
  salesTaxable: number;
  salesGst: number;
  salesBilledTotal: number;
  salesCollected: number;
  salesPending: number;
  creditNotesTaxable: number;
  debitNotesTaxable: number;
  rtoLogisticsLoss: number;
  otherIncome: number;
  purchasesTaxable: number;
  purchaseGstItc: number;
  totalExpenses: number;
  expenseGstInput: number;
  promoSampleCost: number;
  staffPayrollExpense: number;
  rawInventoryValue: number;
  finishedInventoryValue: number;
  expenseByCategory: Record<string, number>;
  incomeByCategory: Record<string, number>;
  netSalesTaxable: number;
  netPurchasesTaxable: number;
  totalOperatingRevenue: number;
  estimatedNetProfit: number;
  cashSurplusCollected: number;
  totalInventoryValue: number;
}

export interface StaffSummary {
  staff: StaffModel;
  advancesGiven: number;
  advancesRecovered: number;
  payrollAdvanceDeducted: number;
  pendingAdvanceBalance: number;
  totalSalaryPaid: number;
}

export interface SupplierPayableSummary {
  supplier: SupplierModel;
  billCount: number;
  totalBilled: number;
  totalPaid: number;
  balanceDue: number;
}

export interface PurchaseItcSummary {
  billCount: number;
  itcBillCount: number;
  totalTaxable: number;
  cgstItc: number;
  sgstItc: number;
  igstItc: number;
  totalItc: number;
  totalBilled: number;
  totalPaid: number;
  totalPayable: number;
  eligibleBills: PurchaseModel[];
}

export interface Gstr1InvoiceRow {
  order: OrderModel;
  isB2b: boolean;
  isInterState: boolean;
  placeOfSupply: string;
  taxableValue: number;
  cgst: number;
  sgst: number;
  igst: number;
  totalTax: number;
  invoiceTotal: number;
}

export interface Gstr1StateSummary {
  state: string;
  isInterState: boolean;
  invoiceCount: number;
  taxableValue: number;
  cgst: number;
  sgst: number;
  igst: number;
  invoiceTotal: number;
}

export interface Gstr1HsnSummary {
  hsnCode: string;
  gstRate: number;
  totalQty: number;
  taxableValue: number;
  cgst: number;
  sgst: number;
  igst: number;
}

export interface Gstr1Summary {
  b2bInvoices: Gstr1InvoiceRow[];
  b2cInvoices: Gstr1InvoiceRow[];
  b2cByState: Gstr1StateSummary[];
  hsnSummary: Gstr1HsnSummary[];
  creditNotes: CreditDebitNoteModel[];
  promoExcludedCount: number;
  totalTaxable: number;
  totalCgst: number;
  totalSgst: number;
  totalIgst: number;
  totalInvoiceValue: number;
  creditNoteTaxable: number;
  creditNoteCgst: number;
  creditNoteSgst: number;
  creditNoteIgst: number;
  creditNoteTotal: number;
  totalOutputTax: number;
  netTaxableValue: number;
  netInvoiceValue: number;
}

export interface Gstr3bSummary {
  isRegularGst: boolean;
  outputCgst: number;
  outputSgst: number;
  outputIgst: number;
  outputTotal: number;
  purchaseItcCgst: number;
  purchaseItcSgst: number;
  purchaseItcIgst: number;
  purchaseItcTotal: number;
  expenseGstInput: number;
  totalEligibleItc: number;
  netTaxPayable: number;
  itcCarryForward: number;
}

export interface BalanceSheetSummary {
  cashAndBankTotal: number;
  customerReceivables: number;
  rawInventoryValue: number;
  finishedInventoryValue: number;
  staffAdvancesReceivable: number;
  gstItcCredit: number;
  supplierPayables: number;
  unpaidPayrollLiability: number;
  gstPayableLiability: number;
  totalInventoryValue: number;
  totalAssets: number;
  totalLiabilities: number;
  netEquitySurplus: number;
}

export interface CustomerCreditAgingRow {
  customer: CustomerModel;
  unpaidCount: number;
  bucket0To30: number;
  bucket31To60: number;
  bucket61Plus: number;
  creditNoteAdjusted: number;
  totalDue: number;
  maxOverdueDays: number;
  overLimit: boolean;
}

export interface SupplierPayableAgingRow {
  supplier: SupplierModel;
  unpaidCount: number;
  bucket0To30: number;
  bucket31To60: number;
  bucket61Plus: number;
  debitNoteAdjusted: number;
  totalDue: number;
}

export interface PartyStatementRow {
  date: Date;
  refNo: string;
  description: string;
  debit: number;
  credit: number;
  runningBalance: number;
}

export interface SkuProfitabilityRow {
  productId: string;
  productName: string;
  packLabel: string;
  unitsSold: number;
  grossSales: number;
  totalCogs: number;
  grossProfit: number;
  marginPercent: number;
}

export interface PaymentChannelSplitRow {
  mode: string;
  orderCount: number;
  collectedAmount: number;
}

export interface BatchExpiryAlert {
  batch: ProductionBatchModel;
  daysRemaining: number;
  isExpired: boolean;
}

export interface ReorderSuggestion {
  material: RawMaterialModel;
  avgDailyUsage: number;
  daysOfCoverLeft: number;
  suggestedReorderQty: number;
}

export interface CodReconciliationRow {
  rawTrackingId: string;
  rawOrderRef: string;
  rawPhone: string;
  csvAmount: number;
  csvStatus: string;
  matchedOrder: OrderModel | null;
  matchStatus: 'matched' | 'amount_mismatch' | 'already_settled' | 'unmatched';
}

export interface YearEndClosingSummary {
  fiscalLabel: string;
  closingCashAndBank: number;
  closingInventoryValue: number;
  closingReceivables: number;
  closingPayables: number;
  netRevenue: number;
  netProfit: number;
  gstNetPosition: number;
}

export function resolveAccountIdForPaymentMode(
  paymentMode: string,
  accounts: CashAccount[],
): string {
  const active = accounts.filter((a) => !a.isDeleted);
  if (active.length === 0) return 'acc_cash';
  const clean = paymentMode.trim().toLowerCase();
  for (const acc of active) {
    if (acc.linkedPaymentModes.some((m) => m.trim().toLowerCase() === clean)) {
      return acc.id;
    }
  }
  if (clean.includes('cash') || clean === 'cod') {
    const c = active.find((a) => a.accountType === 'cash');
    if (c) return c.id;
  }
  if (clean.includes('upi')) {
    const u = active.find((a) => a.accountType === 'upi');
    if (u) return u.id;
  }
  const b = active.find((a) => a.accountType === 'bank');
  return b ? b.id : active[0].id;
}

export function buildAccountSummaries(params: {
  accounts: CashAccount[];
  orders: OrderModel[];
  entries: LedgerEntry[];
  purchases?: PurchaseModel[];
  linkPurchasePayments?: boolean;
  staffAdvances?: StaffAdvanceModel[];
  payrollRuns?: PayrollRunModel[];
  creditDebitNotes?: CreditDebitNoteModel[];
  paymentVouchers?: PaymentVoucherModel[];
}): AccountBalanceSummary[] {
  const activeAccounts = params.accounts.filter((a) => !a.isDeleted);
  const activeEntries = params.entries.filter((e) => !e.isDeleted);
  const activeOrders = params.orders.filter(
    (o) => !o.isDeleted && !o.isPromotional && !o.isRto && getOrderEffectivePaidAmount(o) > 0,
  );
  const activePurchases = (params.purchases ?? []).filter((p) => !p.isDeleted && p.paidAmount > 0);
  const linkPurchases = params.linkPurchasePayments ?? true;

  const orderSums: Record<string, number> = {};
  for (const o of activeOrders) {
    const directPaid = r2(getOrderEffectivePaidAmount(o) - o.voucherAllocatedAmount);
    if (directPaid <= 0.005) continue;
    const entriesSplit = Object.entries(o.paymentBreakdown || {});
    if (entriesSplit.length > 0) {
      const totalSplit = entriesSplit.reduce((s, [, v]) => s + v, 0);
      if (totalSplit > 0) {
        const ratio = directPaid / totalSplit;
        for (const [k, v] of entriesSplit) {
          const accId = resolveAccountIdForPaymentMode(k, activeAccounts);
          orderSums[accId] = r2((orderSums[accId] ?? 0) + v * ratio);
        }
        continue;
      }
    }
    const accId = resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
    orderSums[accId] = r2((orderSums[accId] ?? 0) + directPaid);
  }

  const purchaseSums: Record<string, number> = {};
  if (linkPurchases) {
    for (const p of activePurchases) {
      if (p.payments.length > 0) {
        for (const pay of p.payments) {
          if (pay.amount <= 0 || pay.voucherId) continue;
          const accId = pay.accountId || 'acc_bank';
          purchaseSums[accId] = r2((purchaseSums[accId] ?? 0) + pay.amount);
        }
      } else {
        const accId = p.accountId || 'acc_bank';
        purchaseSums[accId] = r2((purchaseSums[accId] ?? 0) + p.paidAmount);
      }
    }
  }

  for (const pv of params.paymentVouchers ?? []) {
    if (pv.isDeleted || pv.totalAmount <= 0) continue;
    const accId = pv.accountId || resolveAccountIdForPaymentMode(pv.paymentMode, activeAccounts);
    if (pv.voucherType === 'payment_in') {
      orderSums[accId] = r2((orderSums[accId] ?? 0) + pv.totalAmount);
    } else if (linkPurchases) {
      purchaseSums[accId] = r2((purchaseSums[accId] ?? 0) + pv.totalAmount);
    }
  }

  const payrollSums: Record<string, number> = {};
  for (const adv of params.staffAdvances ?? []) {
    if (adv.isDeleted || !adv.linkToAccounts || adv.amount <= 0) continue;
    const accId = adv.accountId || 'acc_cash';
    const signed = adv.type === 'given' ? adv.amount : -adv.amount;
    payrollSums[accId] = r2((payrollSums[accId] ?? 0) + signed);
  }
  for (const run of params.payrollRuns ?? []) {
    if (run.isDeleted || run.status !== 'Paid' || !run.linkToAccounts || run.netPayable <= 0) continue;
    const accId = run.accountId || 'acc_bank';
    payrollSums[accId] = r2((payrollSums[accId] ?? 0) + run.netPayable);
  }

  const noteSums: Record<string, number> = {};
  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || !n.settledViaCash || n.totalAmount <= 0) continue;
    const accId = n.accountId || 'acc_bank';
    const signed = n.noteType === 'credit_note' ? -n.totalAmount : n.totalAmount;
    noteSums[accId] = r2((noteSums[accId] ?? 0) + signed);
  }

  return activeAccounts.map((acc) => {
    let income = 0;
    let expense = 0;
    let contraIn = 0;
    let contraOut = 0;
    for (const e of activeEntries) {
      if (e.type === 'income' && e.accountId === acc.id) income = r2(income + e.amount);
      else if (e.type === 'expense' && e.accountId === acc.id) expense = r2(expense + e.amount);
      else if (e.type === 'contra') {
        if (e.accountId === acc.id) contraOut = r2(contraOut + e.amount);
        if (e.toAccountId === acc.id) contraIn = r2(contraIn + e.amount);
      }
    }
    const orderReceipts = orderSums[acc.id] ?? 0;
    const purchasePayments = purchaseSums[acc.id] ?? 0;
    const payrollOutflows = payrollSums[acc.id] ?? 0;
    const noteRefundsNet = noteSums[acc.id] ?? 0;
    const currentBalance = r2(
      acc.openingBalance +
        orderReceipts +
        income -
        expense -
        purchasePayments -
        payrollOutflows +
        noteRefundsNet +
        contraIn -
        contraOut,
    );
    return {
      account: acc,
      orderReceipts,
      otherIncome: income,
      expenses: expense,
      purchasePayments,
      payrollOutflows,
      noteRefundsNet,
      contraIn,
      contraOut,
      currentBalance,
    };
  });
}

export function buildPassbookMovements(params: {
  account: CashAccount;
  allAccounts: CashAccount[];
  orders: OrderModel[];
  entries: LedgerEntry[];
  purchases?: PurchaseModel[];
  linkPurchasePayments?: boolean;
  staffAdvances?: StaffAdvanceModel[];
  payrollRuns?: PayrollRunModel[];
  creditDebitNotes?: CreditDebitNoteModel[];
  paymentVouchers?: PaymentVoucherModel[];
}): PassbookRow[] {
  const { account, allAccounts } = params;
  const activeAccounts = allAccounts.filter((a) => !a.isDeleted);
  const accNames = Object.fromEntries(activeAccounts.map((a) => [a.id, a.name]));
  const linkPurchases = params.linkPurchasePayments ?? true;
  const raw: Array<{
    date: Date;
    title: string;
    subtitle: string;
    sourceType: string;
    delta: number;
  }> = [];

  for (const o of params.orders) {
    if (o.isDeleted || o.isPromotional || o.isRto || getOrderEffectivePaidAmount(o) <= 0) continue;
    const directPaid = r2(getOrderEffectivePaidAmount(o) - o.voucherAllocatedAmount);
    if (directPaid <= 0.005) continue;
    const dt = o.paidAt ?? o.createdAt;
    const splits = Object.entries(o.paymentBreakdown || {});
    if (splits.length > 0) {
      const totalSplit = splits.reduce((s, [, v]) => s + v, 0);
      if (totalSplit > 0) {
        const ratio = directPaid / totalSplit;
        for (const [k, v] of splits) {
          if (resolveAccountIdForPaymentMode(k, activeAccounts) === account.id) {
            raw.push({
              date: dt,
              title: `${o.customerName} (${getOrderDisplayInvoiceNumber(o)})`,
              subtitle: `POS Split Receipt · ${k}`,
              sourceType: 'order',
              delta: r2(v * ratio),
            });
          }
        }
        continue;
      }
    }
    if (resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts) === account.id) {
      raw.push({
        date: dt,
        title: `${o.customerName} (${getOrderDisplayInvoiceNumber(o)})`,
        subtitle: `Order Receipt · ${o.paymentMode || o.paymentStatus}`,
        sourceType: 'order',
        delta: directPaid,
      });
    }
  }

  if (linkPurchases) {
    for (const p of params.purchases ?? []) {
      if (p.isDeleted || p.paidAmount <= 0) continue;
      if (p.payments.length > 0) {
        for (const pay of p.payments) {
          if (pay.amount <= 0 || pay.voucherId) continue;
          if ((pay.accountId || 'acc_bank') === account.id) {
            raw.push({
              date: pay.date,
              title: `Purchase: ${p.supplierName} (${p.billNumber})`,
              subtitle: `Supplier Payment · ${pay.paymentMode}`,
              sourceType: 'purchase',
              delta: -pay.amount,
            });
          }
        }
      } else if ((p.accountId || 'acc_bank') === account.id) {
        raw.push({
          date: p.billDate,
          title: `Purchase: ${p.supplierName} (${p.billNumber})`,
          subtitle: `Supplier Payment · ${p.paymentMode}`,
          sourceType: 'purchase',
          delta: -p.paidAmount,
        });
      }
    }
  }

  for (const pv of params.paymentVouchers ?? []) {
    if (pv.isDeleted || pv.totalAmount <= 0) continue;
    if (pv.voucherType !== 'payment_in' && !linkPurchases) continue;
    const accId = pv.accountId || resolveAccountIdForPaymentMode(pv.paymentMode, activeAccounts);
    if (accId !== account.id) continue;
    raw.push({
      date: pv.date,
      title: `${pv.voucherType === 'payment_in' ? 'Payment-In' : 'Payment-Out'}: ${pv.partyName} (${pv.voucherNumber})`,
      subtitle: `${pv.paymentMode}${pv.allocations.length > 0 ? ` · ${pv.allocations.length} bill(s)` : ''}`,
      sourceType: pv.voucherType,
      delta: pv.voucherType === 'payment_in' ? pv.totalAmount : -pv.totalAmount,
    });
  }

  for (const adv of params.staffAdvances ?? []) {
    if (adv.isDeleted || !adv.linkToAccounts || adv.amount <= 0) continue;
    if ((adv.accountId || 'acc_cash') !== account.id) continue;
    raw.push({
      date: adv.date,
      title: `${adv.type === 'given' ? 'Advance Given' : 'Advance Recovered'}: ${adv.staffName}`,
      subtitle: `Staff Advance · ${adv.paymentMode}`,
      sourceType: adv.type === 'given' ? 'staff_advance_given' : 'staff_advance_recovered',
      delta: adv.type === 'given' ? -adv.amount : adv.amount,
    });
  }

  for (const run of params.payrollRuns ?? []) {
    if (run.isDeleted || run.status !== 'Paid' || !run.linkToAccounts || run.netPayable <= 0) continue;
    if ((run.accountId || 'acc_bank') !== account.id) continue;
    raw.push({
      date: run.paidAt ?? run.createdAt,
      title: `Salary Paid: ${run.staffName} (${run.monthKey})`,
      subtitle: `Staff Payroll · ${run.paymentMode}`,
      sourceType: 'payroll_paid',
      delta: -run.netPayable,
    });
  }

  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || !n.settledViaCash || n.totalAmount <= 0) continue;
    if ((n.accountId || 'acc_bank') !== account.id) continue;
    raw.push({
      date: n.date,
      title: `${n.noteType === 'credit_note' ? 'Credit Note Refund' : 'Debit Note Refund'}: ${n.partyName} (${n.noteNumber})`,
      subtitle: `${n.reason} · ${n.paymentMode}`,
      sourceType: n.noteType === 'credit_note' ? 'credit_note_refund' : 'debit_note_refund',
      delta: n.noteType === 'credit_note' ? -n.totalAmount : n.totalAmount,
    });
  }

  for (const e of params.entries) {
    if (e.isDeleted) continue;
    if (e.type === 'income' && e.accountId === account.id) {
      raw.push({
        date: e.date,
        title: e.title || e.category,
        subtitle: `${e.category}${e.partyName ? ` · ${e.partyName}` : ''}`,
        sourceType: 'income',
        delta: e.amount,
      });
    } else if (e.type === 'expense' && e.accountId === account.id) {
      raw.push({
        date: e.date,
        title: e.title || e.category,
        subtitle: `${e.category}${e.partyName ? ` · ${e.partyName}` : ''}`,
        sourceType: 'expense',
        delta: -e.amount,
      });
    } else if (e.type === 'contra') {
      if (e.accountId === account.id) {
        const targetName = accNames[e.toAccountId] ?? 'Account';
        raw.push({
          date: e.date,
          title: e.title || `Transfer to ${targetName}`,
          subtitle: `Contra Out → ${targetName}`,
          sourceType: 'contra_out',
          delta: -e.amount,
        });
      }
      if (e.toAccountId === account.id) {
        const srcName = accNames[e.accountId] ?? 'Account';
        raw.push({
          date: e.date,
          title: e.title || `Transfer from ${srcName}`,
          subtitle: `Contra In ← ${srcName}`,
          sourceType: 'contra_in',
          delta: e.amount,
        });
      }
    }
  }

  raw.sort((a, b) => a.date.getTime() - b.date.getTime());
  let bal = account.openingBalance;
  const rows: PassbookRow[] = [];
  for (const r of raw) {
    bal = r2(bal + r.delta);
    rows.push({ ...r, runningBalance: bal });
  }
  return rows.reverse();
}

export function buildPnlSummary(params: {
  orders: OrderModel[];
  entries: LedgerEntry[];
  purchases?: PurchaseModel[];
  products?: ProductModel[];
  rawMaterials?: RawMaterialModel[];
  stockMovements?: StockMovementModel[];
  payrollRuns?: PayrollRunModel[];
  creditDebitNotes?: CreditDebitNoteModel[];
  start?: Date | null;
  end?: Date | null;
}): PnlSummary {
  let billableCount = 0;
  let promoCount = 0;
  let rtoCount = 0;
  let salesTaxable = 0;
  let salesGst = 0;
  let salesBilledTotal = 0;
  let salesCollected = 0;
  let salesPending = 0;
  let rtoLoss = 0;

  for (const o of params.orders) {
    if (o.isDeleted || !isWithinDateRange(o.createdAt, params.start, params.end)) continue;
    if (o.isPromotional) {
      promoCount++;
      continue;
    }
    if (o.isRto) {
      rtoCount++;
      rtoLoss = r2(rtoLoss + o.rtoLossCharge);
      continue;
    }
    billableCount++;
    const taxable = o.taxableSubtotal > 0 ? o.taxableSubtotal : r2(o.totalAmount - o.totalTax);
    salesTaxable = r2(salesTaxable + taxable);
    salesGst = r2(salesGst + o.totalTax);
    salesBilledTotal = r2(salesBilledTotal + o.totalAmount);
    salesCollected = r2(salesCollected + getOrderEffectivePaidAmount(o));
    salesPending = r2(salesPending + getOrderBalanceDue(o));
  }

  let creditNotesTaxable = 0;
  let debitNotesTaxable = 0;
  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || !isWithinDateRange(n.date, params.start, params.end)) continue;
    if (n.noteType === 'credit_note') creditNotesTaxable = r2(creditNotesTaxable + n.subtotalTaxable);
    else debitNotesTaxable = r2(debitNotesTaxable + n.subtotalTaxable);
  }

  let otherIncome = 0;
  let totalExpenses = 0;
  let expenseGstInput = 0;
  const expCats: Record<string, number> = {};
  const incCats: Record<string, number> = {};

  for (const e of params.entries) {
    if (e.isDeleted || e.type === 'contra' || !isWithinDateRange(e.date, params.start, params.end)) continue;
    if (e.type === 'income') {
      otherIncome = r2(otherIncome + e.amount);
      incCats[e.category] = r2((incCats[e.category] ?? 0) + e.amount);
    } else if (e.type === 'expense') {
      totalExpenses = r2(totalExpenses + e.amount);
      expenseGstInput = r2(expenseGstInput + e.gstAmount);
      expCats[e.category] = r2((expCats[e.category] ?? 0) + e.amount);
    }
  }

  let purchasesTaxable = 0;
  let purchaseGstItc = 0;
  for (const p of params.purchases ?? []) {
    if (p.isDeleted || !isWithinDateRange(p.billDate, params.start, params.end)) continue;
    purchasesTaxable = r2(purchasesTaxable + p.subtotalTaxable + p.otherCharges);
    if (p.isEligibleItc) {
      purchaseGstItc = r2(purchaseGstItc + p.cgstTotal + p.sgstTotal + p.igstTotal);
    }
  }

  let staffPayrollExpense = 0;
  for (const run of params.payrollRuns ?? []) {
    if (run.isDeleted || run.status !== 'Paid' || !run.linkToAccounts) continue;
    const dt = run.paidAt ?? run.createdAt;
    if (!isWithinDateRange(dt, params.start, params.end)) continue;
    staffPayrollExpense = r2(staffPayrollExpense + run.earnedSalary);
  }

  const inv = buildInventorySummary({
    rawMaterials: params.rawMaterials ?? [],
    products: params.products ?? [],
    orders: params.orders,
    movements: params.stockMovements ?? [],
    promoStart: params.start,
    promoEnd: params.end,
  });

  const netSalesTaxable = r2(salesTaxable - creditNotesTaxable);
  const netPurchasesTaxable = r2(purchasesTaxable - debitNotesTaxable);
  const totalOperatingRevenue = r2(netSalesTaxable + otherIncome);
  const estimatedNetProfit = r2(
    totalOperatingRevenue -
      netPurchasesTaxable -
      totalExpenses -
      inv.promoSampleCost -
      staffPayrollExpense -
      rtoLoss,
  );
  const cashSurplusCollected = r2(
    salesCollected + otherIncome - totalExpenses - staffPayrollExpense,
  );

  return {
    billableOrdersCount: billableCount,
    promoOrdersCount: promoCount,
    rtoOrdersCount: rtoCount,
    salesTaxable,
    salesGst,
    salesBilledTotal,
    salesCollected,
    salesPending,
    creditNotesTaxable,
    debitNotesTaxable,
    rtoLogisticsLoss: rtoLoss,
    otherIncome,
    purchasesTaxable,
    purchaseGstItc,
    totalExpenses,
    expenseGstInput,
    promoSampleCost: inv.promoSampleCost,
    staffPayrollExpense,
    rawInventoryValue: inv.rawStockValue,
    finishedInventoryValue: inv.finishedStockValue,
    expenseByCategory: expCats,
    incomeByCategory: incCats,
    netSalesTaxable,
    netPurchasesTaxable,
    totalOperatingRevenue,
    estimatedNetProfit,
    cashSurplusCollected,
    totalInventoryValue: inv.totalInventoryValue,
  };
}

export function buildStaffSummaries(params: {
  staff: StaffModel[];
  advances: StaffAdvanceModel[];
  payrollRuns: PayrollRunModel[];
}): StaffSummary[] {
  const activeStaff = params.staff.filter((s) => !s.isDeleted);
  const activeAdv = params.advances.filter((a) => !a.isDeleted);
  const activeRuns = params.payrollRuns.filter((r) => !r.isDeleted);

  return activeStaff.map((member) => {
    let given = 0;
    let recovered = 0;
    for (const a of activeAdv) {
      if (a.staffId !== member.id) continue;
      if (a.type === 'given') given = r2(given + a.amount);
      else recovered = r2(recovered + a.amount);
    }
    let advDeducted = 0;
    let salaryPaid = 0;
    for (const r of activeRuns) {
      if (r.staffId !== member.id) continue;
      advDeducted = r2(advDeducted + r.advanceDeducted);
      if (r.status === 'Paid') salaryPaid = r2(salaryPaid + r.earnedSalary);
    }
    const pending = r2(given - recovered - advDeducted);
    return {
      staff: member,
      advancesGiven: given,
      advancesRecovered: recovered,
      payrollAdvanceDeducted: advDeducted,
      pendingAdvanceBalance: pending > 0 ? pending : 0,
      totalSalaryPaid: salaryPaid,
    };
  });
}

export function buildSupplierSummaries(params: {
  suppliers: SupplierModel[];
  purchases: PurchaseModel[];
  creditDebitNotes?: CreditDebitNoteModel[];
}): SupplierPayableSummary[] {
  const activeSuppliers = params.suppliers.filter((s) => !s.isDeleted);
  const activePurchases = params.purchases.filter((p) => !p.isDeleted);
  const activeDebitNotes = (params.creditDebitNotes ?? []).filter(
    (n) => !n.isDeleted && n.noteType === 'debit_note' && !n.settledViaCash,
  );
  return activeSuppliers
    .map((sup) => {
      const supLower = sup.name.trim().toLowerCase();
      const matched = activePurchases.filter(
        (p) =>
          (p.supplierId && p.supplierId === sup.id) ||
          (!p.supplierId && p.supplierName.trim().toLowerCase() === supLower),
      );
      const billed = r2(matched.reduce((s, p) => s + p.grandTotal, 0));
      const paid = r2(matched.reduce((s, p) => s + p.paidAmount, 0));
      const debitNotes = r2(
        activeDebitNotes
          .filter((n) => n.partyName.trim().toLowerCase() === supLower)
          .reduce((s, n) => s + n.totalAmount, 0),
      );
      const balance = r2(sup.openingPayable + billed - paid - debitNotes);
      return {
        supplier: sup,
        billCount: matched.length,
        totalBilled: billed,
        totalPaid: paid,
        balanceDue: balance > 0 ? balance : 0,
      };
    })
    .sort((a, b) => b.balanceDue - a.balanceDue);
}

export function buildPurchaseItcSummary(params: {
  purchases: PurchaseModel[];
  start?: Date | null;
  end?: Date | null;
}): PurchaseItcSummary {
  let billCount = 0;
  let totalTaxable = 0;
  let cgst = 0;
  let sgst = 0;
  let igst = 0;
  let totalItc = 0;
  let totalBilled = 0;
  let totalPaid = 0;
  let totalPayable = 0;
  const eligible: PurchaseModel[] = [];

  for (const p of params.purchases) {
    if (p.isDeleted || !isWithinDateRange(p.billDate, params.start, params.end)) continue;
    billCount++;
    totalBilled = r2(totalBilled + p.grandTotal);
    totalPaid = r2(totalPaid + p.paidAmount);
    totalPayable = r2(totalPayable + Math.max(0, p.grandTotal - p.paidAmount));
    if (p.isEligibleItc) {
      eligible.push(p);
      totalTaxable = r2(totalTaxable + p.subtotalTaxable);
      cgst = r2(cgst + p.cgstTotal);
      sgst = r2(sgst + p.sgstTotal);
      igst = r2(igst + p.igstTotal);
      totalItc = r2(totalItc + p.cgstTotal + p.sgstTotal + p.igstTotal);
    }
  }
  return {
    billCount,
    itcBillCount: eligible.length,
    totalTaxable,
    cgstItc: cgst,
    sgstItc: sgst,
    igstItc: igst,
    totalItc,
    totalBilled,
    totalPaid,
    totalPayable,
    eligibleBills: eligible,
  };
}

export function buildGstr1Summary(params: {
  orders: OrderModel[];
  products: ProductModel[];
  profile: BusinessProfile;
  creditDebitNotes?: CreditDebitNoteModel[];
  start?: Date | null;
  end?: Date | null;
}): Gstr1Summary {
  const prodById = new Map(params.products.map((p) => [p.id, p]));
  const prodByName = new Map(params.products.map((p) => [p.name.trim().toLowerCase(), p]));
  const b2b: Gstr1InvoiceRow[] = [];
  const b2c: Gstr1InvoiceRow[] = [];
  const stateBuckets = new Map<string, Gstr1StateSummary>();
  const hsnBuckets = new Map<string, Gstr1HsnSummary>();
  let promoExcluded = 0;
  let totalTaxable = 0;
  let totalCgst = 0;
  let totalSgst = 0;
  let totalIgst = 0;
  let totalInvVal = 0;

  for (const o of params.orders) {
    if (o.isDeleted || !isWithinDateRange(o.createdAt, params.start, params.end)) continue;
    if (o.isPromotional || o.isRto) {
      promoExcluded++;
      continue;
    }
    const verifiedInter = verifyInterStateSupply({
      businessState: params.profile.businessState,
      businessStateCode: params.profile.businessStateCode,
      businessPincode: params.profile.businessPincode,
      customerState: o.placeOfSupply,
      customerPincode: o.pincode,
    });
    const isInterState = verifiedInter ?? o.isInterState;
    const placeOfSupply =
      o.placeOfSupply.trim() || params.profile.businessState.trim() || 'Local / Intra-State';

    let invTaxable = 0;
    let invTax = 0;
    const discountFactor =
      o.subtotal > 0 ? Math.max(0, Math.min(o.subtotal, o.subtotal - o.discountAmount)) / o.subtotal : 1;

    for (const item of o.items) {
      const prod = prodById.get(item.productId) ?? prodByName.get(item.productName.trim().toLowerCase());
      const hsn = item.hsnCode.trim() || prod?.hsnCode.trim() || '-';
      const gstRate = item.gstPercent > 0 ? item.gstPercent : prod?.gstPercent ?? 0;
      const inclusive = item.gstPercent > 0 ? item.gstInclusive : prod?.gstInclusive ?? true;
      const lineAfterDisc = r2(orderItemLineSubtotal(item) * discountFactor);
      let taxable: number;
      let tax: number;
      if (item.taxableAmount > 0 || item.taxAmount > 0) {
        taxable = item.taxableAmount;
        tax = item.taxAmount;
      } else if (gstRate > 0) {
        if (inclusive) {
          taxable = r2(lineAfterDisc / (1 + gstRate / 100));
          tax = r2(lineAfterDisc - taxable);
        } else {
          taxable = lineAfterDisc;
          tax = r2(taxable * (gstRate / 100));
        }
      } else {
        taxable = lineAfterDisc;
        tax = 0;
      }
      invTaxable = r2(invTaxable + taxable);
      invTax = r2(invTax + tax);

      const itemCgst = isInterState ? 0 : r2(tax / 2);
      const itemSgst = isInterState ? 0 : r2(tax - itemCgst);
      const itemIgst = isInterState ? tax : 0;
      const hsnKey = `${hsn}|${gstRate.toFixed(1)}`;
      const prevHsn = hsnBuckets.get(hsnKey);
      hsnBuckets.set(hsnKey, {
        hsnCode: hsn,
        gstRate,
        totalQty: (prevHsn?.totalQty ?? 0) + item.quantity,
        taxableValue: r2((prevHsn?.taxableValue ?? 0) + taxable),
        cgst: r2((prevHsn?.cgst ?? 0) + itemCgst),
        sgst: r2((prevHsn?.sgst ?? 0) + itemSgst),
        igst: r2((prevHsn?.igst ?? 0) + itemIgst),
      });
    }

    if (o.taxableSubtotal > 0) invTaxable = o.taxableSubtotal;
    if (o.totalTax > 0) invTax = o.totalTax;
    if (invTaxable === 0 && o.items.length === 0 && o.totalAmount > 0) {
      invTaxable = r2(o.totalAmount - invTax);
    }

    const cgst = isInterState ? 0 : r2(invTax / 2);
    const sgst = isInterState ? 0 : r2(invTax - cgst);
    const igst = isInterState ? invTax : 0;
    const isB2b = o.customerGstin.trim().length > 0;
    const row: Gstr1InvoiceRow = {
      order: o,
      isB2b,
      isInterState,
      placeOfSupply,
      taxableValue: invTaxable,
      cgst,
      sgst,
      igst,
      totalTax: invTax,
      invoiceTotal: o.totalAmount,
    };
    if (isB2b) {
      b2b.push(row);
    } else {
      b2c.push(row);
      const stKey = `${placeOfSupply.toLowerCase()}|${isInterState}`;
      const prev = stateBuckets.get(stKey);
      stateBuckets.set(stKey, {
        state: placeOfSupply,
        isInterState,
        invoiceCount: (prev?.invoiceCount ?? 0) + 1,
        taxableValue: r2((prev?.taxableValue ?? 0) + invTaxable),
        cgst: r2((prev?.cgst ?? 0) + cgst),
        sgst: r2((prev?.sgst ?? 0) + sgst),
        igst: r2((prev?.igst ?? 0) + igst),
        invoiceTotal: r2((prev?.invoiceTotal ?? 0) + o.totalAmount),
      });
    }

    totalTaxable = r2(totalTaxable + invTaxable);
    totalCgst = r2(totalCgst + cgst);
    totalSgst = r2(totalSgst + sgst);
    totalIgst = r2(totalIgst + igst);
    totalInvVal = r2(totalInvVal + o.totalAmount);
  }

  const activeCreditNotes: CreditDebitNoteModel[] = [];
  let cnTaxable = 0;
  let cnCgst = 0;
  let cnSgst = 0;
  let cnIgst = 0;
  let cnTotal = 0;
  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || n.noteType !== 'credit_note' || !isWithinDateRange(n.date, params.start, params.end)) {
      continue;
    }
    activeCreditNotes.push(n);
    cnTaxable = r2(cnTaxable + n.subtotalTaxable);
    cnCgst = r2(cnCgst + n.cgstTotal);
    cnSgst = r2(cnSgst + n.sgstTotal);
    cnIgst = r2(cnIgst + n.igstTotal);
    cnTotal = r2(cnTotal + n.totalAmount);
  }

  const cnTax = r2(cnCgst + cnSgst + cnIgst);
  return {
    b2bInvoices: b2b,
    b2cInvoices: b2c,
    b2cByState: [...stateBuckets.values()].sort((a, b) => b.invoiceTotal - a.invoiceTotal),
    hsnSummary: [...hsnBuckets.values()].sort((a, b) => b.taxableValue - a.taxableValue),
    creditNotes: activeCreditNotes,
    promoExcludedCount: promoExcluded,
    totalTaxable,
    totalCgst,
    totalSgst,
    totalIgst,
    totalInvoiceValue: totalInvVal,
    creditNoteTaxable: cnTaxable,
    creditNoteCgst: cnCgst,
    creditNoteSgst: cnSgst,
    creditNoteIgst: cnIgst,
    creditNoteTotal: cnTotal,
    totalOutputTax: r2(totalCgst + totalSgst + totalIgst - cnTax),
    netTaxableValue: r2(totalTaxable - cnTaxable),
    netInvoiceValue: r2(totalInvVal - cnTotal),
  };
}

export function buildGstr3bSummary(params: {
  gstr1: Gstr1Summary;
  pnl: PnlSummary;
  itc: PurchaseItcSummary;
  creditDebitNotes?: CreditDebitNoteModel[];
  start?: Date | null;
  end?: Date | null;
  includePurchaseItc?: boolean;
  isRegularGst?: boolean;
}): Gstr3bSummary {
  const isRegular = params.isRegularGst ?? true;
  const includePurchaseItc = params.includePurchaseItc ?? true;
  let dnCgst = 0;
  let dnSgst = 0;
  let dnIgst = 0;
  let dnTotal = 0;
  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || n.noteType !== 'debit_note') continue;
    if (!isWithinDateRange(n.date, params.start, params.end)) continue;
    dnCgst = r2(dnCgst + n.cgstTotal);
    dnSgst = r2(dnSgst + n.sgstTotal);
    dnIgst = r2(dnIgst + n.igstTotal);
    dnTotal = r2(dnTotal + n.cgstTotal + n.sgstTotal + n.igstTotal);
  }
  const pCgst = isRegular && includePurchaseItc ? Math.max(0, r2(params.itc.cgstItc - dnCgst)) : 0;
  const pSgst = isRegular && includePurchaseItc ? Math.max(0, r2(params.itc.sgstItc - dnSgst)) : 0;
  const pIgst = isRegular && includePurchaseItc ? Math.max(0, r2(params.itc.igstItc - dnIgst)) : 0;
  const pTotal = isRegular && includePurchaseItc ? Math.max(0, r2(params.itc.totalItc - dnTotal)) : 0;
  const expInput = isRegular ? params.pnl.expenseGstInput : 0;
  const totalItc = r2(pTotal + expInput);
  const rawNet = r2(params.gstr1.totalOutputTax - totalItc);
  return {
    isRegularGst: isRegular,
    outputCgst: r2(params.gstr1.totalCgst - params.gstr1.creditNoteCgst),
    outputSgst: r2(params.gstr1.totalSgst - params.gstr1.creditNoteSgst),
    outputIgst: r2(params.gstr1.totalIgst - params.gstr1.creditNoteIgst),
    outputTotal: params.gstr1.totalOutputTax,
    purchaseItcCgst: pCgst,
    purchaseItcSgst: pSgst,
    purchaseItcIgst: pIgst,
    purchaseItcTotal: pTotal,
    expenseGstInput: expInput,
    totalEligibleItc: totalItc,
    netTaxPayable: rawNet > 0 ? rawNet : 0,
    itcCarryForward: rawNet < 0 ? r2(-rawNet) : 0,
  };
}

export function buildBalanceSheetSummary(params: {
  accounts: CashAccount[];
  orders: OrderModel[];
  entries: LedgerEntry[];
  suppliers: SupplierModel[];
  purchases: PurchaseModel[];
  products: ProductModel[];
  rawMaterials: RawMaterialModel[];
  stockMovements: StockMovementModel[];
  staff: StaffModel[];
  staffAdvances: StaffAdvanceModel[];
  payrollRuns: PayrollRunModel[];
  profile: BusinessProfile;
  creditDebitNotes?: CreditDebitNoteModel[];
  paymentVouchers?: PaymentVoucherModel[];
  gstr3b?: Gstr3bSummary;
}): BalanceSheetSummary {
  const accSummaries = buildAccountSummaries({
    accounts: params.accounts,
    orders: params.orders,
    entries: params.entries,
    purchases: params.purchases,
    linkPurchasePayments: params.profile.autoLinkPurchaseToCashBank,
    staffAdvances: params.staffAdvances,
    payrollRuns: params.payrollRuns,
    creditDebitNotes: params.creditDebitNotes,
    paymentVouchers: params.paymentVouchers,
  });
  const cashAndBankTotal = r2(accSummaries.reduce((s, a) => s + a.currentBalance, 0));

  let receivables = 0;
  for (const o of params.orders) {
    if (o.isDeleted || o.isPromotional || o.isRto) continue;
    const due = getOrderBalanceDue(o);
    if (due > 0) receivables = r2(receivables + due);
  }
  for (const n of params.creditDebitNotes ?? []) {
    if (n.isDeleted || n.noteType !== 'credit_note' || n.settledViaCash) continue;
    receivables = r2(receivables - n.totalAmount);
  }
  if (receivables < 0) receivables = 0;

  const inv = buildInventorySummary({
    rawMaterials: params.rawMaterials,
    products: params.products,
    orders: params.orders,
    movements: params.stockMovements,
  });

  const staffSummaries = buildStaffSummaries({
    staff: params.staff,
    advances: params.staffAdvances,
    payrollRuns: params.payrollRuns,
  });
  const advReceivable = r2(staffSummaries.reduce((s, st) => s + st.pendingAdvanceBalance, 0));

  const supSummaries = buildSupplierSummaries({
    suppliers: params.suppliers,
    purchases: params.purchases,
    creditDebitNotes: params.creditDebitNotes,
  });
  let payables = r2(supSummaries.reduce((s, x) => s + (x.balanceDue > 0 ? x.balanceDue : 0), 0));
  const matchedSupIds = new Set(params.suppliers.filter((s) => !s.isDeleted).map((s) => s.id));
  const matchedSupNames = new Set(
    params.suppliers.filter((s) => !s.isDeleted).map((s) => s.name.trim().toLowerCase()),
  );
  for (const p of params.purchases) {
    if (p.isDeleted) continue;
    const due = Math.max(0, r2(p.grandTotal - p.paidAmount));
    if (due <= 0) continue;
    const matched =
      (p.supplierId && matchedSupIds.has(p.supplierId)) ||
      (!p.supplierId && matchedSupNames.has(p.supplierName.trim().toLowerCase()));
    if (!matched) payables = r2(payables + due);
  }

  let unpaidPayroll = 0;
  for (const r of params.payrollRuns) {
    if (r.isDeleted || r.status === 'Paid' || r.netPayable <= 0) continue;
    unpaidPayroll = r2(unpaidPayroll + r.netPayable);
  }

  const gstr3b =
    params.gstr3b ??
    buildGstr3bSummary({
      gstr1: buildGstr1Summary({
        orders: params.orders,
        products: params.products,
        profile: params.profile,
        creditDebitNotes: params.creditDebitNotes,
      }),
      pnl: buildPnlSummary({
        orders: params.orders,
        entries: params.entries,
        purchases: params.purchases,
        products: params.products,
        rawMaterials: params.rawMaterials,
        stockMovements: params.stockMovements,
        payrollRuns: params.payrollRuns,
        creditDebitNotes: params.creditDebitNotes,
      }),
      itc: buildPurchaseItcSummary({ purchases: params.purchases }),
      creditDebitNotes: params.creditDebitNotes,
      includePurchaseItc: params.profile.autoIncludePurchaseItcInGstr3b,
      isRegularGst: params.profile.gstRegime !== 'composition',
    });

  const totalAssets = r2(
    cashAndBankTotal + receivables + inv.totalInventoryValue + advReceivable + gstr3b.itcCarryForward,
  );
  const totalLiabilities = r2(payables + unpaidPayroll + gstr3b.netTaxPayable);
  return {
    cashAndBankTotal,
    customerReceivables: receivables,
    rawInventoryValue: inv.rawStockValue,
    finishedInventoryValue: inv.finishedStockValue,
    staffAdvancesReceivable: advReceivable,
    gstItcCredit: gstr3b.itcCarryForward,
    supplierPayables: payables,
    unpaidPayrollLiability: unpaidPayroll,
    gstPayableLiability: gstr3b.netTaxPayable,
    totalInventoryValue: inv.totalInventoryValue,
    totalAssets,
    totalLiabilities,
    netEquitySurplus: r2(totalAssets - totalLiabilities),
  };
}

export function buildGstr1Json(params: {
  summary: Gstr1Summary;
  profile: BusinessProfile;
  fp?: string;
}): string {
  const now = new Date();
  const resolvedFp =
    params.fp?.trim() || `${String(now.getMonth() + 1).padStart(2, '0')}${now.getFullYear()}`;
  const b2bByGstin: Record<string, unknown[]> = {};
  for (const r of params.summary.b2bInvoices) {
    const ctin = r.order.customerGstin.trim().toUpperCase();
    const d = r.order.createdAt;
    const idt = `${String(d.getDate()).padStart(2, '0')}-${String(d.getMonth() + 1).padStart(
      2,
      '0',
    )}-${d.getFullYear()}`;
    const posCode =
      stateCodeForState(r.placeOfSupply) ??
      (params.profile.businessStateCode || '32');
    const firstRate =
      r.order.items.length > 0
        ? r.order.items[0].gstPercent
        : r.taxableValue > 0
          ? r2((r.totalTax / r.taxableValue) * 100)
          : 0;
    b2bByGstin[ctin] = b2bByGstin[ctin] ?? [];
    b2bByGstin[ctin].push({
      inum: getOrderDisplayInvoiceNumber(r.order),
      idt,
      val: r2(r.invoiceTotal),
      pos: posCode,
      rchrg: 'N',
      inv_typ: 'R',
      itms: [
        {
          num: 1,
          itm_det: {
            rt: firstRate,
            txval: r2(r.taxableValue),
            iamt: r2(r.igst),
            camt: r2(r.cgst),
            samt: r2(r.sgst),
            csamt: 0,
          },
        },
      ],
    });
  }
  const b2csRows = params.summary.b2cByState.map((st) => {
    const posCode = stateCodeForState(st.state) ?? (params.profile.businessStateCode || '32');
    const totalTax = st.cgst + st.sgst + st.igst;
    const rate = st.taxableValue > 0 ? r2((totalTax / st.taxableValue) * 100) : 0;
    return {
      sply_ty: st.isInterState ? 'INTER' : 'INTRA',
      pos: posCode,
      typ: 'OE',
      rt: rate,
      txval: r2(st.taxableValue),
      iamt: r2(st.igst),
      camt: r2(st.cgst),
      samt: r2(st.sgst),
      csamt: 0,
    };
  });
  const hsnData = params.summary.hsnSummary.map((h, i) => ({
    num: i + 1,
    hsn_sc: h.hsnCode === '-' ? '2103' : h.hsnCode,
    uqc: 'NOS',
    qty: h.totalQty,
    rt: h.gstRate,
    val: r2(h.taxableValue + h.cgst + h.sgst + h.igst),
    txval: r2(h.taxableValue),
    iamt: r2(h.igst),
    camt: r2(h.cgst),
    samt: r2(h.sgst),
    csamt: 0,
  }));
  return JSON.stringify(
    {
      gstin: params.profile.gstin.trim().toUpperCase(),
      legal_name: params.profile.legalName.trim() || params.profile.brandName,
      fp: resolvedFp,
      gt: r2(params.summary.netInvoiceValue),
      cur_gt: r2(params.summary.netInvoiceValue),
      b2b: Object.entries(b2bByGstin).map(([ctin, inv]) => ({ ctin, inv })),
      b2cs: b2csRows,
      hsn: { data: hsnData },
      doc_issue: {
        total_invoices: params.summary.b2bInvoices.length + params.summary.b2cInvoices.length,
        credit_notes: params.summary.creditNotes.length,
        promo_excluded: params.summary.promoExcludedCount,
      },
    },
    null,
    2,
  );
}

export function buildCustomerReceivablesAging(params: {
  customers: CustomerModel[];
  orders: OrderModel[];
  creditNotes?: CreditDebitNoteModel[];
  asOfDate?: Date;
}): CustomerCreditAgingRow[] {
  const now = params.asOfDate ?? new Date();
  const activeCustomers = params.customers.filter((c) => !c.isDeleted);
  const activeCreditNotes = (params.creditNotes ?? []).filter(
    (n) => !n.isDeleted && n.noteType === 'credit_note' && !n.settledViaCash,
  );
  return activeCustomers
    .map((c) => {
      const normName = c.name.trim().toLowerCase();
      const normPhone = c.phone.replace(/[^0-9]/g, '');
      const dueOrders = params.orders.filter((o) => {
        if (o.isDeleted || o.isPromotional || o.isRto || getOrderBalanceDue(o) <= 0) return false;
        const oPhone = o.phone.replace(/[^0-9]/g, '');
        if (normPhone.length >= 10 && oPhone.length >= 10 && oPhone.endsWith(normPhone.slice(-10))) {
          return true;
        }
        return o.customerName.trim().toLowerCase() === normName;
      });
      let b0 = 0;
      let b31 = 0;
      let b61 = 0;
      let maxDays = 0;
      for (const o of dueOrders) {
        const due = getOrderBalanceDue(o);
        const days = Math.floor((now.getTime() - o.createdAt.getTime()) / 86400000);
        if (days > maxDays) maxDays = days;
        if (days <= 30) b0 = r2(b0 + due);
        else if (days <= 60) b31 = r2(b31 + due);
        else b61 = r2(b61 + due);
      }
      const cnAdj = r2(
        activeCreditNotes
          .filter((n) => n.partyName.trim().toLowerCase() === normName)
          .reduce((s, n) => s + n.totalAmount, 0),
      );
      const netDue = Math.max(0, r2(b0 + b31 + b61 - cnAdj));
      return {
        customer: c,
        unpaidCount: dueOrders.length,
        bucket0To30: b0,
        bucket31To60: b31,
        bucket61Plus: b61,
        creditNoteAdjusted: cnAdj,
        totalDue: netDue,
        maxOverdueDays: maxDays,
        overLimit: c.creditLimit > 0 && netDue > c.creditLimit,
      };
    })
    .sort((a, b) => b.totalDue - a.totalDue);
}

export function buildSupplierPayablesAging(params: {
  suppliers: SupplierModel[];
  purchases: PurchaseModel[];
  debitNotes?: CreditDebitNoteModel[];
  asOfDate?: Date;
}): SupplierPayableAgingRow[] {
  const now = params.asOfDate ?? new Date();
  const activeSups = params.suppliers.filter((s) => !s.isDeleted);
  const activeDebit = (params.debitNotes ?? []).filter(
    (n) => !n.isDeleted && n.noteType === 'debit_note' && !n.settledViaCash,
  );
  return activeSups
    .map((s) => {
      const normName = s.name.trim().toLowerCase();
      const matched = params.purchases.filter((p) => {
        if (p.isDeleted || p.grandTotal - p.paidAmount <= 0.01) return false;
        return (
          (p.supplierId && p.supplierId === s.id) ||
          (!p.supplierId && p.supplierName.trim().toLowerCase() === normName)
        );
      });
      let b0 = 0;
      let b31 = 0;
      let b61 = s.openingPayable > 0 ? s.openingPayable : 0;
      for (const p of matched) {
        const due = Math.max(0, r2(p.grandTotal - p.paidAmount));
        const days = Math.floor((now.getTime() - p.billDate.getTime()) / 86400000);
        if (days <= 30) b0 = r2(b0 + due);
        else if (days <= 60) b31 = r2(b31 + due);
        else b61 = r2(b61 + due);
      }
      const dnAdj = r2(
        activeDebit
          .filter((n) => n.partyName.trim().toLowerCase() === normName)
          .reduce((sum, n) => sum + n.totalAmount, 0),
      );
      return {
        supplier: s,
        unpaidCount: matched.length,
        bucket0To30: b0,
        bucket31To60: b31,
        bucket61Plus: b61,
        debitNoteAdjusted: dnAdj,
        totalDue: Math.max(0, r2(b0 + b31 + b61 - dnAdj)),
      };
    })
    .sort((a, b) => b.totalDue - a.totalDue);
}

export function buildCustomerStatementMovements(params: {
  customer: CustomerModel;
  orders: OrderModel[];
  creditNotes?: CreditDebitNoteModel[];
  paymentVouchers?: PaymentVoucherModel[];
  start?: Date | null;
  end?: Date | null;
}): PartyStatementRow[] {
  const normName = params.customer.name.trim().toLowerCase();
  const normPhone = params.customer.phone.replace(/[^0-9]/g, '');
  const matchesCust = (name: string, phone: string) => {
    const p = phone.replace(/[^0-9]/g, '');
    if (normPhone.length >= 10 && p.length >= 10 && p.endsWith(normPhone.slice(-10))) return true;
    return name.trim().toLowerCase() === normName;
  };
  const events: Array<{ date: Date; refNo: string; desc: string; debit: number; credit: number }> = [];
  for (const o of params.orders) {
    if (o.isDeleted || o.isPromotional || o.isRto || !matchesCust(o.customerName, o.phone)) continue;
    events.push({
      date: o.createdAt,
      refNo: getOrderDisplayInvoiceNumber(o),
      desc: `Sales Invoice (${o.status})`,
      debit: o.totalAmount,
      credit: 0,
    });
    const directPaid = r2(getOrderEffectivePaidAmount(o) - o.voucherAllocatedAmount);
    if (directPaid > 0.005) {
      events.push({
        date: o.paidAt ?? o.createdAt,
        refNo: getOrderDisplayInvoiceNumber(o),
        desc: `Payment Received (${o.paymentMode || o.paymentStatus})`,
        debit: 0,
        credit: directPaid,
      });
    }
  }
  for (const pv of params.paymentVouchers ?? []) {
    if (pv.isDeleted || pv.voucherType !== 'payment_in' || pv.totalAmount <= 0) continue;
    const match =
      (pv.partyId && pv.partyId === params.customer.id) || matchesCust(pv.partyName, pv.partyPhone);
    if (!match) continue;
    events.push({
      date: pv.date,
      refNo: pv.voucherNumber,
      desc: `Payment-In · ${pv.paymentMode}`,
      debit: 0,
      credit: pv.totalAmount,
    });
  }
  for (const n of params.creditNotes ?? []) {
    if (n.isDeleted || n.noteType !== 'credit_note') continue;
    if (n.partyName.trim().toLowerCase() !== normName) continue;
    events.push({
      date: n.date,
      refNo: n.noteNumber,
      desc: `Credit Note (${n.reason})`,
      debit: 0,
      credit: n.totalAmount,
    });
  }
  return finalizeStatement(events, params.start, params.end, false);
}

export function buildSupplierStatementMovements(params: {
  supplier: SupplierModel;
  purchases: PurchaseModel[];
  debitNotes?: CreditDebitNoteModel[];
  paymentVouchers?: PaymentVoucherModel[];
  start?: Date | null;
  end?: Date | null;
}): PartyStatementRow[] {
  const normName = params.supplier.name.trim().toLowerCase();
  const normPhone = params.supplier.phone.replace(/[^0-9]/g, '');
  const matchesSup = (id: string, name: string, phone: string) => {
    if (id && id === params.supplier.id) return true;
    const p = phone.replace(/[^0-9]/g, '');
    if (normPhone.length >= 10 && p.length >= 10 && p.endsWith(normPhone.slice(-10))) return true;
    return name.trim().toLowerCase() === normName;
  };
  const events: Array<{ date: Date; refNo: string; desc: string; debit: number; credit: number }> = [];
  if (params.supplier.openingPayable > 0) {
    events.push({
      date: params.supplier.createdAt,
      refNo: 'OPENING',
      desc: 'Opening Payable Balance',
      debit: 0,
      credit: params.supplier.openingPayable,
    });
  }
  for (const p of params.purchases) {
    if (p.isDeleted) continue;
    const match =
      (p.supplierId && p.supplierId === params.supplier.id) ||
      (!p.supplierId && p.supplierName.trim().toLowerCase() === normName);
    if (!match) continue;
    events.push({
      date: p.billDate,
      refNo: p.billNumber,
      desc: 'Purchase Bill',
      debit: 0,
      credit: p.grandTotal,
    });
    if (p.payments.length > 0) {
      for (const pay of p.payments) {
        if (pay.voucherId || pay.amount <= 0) continue;
        events.push({
          date: pay.date,
          refNo: p.billNumber,
          desc: `Paid (${pay.paymentMode})`,
          debit: pay.amount,
          credit: 0,
        });
      }
    } else if (p.paidAmount > 0) {
      events.push({
        date: p.billDate,
        refNo: p.billNumber,
        desc: `Paid (${p.paymentMode})`,
        debit: p.paidAmount,
        credit: 0,
      });
    }
  }
  for (const pv of params.paymentVouchers ?? []) {
    if (pv.isDeleted || pv.voucherType !== 'payment_out' || pv.totalAmount <= 0) continue;
    if (!matchesSup(pv.partyId, pv.partyName, pv.partyPhone)) continue;
    events.push({
      date: pv.date,
      refNo: pv.voucherNumber,
      desc: `Payment-Out · ${pv.paymentMode}`,
      debit: pv.totalAmount,
      credit: 0,
    });
  }
  for (const n of params.debitNotes ?? []) {
    if (n.isDeleted || n.noteType !== 'debit_note') continue;
    if (n.partyName.trim().toLowerCase() !== normName) continue;
    events.push({
      date: n.date,
      refNo: n.noteNumber,
      desc: `Debit Note (${n.reason})`,
      debit: n.totalAmount,
      credit: 0,
    });
  }
  return finalizeStatement(events, params.start, params.end, true);
}

function finalizeStatement(
  events: Array<{ date: Date; refNo: string; desc: string; debit: number; credit: number }>,
  start?: Date | null,
  end?: Date | null,
  creditIsPositive: boolean = false,
): PartyStatementRow[] {
  events.sort((a, b) => a.date.getTime() - b.date.getTime());
  const startDay = start ? new Date(start.getFullYear(), start.getMonth(), start.getDate()) : null;
  const endDay = end ? new Date(end.getFullYear(), end.getMonth(), end.getDate(), 23, 59, 59, 999) : null;
  let running = 0;
  const out: PartyStatementRow[] = [];
  let openingEmitted = !startDay;

  for (const e of events) {
    const delta = creditIsPositive ? e.credit - e.debit : e.debit - e.credit;
    if (startDay && e.date < startDay) {
      running = r2(running + delta);
      continue;
    }
    if (!openingEmitted && startDay) {
      openingEmitted = true;
      if (Math.abs(running) > 0.005) {
        out.push({
          date: startDay,
          refNo: 'B/F',
          description: 'Opening Balance Brought Forward',
          debit: !creditIsPositive && running > 0 ? running : creditIsPositive && running < 0 ? -running : 0,
          credit: creditIsPositive && running > 0 ? running : !creditIsPositive && running < 0 ? -running : 0,
          runningBalance: running,
        });
      }
    }
    if (endDay && e.date > endDay) continue;
    running = r2(running + delta);
    out.push({
      date: e.date,
      refNo: e.refNo,
      description: e.desc,
      debit: e.debit,
      credit: e.credit,
      runningBalance: running,
    });
  }
  return out;
}

export function buildSkuProfitability(params: {
  orders: OrderModel[];
  products: ProductModel[];
  start?: Date | null;
  end?: Date | null;
}): SkuProfitabilityRow[] {
  const cogsLookup = new Map<string, number>();
  for (const p of params.products) {
    for (const pk of p.packs) {
      cogsLookup.set(`${p.id}__${pk.label.trim().toLowerCase()}`, pk.unitCogs);
    }
  }
  const acc = new Map<
    string,
    { productId: string; productName: string; packLabel: string; qty: number; sales: number; cogs: number }
  >();
  for (const o of params.orders) {
    if (o.isDeleted || o.isPromotional || o.isRto || !isWithinDateRange(o.createdAt, params.start, params.end)) continue;
    const discFactor =
      o.subtotal > 0 ? Math.max(0, Math.min(o.subtotal, o.subtotal - o.discountAmount)) / o.subtotal : 1;
    for (const item of o.items) {
      const key = `${item.productId}__${item.packLabel.trim().toLowerCase()}`;
      const unitCogs = cogsLookup.get(key) ?? 0;
      const itemSales = r2(orderItemLineSubtotal(item) * discFactor);
      const itemCogs = r2(item.quantity * unitCogs);
      const prev = acc.get(key);
      acc.set(key, {
        productId: item.productId,
        productName: item.productName,
        packLabel: item.packLabel,
        qty: (prev?.qty ?? 0) + item.quantity,
        sales: r2((prev?.sales ?? 0) + itemSales),
        cogs: r2((prev?.cogs ?? 0) + itemCogs),
      });
    }
  }
  return [...acc.values()]
    .map((e) => {
      const profit = r2(e.sales - e.cogs);
      const margin = e.sales > 0 ? r2((profit / e.sales) * 100) : 0;
      return {
        productId: e.productId,
        productName: e.productName,
        packLabel: e.packLabel,
        unitsSold: e.qty,
        grossSales: e.sales,
        totalCogs: e.cogs,
        grossProfit: profit,
        marginPercent: margin,
      };
    })
    .sort((a, b) => b.grossProfit - a.grossProfit);
}

export function buildPaymentModeSplit(params: {
  orders: OrderModel[];
  start?: Date | null;
  end?: Date | null;
}): PaymentChannelSplitRow[] {
  const counts: Record<string, number> = {};
  const totals: Record<string, number> = {};
  for (const o of params.orders) {
    if (o.isDeleted || o.isPromotional || o.isRto) continue;
    if (!isWithinDateRange(o.createdAt, params.start, params.end)) continue;
    const paid = getOrderEffectivePaidAmount(o);
    if (paid <= 0) continue;
    const mode = o.paymentMode.trim() || 'Unspecified';
    counts[mode] = (counts[mode] ?? 0) + 1;
    totals[mode] = r2((totals[mode] ?? 0) + paid);
  }
  return Object.entries(totals)
    .map(([mode, collectedAmount]) => ({ mode, orderCount: counts[mode] ?? 0, collectedAmount }))
    .sort((a, b) => b.collectedAmount - a.collectedAmount);
}

export function buildExpiryAndReorderAlerts(params: {
  batches: ProductionBatchModel[];
  rawMaterials: RawMaterialModel[];
  stockMovements: StockMovementModel[];
  alertDaysWindow?: number;
  asOfDate?: Date;
}): { expiryAlerts: BatchExpiryAlert[]; reorderSuggestions: ReorderSuggestion[] } {
  const now = params.asOfDate ?? new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const windowDays = params.alertDaysWindow ?? 30;
  const expiryAlerts: BatchExpiryAlert[] = [];
  for (const b of params.batches) {
    if (b.isDeleted || !b.expiryDate) continue;
    const expDay = new Date(b.expiryDate.getFullYear(), b.expiryDate.getMonth(), b.expiryDate.getDate());
    const diff = Math.round((expDay.getTime() - today.getTime()) / 86400000);
    if (diff <= windowDays) {
      expiryAlerts.push({ batch: b, daysRemaining: diff, isExpired: diff < 0 });
    }
  }
  expiryAlerts.sort((a, b) => a.daysRemaining - b.daysRemaining);

  const cutoff = new Date(now.getTime() - 30 * 86400000);
  const usage30d: Record<string, number> = {};
  for (const mv of params.stockMovements) {
    if (mv.itemType !== 'raw' || mv.direction !== 'OUT' || mv.date < cutoff) continue;
    usage30d[mv.itemId] = (usage30d[mv.itemId] ?? 0) + mv.qty;
  }

  const reorderSuggestions: ReorderSuggestion[] = [];
  for (const mat of params.rawMaterials) {
    if (mat.isDeleted) continue;
    const used = usage30d[mat.id] ?? 0;
    const avgDaily = r2(used / 30);
    const daysLeft = avgDaily > 0 ? r2(mat.currentStock / avgDaily) : 999;
    const isLow = mat.reorderLevel > 0 && mat.currentStock <= mat.reorderLevel;
    if (isLow || (avgDaily > 0 && daysLeft <= 14)) {
      const targetCover = avgDaily > 0 ? avgDaily * 30 : mat.reorderLevel * 2;
      const suggested = r2(Math.max(0, targetCover - mat.currentStock));
      reorderSuggestions.push({
        material: mat,
        avgDailyUsage: avgDaily,
        daysOfCoverLeft: daysLeft,
        suggestedReorderQty: suggested > 0 ? suggested : mat.reorderLevel,
      });
    }
  }
  reorderSuggestions.sort((a, b) => a.daysOfCoverLeft - b.daysOfCoverLeft);
  return { expiryAlerts, reorderSuggestions };
}

export function isValidGstin(gstin: string): boolean {
  const cleaned = gstin.trim().toUpperCase();
  if (!cleaned) return false;
  return /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/.test(cleaned);
}

export function buildEwayBillJson(params: {
  order: OrderModel;
  profile: BusinessProfile;
  products: ProductModel[];
  vehicleNo?: string;
  transporterName?: string;
  approxDistanceKm?: number;
}): string {
  const prodById = new Map(params.products.map((p) => [p.id, p]));
  const d = params.order.createdAt;
  const docDate = `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(
    2,
    '0',
  )}/${d.getFullYear()}`;
  const fromState = Number(params.profile.businessStateCode) || 32;
  const toStateStr = stateCodeForState(params.order.placeOfSupply) ?? params.profile.businessStateCode;
  const toState = Number(toStateStr) || fromState;
  const itemList = params.order.items.map((it, i) => {
    const p = prodById.get(it.productId);
    const hsn = it.hsnCode || p?.hsnCode || '2103';
    const taxable = it.taxableAmount > 0 ? it.taxableAmount : orderItemLineSubtotal(it);
    return {
      itemNo: i + 1,
      productName: it.productName,
      productDesc: `${it.productName} (${it.packLabel})`,
      hsnCode: Number(hsn) || 2103,
      quantity: it.quantity,
      qtyUnit: 'NOS',
      taxableAmount: r2(taxable),
      cgstRate: params.order.isInterState ? 0 : r2(it.gstPercent / 2),
      sgstRate: params.order.isInterState ? 0 : r2(it.gstPercent / 2),
      igstRate: params.order.isInterState ? it.gstPercent : 0,
    };
  });
  return JSON.stringify(
    {
      version: '1.0.0421',
      supplyType: 'O',
      subSupplyType: 1,
      docType: 'INV',
      docNo: getOrderDisplayInvoiceNumber(params.order),
      docDate,
      fromGstin: params.profile.gstin.trim().toUpperCase(),
      fromTrdName: params.profile.legalName || params.profile.brandName,
      fromAddr1: params.profile.businessAddress,
      fromPincode: Number(params.profile.businessPincode) || 0,
      fromStateCode: fromState,
      toGstin: params.order.customerGstin.trim().toUpperCase() || 'URP',
      toTrdName: params.order.customerName,
      toAddr1: params.order.address,
      toPincode: Number(params.order.pincode) || 0,
      toStateCode: toState,
      totalValue: r2(
        params.order.taxableSubtotal > 0
          ? params.order.taxableSubtotal
          : params.order.totalAmount - params.order.totalTax,
      ),
      cgstValue: params.order.isInterState ? 0 : r2(params.order.totalTax / 2),
      sgstValue: params.order.isInterState ? 0 : r2(params.order.totalTax / 2),
      igstValue: params.order.isInterState ? r2(params.order.totalTax) : 0,
      totInvValue: r2(params.order.totalAmount),
      transMode: '1',
      transDistance: Math.round(params.approxDistanceKm ?? 50),
      transporterName: params.transporterName || params.profile.courierName,
      vehicleNo: (params.vehicleNo || '').trim().toUpperCase(),
      itemList,
    },
    null,
    2,
  );
}

export function buildGstr1Csv(summary: Gstr1Summary): string {
  const cell = (v: unknown) => `"${String(v ?? '').replace(/"/g, '""')}"`;
  const lines: string[] = [
    'SECTION,INVOICE_NO,DATE,CUSTOMER,GSTIN,PLACE_OF_SUPPLY,TAXABLE,CGST,SGST,IGST,TOTAL_TAX,INVOICE_TOTAL',
  ];
  for (const r of [...summary.b2bInvoices, ...summary.b2cInvoices]) {
    lines.push(
      [
        cell(r.isB2b ? 'B2B' : 'B2C'),
        cell(getOrderDisplayInvoiceNumber(r.order)),
        cell(r.order.createdAt.toISOString().slice(0, 10)),
        cell(r.order.customerName),
        cell(r.order.customerGstin),
        cell(r.placeOfSupply),
        r.taxableValue.toFixed(2),
        r.cgst.toFixed(2),
        r.sgst.toFixed(2),
        r.igst.toFixed(2),
        r.totalTax.toFixed(2),
        r.invoiceTotal.toFixed(2),
      ].join(','),
    );
  }
  return lines.join('\n');
}

export function buildYearEndClosingSummary(params: {
  pnl: PnlSummary;
  balanceSheet: BalanceSheetSummary;
  gstr3b: Gstr3bSummary;
  asOfDate?: Date;
}): YearEndClosingSummary {
  const now = params.asOfDate ?? new Date();
  const fyStart = now.getMonth() >= 3 ? now.getFullYear() : now.getFullYear() - 1;
  const fiscalLabel = `FY ${fyStart}-${String(fyStart + 1).slice(2)}`;
  const gstNetPosition =
    params.gstr3b.netTaxPayable > 0
      ? params.gstr3b.netTaxPayable
      : -params.gstr3b.itcCarryForward;
  return {
    fiscalLabel,
    closingCashAndBank: params.balanceSheet.cashAndBankTotal,
    closingInventoryValue: params.balanceSheet.totalInventoryValue,
    closingReceivables: params.balanceSheet.customerReceivables,
    closingPayables: params.balanceSheet.supplierPayables,
    netRevenue: params.pnl.totalOperatingRevenue,
    netProfit: params.pnl.estimatedNetProfit,
    gstNetPosition,
  };
}
