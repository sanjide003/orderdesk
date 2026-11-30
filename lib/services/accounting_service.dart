import 'dart:convert';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import 'inventory_service.dart';
import 'pincode_service.dart';

class AccountBalanceSummary {
  final CashAccount account;
  final double orderReceipts;
  final double otherIncome;
  final double expenses;
  final double purchasePayments;
  final double payrollOutflows;
  final double contraIn;
  final double contraOut;

  const AccountBalanceSummary({
    required this.account,
    required this.orderReceipts,
    required this.otherIncome,
    required this.expenses,
    this.purchasePayments = 0,
    this.payrollOutflows = 0,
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
      contraIn -
      contraOut;
}

class PassbookRow {
  final DateTime date;
  final String title;
  final String subtitle;
  final String sourceType; // 'order', 'income', 'expense', 'purchase', 'staff_advance_given', 'staff_advance_recovered', 'payroll_paid', 'contra_in', 'contra_out'
  final double delta; // positive for inflow, negative for outflow
  final double runningBalance;
  final LedgerEntry? ledgerEntry;
  final OrderModel? order;
  final PurchaseModel? purchase;
  final StaffAdvanceModel? staffAdvance;
  final PayrollRunModel? payrollRun;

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
  });
}

class PnlSummary {
  final int billableOrdersCount;
  final int promoOrdersCount;
  final double salesTaxable;
  final double salesGst;
  final double salesBilledTotal;
  final double salesCollected;
  final double salesPending;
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
    required this.salesTaxable,
    required this.salesGst,
    required this.salesBilledTotal,
    required this.salesCollected,
    required this.salesPending,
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

  double get totalOperatingRevenue => salesTaxable + otherIncome;
  double get estimatedNetProfit =>
      totalOperatingRevenue -
      purchasesTaxable -
      totalExpenses -
      promoSampleCost -
      staffPayrollExpense;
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
  final int promoExcludedCount;
  final double totalTaxable;
  final double totalCgst;
  final double totalSgst;
  final double totalIgst;
  final double totalInvoiceValue;

  const Gstr1Summary({
    required this.b2bInvoices,
    required this.b2cInvoices,
    required this.b2cByState,
    required this.hsnSummary,
    required this.promoExcludedCount,
    required this.totalTaxable,
    required this.totalCgst,
    required this.totalSgst,
    required this.totalIgst,
    required this.totalInvoiceValue,
  });

