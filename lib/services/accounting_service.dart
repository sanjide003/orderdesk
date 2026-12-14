import 'dart:convert';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/enterprise_models.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import '../models/voucher_models.dart';
import 'inventory_service.dart';
import 'pincode_service.dart';

class AccountBalanceSummary {
  final CashAccount account;
  final double orderReceipts;
  final double otherIncome;
  final double expenses;
  final double purchasePayments;
  final double payrollOutflows;
  final double noteRefundsNet; // positive = net cash inflow from debit note refunds minus credit note refunds
  final double contraIn;
  final double contraOut;

  const AccountBalanceSummary({
    required this.account,
    required this.orderReceipts,
    required this.otherIncome,
    required this.expenses,
    this.purchasePayments = 0,
    this.payrollOutflows = 0,
    this.noteRefundsNet = 0,
    required this.contraIn,
    required this.contraOut,
  });

  double get currentBalance =>
      account.openingBalance +
      orderReceipts +
      otherIncome -
      expenses -
      purchasePayments -
      payrollOutflows +
      noteRefundsNet +
      contraIn -
      contraOut;
}

class PassbookRow {
  final DateTime date;
  final String title;
  final String subtitle;
  final String sourceType; // 'order', 'income', 'expense', 'purchase', 'staff_advance_given', 'staff_advance_recovered', 'payroll_paid', 'credit_note_refund', 'debit_note_refund', 'contra_in', 'contra_out'
  final double delta; // positive for inflow, negative for outflow
  final double runningBalance;
  final LedgerEntry? ledgerEntry;
  final OrderModel? order;
  final PurchaseModel? purchase;
  final StaffAdvanceModel? staffAdvance;
  final PayrollRunModel? payrollRun;
  final CreditDebitNoteModel? creditDebitNote;
  final PaymentVoucherModel? paymentVoucher;

  const PassbookRow({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.sourceType,
    required this.delta,
    required this.runningBalance,
    this.ledgerEntry,
    this.order,
    this.purchase,
    this.staffAdvance,
    this.payrollRun,
    this.creditDebitNote,
    this.paymentVoucher,
  });
}

class PnlSummary {
  final int billableOrdersCount;
  final int promoOrdersCount;
  final int rtoOrdersCount;
  final double salesTaxable;
  final double salesGst;
  final double salesBilledTotal;
  final double salesCollected;
  final double salesPending;
  final double creditNotesTaxable;
  final double debitNotesTaxable;
  final double rtoLogisticsLoss;
  final double otherIncome;
  final double purchasesTaxable;
  final double purchaseGstItc;
  final double totalExpenses;
  final double expenseGstInput;
  final double promoSampleCost;
  final double staffPayrollExpense;
  final double rawInventoryValue;
  final double finishedInventoryValue;
  final Map<String, double> expenseByCategory;
  final Map<String, double> incomeByCategory;

  const PnlSummary({
    required this.billableOrdersCount,
    required this.promoOrdersCount,
    this.rtoOrdersCount = 0,
    required this.salesTaxable,
    required this.salesGst,
    required this.salesBilledTotal,
    required this.salesCollected,
    required this.salesPending,
    this.creditNotesTaxable = 0,
    this.debitNotesTaxable = 0,
    this.rtoLogisticsLoss = 0,
    required this.otherIncome,
    this.purchasesTaxable = 0,
    this.purchaseGstItc = 0,
    required this.totalExpenses,
    required this.expenseGstInput,
    this.promoSampleCost = 0,
    this.staffPayrollExpense = 0,
    this.rawInventoryValue = 0,
    this.finishedInventoryValue = 0,
    required this.expenseByCategory,
    required this.incomeByCategory,
  });

  double get netSalesTaxable => salesTaxable - creditNotesTaxable;
  double get netPurchasesTaxable => purchasesTaxable - debitNotesTaxable;
  double get totalOperatingRevenue => netSalesTaxable + otherIncome;
  double get estimatedNetProfit =>
      totalOperatingRevenue -
      netPurchasesTaxable -
      totalExpenses -
      promoSampleCost -
      staffPayrollExpense -
      rtoLogisticsLoss;
  double get cashSurplusCollected =>
      salesCollected + otherIncome - totalExpenses - staffPayrollExpense;
  double get totalInventoryValue => rawInventoryValue + finishedInventoryValue;
}

class StaffSummary {
  final StaffModel staff;
  final double advancesGiven;
  final double advancesRecovered;
  final double payrollAdvanceDeducted;
  final double pendingAdvanceBalance;
  final double totalSalaryPaid;

  const StaffSummary({
    required this.staff,
    required this.advancesGiven,
    required this.advancesRecovered,
    required this.payrollAdvanceDeducted,
    required this.pendingAdvanceBalance,
    required this.totalSalaryPaid,
  });
}

class BalanceSheetSummary {
  // Assets
  final double cashAndBankTotal;
  final double customerReceivables;
  final double rawInventoryValue;
  final double finishedInventoryValue;
  final double staffAdvancesReceivable;
  final double gstItcCredit;

  // Liabilities
  final double supplierPayables;
  final double unpaidPayrollLiability;
  final double gstPayableLiability;

  const BalanceSheetSummary({
    required this.cashAndBankTotal,
    required this.customerReceivables,
    required this.rawInventoryValue,
    required this.finishedInventoryValue,
    required this.staffAdvancesReceivable,
    required this.gstItcCredit,
    required this.supplierPayables,
    required this.unpaidPayrollLiability,
    required this.gstPayableLiability,
  });

  double get totalInventoryValue =>
      ((rawInventoryValue + finishedInventoryValue) * 100).roundToDouble() /
      100.0;

  double get totalAssets =>
      ((cashAndBankTotal +
              customerReceivables +
              totalInventoryValue +
              staffAdvancesReceivable +
              gstItcCredit) *
          100)
          .roundToDouble() /
      100.0;

  double get totalLiabilities =>
      ((supplierPayables + unpaidPayrollLiability + gstPayableLiability) *
              100)
          .roundToDouble() /
      100.0;

  double get netEquitySurplus =>
      ((totalAssets - totalLiabilities) * 100).roundToDouble() / 100.0;
}

class SupplierPayableSummary {
  final SupplierModel supplier;
  final int billCount;
  final double totalBilled;
  final double totalPaid;
  final double balanceDue;

  const SupplierPayableSummary({
    required this.supplier,
    required this.billCount,
    required this.totalBilled,
    required this.totalPaid,
    required this.balanceDue,
  });
}

class PurchaseItcSummary {
  final int billCount;
  final int itcBillCount;
  final double totalTaxable;
  final double cgstItc;
  final double sgstItc;
  final double igstItc;
  final double totalItc;
  final double totalBilled;
  final double totalPaid;
  final double totalPayable;
  final List<PurchaseModel> eligibleBills;

  const PurchaseItcSummary({
    required this.billCount,
    required this.itcBillCount,
    required this.totalTaxable,
    required this.cgstItc,
    required this.sgstItc,
    required this.igstItc,
    required this.totalItc,
    required this.totalBilled,
    required this.totalPaid,
    required this.totalPayable,
    required this.eligibleBills,
  });
}

class Gstr3bSummary {
  final bool isRegularGst;
  final double outputCgst;
  final double outputSgst;
  final double outputIgst;
  final double outputTotal;
  final double purchaseItcCgst;
  final double purchaseItcSgst;
  final double purchaseItcIgst;
  final double purchaseItcTotal;
  final double expenseGstInput;
  final double totalEligibleItc;
  final double netTaxPayable;
  final double itcCarryForward;

  const Gstr3bSummary({
    required this.isRegularGst,
    required this.outputCgst,
    required this.outputSgst,
    required this.outputIgst,
    required this.outputTotal,
    required this.purchaseItcCgst,
    required this.purchaseItcSgst,
    required this.purchaseItcIgst,
    required this.purchaseItcTotal,
    required this.expenseGstInput,
    required this.totalEligibleItc,
    required this.netTaxPayable,
    required this.itcCarryForward,
  });
}

class Gstr1InvoiceRow {
  final OrderModel order;
  final bool isB2b;
  final bool isInterState;
  final String placeOfSupply;
  final double taxableValue;
  final double cgst;
  final double sgst;
  final double igst;
  final double totalTax;
  final double invoiceTotal;

  const Gstr1InvoiceRow({
    required this.order,
    required this.isB2b,
    required this.isInterState,
    required this.placeOfSupply,
    required this.taxableValue,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.totalTax,
    required this.invoiceTotal,
  });
}

class Gstr1StateSummary {
  final String state;
  final bool isInterState;
  final int invoiceCount;
  final double taxableValue;
  final double cgst;
  final double sgst;
  final double igst;
  final double invoiceTotal;

  const Gstr1StateSummary({
    required this.state,
    required this.isInterState,
    required this.invoiceCount,
    required this.taxableValue,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.invoiceTotal,
  });

  double get totalTax => cgst + sgst + igst;
}

class Gstr1HsnSummary {
  final String hsnCode;
  final double gstRate;
  final int totalQty;
  final double taxableValue;
  final double cgst;
  final double sgst;
  final double igst;

  const Gstr1HsnSummary({
    required this.hsnCode,
    required this.gstRate,
    required this.totalQty,
    required this.taxableValue,
    required this.cgst,
    required this.sgst,
    required this.igst,
  });

  double get totalTax => cgst + sgst + igst;
}

class Gstr1Summary {
  final List<Gstr1InvoiceRow> b2bInvoices;
  final List<Gstr1InvoiceRow> b2cInvoices;
  final List<Gstr1StateSummary> b2cByState;
  final List<Gstr1HsnSummary> hsnSummary;
  final List<CreditDebitNoteModel> creditNotes;
  final int promoExcludedCount;
  final double totalTaxable;
  final double totalCgst;
  final double totalSgst;
  final double totalIgst;
  final double totalInvoiceValue;
  final double creditNoteTaxable;
  final double creditNoteCgst;
  final double creditNoteSgst;
  final double creditNoteIgst;
  final double creditNoteTotal;

  const Gstr1Summary({
    required this.b2bInvoices,
    required this.b2cInvoices,
    required this.b2cByState,
    required this.hsnSummary,
    this.creditNotes = const [],
    required this.promoExcludedCount,
    required this.totalTaxable,
    required this.totalCgst,
    required this.totalSgst,
    required this.totalIgst,
    required this.totalInvoiceValue,
    this.creditNoteTaxable = 0,
    this.creditNoteCgst = 0,
    this.creditNoteSgst = 0,
    this.creditNoteIgst = 0,
    this.creditNoteTotal = 0,
  });

  double get creditNoteTotalTax => creditNoteCgst + creditNoteSgst + creditNoteIgst;
  double get totalOutputTax =>
      ((totalCgst + totalSgst + totalIgst - creditNoteTotalTax) * 100).roundToDouble() / 100.0;
  double get netTaxableValue =>
      ((totalTaxable - creditNoteTaxable) * 100).roundToDouble() / 100.0;
  double get netInvoiceValue =>
      ((totalInvoiceValue - creditNoteTotal) * 100).roundToDouble() / 100.0;
  int get totalBillableInvoices => b2bInvoices.length + b2cInvoices.length;
}

class CustomerCreditAgingRow {
  final CustomerModel customer;
  final int unpaidCount;
  final double bucket0To30;
  final double bucket31To60;
  final double bucket61Plus;
  final double creditNoteAdjusted;
  final double totalDue;
  final int maxOverdueDays;
  final bool overLimit;

  const CustomerCreditAgingRow({
    required this.customer,
    required this.unpaidCount,
    required this.bucket0To30,
    required this.bucket31To60,
    required this.bucket61Plus,
    this.creditNoteAdjusted = 0,
    required this.totalDue,
    required this.maxOverdueDays,
    required this.overLimit,
  });
}

