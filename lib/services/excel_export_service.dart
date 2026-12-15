import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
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
import 'accounting_service.dart';

class ExcelExportService {
  static double _r2(double v) => (v * 100).roundToDouble() / 100.0;
  static final DateFormat _df = DateFormat('yyyy-MM-dd');

  static xl.CellValue _t(String v) => xl.TextCellValue(v);
  static xl.CellValue _d(double v) => xl.DoubleCellValue(_r2(v));
  static xl.CellValue _i(int v) => xl.IntCellValue(v);

  static void _writeHeader(xl.Sheet sheet, List<String> headers) {
    sheet.appendRow(headers.map(_t).toList());
    final headerStyle = xl.CellStyle(bold: true);
    for (int col = 0; col < headers.length; col++) {
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
          .cellStyle = headerStyle;
    }
  }

  static void _styleRowBold(xl.Sheet sheet, int rowIndex, int colCount) {
    final style = xl.CellStyle(bold: true);
    for (int col = 0; col < colCount; col++) {
      sheet
          .cell(xl.CellIndex.indexByColumnRow(
              columnIndex: col, rowIndex: rowIndex))
          .cellStyle = style;
    }
  }

  static xl.Excel _createBook(String firstSheetName) {
    final book = xl.Excel.createExcel();
    if (book.sheets.containsKey('Sheet1')) {
      book.rename('Sheet1', firstSheetName);
    }
    return book;
  }

  static Uint8List _encode(xl.Excel book) =>
      Uint8List.fromList(book.encode() ?? <int>[]);

  // 1. Orders / Sales Register (.xlsx)
  static Uint8List buildOrdersRegisterXlsx(List<OrderModel> orders) {
    final book = _createBook('Orders_Register');
    final s = book['Orders_Register'];
    _writeHeader(s, [
      'Date',
      'Invoice No',
      'Customer',
      'Phone',
      'GSTIN',
      'Place of Supply',
      'Tier',
      'Items',
      'Taxable',
      'Tax',
      'Delivery',
      'Discount',
      'Grand Total',
      'Paid Amount',
      'Balance Due',
      'Order Status',
      'Payment Status',
      'Payment Mode',
      'Tracking ID',
      'Type',
    ]);

    double totTaxable = 0;
    double totTax = 0;
    double totGrand = 0;
    double totPaid = 0;
    double totDue = 0;

    for (final o in orders) {
      if (!o.isPromotional && !o.isRto) {
        totTaxable += o.taxableSubtotal;
        totTax += o.totalTax;
        totGrand += o.totalAmount;
        totPaid += o.effectivePaidAmount;
        totDue += o.balanceDue;
      }
      s.appendRow([
        _t(_df.format(o.createdAt)),
        _t(o.displayInvoiceNumber),
        _t(o.customerName),
        _t(o.phone),
        _t(o.customerGstin),
        _t(o.placeOfSupply),
        _t(o.pricingTier.toUpperCase()),
        _t(o.itemsSummary),
        _d(o.taxableSubtotal),
        _d(o.totalTax),
        _d(o.deliveryCharge),
        _d(o.discountAmount),
        _d(o.totalAmount),
        _d(o.effectivePaidAmount),
        _d(o.balanceDue),
        _t(o.status),
        _t(o.paymentStatus),
        _t(o.paymentMode),
        _t(o.trackingId),
        _t(o.isPromotional ? 'Promo Sample' : (o.isRto ? 'RTO' : 'Regular')),
      ]);
    }

    s.appendRow([
      _t('TOTAL (${orders.length})'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totTaxable),
      _d(totTax),
      _t(''),
      _t(''),
      _d(totGrand),
      _d(totPaid),
      _d(totDue),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
    ]);
    _styleRowBold(s, orders.length + 1, 20);
    return _encode(book);
  }

  // 2. Products & Multi-Tier Price Catalog (.xlsx)
  static Uint8List buildProductsCatalogXlsx(List<ProductModel> products) {
    final book = _createBook('Products_Catalog');
    final s = book['Products_Catalog'];
    _writeHeader(s, [
      'Product ID',
      'Product Name',
      'Origin / Category',
      'HSN Code',
      'GST %',
      'Tax Inclusive',
      'Active',
      'Pack Label',
      'MRP',
      'Retail Price',
      'Wholesale Price',
      'Distributor Price',
      'Wholesale Min Qty',
      'Delivery Charge',
      'Unit COGS',
      'Finished Stock',
      'Stock Value',
    ]);

    double totalStockVal = 0;
    int rowCount = 0;
    for (final p in products) {
      for (final pk in p.packs) {
        final val = _r2(pk.finishedStock * pk.unitCogs);
        totalStockVal += val;
        rowCount++;
        s.appendRow([
          _t(p.id),
          _t(p.name),
          _t(p.origin),
          _t(p.hsnCode),
          _d(p.gstPercent),
          _t(p.gstInclusive ? 'Yes' : 'No'),
          _t(p.active ? 'Active' : 'Inactive'),
          _t(pk.label),
          _d(pk.mrp),
          _d(pk.price),
          _d(pk.wholesalePrice),
          _d(pk.distributorPrice),
          _i(pk.wholesaleMinQty),
          _d(pk.deliveryCharge),
          _d(pk.unitCogs),
          _d(pk.finishedStock),
          _d(val),
        ]);
      }
    }
    s.appendRow([
      _t('TOTAL'),
      _t('${products.length} products'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totalStockVal),
    ]);
    _styleRowBold(s, rowCount + 1, 17);
    return _encode(book);
  }

