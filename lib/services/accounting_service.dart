import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import 'pincode_service.dart';

class AccountBalanceSummary {
  final CashAccount account;
  final double orderReceipts;
  final double otherIncome;
  final double expenses;
  final double contraIn;
  final double contraOut;

  const AccountBalanceSummary({
    required this.account,
    required this.orderReceipts,
    required this.otherIncome,
    required this.expenses,
    required this.contraIn,
    required this.contraOut,
  });

  double get currentBalance =>
      account.openingBalance +
      orderReceipts +
      otherIncome -
      expenses +
      contraIn -
      contraOut;
}

class PassbookRow {
  final DateTime date;
  final String title;
  final String subtitle;
  final String sourceType; // 'order', 'income', 'expense', 'contra_in', 'contra_out'
  final double delta; // positive for inflow, negative for outflow
  final double runningBalance;
  final LedgerEntry? ledgerEntry;
  final OrderModel? order;

  const PassbookRow({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.sourceType,
    required this.delta,
    required this.runningBalance,
    this.ledgerEntry,
    this.order,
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
  final double totalExpenses;
  final double expenseGstInput;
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
    required this.totalExpenses,
    required this.expenseGstInput,
    required this.expenseByCategory,
    required this.incomeByCategory,
  });

  double get totalOperatingRevenue => salesTaxable + otherIncome;
  double get estimatedNetProfit => totalOperatingRevenue - totalExpenses;
  double get cashSurplusCollected => salesCollected + otherIncome - totalExpenses;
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
  }) {
    final activeAccounts = accounts.where((a) => !a.isDeleted).toList();
    final activeEntries = entries.where((e) => !e.isDeleted).toList();
    final activeOrders = orders
        .where((o) => !o.isDeleted && !o.isPromotional && o.effectivePaidAmount > 0)
        .toList();

    final orderSums = <String, double>{};
    for (final o in activeOrders) {
      final accId = resolveAccountIdForPaymentMode(o.paymentMode, activeAccounts);
      orderSums[accId] = _round2((orderSums[accId] ?? 0) + o.effectivePaidAmount);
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
      ));
    }

    // Return newest first for UI display
    return rows.reversed.toList();
  }

  static PnlSummary buildPnlSummary({
    required List<OrderModel> orders,
    required List<LedgerEntry> entries,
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

    return PnlSummary(
      billableOrdersCount: billableCount,
      promoOrdersCount: promoCount,
      salesTaxable: salesTaxable,
      salesGst: salesGst,
      salesBilledTotal: salesBilledTotal,
      salesCollected: salesCollected,
      salesPending: salesPending,
      otherIncome: otherIncome,
      totalExpenses: totalExpenses,
      expenseGstInput: expenseGstInput,
      expenseByCategory: expCats,
      incomeByCategory: incCats,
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
}