class SupplierPayableAgingRow {
  final SupplierModel supplier;
  final int unpaidCount;
  final double bucket0To30;
  final double bucket31To60;
  final double bucket61Plus;
  final double debitNoteAdjusted;
  final double totalDue;

  const SupplierPayableAgingRow({
    required this.supplier,
    required this.unpaidCount,
    required this.bucket0To30,
    required this.bucket31To60,
    required this.bucket61Plus,
    this.debitNoteAdjusted = 0,
    required this.totalDue,
  });
}

class PartyStatementRow {
  final DateTime date;
  final String refNo;
  final String description;
  final double debit;
  final double credit;
  final double runningBalance;

  const PartyStatementRow({
    required this.date,
    required this.refNo,
    required this.description,
    required this.debit,
    required this.credit,
    required this.runningBalance,
  });
}

class SkuProfitabilityRow {
  final String productId;
  final String productName;
  final String packLabel;
  final int unitsSold;
  final double grossSales;
  final double totalCogs;
  final double grossProfit;
  final double marginPercent;

  const SkuProfitabilityRow({
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.unitsSold,
    required this.grossSales,
    required this.totalCogs,
    required this.grossProfit,
    required this.marginPercent,
  });
}

class PaymentChannelSplitRow {
  final String mode;
  final int orderCount;
  final double collectedAmount;

  const PaymentChannelSplitRow({
    required this.mode,
    required this.orderCount,
    required this.collectedAmount,
  });
}

class BatchExpiryAlert {
  final ProductionBatchModel batch;
  final int daysRemaining;
  final bool isExpired;

  const BatchExpiryAlert({
    required this.batch,
    required this.daysRemaining,
    required this.isExpired,
  });
}

class ReorderSuggestion {
  final RawMaterialModel material;
  final double avgDailyUsage;
  final double daysOfCoverLeft;
  final double suggestedReorderQty;

  const ReorderSuggestion({
    required this.material,
    required this.avgDailyUsage,
    required this.daysOfCoverLeft,
    required this.suggestedReorderQty,
  });
}

class YearEndClosingSummary {
  final String fiscalLabel;
  final double closingCashAndBank;
  final double closingInventoryValue;
  final double closingReceivables;
  final double closingPayables;
  final double netRevenue;
  final double netProfit;
  final double gstNetPosition;

  const YearEndClosingSummary({
    required this.fiscalLabel,
    required this.closingCashAndBank,
    required this.closingInventoryValue,
    required this.closingReceivables,
    required this.closingPayables,
    required this.netRevenue,
    required this.netProfit,
    required this.gstNetPosition,
  });
}

class AccountingService {
  static double _round2(double v) => (v * 100).roundToDouble() / 100.0;

  static bool isWithinRange(DateTime dt, DateTime? start, DateTime? end) {
    if (start != null) {
      final sDay = DateTime(start.year, start.month, start.day);
      if (dt.isBefore(sDay)) return false;
    }
    if (end != null) {
      final eEnd = DateTime(end.year, end.month, end.day, 23, 59, 59, 999);
      if (dt.isAfter(eEnd)) return false;
    }
    return true;
  }

  static String resolveAccountIdForPaymentMode(
    String paymentMode,
    List<CashAccount> accounts,
  ) {
    final active = accounts.where((a) => !a.isDeleted).toList();
    if (active.isEmpty) return 'acc_cash';

    final clean = paymentMode.trim().toLowerCase();
    for (final acc in active) {
      for (final m in acc.linkedPaymentModes) {
        if (m.trim().toLowerCase() == clean) {
          return acc.id;
        }
      }
    }

    if (clean.contains('cash') || clean == 'cod') {
      final cashAcc = active.where((a) => a.accountType == 'cash').toList();
      if (cashAcc.isNotEmpty) return cashAcc.first.id;
    }
    if (clean.contains('upi')) {
      final upiAcc = active.where((a) => a.accountType == 'upi').toList();
      if (upiAcc.isNotEmpty) return upiAcc.first.id;
    }
    final bankAcc = active.where((a) => a.accountType == 'bank').toList();
    if (bankAcc.isNotEmpty) return bankAcc.first.id;
    return active.first.id;
  }

  static List<AccountBalanceSummary> buildAccountSummaries({
    required List<CashAccount> accounts,
    required List<OrderModel> orders,
    required List<LedgerEntry> entries,
    List<PurchaseModel> purchases = const [],
    bool linkPurchasePayments = true,
    List<StaffAdvanceModel> staffAdvances = const [],
    List<PayrollRunModel> payrollRuns = const [],
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    List<PaymentVoucherModel> paymentVouchers = const [],
  }) {
    final activeAccounts = accounts.where((a) => !a.isDeleted).toList();
    final activeEntries = entries.where((e) => !e.isDeleted).toList();
    final activeOrders = orders
        .where((o) =>
            !o.isDeleted &&
            !o.isPromotional &&
            !o.isRto &&
            o.effectivePaidAmount > 0)
        .toList();
    final activePurchases =
        purchases.where((p) => !p.isDeleted && p.paidAmount > 0).toList();

    final orderSums = <String, double>{};
    for (final o in activeOrders) {
      final directPaid = _round2(o.effectivePaidAmount - o.voucherAllocatedAmount);
      if (directPaid <= 0.005) continue;
      if (o.paymentBreakdown.isNotEmpty) {
        final totalSplit = o.paymentBreakdown.values.fold<double>(0, (s, v) => s + v);
        if (totalSplit > 0) {
          final ratio = directPaid / totalSplit;
          for (final entry in o.paymentBreakdown.entries) {
            final accId = resolveAccountIdForPaymentMode(entry.key, activeAccounts);
            orderSums[accId] = _round2((orderSums[accId] ?? 0) + (entry.value * ratio));
          }
          continue;
        }
      }
      final accId = resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
      orderSums[accId] = _round2((orderSums[accId] ?? 0) + directPaid);
    }

    final purchaseSums = <String, double>{};
    if (linkPurchasePayments) {
      for (final p in activePurchases) {
        if (p.payments.isNotEmpty) {
          for (final pay in p.payments) {
            if (pay.amount <= 0 || pay.voucherId.isNotEmpty) continue;
            final accId = pay.accountId.isNotEmpty ? pay.accountId : 'acc_bank';
            purchaseSums[accId] = _round2((purchaseSums[accId] ?? 0) + pay.amount);
          }
        } else {
          final accId = p.accountId.isNotEmpty ? p.accountId : 'acc_bank';
          purchaseSums[accId] = _round2((purchaseSums[accId] ?? 0) + p.paidAmount);
        }
      }
    }

    for (final pv in paymentVouchers) {
      if (pv.isDeleted || pv.totalAmount <= 0) continue;
      final accId = pv.accountId.isNotEmpty
          ? pv.accountId
          : resolveAccountIdForPaymentMode(pv.paymentMode, activeAccounts);
      if (pv.isPaymentIn) {
        orderSums[accId] = _round2((orderSums[accId] ?? 0) + pv.totalAmount);
      } else if (linkPurchasePayments) {
        purchaseSums[accId] = _round2((purchaseSums[accId] ?? 0) + pv.totalAmount);
      }
    }

    final payrollSums = <String, double>{};
    for (final adv in staffAdvances) {
      if (adv.isDeleted || !adv.linkToAccounts || adv.amount <= 0) continue;
      final accId = adv.accountId.isNotEmpty ? adv.accountId : 'acc_cash';
      final signedOutflow = adv.isGiven ? adv.amount : -adv.amount;
      payrollSums[accId] = _round2((payrollSums[accId] ?? 0) + signedOutflow);
    }
    for (final run in payrollRuns) {
      if (run.isDeleted || !run.isPaid || !run.linkToAccounts || run.netPayable <= 0) {
        continue;
      }
      final accId = run.accountId.isNotEmpty ? run.accountId : 'acc_bank';
      payrollSums[accId] = _round2((payrollSums[accId] ?? 0) + run.netPayable);
    }

    final noteSums = <String, double>{};
    for (final n in creditDebitNotes) {
      if (n.isDeleted || !n.settledViaCash || n.totalAmount <= 0) continue;
      final accId = n.accountId.isNotEmpty ? n.accountId : 'acc_bank';
      final signedDelta = n.isCreditNote ? -n.totalAmount : n.totalAmount;
      noteSums[accId] = _round2((noteSums[accId] ?? 0) + signedDelta);
    }

    return activeAccounts.map((acc) {
      double income = 0;
      double expense = 0;
      double contraIn = 0;
      double contraOut = 0;

      for (final e in activeEntries) {
        if (e.isIncome && e.accountId == acc.id) {
          income = _round2(income + e.amount);
        } else if (e.isExpense && e.accountId == acc.id) {
          expense = _round2(expense + e.amount);
        } else if (e.isContra) {
          if (e.accountId == acc.id) {
            contraOut = _round2(contraOut + e.amount);
          }
          if (e.toAccountId == acc.id) {
            contraIn = _round2(contraIn + e.amount);
          }
        }
      }

      return AccountBalanceSummary(
        account: acc,
        orderReceipts: orderSums[acc.id] ?? 0,
        otherIncome: income,
        expenses: expense,
        purchasePayments: purchaseSums[acc.id] ?? 0,
        payrollOutflows: payrollSums[acc.id] ?? 0,
        noteRefundsNet: noteSums[acc.id] ?? 0,
        contraIn: contraIn,
        contraOut: contraOut,
      );
    }).toList();
  }