  // 3. Customers + Suppliers Aging (.xlsx)
  static Uint8List buildCustomersAndSuppliersAgingXlsx({
    required List<CustomerModel> customers,
    required List<CustomerCreditAgingRow> customerAging,
    required List<SupplierModel> suppliers,
    required List<SupplierPayableAgingRow> supplierAging,
  }) {
    final book = _createBook('Customers_Directory');
    final cs = book['Customers_Directory'];
    _writeHeader(cs, [
      'Customer Name',
      'Phone',
      'GSTIN',
      'Price Tier',
      'Credit Limit',
      'Terms (Days)',
      'State',
      'District',
      'Pincode',
      'Address',
    ]);
    for (final c in customers) {
      cs.appendRow([
        _t(c.name),
        _t(c.phone),
        _t(c.customerGstin),
        _t(c.priceTier),
        _d(c.creditLimit),
        _i(c.paymentTermsDays),
        _t(c.state),
        _t(c.district),
        _t(c.pincode),
        _t(c.address),
      ]);
    }

    final ca = book['Receivables_Aging'];
    _writeHeader(ca, [
      'Customer',
      'Phone',
      'GSTIN',
      'Unpaid Bills',
      '0-30 Days',
      '31-60 Days',
      '61+ Days',
      'Credit Notes Adj',
      'Total Due',
      'Credit Limit',
      'Over Limit',
    ]);
    for (final r in customerAging) {
      ca.appendRow([
        _t(r.customer.name),
        _t(r.customer.phone),
        _t(r.customer.customerGstin),
        _i(r.unpaidCount),
        _d(r.bucket0To30),
        _d(r.bucket31To60),
        _d(r.bucket61Plus),
        _d(r.creditNoteAdjusted),
        _d(r.totalDue),
        _d(r.customer.creditLimit),
        _t(r.overLimit ? 'OVER LIMIT' : 'OK'),
      ]);
    }

    final sa = book['Payables_Aging'];
    _writeHeader(sa, [
      'Supplier',
      'Phone',
      'GSTIN',
      'State',
      'Unpaid Bills',
      '0-30 Days',
      '31-60 Days',
      '61+ Days',
      'Debit Notes Adj',
      'Total Payable',
    ]);
    for (final r in supplierAging) {
      sa.appendRow([
        _t(r.supplier.name),
        _t(r.supplier.phone),
        _t(r.supplier.gstin),
        _t(r.supplier.state),
        _i(r.unpaidCount),
        _d(r.bucket0To30),
        _d(r.bucket31To60),
        _d(r.bucket61Plus),
        _d(r.debitNoteAdjusted),
        _d(r.totalDue),
      ]);
    }
    return _encode(book);
  }

  // 4. Quotations, Credit/Debit Notes & RTO (.xlsx)
  static Uint8List buildQuotationsAndNotesXlsx({
    required List<QuotationModel> quotations,
    required List<CreditDebitNoteModel> notes,
    required List<OrderModel> rtoOrders,
  }) {
    final book = _createBook('Quotations');
    final qs = book['Quotations'];
    _writeHeader(qs, [
      'Quote No',
      'Date',
      'Valid Until',
      'Customer',
      'Phone',
      'GSTIN',
      'Tier',
      'Taxable',
      'Tax',
      'Grand Total',
      'Status',
      'Converted Order',
    ]);
    for (final q in quotations) {
      qs.appendRow([
        _t(q.displayQuoteNumber),
        _t(_df.format(q.createdAt)),
        _t(_df.format(q.validUntil)),
        _t(q.customerName),
        _t(q.phone),
        _t(q.customerGstin),
        _t(q.pricingTier),
        _d(q.taxableSubtotal),
        _d(q.totalTax),
        _d(q.totalAmount),
        _t(q.status),
        _t(q.convertedOrderId),
      ]);
    }

    final ns = book['Credit_Debit_Notes'];
    _writeHeader(ns, [
      'Note No',
      'Date',
      'Type',
      'Party Name',
      'GSTIN',
      'Ref Invoice/Bill',
      'Reason',
      'Taxable',
      'CGST',
      'SGST',
      'IGST',
      'Total Amount',
      'Cash/Bank Settled',
    ]);
    for (final n in notes) {
      ns.appendRow([
        _t(n.noteNumber),
        _t(_df.format(n.date)),
        _t(n.isCreditNote ? 'Credit Note (Sales Return)' : 'Debit Note (Purchase Return)'),
        _t(n.partyName),
        _t(n.partyGstin),
        _t(n.referenceNumber),
        _t(n.reason),
        _d(n.subtotalTaxable),
        _d(n.cgstTotal),
        _d(n.sgstTotal),
        _d(n.igstTotal),
        _d(n.totalAmount),
        _t(n.settledViaCash ? 'Cash/Bank' : 'Ledger Adjust'),
      ]);
    }

    final rs = book['RTO_Orders'];
    _writeHeader(rs, [
      'Date',
      'Invoice No',
      'Customer',
      'Phone',
      'Tracking ID',
      'Original Value',
      'RTO Freight Loss',
      'Stock Restored',
    ]);
    for (final o in rtoOrders) {
      rs.appendRow([
        _t(_df.format(o.createdAt)),
        _t(o.displayInvoiceNumber),
        _t(o.customerName),
        _t(o.phone),
        _t(o.trackingId),
        _d(o.totalAmount),
        _d(o.rtoLossCharge),
        _t(o.stockDeducted ? 'No' : 'Yes'),
      ]);
    }
    return _encode(book);
  }