  double get totalOutputTax => totalCgst + totalSgst + totalIgst;
  int get totalBillableInvoices => b2bInvoices.length + b2cInvoices.length;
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
  }) {
    final activeAccounts = accounts.where((a) => !a.isDeleted).toList();
    final activeEntries = entries.where((e) => !e.isDeleted).toList();
    final activeOrders = orders
        .where((o) => !o.isDeleted && !o.isPromotional && o.effectivePaidAmount > 0)
        .toList();
    final activePurchases =
        purchases.where((p) => !p.isDeleted && p.paidAmount > 0).toList();

    final orderSums = <String, double>{};
    for (final o in activeOrders) {
      final accId = resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
      orderSums[accId] = _round2((orderSums[accId] ?? 0) + o.effectivePaidAmount);
    }

    final purchaseSums = <String, double>{};
    if (linkPurchasePayments) {
      for (final p in activePurchases) {
        if (p.payments.isNotEmpty) {
          for (final pay in p.payments) {
            if (pay.amount <= 0) continue;
            final accId = pay.accountId.isNotEmpty ? pay.accountId : 'acc_bank';
            purchaseSums[accId] = _round2((purchaseSums[accId] ?? 0) + pay.amount);
          }
        } else {
          final accId = p.accountId.isNotEmpty ? p.accountId : 'acc_bank';
          purchaseSums[accId] = _round2((purchaseSums[accId] ?? 0) + p.paidAmount);
        }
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
    })>[];

    for (final o in orders) {
      if (o.isDeleted || o.isPromotional || o.effectivePaidAmount <= 0) continue;
      final mappedId =
          resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
      if (mappedId != account.id) continue;
      final dt = o.paidAt ?? o.createdAt;
      raw.add((
        date: dt,
        title: '${o.customerName} (${o.displayInvoiceNumber})',
        subtitle:
            'Order Receipt · ${o.paymentMode.isEmpty ? o.paymentStatus : o.paymentMode}',
        sourceType: 'order',
        delta: o.effectivePaidAmount,
        entry: null,
        order: o,
        purchase: null,
        staffAdvance: null,
        payrollRun: null,
      ));
    }

    if (linkPurchasePayments) {
      for (final p in purchases) {
        if (p.isDeleted || p.paidAmount <= 0) continue;
        if (p.payments.isNotEmpty) {
          for (final pay in p.payments) {
            if (pay.amount <= 0) continue;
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
            ));
          }
        }
      }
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
    DateTime? start,
    DateTime? end,
  }) {
    int billableCount = 0;
    int promoCount = 0;
    double salesTaxable = 0;
    double salesGst = 0;
    double salesBilledTotal = 0;
    double salesCollected = 0;
    double salesPending = 0;

    for (final o in orders) {
      if (o.isDeleted || !isWithinRange(o.createdAt, start, end)) continue;
      if (o.isPromotional) {
        promoCount++;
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
      salesTaxable: salesTaxable,
      salesGst: salesGst,
      salesBilledTotal: salesBilledTotal,
      salesCollected: salesCollected,
      salesPending: salesPending,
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
    );
    final cashBankTotal = accSummaries.fold<double>(
        0, (sum, a) => _round2(sum + a.currentBalance));

    double receivables = 0;
    for (final o in orders) {
      if (o.isDeleted || o.isPromotional) continue;
      if (o.balanceDue > 0) {
        receivables = _round2(receivables + o.balanceDue);
      }
    }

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
          ),
          pnl: buildPnlSummary(
            orders: orders,
            entries: entries,
            purchases: purchases,
            products: products,
            rawMaterials: rawMaterials,
            stockMovements: stockMovements,
            payrollRuns: payrollRuns,
          ),
          itc: buildPurchaseItcSummary(purchases: purchases),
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
  }) {
    final activeSuppliers = suppliers.where((s) => !s.isDeleted).toList();
    final activePurchases = purchases.where((p) => !p.isDeleted).toList();

    return activeSuppliers.map((sup) {
      final matched = activePurchases
          .where((p) =>
              (p.supplierId.isNotEmpty && p.supplierId == sup.id) ||
              (p.supplierId.isEmpty &&
                  p.supplierName.trim().toLowerCase() ==
                      sup.name.trim().toLowerCase()))
          .toList();
      final billed = matched.fold<double>(
          0, (sum, p) => _round2(sum + p.grandTotal));
      final paid = matched.fold<double>(
          0, (sum, p) => _round2(sum + p.paidAmount));
      final balance = _round2(sup.openingPayable + billed - paid);
      return SupplierPayableSummary(
        supplier: sup,
        billCount: matched.length,
        totalBilled: billed,
        totalPaid: paid,
        balanceDue: balance,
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
    bool includePurchaseItc = true,
    bool isRegularGst = true,
  }) {
    final pCgst = (isRegularGst && includePurchaseItc) ? itc.cgstItc : 0.0;
    final pSgst = (isRegularGst && includePurchaseItc) ? itc.sgstItc : 0.0;
    final pIgst = (isRegularGst && includePurchaseItc) ? itc.igstItc : 0.0;
    final pTotal = (isRegularGst && includePurchaseItc) ? itc.totalItc : 0.0;
    final expInput = isRegularGst ? pnl.expenseGstInput : 0.0;
    final totalItc = _round2(pTotal + expInput);
    final rawNet = _round2(gstr1.totalOutputTax - totalItc);

    return Gstr3bSummary(
      isRegularGst: isRegularGst,
      outputCgst: gstr1.totalCgst,
      outputSgst: gstr1.totalSgst,
      outputIgst: gstr1.totalIgst,
      outputTotal: gstr1.totalOutputTax,
      purchaseItcCgst: pCgst,
      purchaseItcSgst: pSgst,
      purchaseItcIgst: pIgst,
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
      if (o.isPromotional) {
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

    final statesList = stateBuckets.values.toList()
      ..sort((a, b) => b.invoiceTotal.compareTo(a.invoiceTotal));
    final hsnList = hsnBuckets.values.toList()
      ..sort((a, b) => b.taxableValue.compareTo(a.taxableValue));

    return Gstr1Summary(
      b2bInvoices: b2b,
      b2cInvoices: b2c,
      b2cByState: statesList,
      hsnSummary: hsnList,
      promoExcludedCount: promoExcluded,
      totalTaxable: totalTaxable,
      totalCgst: totalCgst,
      totalSgst: totalSgst,
      totalIgst: totalIgst,
      totalInvoiceValue: totalInvVal,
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

    final payload = {
      'gstin': profile.gstin.trim().toUpperCase(),
      'legal_name': profile.legalName.trim().isNotEmpty
          ? profile.legalName.trim()
          : profile.brandName,
      'fp': resolvedFp,
      'gt': _round2(summary.totalInvoiceValue),
      'cur_gt': _round2(summary.totalInvoiceValue),
      'b2b': b2bByGstin.entries
          .map((e) => {'ctin': e.key, 'inv': e.value})
          .toList(),
      'b2cs': b2csRows,
      'hsn': {'data': hsnData},
      'doc_issue': {
        'total_invoices': summary.totalBillableInvoices,
        'promo_excluded': summary.promoExcludedCount,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