  static List<PassbookRow> buildPassbookMovements({
    required CashAccount account,
    required List<CashAccount> allAccounts,
    required List<OrderModel> orders,
    required List<LedgerEntry> entries,
    List<PurchaseModel> purchases = const [],
    bool linkPurchasePayments = true,
    List<StaffAdvanceModel> staffAdvances = const [],
    List<PayrollRunModel> payrollRuns = const [],
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    List<PaymentVoucherModel> paymentVouchers = const [],
  }) {
    final activeAccounts = allAccounts.where((a) => !a.isDeleted).toList();
    final accNames = {for (final a in activeAccounts) a.id: a.name};

    final raw = <({
      DateTime date,
      String title,
      String subtitle,
      String sourceType,
      double delta,
      LedgerEntry? entry,
      OrderModel? order,
      PurchaseModel? purchase,
      StaffAdvanceModel? staffAdvance,
      PayrollRunModel? payrollRun,
      CreditDebitNoteModel? note,
      PaymentVoucherModel? voucher,
    })>[];

    for (final o in orders) {
      if (o.isDeleted ||
          o.isPromotional ||
          o.isRto ||
          o.effectivePaidAmount <= 0) continue;
      final directPaid = _round2(o.effectivePaidAmount - o.voucherAllocatedAmount);
      if (directPaid <= 0.005) continue;
      final dt = o.paidAt ?? o.createdAt;
      if (o.paymentBreakdown.isNotEmpty) {
        final totalSplit = o.paymentBreakdown.values.fold<double>(0, (s, v) => s + v);
        if (totalSplit > 0) {
          final ratio = directPaid / totalSplit;
          for (final entry in o.paymentBreakdown.entries) {
            final mappedId = resolveAccountIdForPaymentMode(entry.key, activeAccounts);
            if (mappedId == account.id) {
              raw.add((
                date: dt,
                title: '${o.customerName} (${o.displayInvoiceNumber})',
                subtitle: 'POS Split Receipt · ${entry.key}',
                sourceType: 'order',
                delta: _round2(entry.value * ratio),
                entry: null,
                order: o,
                purchase: null,
                staffAdvance: null,
                payrollRun: null,
                note: null,
                voucher: null,
              ));
            }
          }
          continue;
        }
      }
      final mappedId =
          resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
      if (mappedId != account.id) continue;
      raw.add((
        date: dt,
        title: '${o.customerName} (${o.displayInvoiceNumber})',
        subtitle:
            'Order Receipt · ${o.paymentMode.isEmpty ? o.paymentStatus : o.paymentMode}',
        sourceType: 'order',
        delta: directPaid,
        entry: null,
        order: o,
        purchase: null,
        staffAdvance: null,
        payrollRun: null,
        note: null,
        voucher: null,
      ));
    }

    if (linkPurchasePayments) {
      for (final p in purchases) {
        if (p.isDeleted || p.paidAmount <= 0) continue;
        if (p.payments.isNotEmpty) {
          for (final pay in p.payments) {
            if (pay.amount <= 0 || pay.voucherId.isNotEmpty) continue;
            final accId = pay.accountId.isNotEmpty ? pay.accountId : 'acc_bank';
            if (accId != account.id) continue;
            raw.add((
              date: pay.date,
              title: 'Purchase: ${p.supplierName} (${p.billNumber})',
              subtitle: 'Supplier Payment · ${pay.paymentMode}',
              sourceType: 'purchase',
              delta: -pay.amount,
              entry: null,
              order: null,
              purchase: p,
              staffAdvance: null,
              payrollRun: null,
              note: null,
              voucher: null,
            ));
          }
        } else {
          final accId = p.accountId.isNotEmpty ? p.accountId : 'acc_bank';
          if (accId == account.id) {
            raw.add((
              date: p.billDate,
              title: 'Purchase: ${p.supplierName} (${p.billNumber})',
              subtitle: 'Supplier Payment · ${p.paymentMode}',
              sourceType: 'purchase',
              delta: -p.paidAmount,
              entry: null,
              order: null,
              purchase: p,
              staffAdvance: null,
              payrollRun: null,
              note: null,
              voucher: null,
            ));
          }
        }
      }
    }

    for (final pv in paymentVouchers) {
      if (pv.isDeleted || pv.totalAmount <= 0) continue;
      if (!pv.isPaymentIn && !linkPurchasePayments) continue;
      final accId = pv.accountId.isNotEmpty
          ? pv.accountId
          : resolveAccountIdForPaymentMode(pv.paymentMode, activeAccounts);
      if (accId != account.id) continue;
      raw.add((
        date: pv.date,
        title:
            '${pv.isPaymentIn ? "Payment-In" : "Payment-Out"}: ${pv.partyName} (${pv.displayVoucherNumber})',
        subtitle:
            '${pv.paymentMode}${pv.allocations.isNotEmpty ? " · ${pv.allocations.length} bill(s)" : ""}',
        sourceType: pv.isPaymentIn ? 'payment_in' : 'payment_out',
        delta: pv.isPaymentIn ? pv.totalAmount : -pv.totalAmount,
        entry: null,
        order: null,
        purchase: null,
        staffAdvance: null,
        payrollRun: null,
        note: null,
        voucher: pv,
      ));
    }

    for (final adv in staffAdvances) {
      if (adv.isDeleted || !adv.linkToAccounts || adv.amount <= 0) continue;
      final accId = adv.accountId.isNotEmpty ? adv.accountId : 'acc_cash';
      if (accId != account.id) continue;
      raw.add((
        date: adv.date,
        title:
            '${adv.isGiven ? "Advance Given" : "Advance Recovered"}: ${adv.staffName}',
        subtitle: 'Staff Advance · ${adv.paymentMode}',
        sourceType:
            adv.isGiven ? 'staff_advance_given' : 'staff_advance_recovered',
        delta: adv.isGiven ? -adv.amount : adv.amount,
        entry: null,
        order: null,
        purchase: null,
        staffAdvance: adv,
        payrollRun: null,
        note: null,
        voucher: null,
      ));
    }

    for (final run in payrollRuns) {
      if (run.isDeleted || !run.isPaid || !run.linkToAccounts || run.netPayable <= 0) {
        continue;
      }
      final accId = run.accountId.isNotEmpty ? run.accountId : 'acc_bank';
      if (accId != account.id) continue;
      raw.add((
        date: run.paidAt ?? run.createdAt,
        title: 'Salary Paid: ${run.staffName} (${run.monthKey})',
        subtitle: 'Staff Payroll · ${run.paymentMode}',
        sourceType: 'payroll_paid',
        delta: -run.netPayable,
        entry: null,
        order: null,
        purchase: null,
        staffAdvance: null,
        payrollRun: run,
        note: null,
        voucher: null,
      ));
    }

    for (final n in creditDebitNotes) {
      if (n.isDeleted || !n.settledViaCash || n.totalAmount <= 0) continue;
      final accId = n.accountId.isNotEmpty ? n.accountId : 'acc_bank';
      if (accId != account.id) continue;
      raw.add((
        date: n.date,
        title:
            '${n.isCreditNote ? "Credit Note Refund" : "Debit Note Refund"}: ${n.partyName} (${n.noteNumber})',
        subtitle: '${n.reason} · ${n.paymentMode}',
        sourceType:
            n.isCreditNote ? 'credit_note_refund' : 'debit_note_refund',
        delta: n.isCreditNote ? -n.totalAmount : n.totalAmount,
        entry: null,
        order: null,
        purchase: null,
        staffAdvance: null,
        payrollRun: null,
        note: n,
        voucher: null,
      ));
    }

    for (final e in entries) {
      if (e.isDeleted) continue;
      if (e.isIncome && e.accountId == account.id) {
        raw.add((
          date: e.date,
          title: e.title.isEmpty ? e.category : e.title,
          subtitle: '${e.category}${e.partyName.isNotEmpty ? " · ${e.partyName}" : ""}',
          sourceType: 'income',
          delta: e.amount,
          entry: e,
          order: null,
          purchase: null,
          staffAdvance: null,
          payrollRun: null,
          note: null,
          voucher: null,
        ));
      } else if (e.isExpense && e.accountId == account.id) {
        raw.add((
          date: e.date,
          title: e.title.isEmpty ? e.category : e.title,
          subtitle: '${e.category}${e.partyName.isNotEmpty ? " · ${e.partyName}" : ""}',
          sourceType: 'expense',
          delta: -e.amount,
          entry: e,
          order: null,
          purchase: null,
          staffAdvance: null,
          payrollRun: null,
          note: null,
          voucher: null,
        ));
      } else if (e.isContra) {
        if (e.accountId == account.id) {
          final targetName = accNames[e.toAccountId] ?? 'Account';
          raw.add((
            date: e.date,
            title: e.title.isEmpty ? 'Transfer to $targetName' : e.title,
            subtitle: 'Contra Out → $targetName',
            sourceType: 'contra_out',
            delta: -e.amount,
            entry: e,
            order: null,
            purchase: null,
            staffAdvance: null,
            payrollRun: null,
            note: null,
            voucher: null,
          ));
        }
        if (e.toAccountId == account.id) {
          final srcName = accNames[e.accountId] ?? 'Account';
          raw.add((
            date: e.date,
            title: e.title.isEmpty ? 'Transfer from $srcName' : e.title,
            subtitle: 'Contra In ← $srcName',
            sourceType: 'contra_in',
            delta: e.amount,
            entry: e,
            order: null,
            purchase: null,
            staffAdvance: null,
            payrollRun: null,
            note: null,
            voucher: null,
          ));
        }
      }
    }

    raw.sort((a, b) => a.date.compareTo(b.date));

    double balance = account.openingBalance;
    final rows = <PassbookRow>[];
    for (final r in raw) {
      balance = _round2(balance + r.delta);
      rows.add(PassbookRow(
        date: r.date,
        title: r.title,
        subtitle: r.subtitle,
        sourceType: r.sourceType,
        delta: r.delta,
        runningBalance: balance,
        ledgerEntry: r.entry,
        order: r.order,
        purchase: r.purchase,
        staffAdvance: r.staffAdvance,
        payrollRun: r.payrollRun,
        creditDebitNote: r.note,
        paymentVoucher: r.voucher,
      ));
    }

    // Return newest first for UI display
    return rows.reversed.toList();
  }

  static PnlSummary buildPnlSummary({
    required List<OrderModel> orders,
    required List<LedgerEntry> entries,
    List<PurchaseModel> purchases = const [],
    List<ProductModel> products = const [],
    List<RawMaterialModel> rawMaterials = const [],
    List<StockMovementModel> stockMovements = const [],
    List<PayrollRunModel> payrollRuns = const [],
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    DateTime? start,
    DateTime? end,
  }) {
    int billableCount = 0;
    int promoCount = 0;
    int rtoCount = 0;
    double salesTaxable = 0;
    double salesGst = 0;
    double salesBilledTotal = 0;
    double salesCollected = 0;
    double salesPending = 0;
    double rtoLoss = 0;

    for (final o in orders) {
      if (o.isDeleted || !isWithinRange(o.createdAt, start, end)) continue;
      if (o.isPromotional) {
        promoCount++;
        continue;
      }
      if (o.isRto) {
        rtoCount++;
        rtoLoss = _round2(rtoLoss + o.rtoLossCharge);
        continue;
      }
      billableCount++;
      final taxable = o.taxableSubtotal > 0
          ? o.taxableSubtotal
          : _round2(o.totalAmount - o.totalTax);
      salesTaxable = _round2(salesTaxable + taxable);
      salesGst = _round2(salesGst + o.totalTax);
      salesBilledTotal = _round2(salesBilledTotal + o.totalAmount);
      salesCollected = _round2(salesCollected + o.effectivePaidAmount);
      salesPending = _round2(salesPending + o.balanceDue);
    }

    double creditNotesTaxable = 0;
    double debitNotesTaxable = 0;
    for (final n in creditDebitNotes) {
      if (n.isDeleted || !isWithinRange(n.date, start, end)) continue;
      if (n.isCreditNote) {
        creditNotesTaxable = _round2(creditNotesTaxable + n.subtotalTaxable);
      } else if (n.isDebitNote) {
        debitNotesTaxable = _round2(debitNotesTaxable + n.subtotalTaxable);
      }
    }

    double otherIncome = 0;
    double totalExpenses = 0;
    double expenseGstInput = 0;
    final expCats = <String, double>{};
    final incCats = <String, double>{};

    for (final e in entries) {
      if (e.isDeleted || e.isContra || !isWithinRange(e.date, start, end)) {
        continue;
      }
      if (e.isIncome) {
        otherIncome = _round2(otherIncome + e.amount);
        incCats[e.category] = _round2((incCats[e.category] ?? 0) + e.amount);
      } else if (e.isExpense) {
        totalExpenses = _round2(totalExpenses + e.amount);
        expenseGstInput = _round2(expenseGstInput + e.gstAmount);
        expCats[e.category] = _round2((expCats[e.category] ?? 0) + e.amount);
      }
    }

    double purchasesTaxable = 0;
    double purchaseGstItc = 0;
    for (final p in purchases) {
      if (p.isDeleted || !isWithinRange(p.billDate, start, end)) continue;
      purchasesTaxable = _round2(purchasesTaxable + p.subtotalTaxable + p.otherCharges);
      if (p.isEligibleItc) {
        purchaseGstItc = _round2(purchaseGstItc + p.totalTax);
      }
    }

    double staffPayrollExpense = 0;
    for (final run in payrollRuns) {
      if (run.isDeleted || !run.isPaid || !run.linkToAccounts) continue;
      final dt = run.paidAt ?? run.createdAt;
      if (!isWithinRange(dt, start, end)) continue;
      staffPayrollExpense = _round2(staffPayrollExpense + run.earnedSalary);
    }

    final invSummary = InventoryService.buildInventorySummary(
      rawMaterials: rawMaterials,
      products: products,
      orders: orders,
      movements: stockMovements,
      promoStart: start,
      promoEnd: end,
    );

    return PnlSummary(
      billableOrdersCount: billableCount,
      promoOrdersCount: promoCount,
      rtoOrdersCount: rtoCount,
      salesTaxable: salesTaxable,
      salesGst: salesGst,
      salesBilledTotal: salesBilledTotal,
      salesCollected: salesCollected,
      salesPending: salesPending,
      creditNotesTaxable: creditNotesTaxable,
      debitNotesTaxable: debitNotesTaxable,
      rtoLogisticsLoss: rtoLoss,
      otherIncome: otherIncome,
      purchasesTaxable: purchasesTaxable,
      purchaseGstItc: purchaseGstItc,
      totalExpenses: totalExpenses,
      expenseGstInput: expenseGstInput,
      promoSampleCost: invSummary.promoSampleCost,
      staffPayrollExpense: staffPayrollExpense,
      rawInventoryValue: invSummary.rawStockValue,
      finishedInventoryValue: invSummary.finishedStockValue,
      expenseByCategory: expCats,
      incomeByCategory: incCats,
    );
  }