  // 5. Purchase Bills & ITC (.xlsx)
  static Uint8List buildPurchasesXlsx(List<PurchaseModel> purchases) {
    final book = _createBook('Purchase_Bills');
    final bs = book['Purchase_Bills'];
    _writeHeader(bs, [
      'Bill Date',
      'Bill Number',
      'Supplier',
      'GSTIN',
      'Place of Supply',
      'GST Mode',
      'Taxable',
      'CGST ITC',
      'SGST ITC',
      'IGST ITC',
      'Total Tax',
      'Other Charges',
      'Grand Total',
      'Paid Amount',
      'Balance Due',
      'Payment Status',
    ]);
    double totTaxable = 0;
    double totItc = 0;
    double totGrand = 0;
    double totDue = 0;
    for (final p in purchases) {
      totTaxable += p.subtotalTaxable;
      totItc += p.totalTax;
      totGrand += p.grandTotal;
      totDue += p.balanceDue;
      bs.appendRow([
        _t(_df.format(p.billDate)),
        _t(p.billNumber),
        _t(p.supplierName),
        _t(p.supplierGstin),
        _t(p.placeOfSupply),
        _t(p.gstMode),
        _d(p.subtotalTaxable),
        _d(p.cgstTotal),
        _d(p.sgstTotal),
        _d(p.igstTotal),
        _d(p.totalTax),
        _d(p.otherCharges),
        _d(p.grandTotal),
        _d(p.paidAmount),
        _d(p.balanceDue),
        _t(p.paymentStatus),
      ]);
    }
    bs.appendRow([
      _t('TOTAL'),
      _t('${purchases.length} bills'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totTaxable),
      _t(''),
      _t(''),
      _t(''),
      _d(totItc),
      _t(''),
      _d(totGrand),
      _t(''),
      _d(totDue),
      _t(''),
    ]);
    _styleRowBold(bs, purchases.length + 1, 16);

    final isheet = book['Purchase_Line_Items'];
    _writeHeader(isheet, [
      'Bill Date',
      'Bill Number',
      'Supplier',
      'Item Name',
      'HSN',
      'Qty',
      'Unit',
      'Rate',
      'GST %',
      'Taxable',
      'Tax Amount',
      'Line Total',
    ]);
    for (final p in purchases) {
      for (final it in p.items) {
        isheet.appendRow([
          _t(_df.format(p.billDate)),
          _t(p.billNumber),
          _t(p.supplierName),
          _t(it.itemName),
          _t(it.hsnCode),
          _d(it.qty),
          _t(it.unit),
          _d(it.rate),
          _d(it.gstPercent),
          _d(it.taxableAmount),
          _d(it.taxAmount),
          _d(it.lineTotal),
        ]);
      }
    }
    return _encode(book);
  }

  // 6. Raw Materials, BOM & Production Batches (.xlsx)
  static Uint8List buildRawMaterialsAndProductionXlsx({
    required List<RawMaterialModel> rawMaterials,
    required List<ProductBomModel> boms,
    required List<ProductionBatchModel> batches,
  }) {
    final book = _createBook('Raw_Materials');
    final rm = book['Raw_Materials'];
    _writeHeader(rm, [
      'Material Name',
      'SKU',
      'Unit',
      'Current Stock',
      'Min Alert',
      'Weighted Avg Cost',
      'Stock Value',
      'HSN',
      'GST %',
      'Status',
    ]);
    double totalRaw = 0;
    for (final m in rawMaterials) {
      totalRaw += m.stockValue;
      rm.appendRow([
        _t(m.name),
        _t(m.sku),
        _t(m.unit),
        _d(m.currentStock),
        _d(m.minStockAlert),
        _d(m.weightedAvgCost),
        _d(m.stockValue),
        _t(m.hsnCode),
        _d(m.gstPercent),
        _t(m.isLowStock ? 'LOW STOCK' : 'OK'),
      ]);
    }
    rm.appendRow([
      _t('TOTAL'),
      _t('${rawMaterials.length} items'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totalRaw),
      _t(''),
      _t(''),
      _t(''),
    ]);
    _styleRowBold(rm, rawMaterials.length + 1, 10);

    final bomSheet = book['BOM_Recipes'];
    _writeHeader(bomSheet, [
      'Product',
      'Pack Label',
      'Yield Qty',
      'Overhead / Pack',
      'Ingredient',
      'Qty Required',
      'Unit',
    ]);
    for (final b in boms) {
      for (final ing in b.ingredients) {
        bomSheet.appendRow([
          _t(b.productName),
          _t(b.packLabel),
          _d(b.yieldQty),
          _d(b.overheadCostPerPack),
          _t(ing.rawMaterialName),
          _d(ing.qtyRequired),
          _t(ing.unit),
        ]);
      }
    }

    final batchSheet = book['Production_Batches'];
    _writeHeader(batchSheet, [
      'Production Date',
      'Batch No',
      'Product',
      'Pack',
      'Planned Qty',
      'Produced Qty',
      'Wastage Qty',
      'Raw Cost',
      'Overhead',
      'Total Cost',
      'Unit COGS',
      'Expiry Date',
    ]);
    for (final bt in batches) {
      batchSheet.appendRow([
        _t(_df.format(bt.productionDate)),
        _t(bt.batchNumber),
        _t(bt.productName),
        _t(bt.packLabel),
        _d(bt.plannedQty),
        _d(bt.producedQty),
        _d(bt.wastageQty),
        _d(bt.rawCostTotal),
        _d(bt.overheadCostTotal),
        _d(bt.totalBatchCost),
        _d(bt.unitCogs),
        _t(bt.expiryDate != null ? _df.format(bt.expiryDate!) : ''),
      ]);
    }
    return _encode(book);
  }

  // 7. Stock Valuation & Movement Ledger (.xlsx)
  static Uint8List buildStockLedgerXlsx({
    required List<RawMaterialModel> rawMaterials,
    required List<ProductModel> products,
    required List<StockMovementModel> movements,
  }) {
    final book = _createBook('Stock_Valuation');
    final vs = book['Stock_Valuation'];
    _writeHeader(vs, [
      'Type',
      'Item Name',
      'Pack / SKU',
      'Unit',
      'Stock Qty',
      'Unit Cost',
      'Valuation',
    ]);
    double rawTot = 0;
    double finTot = 0;
    int rows = 0;
    for (final m in rawMaterials) {
      rawTot += m.stockValue;
      rows++;
      vs.appendRow([
        _t('Raw Material'),
        _t(m.name),
        _t(m.sku),
        _t(m.unit),
        _d(m.currentStock),
        _d(m.weightedAvgCost),
        _d(m.stockValue),
      ]);
    }
    for (final p in products) {
      for (final pk in p.packs) {
        final v = _r2(pk.finishedStock * pk.unitCogs);
        finTot += v;
        rows++;
        vs.appendRow([
          _t('Finished Pack'),
          _t(p.name),
          _t(pk.label),
          _t('packs'),
          _d(pk.finishedStock),
          _d(pk.unitCogs),
          _d(v),
        ]);
      }
    }
    vs.appendRow([
      _t('TOTAL INVENTORY VALUE'),
      _t('Raw: ${rawTot.toStringAsFixed(2)} | Finished: ${finTot.toStringAsFixed(2)}'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(rawTot + finTot),
    ]);
    _styleRowBold(vs, rows + 1, 7);

    final ms = book['Stock_Movements'];
    _writeHeader(ms, [
      'Date',
      'Item Type',
      'Item Name',
      'Pack',
      'Direction',
      'Qty',
      'Unit',
      'Unit Cost',
      'Total Value',
      'Source Type',
      'Source ID',
      'Notes',
    ]);
    for (final mv in movements) {
      ms.appendRow([
        _t(_df.format(mv.date)),
        _t(mv.itemType),
        _t(mv.itemName),
        _t(mv.packLabel),
        _t(mv.direction),
        _d(mv.qty),
        _t(mv.unit),
        _d(mv.unitCost),
        _d(mv.totalValue),
        _t(mv.sourceType),
        _t(mv.sourceId),
        _t(mv.notes),
      ]);
    }
    return _encode(book);
  }

  // 8. Cash & Bank Passbook (.xlsx)
  static Uint8List buildCashBankPassbookXlsx({
    required List<AccountBalanceSummary> summaries,
    required String selectedAccountName,
    required List<PassbookRow> passbookRows,
  }) {
    final book = _createBook('Account_Balances');
    final ab = book['Account_Balances'];
    _writeHeader(ab, [
      'Account Name',
      'Type',
      'Opening Balance',
      'Order Receipts',
      'Other Income',
      'Expenses',
      'Purchases Paid',
      'Payroll Paid',
      'Credit/Debit Note Net',
      'Contra Net',
      'Current Balance',
    ]);
    double grandClosing = 0;
    for (final s in summaries) {
      grandClosing += s.currentBalance;
      ab.appendRow([
        _t(s.account.name),
        _t(s.account.accountType.toUpperCase()),
        _d(s.account.openingBalance),
        _d(s.orderReceipts),
        _d(s.otherIncome),
        _d(s.expenses),
        _d(s.purchasePayments),
        _d(s.payrollOutflows),
        _d(s.noteRefundsNet),
        _d(s.contraIn - s.contraOut),
        _d(s.currentBalance),
      ]);
    }
    ab.appendRow([
      _t('TOTAL LIQUID FUNDS'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(grandClosing),
    ]);
    _styleRowBold(ab, summaries.length + 1, 11);

    final ps = book['Passbook_Statement'];
    _writeHeader(ps, [
      'Date',
      'Account',
      'Particulars',
      'Details',
      'Source',
      'Credit (+)',
      'Debit (-)',
      'Running Balance',
    ]);
    for (final r in passbookRows) {
      ps.appendRow([
        _t(_df.format(r.date)),
        _t(selectedAccountName),
        _t(r.title),
        _t(r.subtitle),
        _t(r.sourceType),
        _d(r.delta > 0 ? r.delta : 0),
        _d(r.delta < 0 ? r.delta.abs() : 0),
        _d(r.runningBalance),
      ]);
    }
    return _encode(book);
  }

  // 9. Income, Expense & Recurring Schedule (.xlsx)
  static Uint8List buildIncomeExpenseXlsx({
    required List<LedgerEntry> entries,
    required List<CashAccount> accounts,
    List<RecurringExpenseModel> recurring = const [],
  }) {
    final accMap = {for (final a in accounts) a.id: a.name};
    final book = _createBook('Income_Expense_Ledger');
    final ls = book['Income_Expense_Ledger'];
    _writeHeader(ls, [
      'Date',
      'Type',
      'Category',
      'Title',
      'Party',
      'Bill / Ref No',
      'Account',
      'Payment Mode',
      'Amount',
      'GST %',
      'GST Amount',
      'Notes',
    ]);
    double totInc = 0;
    double totExp = 0;
    for (final e in entries) {
      if (e.isIncome) totInc += e.amount;
      if (e.isExpense) totExp += e.amount;
      ls.appendRow([
        _t(_df.format(e.date)),
        _t(e.type.toUpperCase()),
        _t(e.category),
        _t(e.title),
        _t(e.partyName),
        _t(e.invoiceOrBillNo),
        _t(accMap[e.accountId] ?? e.accountId),
        _t(e.paymentMode),
        _d(e.amount),
        _d(e.gstRate),
        _d(e.gstAmount),
        _t(e.notes),
      ]);
    }
    ls.appendRow([
      _t('SUMMARY'),
      _t('Income: ${totInc.toStringAsFixed(2)}'),
      _t('Expense: ${totExp.toStringAsFixed(2)}'),
      _t('Net: ${(totInc - totExp).toStringAsFixed(2)}'),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totInc - totExp),
      _t(''),
      _t(''),
      _t(''),
    ]);
    _styleRowBold(ls, entries.length + 1, 12);

    if (recurring.isNotEmpty) {
      final rs = book['Recurring_Schedule'];
      _writeHeader(rs, [
        'Title',
        'Category',
        'Party',
        'Amount',
        'Frequency',
        'Due Day',
        'Next Due Date',
        'Account',
        'Payment Mode',
        'Status',
      ]);
      for (final r in recurring) {
        rs.appendRow([
          _t(r.title),
          _t(r.category),
          _t(r.partyName),
          _d(r.amount),
          _t(r.frequency.toUpperCase()),
          _i(r.dueDay),
          _t(_df.format(r.nextDueDate)),
          _t(accMap[r.accountId] ?? r.accountId),
          _t(r.paymentMode),
          _t(r.active ? 'Active' : 'Paused'),
        ]);
      }
    }
    return _encode(book);
  }

  // 10. Monthly Payroll Register & Advances (.xlsx)
  static Uint8List buildPayrollRegisterXlsx({
    required String monthKey,
    required List<StaffSummary> staffSummaries,
    required List<PayrollRunModel> runs,
    required List<StaffAdvanceModel> advances,
  }) {
    final book = _createBook('Payroll_Register');
    final ps = book['Payroll_Register'];
    _writeHeader(ps, [
      'Month',
      'Staff Name',
      'Role',
      'Fixed Base Salary',
      'Overtime / Bonus',
      'Deductions',
      'Advance Deducted',
      'Net Payable',
      'Status',
      'Paid Date',
      'Linked to Accounts',
      'Payment Mode',
    ]);
    double totBase = 0;
    double totBonus = 0;
    double totDed = 0;
    double totAdv = 0;
    double totNet = 0;
    for (final r in runs) {
      totBase += r.baseSalary;
      totBonus += r.overtimeBonus;
      totDed += r.deductions;
      totAdv += r.advanceDeducted;
      totNet += r.netPayable;
      ps.appendRow([
        _t(r.monthKey),
        _t(r.staffName),
        _t(r.staffRole),
        _d(r.baseSalary),
        _d(r.overtimeBonus),
        _d(r.deductions),
        _d(r.advanceDeducted),
        _d(r.netPayable),
        _t(r.status.toUpperCase()),
        _t(r.paidAt != null ? _df.format(r.paidAt!) : ''),
        _t(r.linkToAccounts ? 'Yes' : 'No'),
        _t(r.paymentMode),
      ]);
    }
    ps.appendRow([
      _t('TOTAL ($monthKey)'),
      _t('${runs.length} staff'),
      _t(''),
      _d(totBase),
      _d(totBonus),
      _d(totDed),
      _d(totAdv),
      _d(totNet),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
    ]);
    _styleRowBold(ps, runs.length + 1, 12);

    final asheet = book['Staff_Advances'];
    _writeHeader(asheet, [
      'Date',
      'Staff Name',
      'Type',
      'Amount',
      'Linked to Cash/Bank',
      'Payment Mode',
      'Notes',
    ]);
    for (final a in advances) {
      asheet.appendRow([
        _t(_df.format(a.date)),
        _t(a.staffName),
        _t(a.isGiven ? 'Given' : 'Recovered'),
        _d(a.amount),
        _t(a.linkToAccounts ? 'Yes' : 'No'),
        _t(a.paymentMode),
        _t(a.notes),
      ]);
    }

    final ss = book['Staff_Balances'];
    _writeHeader(ss, [
      'Staff Name',
      'Role',
      'Phone',
      'Base Salary',
      'Advances Given',
      'Advances Recovered',
      'Payroll Advance Deducted',
      'Pending Advance Balance',
      'Total Salary Paid',
    ]);
    for (final st in staffSummaries) {
      ss.appendRow([
        _t(st.staff.name),
        _t(st.staff.role),
        _t(st.staff.phone),
        _d(st.staff.baseSalary),
        _d(st.advancesGiven),
        _d(st.advancesRecovered),
        _d(st.payrollAdvanceDeducted),
        _d(st.pendingAdvanceBalance),
        _d(st.totalSalaryPaid),
      ]);
    }
    return _encode(book);
  }

  // 11. 8-Sheet CA Monthly Audit & GST Workbook (.xlsx)
  static Uint8List buildCaMonthlyAuditWorkbookXlsx({
    required BusinessProfile profile,
    required String periodLabel,
    required PnlSummary pnl,
    required BalanceSheetSummary balanceSheet,
    required Gstr1Summary gstr1,
    required PurchaseItcSummary purchaseItc,
    required Gstr3bSummary gstr3b,
  }) {
    final book = _createBook('1_PnL_Summary');

    // Sheet 1: P&L Summary
    final s1 = book['1_PnL_Summary'];
    _writeHeader(s1, ['Particulars ($periodLabel)', 'Amount (INR)']);
    final displayBiz = profile.legalName.trim().isNotEmpty
        ? profile.legalName.trim()
        : profile.brandName;
    s1.appendRow([_t('Business Name'), _t(displayBiz)]);
    s1.appendRow([_t('GSTIN'), _t(profile.gstin)]);
    s1.appendRow([_t('Gross Sales (Taxable)'), _d(pnl.salesTaxable)]);
    s1.appendRow([_t('Less: Credit Notes (Taxable)'), _d(pnl.creditNotesTaxable)]);
    s1.appendRow([_t('Net Sales (Taxable)'), _d(pnl.netSalesTaxable)]);
    s1.appendRow([_t('Output GST Collected'), _d(pnl.salesGst)]);
    s1.appendRow([_t('Other Operating Income'), _d(pnl.otherIncome)]);
    s1.appendRow([_t('Net Purchases (Taxable)'), _d(pnl.netPurchasesTaxable)]);
    s1.appendRow([_t('Operating Expenses'), _d(pnl.totalExpenses)]);
    s1.appendRow([_t('Staff Payroll Expense'), _d(pnl.staffPayrollExpense)]);
    s1.appendRow([_t('Promo Sample COGS'), _d(pnl.promoSampleCost)]);
    s1.appendRow([_t('RTO Freight Loss'), _d(pnl.rtoLogisticsLoss)]);
    s1.appendRow([_t('Estimated Net Profit'), _d(pnl.estimatedNetProfit)]);
    _styleRowBold(s1, 13, 2);

    // Sheet 2: Balance Sheet
    final s2 = book['2_Balance_Sheet'];
    _writeHeader(s2, ['Classification', 'Item', 'Amount (INR)']);
    s2.appendRow([_t('Asset'), _t('Cash & Bank Balances'), _d(balanceSheet.cashAndBankTotal)]);
    s2.appendRow([_t('Asset'), _t('Customer Receivables Due'), _d(balanceSheet.customerReceivables)]);
    s2.appendRow([_t('Asset'), _t('Raw Materials Inventory'), _d(balanceSheet.rawInventoryValue)]);
    s2.appendRow([_t('Asset'), _t('Finished Goods Inventory'), _d(balanceSheet.finishedInventoryValue)]);
    s2.appendRow([_t('Asset'), _t('Staff Advances Recoverable'), _d(balanceSheet.staffAdvancesReceivable)]);
    s2.appendRow([_t('Asset'), _t('Excess GST ITC Credit'), _d(balanceSheet.gstItcCredit)]);
    s2.appendRow([_t('TOTAL ASSETS'), _t(''), _d(balanceSheet.totalAssets)]);
    s2.appendRow([_t('Liability'), _t('Supplier Payables'), _d(balanceSheet.supplierPayables)]);
    s2.appendRow([_t('Liability'), _t('Unpaid Payroll'), _d(balanceSheet.unpaidPayrollLiability)]);
    s2.appendRow([_t('Liability'), _t('Net GST Payable'), _d(balanceSheet.gstPayableLiability)]);
    s2.appendRow([_t('TOTAL LIABILITIES'), _t(''), _d(balanceSheet.totalLiabilities)]);
    s2.appendRow([_t('Equity'), _t('Net Equity / Surplus'), _d(balanceSheet.netEquitySurplus)]);
    _styleRowBold(s2, 7, 3);
    _styleRowBold(s2, 11, 3);
    _styleRowBold(s2, 12, 3);

    // Sheet 3: GSTR-1 B2B
    final s3 = book['3_GSTR1_B2B'];
    _writeHeader(s3, [
      'Invoice Date',
      'Invoice No',
      'Customer',
      'GSTIN',
      'Place of Supply',
      'Inter-State',
      'Taxable',
      'CGST',
      'SGST',
      'IGST',
      'Total Tax',
      'Invoice Value',
    ]);
    for (final r in gstr1.b2bInvoices) {
      s3.appendRow([
        _t(_df.format(r.order.createdAt)),
        _t(r.order.displayInvoiceNumber),
        _t(r.order.customerName),
        _t(r.order.customerGstin),
        _t(r.placeOfSupply),
        _t(r.isInterState ? 'Y' : 'N'),
        _d(r.taxableValue),
        _d(r.cgst),
        _d(r.sgst),
        _d(r.igst),
        _d(r.totalTax),
        _d(r.invoiceTotal),
      ]);
    }

    // Sheet 4: GSTR-1 B2C State Summary
    final s4 = book['4_GSTR1_B2C_State'];
    _writeHeader(s4, [
      'Place of Supply',
      'Supply Type',
      'Invoices',
      'Taxable',
      'CGST',
      'SGST',
      'IGST',
      'Total Value',
    ]);
    for (final r in gstr1.b2cByState) {
      s4.appendRow([
        _t(r.state),
        _t(r.isInterState ? 'Inter-State' : 'Intra-State'),
        _i(r.invoiceCount),
        _d(r.taxableValue),
        _d(r.cgst),
        _d(r.sgst),
        _d(r.igst),
        _d(r.invoiceTotal),
      ]);
    }

    // Sheet 5: CDNR Notes
    final s5 = book['5_CDNR_Notes'];
    _writeHeader(s5, [
      'Note No',
      'Date',
      'Party',
      'GSTIN',
      'Ref Invoice',
      'Reason',
      'Taxable',
      'CGST',
      'SGST',
      'IGST',
      'Note Value',
    ]);
    for (final n in gstr1.creditNotes) {
      s5.appendRow([
        _t(n.noteNumber),
        _t(_df.format(n.date)),
        _t(n.partyName),
        _t(n.partyGstin),
        _t(n.referenceNumber),
        _t(n.reason),
        _d(n.subtotalTaxable),
        _d(n.cgstTotal),
        _d(n.sgstTotal),
        _d(n.igstTotal),
        _d(n.totalAmount),
      ]);
    }

    // Sheet 6: HSN Summary
    final s6 = book['6_HSN_Summary'];
    _writeHeader(s6, [
      'HSN Code',
      'GST %',
      'Total Qty',
      'Taxable Value',
      'CGST',
      'SGST',
      'IGST',
      'Total Tax',
    ]);
    for (final h in gstr1.hsnSummary) {
      s6.appendRow([
        _t(h.hsnCode),
        _d(h.gstRate),
        _i(h.totalQty),
        _d(h.taxableValue),
        _d(h.cgst),
        _d(h.sgst),
        _d(h.igst),
        _d(h.totalTax),
      ]);
    }

    // Sheet 7: Purchase ITC
    final s7 = book['7_Purchase_ITC'];
    _writeHeader(s7, [
      'Bill Date',
      'Bill No',
      'Supplier',
      'Supplier GSTIN',
      'Taxable',
      'CGST ITC',
      'SGST ITC',
      'IGST ITC',
      'Total ITC',
      'Bill Total',
    ]);
    for (final p in purchaseItc.eligibleBills) {
      s7.appendRow([
        _t(_df.format(p.billDate)),
        _t(p.billNumber),
        _t(p.supplierName),
        _t(p.supplierGstin),
        _d(p.subtotalTaxable),
        _d(p.cgstTotal),
        _d(p.sgstTotal),
        _d(p.igstTotal),
        _d(p.totalTax),
        _d(p.grandTotal),
      ]);
    }

    // Sheet 8: GSTR-3B Net Position
    final s8 = book['8_GSTR3B_Net'];
    _writeHeader(s8, ['Component', 'CGST', 'SGST', 'IGST', 'Total']);
    s8.appendRow([
      _t('Output Tax Liability (Net of CN)'),
      _d(gstr3b.outputCgst),
      _d(gstr3b.outputSgst),
      _d(gstr3b.outputIgst),
      _d(gstr3b.outputTotal),
    ]);
    s8.appendRow([
      _t('Eligible Purchase ITC (Net of DN)'),
      _d(gstr3b.purchaseItcCgst),
      _d(gstr3b.purchaseItcSgst),
      _d(gstr3b.purchaseItcIgst),
      _d(gstr3b.purchaseItcTotal),
    ]);
    s8.appendRow([
      _t('Expense GST Input'),
      _t(''),
      _t(''),
      _t(''),
      _d(gstr3b.expenseGstInput),
    ]);
    s8.appendRow([
      _t('Total Eligible ITC'),
      _t(''),
      _t(''),
      _t(''),
      _d(gstr3b.totalEligibleItc),
    ]);
    s8.appendRow([
      _t('Net GST Cash Payable'),
      _t(''),
      _t(''),
      _t(''),
      _d(gstr3b.netTaxPayable),
    ]);
    s8.appendRow([
      _t('Excess ITC Carry Forward'),
      _t(''),
      _t(''),
      _t(''),
      _d(gstr3b.itcCarryForward),
    ]);
    _styleRowBold(s8, 5, 5);
    return _encode(book);
  }

  // 12. Analytics, Expiry/Reorder Alerts & Audit Trail (.xlsx)
  static Uint8List buildAnalyticsAndAuditXlsx({
    required List<SkuProfitabilityRow> skuRows,
    required List<PaymentChannelSplitRow> paymentSplit,
    required List<BatchExpiryAlert> expiryAlerts,
    required List<ReorderSuggestion> reorderSuggestions,
    required List<AuditLogEntry> auditLogs,
  }) {
    final book = _createBook('SKU_Profitability');
    final s1 = book['SKU_Profitability'];
    _writeHeader(s1, [
      'Product',
      'Pack',
      'Units Sold',
      'Gross Sales (Taxable)',
      'Total COGS',
      'Gross Profit',
      'Margin %',
    ]);
    for (final r in skuRows) {
      s1.appendRow([
        _t(r.productName),
        _t(r.packLabel),
        _i(r.unitsSold),
        _d(r.grossSales),
        _d(r.totalCogs),
        _d(r.grossProfit),
        _d(r.marginPercent),
      ]);
    }

    final s2 = book['Payment_Split'];
    _writeHeader(s2, ['Payment Mode', 'Orders', 'Collected Amount']);
    for (final p in paymentSplit) {
      s2.appendRow([
        _t(p.mode),
        _i(p.orderCount),
        _d(p.collectedAmount),
      ]);
    }

    final s3 = book['Expiry_and_Reorder'];
    _writeHeader(s3, [
      'Alert Type',
      'Item / Batch',
      'Detail',
      'Days Left / Cover',
      'Suggested Qty / Status',
    ]);
    for (final e in expiryAlerts) {
      s3.appendRow([
        _t(e.isExpired ? 'EXPIRED BATCH' : 'EXPIRING SOON'),
        _t('${e.batch.productName} (${e.batch.packLabel})'),
        _t('Batch ${e.batch.batchNumber}'),
        _i(e.daysRemaining),
        _t(e.isExpired ? 'HOLD / DISCARD' : 'FEFO PRIORITY'),
      ]);
    }
    for (final r in reorderSuggestions) {
      s3.appendRow([
        _t('REORDER RAW MATERIAL'),
        _t(r.material.name),
        _t('Stock ${r.material.currentStock} ${r.material.unit}'),
        _d(r.daysOfCoverLeft),
        _d(r.suggestedReorderQty),
      ]);
    }

    final s4 = book['Audit_Trail'];
    _writeHeader(s4, [
      'Timestamp',
      'Actor Email',
      'Role',
      'Action',
      'Entity Type',
      'Entity ID',
      'Summary',
    ]);
    final dtFmt = DateFormat('yyyy-MM-dd HH:mm');
    for (final a in auditLogs) {
      s4.appendRow([
        _t(dtFmt.format(a.timestamp)),
        _t(a.actorEmail),
        _t(a.actorRole),
        _t(a.action),
        _t(a.entityType),
        _t(a.entityId),
        _t(a.summary),
      ]);
    }
    return _encode(book);
  }

  // 13. Sale Documents (Proforma / Sale Order / Delivery Challan) (.xlsx)
  static Uint8List buildSaleDocumentsXlsx({
    required String docType,
    required List<SaleDocumentModel> docs,
  }) {
    final sheetName = switch (docType) {
      SaleDocumentModel.typeProforma => 'Proforma_Invoices',
      SaleDocumentModel.typeSaleOrder => 'Sale_Orders',
      SaleDocumentModel.typeDeliveryChallan => 'Delivery_Challans',
      _ => 'Sale_Documents',
    };
    final book = _createBook(sheetName);
    final s = book[sheetName];
    _writeHeader(s, [
      'Date',
      'Doc No',
      'Customer',
      'Phone',
      'GSTIN',
      'Due / Dispatch Date',
      'Status',
      'Taxable',
      'GST',
      'Grand Total',
      'Converted To',
      'Vehicle / Transporter',
    ]);
    double totalVal = 0;
    for (final d in docs) {
      totalVal += d.totalAmount;
      s.appendRow([
        _t(_df.format(d.docDate)),
        _t(d.displayDocNumber),
        _t(d.customerName),
        _t(d.phone),
        _t(d.customerGstin),
        _t(_df.format(d.dueDate)),
        _t(d.status),
        _d(d.taxableSubtotal),
        _d(d.totalTax),
        _d(d.totalAmount),
        _t(d.convertedToDocNumber),
        _t([d.vehicleNumber, d.transporterName]
            .where((e) => e.trim().isNotEmpty)
            .join(' · ')),
      ]);
    }
    s.appendRow([
      _t('TOTAL'),
      _i(docs.length),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totalVal),
      _t(''),
      _t(''),
    ]);
    _styleRowBold(s, docs.length + 1, 12);
    return _encode(book);
  }