  static List<StaffSummary> buildStaffSummaries({
    required List<StaffModel> staff,
    required List<StaffAdvanceModel> advances,
    required List<PayrollRunModel> payrollRuns,
  }) {
    final activeStaff = staff.where((s) => !s.isDeleted).toList();
    final activeAdv = advances.where((a) => !a.isDeleted).toList();
    final activeRuns = payrollRuns.where((r) => !r.isDeleted).toList();

    return activeStaff.map((member) {
      double given = 0;
      double recovered = 0;
      for (final a in activeAdv) {
        if (a.staffId != member.id) continue;
        if (a.isGiven) {
          given = _round2(given + a.amount);
        } else {
          recovered = _round2(recovered + a.amount);
        }
      }
      double advDeducted = 0;
      double salaryPaid = 0;
      for (final r in activeRuns) {
        if (r.staffId != member.id) continue;
        advDeducted = _round2(advDeducted + r.advanceDeducted);
        if (r.isPaid) {
          salaryPaid = _round2(salaryPaid + r.earnedSalary);
        }
      }
      final pending = _round2(given - recovered - advDeducted);
      return StaffSummary(
        staff: member,
        advancesGiven: given,
        advancesRecovered: recovered,
        payrollAdvanceDeducted: advDeducted,
        pendingAdvanceBalance: pending > 0 ? pending : 0.0,
        totalSalaryPaid: salaryPaid,
      );
    }).toList();
  }

  static BalanceSheetSummary buildBalanceSheetSummary({
    required List<CashAccount> accounts,
    required List<OrderModel> orders,
    required List<LedgerEntry> entries,
    required List<SupplierModel> suppliers,
    required List<PurchaseModel> purchases,
    required List<ProductModel> products,
    required List<RawMaterialModel> rawMaterials,
    required List<StockMovementModel> stockMovements,
    required List<StaffModel> staff,
    required List<StaffAdvanceModel> staffAdvances,
    required List<PayrollRunModel> payrollRuns,
    required BusinessProfile profile,
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    List<PaymentVoucherModel> paymentVouchers = const [],
    Gstr3bSummary? gstr3b,
  }) {
    final accSummaries = buildAccountSummaries(
      accounts: accounts,
      orders: orders,
      entries: entries,
      purchases: purchases,
      linkPurchasePayments: profile.autoLinkPurchaseToCashBank,
      staffAdvances: staffAdvances,
      payrollRuns: payrollRuns,
      creditDebitNotes: creditDebitNotes,
      paymentVouchers: paymentVouchers,
    );
    final cashBankTotal = accSummaries.fold<double>(
        0, (sum, a) => _round2(sum + a.currentBalance));

    double receivables = 0;
    for (final o in orders) {
      if (o.isDeleted || o.isPromotional || o.isRto) continue;
      if (o.balanceDue > 0) {
        receivables = _round2(receivables + o.balanceDue);
      }
    }
    for (final n in creditDebitNotes) {
      if (n.isDeleted || !n.isCreditNote || n.settledViaCash) continue;
      receivables = _round2(receivables - n.totalAmount);
    }
    if (receivables < 0) receivables = 0;

    final inv = InventoryService.buildInventorySummary(
      rawMaterials: rawMaterials,
      products: products,
      orders: orders,
      movements: stockMovements,
    );

    final staffSummaries = buildStaffSummaries(
      staff: staff,
      advances: staffAdvances,
      payrollRuns: payrollRuns,
    );
    final advReceivable = staffSummaries.fold<double>(
        0, (sum, s) => _round2(sum + s.pendingAdvanceBalance));

    final supSummaries = buildSupplierSummaries(
      suppliers: suppliers,
      purchases: purchases,
      creditDebitNotes: creditDebitNotes,
    );
    double payables = supSummaries.fold<double>(
        0, (sum, s) => s.balanceDue > 0 ? _round2(sum + s.balanceDue) : sum);
    // Include unpaid purchase bills without a linked supplier record
    final matchedSupIds = {
      for (final s in suppliers.where((x) => !x.isDeleted)) s.id
    };
    final matchedSupNames = {
      for (final s in suppliers.where((x) => !x.isDeleted))
        s.name.trim().toLowerCase()
    };
    for (final p in purchases) {
      if (p.isDeleted || p.balanceDue <= 0) continue;
      final matched = (p.supplierId.isNotEmpty &&
              matchedSupIds.contains(p.supplierId)) ||
          (p.supplierId.isEmpty &&
              matchedSupNames.contains(p.supplierName.trim().toLowerCase()));
      if (!matched) {
        payables = _round2(payables + p.balanceDue);
      }
    }

    double unpaidPayroll = 0;
    for (final r in payrollRuns) {
      if (r.isDeleted || r.isPaid || r.netPayable <= 0) continue;
      unpaidPayroll = _round2(unpaidPayroll + r.netPayable);
    }

    final resolvedGstr3b = gstr3b ??
        buildGstr3bSummary(
          gstr1: buildGstr1Summary(
            orders: orders,
            products: products,
            profile: profile,
            creditDebitNotes: creditDebitNotes,
          ),
          pnl: buildPnlSummary(
            orders: orders,
            entries: entries,
            purchases: purchases,
            products: products,
            rawMaterials: rawMaterials,
            stockMovements: stockMovements,
            payrollRuns: payrollRuns,
            creditDebitNotes: creditDebitNotes,
          ),
          itc: buildPurchaseItcSummary(purchases: purchases),
          creditDebitNotes: creditDebitNotes,
          includePurchaseItc: profile.autoIncludePurchaseItcInGstr3b,
          isRegularGst: profile.gstRegime != 'composition',
        );

    return BalanceSheetSummary(
      cashAndBankTotal: cashBankTotal,
      customerReceivables: receivables,
      rawInventoryValue: inv.rawStockValue,
      finishedInventoryValue: inv.finishedStockValue,
      staffAdvancesReceivable: advReceivable,
      gstItcCredit: resolvedGstr3b.itcCarryForward,
      supplierPayables: payables,
      unpaidPayrollLiability: unpaidPayroll,
      gstPayableLiability: resolvedGstr3b.netTaxPayable,
    );
  }

  static List<SupplierPayableSummary> buildSupplierSummaries({
    required List<SupplierModel> suppliers,
    required List<PurchaseModel> purchases,
    List<CreditDebitNoteModel> creditDebitNotes = const [],
  }) {
    final activeSuppliers = suppliers.where((s) => !s.isDeleted).toList();
    final activePurchases = purchases.where((p) => !p.isDeleted).toList();
    final activeDebitNotes = creditDebitNotes
        .where((n) => !n.isDeleted && n.isDebitNote && !n.settledViaCash)
        .toList();

    return activeSuppliers.map((sup) {
      final supNameLower = sup.name.trim().toLowerCase();
      final matched = activePurchases
          .where((p) =>
              (p.supplierId.isNotEmpty && p.supplierId == sup.id) ||
              (p.supplierId.isEmpty &&
                  p.supplierName.trim().toLowerCase() == supNameLower))
          .toList();
      final billed = matched.fold<double>(
          0, (sum, p) => _round2(sum + p.grandTotal));
      final paid = matched.fold<double>(
          0, (sum, p) => _round2(sum + p.paidAmount));
      final debitNotes = activeDebitNotes
          .where((n) => n.partyName.trim().toLowerCase() == supNameLower)
          .fold<double>(0, (sum, n) => _round2(sum + n.totalAmount));
      final balance = _round2(sup.openingPayable + billed - paid - debitNotes);
      return SupplierPayableSummary(
        supplier: sup,
        billCount: matched.length,
        totalBilled: billed,
        totalPaid: paid,
        balanceDue: balance > 0 ? balance : 0.0,
      );
    }).toList()
      ..sort((a, b) => b.balanceDue.compareTo(a.balanceDue));
  }

  static PurchaseItcSummary buildPurchaseItcSummary({
    required List<PurchaseModel> purchases,
    DateTime? start,
    DateTime? end,
  }) {
    int billCount = 0;
    double totalTaxable = 0;
    double cgst = 0;
    double sgst = 0;
    double igst = 0;
    double totalItc = 0;
    double totalBilled = 0;
    double totalPaid = 0;
    double totalPayable = 0;
    final eligible = <PurchaseModel>[];

    for (final p in purchases) {
      if (p.isDeleted || !isWithinRange(p.billDate, start, end)) continue;
      billCount++;
      totalBilled = _round2(totalBilled + p.grandTotal);
      totalPaid = _round2(totalPaid + p.paidAmount);
      totalPayable = _round2(totalPayable + p.balanceDue);
      if (p.isEligibleItc) {
        eligible.add(p);
        totalTaxable = _round2(totalTaxable + p.subtotalTaxable);
        cgst = _round2(cgst + p.cgstTotal);
        sgst = _round2(sgst + p.sgstTotal);
        igst = _round2(igst + p.igstTotal);
        totalItc = _round2(totalItc + p.totalTax);
      }
    }

    return PurchaseItcSummary(
      billCount: billCount,
      itcBillCount: eligible.length,
      totalTaxable: totalTaxable,
      cgstItc: cgst,
      sgstItc: sgst,
      igstItc: igst,
      totalItc: totalItc,
      totalBilled: totalBilled,
      totalPaid: totalPaid,
      totalPayable: totalPayable,
      eligibleBills: eligible,
    );
  }

  static Gstr3bSummary buildGstr3bSummary({
    required Gstr1Summary gstr1,
    required PnlSummary pnl,
    required PurchaseItcSummary itc,
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    DateTime? start,
    DateTime? end,
    bool includePurchaseItc = true,
    bool isRegularGst = true,
  }) {
    double debitNoteItcCgst = 0;
    double debitNoteItcSgst = 0;
    double debitNoteItcIgst = 0;
    double debitNoteItcTotal = 0;
    for (final n in creditDebitNotes) {
      if (n.isDeleted || !n.isDebitNote) continue;
      if (!isWithinRange(n.date, start, end)) continue;
      debitNoteItcCgst = _round2(debitNoteItcCgst + n.cgstTotal);
      debitNoteItcSgst = _round2(debitNoteItcSgst + n.sgstTotal);
      debitNoteItcIgst = _round2(debitNoteItcIgst + n.igstTotal);
      debitNoteItcTotal = _round2(debitNoteItcTotal + n.totalTax);
    }

    final pCgst = (isRegularGst && includePurchaseItc)
        ? (itc.cgstItc - debitNoteItcCgst).clamp(0.0, double.infinity)
        : 0.0;
    final pSgst = (isRegularGst && includePurchaseItc)
        ? (itc.sgstItc - debitNoteItcSgst).clamp(0.0, double.infinity)
        : 0.0;
    final pIgst = (isRegularGst && includePurchaseItc)
        ? (itc.igstItc - debitNoteItcIgst).clamp(0.0, double.infinity)
        : 0.0;
    final pTotal = (isRegularGst && includePurchaseItc)
        ? _round2((itc.totalItc - debitNoteItcTotal).clamp(0.0, double.infinity))
        : 0.0;
    final expInput = isRegularGst ? pnl.expenseGstInput : 0.0;
    final totalItc = _round2(pTotal + expInput);
    final rawNet = _round2(gstr1.totalOutputTax - totalItc);

    return Gstr3bSummary(
      isRegularGst: isRegularGst,
      outputCgst: _round2(gstr1.totalCgst - gstr1.creditNoteCgst),
      outputSgst: _round2(gstr1.totalSgst - gstr1.creditNoteSgst),
      outputIgst: _round2(gstr1.totalIgst - gstr1.creditNoteIgst),
      outputTotal: gstr1.totalOutputTax,
      purchaseItcCgst: _round2(pCgst),
      purchaseItcSgst: _round2(pSgst),
      purchaseItcIgst: _round2(pIgst),
      purchaseItcTotal: pTotal,
      expenseGstInput: expInput,
      totalEligibleItc: totalItc,
      netTaxPayable: rawNet > 0 ? rawNet : 0.0,
      itcCarryForward: rawNet < 0 ? _round2(-rawNet) : 0.0,
    );
  }