  // 14. Purchase Orders (.xlsx)
  static Uint8List buildPurchaseOrdersXlsx(List<PurchaseOrderModel> pos) {
    final book = _createBook('Purchase_Orders');
    final s = book['Purchase_Orders'];
    _writeHeader(s, [
      'PO Date',
      'PO No',
      'Supplier',
      'Supplier GSTIN',
      'Expected Date',
      'Status',
      'Taxable',
      'GST',
      'Other Charges',
      'Grand Total',
      'Converted Bill No',
    ]);
    double totalVal = 0;
    for (final p in pos) {
      totalVal += p.grandTotal;
      s.appendRow([
        _t(_df.format(p.poDate)),
        _t(p.displayPoNumber),
        _t(p.supplierName),
        _t(p.supplierGstin),
        _t(_df.format(p.expectedDate)),
        _t(p.status),
        _d(p.subtotalTaxable),
        _d(p.totalTax),
        _d(p.otherCharges),
        _d(p.grandTotal),
        _t(p.convertedBillNumber),
      ]);
    }
    s.appendRow([
      _t('TOTAL'),
      _i(pos.length),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totalVal),
      _t(''),
    ]);
    _styleRowBold(s, pos.length + 1, 11);
    return _encode(book);
  }

  // 15. Payment-In / Payment-Out Vouchers (.xlsx)
  static Uint8List buildPaymentVouchersXlsx({
    required String voucherType,
    required List<PaymentVoucherModel> vouchers,
  }) {
    final isIn = voucherType == PaymentVoucherModel.typeIn;
    final sheetName = isIn ? 'Payment_In_Receipts' : 'Payment_Out_Vouchers';
    final book = _createBook(sheetName);
    final s = book[sheetName];
    _writeHeader(s, [
      'Date',
      'Voucher No',
      'Party',
      'Phone',
      'Mode',
      'Reference / UTR',
      'Total Amount',
      'Allocated to Bills',
      'Unallocated Advance',
      'Bills Settled',
    ]);
    double totalAmt = 0;
    double totalAlloc = 0;
    double totalAdv = 0;
    for (final v in vouchers) {
      totalAmt += v.totalAmount;
      totalAlloc += v.allocatedAmount;
      totalAdv += v.advanceAmount;
      s.appendRow([
        _t(_df.format(v.date)),
        _t(v.displayVoucherNumber),
        _t(v.partyName),
        _t(v.partyPhone),
        _t(v.paymentMode),
        _t(v.referenceNo),
        _d(v.totalAmount),
        _d(v.allocatedAmount),
        _d(v.advanceAmount),
        _t(v.allocations.map((a) => '${a.billNumber}: ${a.allocatedAmount}').join('; ')),
      ]);
    }
    s.appendRow([
      _t('TOTAL'),
      _i(vouchers.length),
      _t(''),
      _t(''),
      _t(''),
      _t(''),
      _d(totalAmt),
      _d(totalAlloc),
      _d(totalAdv),
      _t(''),
    ]);
    _styleRowBold(s, vouchers.length + 1, 10);
    return _encode(book);
  }

  // 16. Party Statement / Ledger (.xlsx)
  static Uint8List buildPartyLedgerXlsx({
    required String partyName,
    required String partyType,
    required List<PartyStatementRow> rows,
  }) {
    final book = _createBook('${partyType}_Ledger');
    final s = book['${partyType}_Ledger'];
    _writeHeader(s, [
      'Date',
      'Party',
      'Type',
      'Ref No',
      'Particulars',
      'Debit',
      'Credit',
      'Running Balance',
    ]);
    double sumDr = 0;
    double sumCr = 0;
    for (final r in rows) {
      sumDr += r.debit;
      sumCr += r.credit;
      s.appendRow([
        _t(_df.format(r.date)),
        _t(partyName),
        _t(r.debit > 0 ? 'Debit' : (r.credit > 0 ? 'Credit' : 'Opening')),
        _t(r.refNo),
        _t(r.description),
        _d(r.debit),
        _d(r.credit),
        _d(r.runningBalance),
      ]);
    }
    final closing = rows.isNotEmpty ? rows.last.runningBalance : 0.0;
    s.appendRow([
      _t('CLOSING'),
      _t(partyName),
      _t(''),
      _t(''),
      _t('${rows.length} entries'),
      _d(sumDr),
      _d(sumCr),
      _d(closing),
    ]);
    _styleRowBold(s, rows.length + 1, 8);
    return _encode(book);
  }
}