  static Gstr1Summary buildGstr1Summary({
    required List<OrderModel> orders,
    required List<ProductModel> products,
    required BusinessProfile profile,
    List<CreditDebitNoteModel> creditDebitNotes = const [],
    DateTime? start,
    DateTime? end,
  }) {
    final prodById = {for (final p in products) p.id: p};
    final prodByName = {
      for (final p in products) p.name.trim().toLowerCase(): p
    };

    final b2b = <Gstr1InvoiceRow>[];
    final b2c = <Gstr1InvoiceRow>[];
    final stateBuckets = <String, Gstr1StateSummary>{};
    final hsnBuckets = <String, Gstr1HsnSummary>{};
    int promoExcluded = 0;

    double totalTaxable = 0;
    double totalCgst = 0;
    double totalSgst = 0;
    double totalIgst = 0;
    double totalInvVal = 0;

    for (final o in orders) {
      if (o.isDeleted || !isWithinRange(o.createdAt, start, end)) continue;
      if (o.isPromotional || o.isRto) {
        promoExcluded++;
        continue;
      }

      final verifiedInter = PincodeService.verifyInterStateSupply(
        businessState: profile.businessState,
        businessStateCode: profile.businessStateCode,
        businessPincode: profile.businessPincode,
        customerState: o.placeOfSupply,
        customerPincode: o.pincode,
      );
      final isInterState = verifiedInter ?? o.isInterState;
      final placeOfSupply = o.placeOfSupply.trim().isNotEmpty
          ? o.placeOfSupply.trim()
          : (profile.businessState.trim().isNotEmpty
              ? profile.businessState.trim()
              : 'Local / Intra-State');

      double invTaxable = 0;
      double invTax = 0;
      final discountFactor = o.subtotal > 0
          ? ((o.subtotal - o.discountAmount).clamp(0.0, o.subtotal) /
              o.subtotal)
          : 1.0;

      for (final item in o.items) {
        final prod = prodById[item.productId] ??
            prodByName[item.productName.trim().toLowerCase()];
        final hsn = item.hsnCode.trim().isNotEmpty
            ? item.hsnCode.trim()
            : (prod?.hsnCode.trim() ?? '-');
        final gstRate =
            item.gstPercent > 0 ? item.gstPercent : (prod?.gstPercent ?? 0);
        final inclusive =
            item.gstPercent > 0 ? item.gstInclusive : (prod?.gstInclusive ?? true);

        double taxable;
        double tax;
        final lineAfterDisc = _round2(item.lineSubtotal * discountFactor);
        if (item.taxableAmount > 0 || item.taxAmount > 0) {
          taxable = item.taxableAmount;
          tax = item.taxAmount;
        } else if (gstRate > 0) {
          if (inclusive) {
            taxable = _round2(lineAfterDisc / (1 + gstRate / 100.0));
            tax = _round2(lineAfterDisc - taxable);
          } else {
            taxable = lineAfterDisc;
            tax = _round2(taxable * (gstRate / 100.0));
          }
        } else {
          taxable = lineAfterDisc;
          tax = 0;
        }

        invTaxable = _round2(invTaxable + taxable);
        invTax = _round2(invTax + tax);

        final itemCgst = isInterState ? 0.0 : _round2(tax / 2);
        final itemSgst = isInterState ? 0.0 : _round2(tax - itemCgst);
        final itemIgst = isInterState ? tax : 0.0;

        final hsnKey = '${hsn.isEmpty ? "-" : hsn}|${gstRate.toStringAsFixed(1)}';
        final prevHsn = hsnBuckets[hsnKey];
        hsnBuckets[hsnKey] = Gstr1HsnSummary(
          hsnCode: hsn.isEmpty ? '-' : hsn,
          gstRate: gstRate,
          totalQty: (prevHsn?.totalQty ?? 0) + item.quantity,
          taxableValue: _round2((prevHsn?.taxableValue ?? 0) + taxable),
          cgst: _round2((prevHsn?.cgst ?? 0) + itemCgst),
          sgst: _round2((prevHsn?.sgst ?? 0) + itemSgst),
          igst: _round2((prevHsn?.igst ?? 0) + itemIgst),
        );
      }

      if (o.taxableSubtotal > 0) invTaxable = o.taxableSubtotal;
      if (o.totalTax > 0) invTax = o.totalTax;
      if (invTaxable == 0 && o.items.isEmpty && o.totalAmount > 0) {
        invTaxable = _round2(o.totalAmount - invTax);
      }

      final cgst = isInterState ? 0.0 : _round2(invTax / 2);
      final sgst = isInterState ? 0.0 : _round2(invTax - cgst);
      final igst = isInterState ? invTax : 0.0;
      final isB2b = o.customerGstin.trim().isNotEmpty;

      final row = Gstr1InvoiceRow(
        order: o,
        isB2b: isB2b,
        isInterState: isInterState,
        placeOfSupply: placeOfSupply,
        taxableValue: invTaxable,
        cgst: cgst,
        sgst: sgst,
        igst: igst,
        totalTax: invTax,
        invoiceTotal: o.totalAmount,
      );

      if (isB2b) {
        b2b.add(row);
      } else {
        b2c.add(row);
        final stateKey = '${placeOfSupply.toLowerCase()}|$isInterState';
        final prevSt = stateBuckets[stateKey];
        stateBuckets[stateKey] = Gstr1StateSummary(
          state: placeOfSupply,
          isInterState: isInterState,
          invoiceCount: (prevSt?.invoiceCount ?? 0) + 1,
          taxableValue: _round2((prevSt?.taxableValue ?? 0) + invTaxable),
          cgst: _round2((prevSt?.cgst ?? 0) + cgst),
          sgst: _round2((prevSt?.sgst ?? 0) + sgst),
          igst: _round2((prevSt?.igst ?? 0) + igst),
          invoiceTotal: _round2((prevSt?.invoiceTotal ?? 0) + o.totalAmount),
        );
      }

      totalTaxable = _round2(totalTaxable + invTaxable);
      totalCgst = _round2(totalCgst + cgst);
      totalSgst = _round2(totalSgst + sgst);
      totalIgst = _round2(totalIgst + igst);
      totalInvVal = _round2(totalInvVal + o.totalAmount);
    }

    final activeCreditNotes = <CreditDebitNoteModel>[];
    double cnTaxable = 0;
    double cnCgst = 0;
    double cnSgst = 0;
    double cnIgst = 0;
    double cnTotal = 0;
    for (final n in creditDebitNotes) {
      if (n.isDeleted || !n.isCreditNote || !isWithinRange(n.date, start, end)) {
        continue;
      }
      activeCreditNotes.add(n);
      cnTaxable = _round2(cnTaxable + n.subtotalTaxable);
      cnCgst = _round2(cnCgst + n.cgstTotal);
      cnSgst = _round2(cnSgst + n.sgstTotal);
      cnIgst = _round2(cnIgst + n.igstTotal);
      cnTotal = _round2(cnTotal + n.totalAmount);
    }

    final statesList = stateBuckets.values.toList()
      ..sort((a, b) => b.invoiceTotal.compareTo(a.invoiceTotal));
    final hsnList = hsnBuckets.values.toList()
      ..sort((a, b) => b.taxableValue.compareTo(a.taxableValue));

    return Gstr1Summary(
      b2bInvoices: b2b,
      b2cInvoices: b2c,
      b2cByState: statesList,
      hsnSummary: hsnList,
      creditNotes: activeCreditNotes,
      promoExcludedCount: promoExcluded,
      totalTaxable: totalTaxable,
      totalCgst: totalCgst,
      totalSgst: totalSgst,
      totalIgst: totalIgst,
      totalInvoiceValue: totalInvVal,
      creditNoteTaxable: cnTaxable,
      creditNoteCgst: cnCgst,
      creditNoteSgst: cnSgst,
      creditNoteIgst: cnIgst,
      creditNoteTotal: cnTotal,
    );
  }

  static String _csvCell(Object value) {
    final s = '$value'.replaceAll('"', '""');
    return '"$s"';
  }

  static String buildGstr1Csv(Gstr1Summary summary) {
    final buf = StringBuffer();
    buf.writeln('SECTION,INVOICE_NO,DATE,CUSTOMER,GSTIN,PLACE_OF_SUPPLY,TAXABLE,CGST,SGST,IGST,TOTAL_TAX,INVOICE_TOTAL');
    for (final r in [...summary.b2bInvoices, ...summary.b2cInvoices]) {
      final d = r.order.createdAt.toIso8601String().substring(0, 10);
      buf.writeln([
        _csvCell(r.isB2b ? 'B2B' : 'B2C'),
        _csvCell(r.order.displayInvoiceNumber),
        _csvCell(d),
        _csvCell(r.order.customerName),
        _csvCell(r.order.customerGstin),
        _csvCell(r.placeOfSupply),
        r.taxableValue.toStringAsFixed(2),
        r.cgst.toStringAsFixed(2),
        r.sgst.toStringAsFixed(2),
        r.igst.toStringAsFixed(2),
        r.totalTax.toStringAsFixed(2),
        r.invoiceTotal.toStringAsFixed(2),
      ].join(','));
    }
    buf.writeln();
    buf.writeln('HSN_SUMMARY,GST_RATE,QTY,TAXABLE,CGST,SGST,IGST,TOTAL_TAX');
    for (final h in summary.hsnSummary) {
      buf.writeln([
        _csvCell(h.hsnCode),
        h.gstRate.toStringAsFixed(1),
        h.totalQty,
        h.taxableValue.toStringAsFixed(2),
        h.cgst.toStringAsFixed(2),
        h.sgst.toStringAsFixed(2),
        h.igst.toStringAsFixed(2),
        h.totalTax.toStringAsFixed(2),
      ].join(','));
    }
    return buf.toString();
  }

  static String buildLedgerCsv(List<LedgerEntry> entries, Map<String, String> accountNames) {
    final buf = StringBuffer();
    buf.writeln('DATE,TYPE,CATEGORY,TITLE,PARTY,BILL_NO,ACCOUNT,PAYMENT_MODE,AMOUNT,GST_AMOUNT,NOTES');
    for (final e in entries) {
      if (e.isDeleted) continue;
      buf.writeln([
        _csvCell(e.date.toIso8601String().substring(0, 10)),
        _csvCell(e.type.toUpperCase()),
        _csvCell(e.category),
        _csvCell(e.title),
        _csvCell(e.partyName),
        _csvCell(e.invoiceOrBillNo),
        _csvCell(accountNames[e.accountId] ?? e.accountId),
        _csvCell(e.paymentMode),
        e.amount.toStringAsFixed(2),
        e.gstAmount.toStringAsFixed(2),
        _csvCell(e.notes),
      ].join(','));
    }
    return buf.toString();
  }

  static String buildPurchaseItcCsv(PurchaseItcSummary summary) {
    final buf = StringBuffer();
    buf.writeln(
        'BILL_DATE,BILL_NO,SUPPLIER,GSTIN,PLACE_OF_SUPPLY,GST_MODE,TAXABLE,CGST_ITC,SGST_ITC,IGST_ITC,TOTAL_ITC,GRAND_TOTAL,PAID,BALANCE_DUE');
    for (final p in summary.eligibleBills) {
      final d = p.billDate.toIso8601String().substring(0, 10);
      buf.writeln([
        _csvCell(d),
        _csvCell(p.billNumber),
        _csvCell(p.supplierName),
        _csvCell(p.supplierGstin),
        _csvCell(p.placeOfSupply),
        _csvCell(p.gstMode),
        p.subtotalTaxable.toStringAsFixed(2),
        p.cgstTotal.toStringAsFixed(2),
        p.sgstTotal.toStringAsFixed(2),
        p.igstTotal.toStringAsFixed(2),
        p.totalTax.toStringAsFixed(2),
        p.grandTotal.toStringAsFixed(2),
        p.paidAmount.toStringAsFixed(2),
        p.balanceDue.toStringAsFixed(2),
      ].join(','));
    }
    return buf.toString();
  }

  /// Generates GSTN Portal-compatible GSTR-1 JSON payload (B2B, B2CS, HSN & Doc summary).
  static String buildGstr1Json({
    required Gstr1Summary summary,
    required BusinessProfile profile,
    String fp = '',
  }) {
    final now = DateTime.now();
    final resolvedFp = fp.trim().isNotEmpty
        ? fp.trim()
        : '${now.month.toString().padLeft(2, '0')}${now.year}';

    final b2bByGstin = <String, List<Map<String, dynamic>>>{};
    for (final r in summary.b2bInvoices) {
      final ctin = r.order.customerGstin.trim().toUpperCase();
      final d = r.order.createdAt;
      final idt =
          '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
      final posCode = PincodeService.stateCodeForState(r.placeOfSupply) ??
          (profile.businessStateCode.isNotEmpty
              ? profile.businessStateCode
              : '32');
      final firstRate = r.order.items.isNotEmpty
          ? r.order.items.first.gstPercent
          : (r.taxableValue > 0
              ? _round2((r.totalTax / r.taxableValue) * 100)
              : 0.0);
      b2bByGstin.putIfAbsent(ctin, () => []).add({
        'inum': r.order.displayInvoiceNumber,
        'idt': idt,
        'val': _round2(r.invoiceTotal),
        'pos': posCode,
        'rchrg': 'N',
        'inv_typ': 'R',
        'itms': [
          {
            'num': 1,
            'itm_det': {
              'rt': firstRate,
              'txval': _round2(r.taxableValue),
              'iamt': _round2(r.igst),
              'camt': _round2(r.cgst),
              'samt': _round2(r.sgst),
              'csamt': 0.0,
            }
          }
        ],
      });
    }

    final b2csRows = summary.b2cByState.map((st) {
      final posCode = PincodeService.stateCodeForState(st.state) ??
          (profile.businessStateCode.isNotEmpty
              ? profile.businessStateCode
              : '32');
      final rate = st.taxableValue > 0
          ? _round2((st.totalTax / st.taxableValue) * 100)
          : 0.0;
      return {
        'sply_ty': st.isInterState ? 'INTER' : 'INTRA',
        'pos': posCode,
        'typ': 'OE',
        'rt': rate,
        'txval': _round2(st.taxableValue),
        'iamt': _round2(st.igst),
        'camt': _round2(st.cgst),
        'samt': _round2(st.sgst),
        'csamt': 0.0,
      };
    }).toList();

    final hsnData = <Map<String, dynamic>>[];
    for (int i = 0; i < summary.hsnSummary.length; i++) {
      final h = summary.hsnSummary[i];
      hsnData.add({
        'num': i + 1,
        'hsn_sc': h.hsnCode == '-' ? '2103' : h.hsnCode,
        'uqc': 'NOS',
        'qty': h.totalQty,
        'rt': h.gstRate,
        'val': _round2(h.taxableValue + h.totalTax),
        'txval': _round2(h.taxableValue),
        'iamt': _round2(h.igst),
        'camt': _round2(h.cgst),
        'samt': _round2(h.sgst),
        'csamt': 0.0,
      });
    }

    final cdnrByGstin = <String, List<Map<String, dynamic>>>{};
    for (final cn in summary.creditNotes) {
      final ctin = cn.partyGstin.trim().toUpperCase();
      if (ctin.isEmpty) continue;
      final d = cn.date;
      final ntDt =
          '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
      final posCode = PincodeService.stateCodeForState(cn.placeOfSupply) ??
          (profile.businessStateCode.isNotEmpty
              ? profile.businessStateCode
              : '32');
      final rate = cn.subtotalTaxable > 0
          ? _round2((cn.totalTax / cn.subtotalTaxable) * 100)
          : 0.0;
      cdnrByGstin.putIfAbsent(ctin, () => []).add({
        'nt_num': cn.noteNumber,
        'nt_dt': ntDt,
        'ntty': 'C',
        'val': _round2(cn.totalAmount),
        'pos': posCode,
        'rchrg': 'N',
        'inv_typ': 'R',
        'itms': [
          {
            'num': 1,
            'itm_det': {
              'rt': rate,
              'txval': _round2(cn.subtotalTaxable),
              'iamt': _round2(cn.igstTotal),
              'camt': _round2(cn.cgstTotal),
              'samt': _round2(cn.sgstTotal),
              'csamt': 0.0,
            }
          }
        ],
      });
    }

    final payload = {
      'gstin': profile.gstin.trim().toUpperCase(),
      'legal_name': profile.legalName.trim().isNotEmpty
          ? profile.legalName.trim()
          : profile.brandName,
      'fp': resolvedFp,
      'gt': _round2(summary.netInvoiceValue),
      'cur_gt': _round2(summary.netInvoiceValue),
      'b2b': b2bByGstin.entries
          .map((e) => {'ctin': e.key, 'inv': e.value})
          .toList(),
      'b2cs': b2csRows,
      if (cdnrByGstin.isNotEmpty)
        'cdnr': cdnrByGstin.entries
            .map((e) => {'ctin': e.key, 'nt': e.value})
            .toList(),
      'hsn': {'data': hsnData},
      'doc_issue': {
        'total_invoices': summary.totalBillableInvoices,
        'credit_notes': summary.creditNotes.length,
        'promo_excluded': summary.promoExcludedCount,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  // -------------------- Phase 7, 8 & 9 Enterprise Analytics & Controls --------------------

  static bool isDateLocked(DateTime date, String lockedMonth) {
    final clean = lockedMonth.trim();
    if (clean.isEmpty) return false;
    final parts = clean.split('-');
    if (parts.length != 2) return false;
    final lockYear = int.tryParse(parts[0]);
    final lockMon = int.tryParse(parts[1]);
    if (lockYear == null || lockMon == null || lockMon < 1 || lockMon > 12) {
      return false;
    }
    return date.year < lockYear ||
        (date.year == lockYear && date.month <= lockMon);
  }

  static bool isValidGstin(String gstin) {
    final cleaned = gstin.trim().toUpperCase();
    if (cleaned.isEmpty) return false;
    final reg = RegExp(
        r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');
    return reg.hasMatch(cleaned);
  }

  static List<CustomerCreditAgingRow> buildCustomerReceivablesAging({
    required List<CustomerModel> customers,
    required List<OrderModel> orders,
    List<CreditDebitNoteModel> creditNotes = const [],
    DateTime? asOfDate,
  }) {
    final now = asOfDate ?? DateTime.now();
    final activeCustomers = customers.where((c) => !c.isDeleted).toList();
    final activeCreditNotes = creditNotes
        .where((n) => !n.isDeleted && n.isCreditNote && !n.settledViaCash)
        .toList();

    final rows = <CustomerCreditAgingRow>[];
    for (final c in activeCustomers) {
      final normName = c.name.trim().toLowerCase();
      final normPhone = c.phone.replaceAll(RegExp(r'[^0-9]'), '');
      final dueOrders = orders.where((o) {
        if (o.isDeleted || o.isPromotional || o.isRto || o.balanceDue <= 0) {
          return false;
        }
        final oPhone = o.phone.replaceAll(RegExp(r'[^0-9]'), '');
        if (normPhone.length >= 10 &&
            oPhone.length >= 10 &&
            oPhone.endsWith(normPhone.substring(normPhone.length - 10))) {
          return true;
        }
        return o.customerName.trim().toLowerCase() == normName;
      }).toList();

      double b0 = 0;
      double b31 = 0;
      double b61 = 0;
      int maxDays = 0;
      for (final o in dueOrders) {
        final days = now.difference(o.createdAt).inDays;
        if (days > maxDays) maxDays = days;
        if (days <= 30) {
          b0 = _round2(b0 + o.balanceDue);
        } else if (days <= 60) {
          b31 = _round2(b31 + o.balanceDue);
        } else {
          b61 = _round2(b61 + o.balanceDue);
        }
      }

      double cnAdj = 0;
      for (final n in activeCreditNotes) {
        if (n.partyName.trim().toLowerCase() == normName) {
          cnAdj = _round2(cnAdj + n.totalAmount);
        }
      }

      final rawDue = _round2(b0 + b31 + b61);
      final netDue = (rawDue - cnAdj) > 0 ? _round2(rawDue - cnAdj) : 0.0;
      final overLimit = c.creditLimit > 0 && netDue > c.creditLimit;

      rows.add(CustomerCreditAgingRow(
        customer: c,
        unpaidCount: dueOrders.length,
        bucket0To30: b0,
        bucket31To60: b31,
        bucket61Plus: b61,
        creditNoteAdjusted: cnAdj,
        totalDue: netDue,
        maxOverdueDays: maxDays,
        overLimit: overLimit,
      ));
    }

    rows.sort((a, b) => b.totalDue.compareTo(a.totalDue));
    return rows;
  }

  static List<SupplierPayableAgingRow> buildSupplierPayablesAging({
    required List<SupplierModel> suppliers,
    required List<PurchaseModel> purchases,
    List<CreditDebitNoteModel> debitNotes = const [],
    DateTime? asOfDate,
  }) {
    final now = asOfDate ?? DateTime.now();
    final activeSups = suppliers.where((s) => !s.isDeleted).toList();
    final activeDebit = debitNotes
        .where((n) => !n.isDeleted && n.isDebitNote && !n.settledViaCash)
        .toList();

    final rows = <SupplierPayableAgingRow>[];
    for (final s in activeSups) {
      final normName = s.name.trim().toLowerCase();
      final matchedBills = purchases
          .where((p) =>
              !p.isDeleted &&
              p.balanceDue > 0 &&
              ((p.supplierId.isNotEmpty && p.supplierId == s.id) ||
                  (p.supplierId.isEmpty &&
                      p.supplierName.trim().toLowerCase() == normName)))
          .toList();

      double b0 = 0;
      double b31 = 0;
      double b61 = 0;
      for (final p in matchedBills) {
        final days = now.difference(p.billDate).inDays;
        if (days <= 30) {
          b0 = _round2(b0 + p.balanceDue);
        } else if (days <= 60) {
          b31 = _round2(b31 + p.balanceDue);
        } else {
          b61 = _round2(b61 + p.balanceDue);
        }
      }
      if (s.openingPayable > 0) {
        b61 = _round2(b61 + s.openingPayable);
      }

      double dnAdj = 0;
      for (final n in activeDebit) {
        if (n.partyName.trim().toLowerCase() == normName) {
          dnAdj = _round2(dnAdj + n.totalAmount);
        }
      }

      final rawDue = _round2(b0 + b31 + b61);
      final netDue = (rawDue - dnAdj) > 0 ? _round2(rawDue - dnAdj) : 0.0;

      rows.add(SupplierPayableAgingRow(
        supplier: s,
        unpaidCount: matchedBills.length,
        bucket0To30: b0,
        bucket31To60: b31,
        bucket61Plus: b61,
        debitNoteAdjusted: dnAdj,
        totalDue: netDue,
      ));
    }

    rows.sort((a, b) => b.totalDue.compareTo(a.totalDue));
    return rows;
  }

  static List<PartyStatementRow> buildCustomerStatementMovements({
    required CustomerModel customer,
    required List<OrderModel> orders,
    List<CreditDebitNoteModel> creditNotes = const [],
    List<PaymentVoucherModel> paymentVouchers = const [],
    DateTime? start,
    DateTime? end,
  }) {
    final normName = customer.name.trim().toLowerCase();
    final normPhone = customer.phone.replaceAll(RegExp(r'[^0-9]'), '');

    bool matchesCustomer(String name, String phone) {
      final p = phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (normPhone.length >= 10 &&
          p.length >= 10 &&
          p.endsWith(normPhone.substring(normPhone.length - 10))) {
        return true;
      }
      return name.trim().toLowerCase() == normName;
    }

    final events = <({
      DateTime date,
      String refNo,
      String desc,
      double debit,
      double credit,
    })>[];

    for (final o in orders) {
      if (o.isDeleted || o.isPromotional || o.isRto) continue;
      if (!matchesCustomer(o.customerName, o.phone)) continue;
      events.add((
        date: o.createdAt,
        refNo: o.displayInvoiceNumber,
        desc: o.isPosOrder ? 'Mobile POS Invoice' : 'Sales Invoice (${o.status})',
        debit: o.totalAmount,
        credit: 0,
      ));
      final directPaid = _round2(o.effectivePaidAmount - o.voucherAllocatedAmount);
      if (directPaid > 0.005) {
        events.add((
          date: o.paidAt ?? o.createdAt,
          refNo: o.displayInvoiceNumber,
          desc: 'Payment Received (${o.paymentMode.isEmpty ? o.paymentStatus : o.paymentMode})',
          debit: 0,
          credit: directPaid,
        ));
      }
    }

    for (final pv in paymentVouchers) {
      if (pv.isDeleted || !pv.isPaymentIn || pv.totalAmount <= 0) continue;
      final match = (pv.partyId.isNotEmpty && pv.partyId == customer.id) ||
          matchesCustomer(pv.partyName, pv.partyPhone);
      if (!match) continue;
      final allocDesc = pv.allocations.isNotEmpty
          ? ' (${pv.allocations.map((a) => a.billNumber).join(", ")})'
          : (pv.advanceAmount > 0 ? ' (Advance)' : '');
      events.add((
        date: pv.date,
        refNo: pv.displayVoucherNumber,
        desc: 'Payment-In · ${pv.paymentMode}$allocDesc',
        debit: 0,
        credit: pv.totalAmount,
      ));
    }

    for (final n in creditNotes) {
      if (n.isDeleted || !n.isCreditNote) continue;
      if (n.partyName.trim().toLowerCase() != normName) continue;
      events.add((
        date: n.date,
        refNo: n.noteNumber,
        desc: 'Credit Note (${n.reason})',
        debit: 0,
        credit: n.totalAmount,
      ));
    }

    return _finalizePartyStatement(events, start: start, end: end, creditIsPositive: false);
  }

  static List<PartyStatementRow> buildSupplierStatementMovements({
    required SupplierModel supplier,
    required List<PurchaseModel> purchases,
    List<CreditDebitNoteModel> debitNotes = const [],
    List<PaymentVoucherModel> paymentVouchers = const [],
    DateTime? start,
    DateTime? end,
  }) {
    final normName = supplier.name.trim().toLowerCase();
    final normPhone = supplier.phone.replaceAll(RegExp(r'[^0-9]'), '');

    bool matchesSupplier(String id, String name, String phone) {
      if (id.isNotEmpty && id == supplier.id) return true;
      final p = phone.replaceAll(RegExp(r'[^0-9]'), '');
      if (normPhone.length >= 10 &&
          p.length >= 10 &&
          p.endsWith(normPhone.substring(normPhone.length - 10))) {
        return true;
      }
      return name.trim().toLowerCase() == normName;
    }

    final events = <({
      DateTime date,
      String refNo,
      String desc,
      double debit,
      double credit,
    })>[];

    if (supplier.openingPayable > 0) {
      events.add((
        date: supplier.createdAt,
        refNo: 'OPENING',
        desc: 'Opening Payable Balance',
        debit: 0,
        credit: supplier.openingPayable,
      ));
    }

    for (final p in purchases) {
      if (p.isDeleted) continue;
      final match = (p.supplierId.isNotEmpty && p.supplierId == supplier.id) ||
          (p.supplierId.isEmpty &&
              p.supplierName.trim().toLowerCase() == normName);
      if (!match) continue;
      events.add((
        date: p.billDate,
        refNo: p.billNumber,
        desc: 'Purchase Bill',
        debit: 0,
        credit: p.grandTotal,
      ));
      if (p.payments.isNotEmpty) {
        for (final pay in p.payments) {
          if (pay.voucherId.isNotEmpty || pay.amount <= 0) continue;
          events.add((
            date: pay.date,
            refNo: p.billNumber,
            desc: 'Paid (${pay.paymentMode})',
            debit: pay.amount,
            credit: 0,
          ));
        }
      } else if (p.paidAmount > 0) {
        events.add((
          date: p.billDate,
          refNo: p.billNumber,
          desc: 'Paid (${p.paymentMode})',
          debit: p.paidAmount,
          credit: 0,
        ));
      }
    }

    for (final pv in paymentVouchers) {
      if (pv.isDeleted || !pv.isPaymentOut || pv.totalAmount <= 0) continue;
      if (!matchesSupplier(pv.partyId, pv.partyName, pv.partyPhone)) continue;
      final allocDesc = pv.allocations.isNotEmpty
          ? ' (${pv.allocations.map((a) => a.billNumber).join(", ")})'
          : (pv.advanceAmount > 0 ? ' (Advance)' : '');
      events.add((
        date: pv.date,
        refNo: pv.displayVoucherNumber,
        desc: 'Payment-Out · ${pv.paymentMode}$allocDesc',
        debit: pv.totalAmount,
        credit: 0,
      ));
    }

    for (final n in debitNotes) {
      if (n.isDeleted || !n.isDebitNote) continue;
      if (n.partyName.trim().toLowerCase() != normName) continue;
      events.add((
        date: n.date,
        refNo: n.noteNumber,
        desc: 'Debit Note (${n.reason})',
        debit: n.totalAmount,
        credit: 0,
      ));
    }

    return _finalizePartyStatement(events, start: start, end: end, creditIsPositive: true);
  }

  static List<PartyStatementRow> _finalizePartyStatement(
    List<({DateTime date, String refNo, String desc, double debit, double credit})>
        events, {
    DateTime? start,
    DateTime? end,
    required bool creditIsPositive,
  }) {
    events.sort((a, b) => a.date.compareTo(b.date));
    final startDay =
        start != null ? DateTime(start.year, start.month, start.day) : null;
    final endDay = end != null
        ? DateTime(end.year, end.month, end.day, 23, 59, 59, 999)
        : null;

    double running = 0;
    final out = <PartyStatementRow>[];
    bool openingEmitted = startDay == null;

    for (final e in events) {
      final delta = creditIsPositive ? (e.credit - e.debit) : (e.debit - e.credit);
      if (startDay != null && e.date.isBefore(startDay)) {
        running = _round2(running + delta);
        continue;
      }
      if (!openingEmitted) {
        openingEmitted = true;
        if (running.abs() > 0.005) {
          out.add(PartyStatementRow(
            date: startDay!,
            refNo: 'B/F',
            description: 'Opening Balance Brought Forward',
            debit: !creditIsPositive && running > 0
                ? running
                : (creditIsPositive && running < 0 ? -running : 0),
            credit: creditIsPositive && running > 0
                ? running
                : (!creditIsPositive && running < 0 ? -running : 0),
            runningBalance: running,
          ));
        }
      }
      if (endDay != null && e.date.isAfter(endDay)) {
        continue;
      }
      running = _round2(running + delta);
      out.add(PartyStatementRow(
        date: e.date,
        refNo: e.refNo,
        description: e.desc,
        debit: e.debit,
        credit: e.credit,
        runningBalance: running,
      ));
    }

    if (!openingEmitted && running.abs() > 0.005 && startDay != null) {
      out.add(PartyStatementRow(
        date: startDay,
        refNo: 'B/F',
        description: 'Opening Balance Brought Forward',
        debit: !creditIsPositive && running > 0
            ? running
            : (creditIsPositive && running < 0 ? -running : 0),
        credit: creditIsPositive && running > 0
            ? running
            : (!creditIsPositive && running < 0 ? -running : 0),
        runningBalance: running,
      ));
    }

    return out;
  }

  static List<SkuProfitabilityRow> buildSkuProfitability({
    required List<OrderModel> orders,
    required List<ProductModel> products,
    DateTime? start,
    DateTime? end,
  }) {
    final cogsLookup = <String, double>{};
    for (final p in products) {
      for (final pk in p.packs) {
        cogsLookup['${p.id}__${pk.label.trim().toLowerCase()}'] = pk.unitCogs;
      }
    }

    final acc = <String, ({
      String productId,
      String productName,
      String packLabel,
      int qty,
      double sales,
      double cogs,
    })>{};

    for (final o in orders) {
      if (o.isDeleted || o.isPromotional || o.isRto) continue;
      if (!isWithinRange(o.createdAt, start, end)) continue;
      final discFactor = o.subtotal > 0
          ? ((o.subtotal - o.discountAmount).clamp(0.0, o.subtotal) /
              o.subtotal)
          : 1.0;

      for (final item in o.items) {
        final key = '${item.productId}__${item.packLabel.trim().toLowerCase()}';
        final unitCogs = cogsLookup[key] ?? 0.0;
        final itemSales = _round2(item.lineSubtotal * discFactor);
        final itemCogs = _round2(item.quantity * unitCogs);
        final prev = acc[key];
        acc[key] = (
          productId: item.productId,
          productName: item.productName,
          packLabel: item.packLabel,
          qty: (prev?.qty ?? 0) + item.quantity,
          sales: _round2((prev?.sales ?? 0) + itemSales),
          cogs: _round2((prev?.cogs ?? 0) + itemCogs),
        );
      }
    }

    final rows = acc.values.map((e) {
      final profit = _round2(e.sales - e.cogs);
      final margin = e.sales > 0 ? _round2((profit / e.sales) * 100) : 0.0;
      return SkuProfitabilityRow(
        productId: e.productId,
        productName: e.productName,
        packLabel: e.packLabel,
        unitsSold: e.qty,
        grossSales: e.sales,
        totalCogs: e.cogs,
        grossProfit: profit,
        marginPercent: margin,
      );
    }).toList();

    rows.sort((a, b) => b.grossProfit.compareTo(a.grossProfit));
    return rows;
  }

  static List<PaymentChannelSplitRow> buildPaymentModeSplit({
    required List<OrderModel> orders,
    DateTime? start,
    DateTime? end,
  }) {
    final counts = <String, int>{};
    final totals = <String, double>{};
    for (final o in orders) {
      if (o.isDeleted || o.isPromotional || o.isRto) continue;
      if (!isWithinRange(o.createdAt, start, end)) continue;
      if (o.effectivePaidAmount <= 0) continue;
      final mode =
          o.paymentMode.trim().isEmpty ? 'Unspecified' : o.paymentMode.trim();
      counts[mode] = (counts[mode] ?? 0) + 1;
      totals[mode] = _round2((totals[mode] ?? 0) + o.effectivePaidAmount);
    }
    final list = totals.entries
        .map((e) => PaymentChannelSplitRow(
              mode: e.key,
              orderCount: counts[e.key] ?? 0,
              collectedAmount: e.value,
            ))
        .toList();
    list.sort((a, b) => b.collectedAmount.compareTo(a.collectedAmount));
    return list;
  }

  static ({
    List<BatchExpiryAlert> expiryAlerts,
    List<ReorderSuggestion> reorderSuggestions,
  }) buildExpiryAndReorderAlerts({
    required List<ProductionBatchModel> batches,
    required List<RawMaterialModel> rawMaterials,
    required List<StockMovementModel> stockMovements,
    int alertDaysWindow = 30,
    DateTime? asOfDate,
  }) {
    final now = asOfDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final expiryAlerts = <BatchExpiryAlert>[];
    for (final b in batches) {
      if (b.isDeleted || b.expiryDate == null) continue;
      final expDay =
          DateTime(b.expiryDate!.year, b.expiryDate!.month, b.expiryDate!.day);
      final diff = expDay.difference(today).inDays;
      if (diff <= alertDaysWindow) {
        expiryAlerts.add(BatchExpiryAlert(
          batch: b,
          daysRemaining: diff,
          isExpired: diff < 0,
        ));
      }
    }
    expiryAlerts.sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));

    // Estimate 30-day average daily raw consumption from batch_raw movements
    final cutoff = now.subtract(const Duration(days: 30));
    final usage30d = <String, double>{};
    for (final mv in stockMovements) {
      if (mv.itemType != 'raw' || mv.direction != 'OUT') continue;
      if (mv.date.isBefore(cutoff)) continue;
      usage30d[mv.itemId] = (usage30d[mv.itemId] ?? 0) + mv.qty;
    }

    final suggestions = <ReorderSuggestion>[];
    for (final mat in rawMaterials) {
      if (mat.isDeleted) continue;
      final used = usage30d[mat.id] ?? 0.0;
      final avgDaily = _round2(used / 30.0);
      final daysLeft = avgDaily > 0 ? _round2(mat.currentStock / avgDaily) : 999.0;
      final needsReorder = mat.isLowStock || (avgDaily > 0 && daysLeft <= 14);
      if (needsReorder) {
        final targetCover = avgDaily > 0 ? avgDaily * 30 : mat.minStockAlert * 2;
        final suggested = _round2(
            (targetCover - mat.currentStock).clamp(0.0, double.infinity));
        suggestions.add(ReorderSuggestion(
          material: mat,
          avgDailyUsage: avgDaily,
          daysOfCoverLeft: daysLeft,
          suggestedReorderQty: suggested > 0 ? suggested : mat.minStockAlert,
        ));
      }
    }
    suggestions.sort((a, b) => a.daysOfCoverLeft.compareTo(b.daysOfCoverLeft));

    return (
      expiryAlerts: expiryAlerts,
      reorderSuggestions: suggestions,
    );
  }

  static String buildEwayBillJson({
    required OrderModel order,
    required BusinessProfile profile,
    required List<ProductModel> products,
    String vehicleNo = '',
    String transporterName = '',
    double approxDistanceKm = 50,
  }) {
    final prodById = {for (final p in products) p.id: p};
    final d = order.createdAt;
    final docDate =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final fromState = int.tryParse(profile.businessStateCode) ?? 32;
    final toStateStr = PincodeService.stateCodeForState(order.placeOfSupply) ??
        profile.businessStateCode;
    final toState = int.tryParse(toStateStr) ?? fromState;

    final itemList = order.items.asMap().entries.map((e) {
      final it = e.value;
      final p = prodById[it.productId];
      final hsn = it.hsnCode.isNotEmpty ? it.hsnCode : (p?.hsnCode ?? '2103');
      final taxable = it.taxableAmount > 0 ? it.taxableAmount : it.lineSubtotal;
      return {
        'itemNo': e.key + 1,
        'productName': it.productName,
        'productDesc': '${it.productName} (${it.packLabel})',
        'hsnCode': int.tryParse(hsn) ?? 2103,
        'quantity': it.quantity,
        'qtyUnit': 'NOS',
        'taxableAmount': _round2(taxable),
        'cgstRate': order.isInterState ? 0 : _round2(it.gstPercent / 2),
        'sgstRate': order.isInterState ? 0 : _round2(it.gstPercent / 2),
        'igstRate': order.isInterState ? it.gstPercent : 0,
      };
    }).toList();

    final payload = {
      'version': '1.0.0421',
      'supplyType': 'O',
      'subSupplyType': 1,
      'docType': 'INV',
      'docNo': order.displayInvoiceNumber,
      'docDate': docDate,
      'fromGstin': profile.gstin.trim().toUpperCase(),
      'fromTrdName': profile.legalName.isNotEmpty
          ? profile.legalName
          : profile.brandName,
      'fromAddr1': profile.businessAddress,
      'fromPincode': int.tryParse(profile.businessPincode) ?? 0,
      'fromStateCode': fromState,
      'toGstin': order.customerGstin.trim().isNotEmpty
          ? order.customerGstin.trim().toUpperCase()
          : 'URP',
      'toTrdName': order.customerName,
      'toAddr1': order.address,
      'toPincode': int.tryParse(order.pincode) ?? 0,
      'toStateCode': toState,
      'totalValue': _round2(order.taxableSubtotal > 0
          ? order.taxableSubtotal
          : order.totalAmount - order.totalTax),
      'cgstValue': order.isInterState ? 0.0 : _round2(order.totalTax / 2),
      'sgstValue': order.isInterState ? 0.0 : _round2(order.totalTax / 2),
      'igstValue': order.isInterState ? _round2(order.totalTax) : 0.0,
      'totInvValue': _round2(order.totalAmount),
      'transMode': '1',
      'transDistance': approxDistanceKm.round(),
      'transporterName':
          transporterName.isNotEmpty ? transporterName : profile.courierName,
      'vehicleNo': vehicleNo.trim().toUpperCase(),
      'itemList': itemList,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static List<CodReconciliationRow> reconcileCodCsvRows({
    required List<List<String>> table,
    required List<OrderModel> orders,
  }) {
    if (table.isEmpty) return [];

    String normCol(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    int findCol(List<String> headers, List<String> candidates) {
      for (int i = 0; i < headers.length; i++) {
        final h = normCol(headers[i]);
        if (h.isEmpty) continue;
        for (final c in candidates) {
          if (h == c || h.contains(c)) return i;
        }
      }
      return -1;
    }

    final firstRow = table.first;
    final awbCol = findCol(
        firstRow, ['awb', 'tracking', 'waybill', 'docket', 'trackingid']);
    final refCol = findCol(
        firstRow, ['invoiceno', 'invoice', 'orderid', 'orderno', 'orderref', 'ref']);
    final phoneCol = findCol(
        firstRow, ['phone', 'mobile', 'whatsapp', 'contact']);
    final amtCol = findCol(firstRow, [
      'codamount',
      'remittedamount',
      'collectedamount',
      'amount',
      'cod',
      'netamount',
      'total',
    ]);
    final statusCol = findCol(
        firstRow, ['status', 'remittance', 'codstatus', 'state']);

    final hasHeader =
        awbCol != -1 || refCol != -1 || amtCol != -1 || phoneCol != -1;
    final startIdx = hasHeader ? 1 : 0;

    final activeCodOrders = orders
        .where((o) =>
            !o.isDeleted &&
            !o.isPromotional &&
            !o.isRto &&
            o.isCodOrder)
        .toList();

    String normPhone(String s) {
      final d = s.replaceAll(RegExp(r'[^0-9]'), '');
      return d.length >= 10 ? d.substring(d.length - 10) : d;
    }

    final rows = <CodReconciliationRow>[];
    for (int r = startIdx; r < table.length; r++) {
      final row = table[r];
      String at(int idx) =>
          (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      final tracking = hasHeader ? at(awbCol) : at(0);
      final orderRef = hasHeader ? at(refCol) : at(1);
      final phoneRaw = hasHeader ? at(phoneCol) : '';
      final amtStr = hasHeader ? at(amtCol) : at(2);
      final statusStr = hasHeader ? at(statusCol) : at(3);

      if (tracking.isEmpty && orderRef.isEmpty && phoneRaw.isEmpty && amtStr.isEmpty) {
        continue;
      }

      final csvAmount =
          double.tryParse(amtStr.replaceAll(RegExp(r'[^0-9.-]'), '')) ?? 0.0;

      OrderModel? matched;
      final cleanTrack = tracking.trim().toLowerCase();
      final cleanRef = orderRef.trim().toLowerCase();
      final cleanPhone = normPhone(phoneRaw);

      if (cleanTrack.isNotEmpty) {
        for (final o in activeCodOrders) {
          if (o.trackingId.trim().toLowerCase() == cleanTrack &&
              cleanTrack.isNotEmpty) {
            matched = o;
            break;
          }
        }
      }
      if (matched == null && cleanRef.isNotEmpty) {
        for (final o in activeCodOrders) {
          if (o.displayInvoiceNumber.trim().toLowerCase() == cleanRef ||
              o.id.trim().toLowerCase() == cleanRef) {
            matched = o;
            break;
          }
        }
      }
      if (matched == null && cleanPhone.isNotEmpty) {
        final phoneMatches = activeCodOrders
            .where((o) => normPhone(o.phone) == cleanPhone)
            .toList();
        if (phoneMatches.length == 1) {
          matched = phoneMatches.first;
        } else if (phoneMatches.length > 1 && csvAmount > 0) {
          matched = phoneMatches.firstWhere(
            (o) => (o.totalAmount - csvAmount).abs() <= 2.0,
            orElse: () => phoneMatches.first,
          );
        }
      }

      String matchStatus;
      if (matched == null) {
        matchStatus = 'unmatched';
      } else if (matched.codRemitted ||
          (matched.paymentStatus == 'Paid' &&
              matched.balanceDue <= 0.01)) {
        matchStatus = 'already_settled';
      } else if (csvAmount > 0 &&
          (matched.totalAmount - csvAmount).abs() > 2.0) {
        matchStatus = 'amount_mismatch';
      } else {
        matchStatus = 'matched';
      }

      rows.add(CodReconciliationRow(
        rawTrackingId: tracking,
        rawOrderRef: orderRef,
        rawPhone: phoneRaw,
        csvAmount: csvAmount,
        csvStatus: statusStr,
        matchedOrder: matched,
        matchStatus: matchStatus,
      ));
    }

    return rows;
  }

  static YearEndClosingSummary buildYearEndClosingSummary({
    required PnlSummary pnl,
    required BalanceSheetSummary balanceSheet,
    required Gstr3bSummary gstr3b,
    DateTime? asOfDate,
  }) {
    final now = asOfDate ?? DateTime.now();
    final fyStartYear = now.month >= 4 ? now.year : now.year - 1;
    final fiscalLabel =
        'FY $fyStartYear-${(fyStartYear + 1).toString().substring(2)}';
    final netGst = gstr3b.netTaxPayable > 0
        ? gstr3b.netTaxPayable
        : -gstr3b.itcCarryForward;

    return YearEndClosingSummary(
      fiscalLabel: fiscalLabel,
      closingCashAndBank: balanceSheet.cashAndBankTotal,
      closingInventoryValue: balanceSheet.totalInventoryValue,
      closingReceivables: balanceSheet.customerReceivables,
      closingPayables: balanceSheet.supplierPayables,
      netRevenue: pnl.totalOperatingRevenue,
      netProfit: pnl.estimatedNetProfit,
      gstNetPosition: netGst,
    );
  }
}
