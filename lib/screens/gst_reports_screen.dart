import 'package:flutter/material.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class GstReportsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const GstReportsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<GstReportsScreen> createState() => _GstReportsScreenState();
}

class _GstReportsScreenState extends State<GstReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String _period = 'month';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?, String) _dateRange() {
    final now = DateTime.now();
    switch (_period) {
      case 'last_month':
        final prev = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0);
        return (prev, end, widget.s.t('period_last_month'));
      case 'quarter':
        final qStartMonth = ((now.month - 1) ~/ 3) * 3 + 1;
        return (
          DateTime(now.year, qStartMonth, 1),
          now,
          widget.s.t('period_this_quarter'),
        );
      case 'all':
        return (null, null, widget.s.t('period_all_time'));
      default:
        return (
          DateTime(now.year, now.month, 1),
          now,
          widget.s.t('period_this_month'),
        );
    }
  }

  Future<void> _exportPdf({
    required PnlSummary pnl,
    required Gstr1Summary gstr1,
    required Gstr3bSummary gstr3b,
    required BalanceSheetSummary balanceSheet,
    required String periodLabel,
    required bool downloadDirect,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await PdfDocumentService.buildPnlAndGstr1Pdf(
        profile: widget.profile,
        pnl: pnl,
        gstr1: gstr1,
        gstr3b: gstr3b,
        balanceSheet: balanceSheet,
        periodLabel: periodLabel,
      );
      if (!mounted) return;
      if (downloadDirect) {
        await FileExportBridge.presentPdfActions(
          context,
          bytes: bytes,
          filename: 'orderdesk_accounting_gstr1.pdf',
          title: '${widget.s.t("gst_reports_title")} ($periodLabel)',
          s: widget.s,
        );
      } else {
        await PdfDocumentService.printOrPreviewA4(
            bytes, 'orderdesk_accounting_gstr1.pdf');
      }
    } catch (e) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${widget.s.t("action_failed")}: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final (start, end, periodLabel) = _dateRange();

    return StreamBuilder<List<LedgerEntry>>(
      stream: widget.service.watchLedgerEntries(),
      builder: (context, ledSnap) {
        final entries = ledSnap.data ?? [];
        return StreamBuilder<List<PurchaseModel>>(
          stream: widget.service.watchPurchases(),
          builder: (context, purSnap) {
            final purchases = purSnap.data ?? [];
            return StreamBuilder<List<RawMaterialModel>>(
              stream: widget.service.watchRawMaterials(),
              builder: (context, rawSnap) {
                final rawMaterials = rawSnap.data ?? [];
                return StreamBuilder<List<StockMovementModel>>(
                  stream: widget.service.watchStockMovements(),
                  builder: (context, mvSnap) {
                    final movements = mvSnap.data ?? [];
                    return StreamBuilder<List<CashAccount>>(
                      stream: widget.service.watchCashAccounts(),
                      builder: (context, accSnap) {
                        final accounts =
                            accSnap.data ?? CashAccount.defaultAccounts();
                        return StreamBuilder<List<SupplierModel>>(
                          stream: widget.service.watchSuppliers(),
                          builder: (context, supSnap) {
                            final suppliers = supSnap.data ?? [];
                            return StreamBuilder<List<StaffModel>>(
                              stream: widget.service.watchStaff(),
                              builder: (context, stSnap) {
                                final staff = stSnap.data ?? [];
                                return StreamBuilder<List<StaffAdvanceModel>>(
                                  stream: widget.service.watchStaffAdvances(),
                                  builder: (context, advSnap) {
                                    final staffAdvances = advSnap.data ?? [];
                                    return StreamBuilder<List<PayrollRunModel>>(
                                      stream: widget.service.watchPayrollRuns(),
                                      builder: (context, runSnap) {
                                        final payrollRuns = runSnap.data ?? [];
                                        return StreamBuilder<
                                            List<CreditDebitNoteModel>>(
                                          stream: widget.service
                                              .watchCreditDebitNotes(),
                                          builder: (context, cdnSnap) {
                                            final notes = cdnSnap.data ?? [];
                                            return StreamBuilder<
                                                List<PaymentVoucherModel>>(
                                              stream: widget.service
                                                  .watchPaymentVouchers(),
                                              builder: (context, pvSnap) {
                                                final paymentVouchers =
                                                    pvSnap.data ?? [];
                                                final pnl = AccountingService
                                                    .buildPnlSummary(
                                                  orders: widget.orders,
                                                  entries: entries,
                                                  purchases: purchases,
                                                  products: widget.products,
                                                  rawMaterials: rawMaterials,
                                                  stockMovements: movements,
                                                  payrollRuns: payrollRuns,
                                                  creditDebitNotes: notes,
                                                  start: start,
                                                  end: end,
                                                );
                                                final gstr1 = AccountingService
                                                    .buildGstr1Summary(
                                                  orders: widget.orders,
                                                  products: widget.products,
                                                  profile: widget.profile,
                                                  creditDebitNotes: notes,
                                                  start: start,
                                                  end: end,
                                                );
                                                final itc = AccountingService
                                                    .buildPurchaseItcSummary(
                                                  purchases: purchases,
                                                  start: start,
                                                  end: end,
                                                );
                                                final gstr3b = AccountingService
                                                    .buildGstr3bSummary(
                                                  gstr1: gstr1,
                                                  pnl: pnl,
                                                  itc: itc,
                                                  creditDebitNotes: notes,
                                                  start: start,
                                                  end: end,
                                                  includePurchaseItc: widget
                                                      .profile
                                                      .autoIncludePurchaseItcInGstr3b,
                                                  isRegularGst: widget
                                                          .profile.gstRegime !=
                                                      'composition',
                                                );
                                                final balanceSheet =
                                                    AccountingService
                                                        .buildBalanceSheetSummary(
                                                  accounts: accounts,
                                                  orders: widget.orders,
                                                  entries: entries,
                                                  suppliers: suppliers,
                                                  purchases: purchases,
                                                  products: widget.products,
                                                  rawMaterials: rawMaterials,
                                                  stockMovements: movements,
                                                  staff: staff,
                                                  staffAdvances: staffAdvances,
                                                  payrollRuns: payrollRuns,
                                                  profile: widget.profile,
                                                  creditDebitNotes: notes,
                                                  paymentVouchers:
                                                      paymentVouchers,
                                                  gstr3b: gstr3b,
                                                );

        final bodyContent = Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0x14000000), width: 1),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: CompactDropdownBox<String>(
                              value: _period,
                              accentColor: primary,
                              items: [
                                DropdownMenuItem(
                                  value: 'month',
                                  child: Text(s.t('period_this_month'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'last_month',
                                  child: Text(s.t('period_last_month'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'quarter',
                                  child: Text(s.t('period_this_quarter'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'all',
                                  child: Text(s.t('period_all_time'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _period = v);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        CompactExportMenu<String>(
                          label: s.t('export_menu'),
                          tooltip: s.t('export_menu'),
                          primaryColor: primary,
                          items: [
                            CompactExportEntry(
                              value: 'ca_xlsx',
                              icon: Icons.table_view_rounded,
                              label: s.t('download_ca_workbook'),
                            ),
                            CompactExportEntry(
                              value: 'pdf',
                              icon: Icons.picture_as_pdf_outlined,
                              label: s.t('export_pdf'),
                            ),
                            CompactExportEntry(
                              value: 'csv',
                              icon: Icons.table_chart_outlined,
                              label: s.t('download_csv'),
                            ),
                            CompactExportEntry(
                              value: 'json',
                              icon: Icons.data_object_rounded,
                              label: s.t('export_gstr1_json'),
                            ),
                          ],
                          onSelected: (choice) async {
                            if (_busy) return;
                            if (choice == 'ca_xlsx') {
                              final bytes = ExcelExportService
                                  .buildCaMonthlyAuditWorkbookXlsx(
                                profile: widget.profile,
                                periodLabel: periodLabel,
                                pnl: pnl,
                                balanceSheet: balanceSheet,
                                gstr1: gstr1,
                                purchaseItc: itc,
                                gstr3b: gstr3b,
                              );
                              if (!context.mounted) return;
                              await FileExportBridge.saveOrShareExport(
                                context,
                                bytes: bytes,
                                filename: 'orderdesk_ca_audit_workbook.xlsx',
                                mimeType: FileExportBridge.xlsxMime,
                                title: s.t('download_ca_workbook'),
                                s: s,
                              );
                            } else if (choice == 'csv') {
                              final csv =
                                  AccountingService.buildGstr1Csv(gstr1);
                              if (!context.mounted) return;
                              await FileExportBridge.saveOrShareTextFile(
                                context,
                                content: csv,
                                filename: 'orderdesk_gstr1.csv',
                                mimeType: FileExportBridge.csvMime,
                                title: 'GSTR-1 CSV',
                                s: s,
                              );
                            } else if (choice == 'json') {
                              final jsonStr = AccountingService.buildGstr1Json(
                                summary: gstr1,
                                profile: widget.profile,
                              );
                              if (!context.mounted) return;
                              await FileExportBridge.saveOrShareTextFile(
                                context,
                                content: jsonStr,
                                filename: 'orderdesk_gstr1.json',
                                mimeType: FileExportBridge.jsonMime,
                                title: s.t('export_gstr1_json'),
                                s: s,
                              );
                            } else if (choice == 'pdf') {
                              await _exportPdf(
                                pnl: pnl,
                                gstr1: gstr1,
                                gstr3b: gstr3b,
                                balanceSheet: balanceSheet,
                                periodLabel: periodLabel,
                                downloadDirect: true,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 40,
                    child: TabBar(
                      controller: _tabCtrl,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: primary,
                      unselectedLabelColor: Colors.grey.shade700,
                      indicatorColor: primary,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                      labelStyle: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800),
                      tabs: [
                        Tab(text: s.t('pnl_tab')),
                        Tab(text: s.t('gstr1_tab')),
                        Tab(text: s.t('gstr3b_tab')),
                        Tab(text: s.t('balance_sheet_tab')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildPnlTab(pnl, primary, s),
                  _buildGstr1Tab(gstr1, primary, s),
                  _buildGstr3bTab(gstr3b, primary, s),
                  _buildBalanceSheetTab(balanceSheet, primary, s),
                ],
              ),
            ),
          ],
        );

        if (widget.embedded) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: bodyContent,
          );
        }
        return Scaffold(
          backgroundColor: const Color(0xFFF4F7F6),
          appBar: AppBar(
            title: Text(s.t('gst_reports_title')),
            backgroundColor: primary,
            foregroundColor: Colors.white,
          ),
          body: bodyContent,
        );
                                              },
                                            );
                                          },
                                        );
                                      },
                                    );
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildPnlTab(PnlSummary pnl, Color primary, AppStrings s) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('pnl_tab'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _metricRow(
                    s.t('sales_revenue_taxable'),
                    TemplateEngine.formatMoney(pnl.salesTaxable),
                    sub: '${pnl.billableOrdersCount} billable orders',
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    s.t('output_gst_collected'),
                    TemplateEngine.formatMoney(pnl.salesGst),
                    color: Colors.indigo.shade700,
                  ),
                  _metricRow(
                    s.t('other_income_label'),
                    TemplateEngine.formatMoney(pnl.otherIncome),
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    s.t('purchases_cost_label'),
                    '-${TemplateEngine.formatMoney(pnl.purchasesTaxable)}',
                    color: Colors.red.shade700,
                  ),
                  _metricRow(
                    s.t('operating_expenses_label'),
                    '-${TemplateEngine.formatMoney(pnl.totalExpenses)}',
                    color: Colors.red.shade700,
                  ),
                  if (pnl.staffPayrollExpense > 0)
                    _metricRow(
                      s.t('staff_payroll_expense'),
                      '-${TemplateEngine.formatMoney(pnl.staffPayrollExpense)}',
                      color: Colors.red.shade700,
                    ),
                  if (pnl.creditNotesTaxable > 0)
                    _metricRow(
                      s.t('credit_note'),
                      '-${TemplateEngine.formatMoney(pnl.creditNotesTaxable)}',
                      color: Colors.red.shade700,
                    ),
                  if (pnl.rtoLogisticsLoss > 0 || pnl.rtoOrdersCount > 0)
                    _metricRow(
                      s.t('rto_freight_loss'),
                      '-${TemplateEngine.formatMoney(pnl.rtoLogisticsLoss)}',
                      sub: '${pnl.rtoOrdersCount} RTO',
                      color: Colors.deepOrange.shade700,
                    ),
                  if (pnl.promoSampleCost > 0)
                    _metricRow(
                      s.t('promo_sample_cost'),
                      '-${TemplateEngine.formatMoney(pnl.promoSampleCost)}',
                      sub: '${pnl.promoOrdersCount} promo samples',
                      color: Colors.deepOrange.shade700,
                    ),
                  if (pnl.totalInventoryValue > 0)
                    _metricRow(
                      s.t('total_inventory_value'),
                      TemplateEngine.formatMoney(pnl.totalInventoryValue),
                      sub:
                          'Raw ${TemplateEngine.formatMoney(pnl.rawInventoryValue)} · Finished ${TemplateEngine.formatMoney(pnl.finishedInventoryValue)}',
                      color: Colors.brown.shade700,
                    ),
                  const Divider(),
                  _metricRow(
                    s.t('estimated_net_profit'),
                    TemplateEngine.formatMoney(pnl.estimatedNetProfit),
                    bold: true,
                    color: pnl.estimatedNetProfit >= 0
                        ? primary
                        : Colors.red.shade700,
                  ),
                ],
              ),
            ),
            if (pnl.promoOrdersCount > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.purple.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.purple.shade200),
                ),
                child: Text(
                  '${s.t("promo_excluded_note")} (${pnl.promoOrdersCount})',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.purple.shade800,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
            if (pnl.expenseByCategory.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('operating_expenses_label'),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    for (final e in pnl.expenseByCategory.entries)
                      _metricRow(
                        e.key,
                        TemplateEngine.formatMoney(e.value),
                        color: Colors.red.shade700,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGstr1Tab(Gstr1Summary gstr1, Color primary, AppStrings s) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GSTR-1 Outward Supplies (${gstr1.totalBillableInvoices} Invoices)',
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _metricRow(
                    s.t('b2b_invoices'),
                    '${gstr1.b2bInvoices.length} · ${TemplateEngine.formatMoney(gstr1.b2bInvoices.fold(0.0, (a, b) => a + b.invoiceTotal))}',
                  ),
                  _metricRow(
                    s.t('b2c_invoices'),
                    '${gstr1.b2cInvoices.length} · ${TemplateEngine.formatMoney(gstr1.b2cInvoices.fold(0.0, (a, b) => a + b.invoiceTotal))}',
                  ),
                  if (gstr1.creditNotes.isNotEmpty)
                    _metricRow(
                      'CDNR (${s.t("credit_note")})',
                      '${gstr1.creditNotes.length} · -${TemplateEngine.formatMoney(gstr1.creditNoteTotal)}',
                      color: Colors.red.shade700,
                    ),
                  const Divider(),
                  _metricRow('Taxable Value',
                      TemplateEngine.formatMoney(gstr1.netTaxableValue)),
                  _metricRow(
                      'CGST', TemplateEngine.formatMoney(gstr1.totalCgst - gstr1.creditNoteCgst)),
                  _metricRow(
                      'SGST', TemplateEngine.formatMoney(gstr1.totalSgst - gstr1.creditNoteSgst)),
                  _metricRow(
                      'IGST', TemplateEngine.formatMoney(gstr1.totalIgst - gstr1.creditNoteIgst)),
                  _metricRow(
                    'Total Output GST',
                    TemplateEngine.formatMoney(gstr1.totalOutputTax),
                    bold: true,
                    color: primary,
                  ),
                ],
              ),
            ),
            if (gstr1.hsnSummary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('hsn_summary_title'),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    for (final h in gstr1.hsnSummary)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'HSN ${h.hsnCode} (${h.gstRate.toStringAsFixed(0)}%) · Qty ${h.totalQty}',
                                style: const TextStyle(
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(
                              'Taxable ${TemplateEngine.formatMoney(h.taxableValue)} · Tax ${TemplateEngine.formatMoney(h.totalTax)}',
                              style: const TextStyle(
                                fontSize: 11.8,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (gstr1.b2cByState.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Place of Supply (State-Wise B2C)',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    for (final st in gstr1.b2cByState)
                      _metricRow(
                        '${st.state} (${st.invoiceCount})',
                        '${TemplateEngine.formatMoney(st.invoiceTotal)} (Tax ${TemplateEngine.formatMoney(st.totalTax)})',
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGstr3bTab(
    Gstr3bSummary gstr3b,
    Color primary,
    AppStrings s,
  ) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.teal.shade300),
              ),
              child: Text(
                s.t('gstr3b_itc_note'),
                style: TextStyle(
                    fontSize: 12,
                    color: Colors.teal.shade900,
                    fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    gstr3b.isRegularGst
                        ? 'GSTR-3B Monthly Liability (Regular GST)'
                        : 'GST Liability (Composition Scheme)',
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  _metricRow(
                    'Table 3.1 Output CGST',
                    TemplateEngine.formatMoney(gstr3b.outputCgst),
                  ),
                  _metricRow(
                    'Table 3.1 Output SGST',
                    TemplateEngine.formatMoney(gstr3b.outputSgst),
                  ),
                  _metricRow(
                    'Table 3.1 Output IGST',
                    TemplateEngine.formatMoney(gstr3b.outputIgst),
                  ),
                  _metricRow(
                    'Total Output GST Liability',
                    TemplateEngine.formatMoney(gstr3b.outputTotal),
                    bold: true,
                    color: Colors.indigo.shade700,
                  ),
                  const Divider(),
                  _metricRow(
                    'Table 4 Purchase CGST ITC',
                    '-${TemplateEngine.formatMoney(gstr3b.purchaseItcCgst)}',
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    'Table 4 Purchase SGST ITC',
                    '-${TemplateEngine.formatMoney(gstr3b.purchaseItcSgst)}',
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    'Table 4 Purchase IGST ITC',
                    '-${TemplateEngine.formatMoney(gstr3b.purchaseItcIgst)}',
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    'Expense GST Input',
                    '-${TemplateEngine.formatMoney(gstr3b.expenseGstInput)}',
                    color: const Color(0xFF16A34A),
                  ),
                  _metricRow(
                    'Total Eligible ITC Claimed',
                    '-${TemplateEngine.formatMoney(gstr3b.totalEligibleItc)}',
                    bold: true,
                    color: const Color(0xFF16A34A),
                  ),
                  const Divider(),
                  if (gstr3b.itcCarryForward > 0)
                    _metricRow(
                      'Excess ITC Credit Carry Forward',
                      TemplateEngine.formatMoney(gstr3b.itcCarryForward),
                      bold: true,
                      color: const Color(0xFF16A34A),
                    )
                  else
                    _metricRow(
                      'Net GST Payable (Cash Ledger)',
                      TemplateEngine.formatMoney(gstr3b.netTaxPayable),
                      bold: true,
                      color: primary,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceSheetTab(
    BalanceSheetSummary bs,
    Color primary,
    AppStrings s,
  ) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('assets_section'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _metricRow(
                    s.t('cash_bank_asset'),
                    TemplateEngine.formatMoney(bs.cashAndBankTotal),
                  ),
                  _metricRow(
                    s.t('customer_receivables'),
                    TemplateEngine.formatMoney(bs.customerReceivables),
                  ),
                  _metricRow(
                    s.t('total_inventory_value'),
                    TemplateEngine.formatMoney(bs.totalInventoryValue),
                    sub:
                        'Raw ${TemplateEngine.formatMoney(bs.rawInventoryValue)} · Finished ${TemplateEngine.formatMoney(bs.finishedInventoryValue)}',
                  ),
                  _metricRow(
                    s.t('staff_advances_asset'),
                    TemplateEngine.formatMoney(bs.staffAdvancesReceivable),
                  ),
                  if (bs.gstItcCredit > 0)
                    _metricRow(
                      s.t('gst_itc_credit'),
                      TemplateEngine.formatMoney(bs.gstItcCredit),
                      color: const Color(0xFF16A34A),
                    ),
                  const Divider(),
                  _metricRow(
                    s.t('total_assets'),
                    TemplateEngine.formatMoney(bs.totalAssets),
                    bold: true,
                    color: primary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('liabilities_equity_section'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.indigo.shade800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _metricRow(
                    s.t('supplier_payables_liab'),
                    TemplateEngine.formatMoney(bs.supplierPayables),
                    color: Colors.red.shade700,
                  ),
                  _metricRow(
                    s.t('unpaid_payroll_liab'),
                    TemplateEngine.formatMoney(bs.unpaidPayrollLiability),
                    color: Colors.red.shade700,
                  ),
                  _metricRow(
                    s.t('gst_payable_liab'),
                    TemplateEngine.formatMoney(bs.gstPayableLiability),
                    color: Colors.red.shade700,
                  ),
                  const Divider(),
                  _metricRow(
                    s.t('total_liabilities'),
                    TemplateEngine.formatMoney(bs.totalLiabilities),
                    bold: true,
                    color: Colors.red.shade700,
                  ),
                  _metricRow(
                    s.t('owner_equity_surplus'),
                    TemplateEngine.formatMoney(bs.netEquitySurplus),
                    bold: true,
                    color: bs.netEquitySurplus >= 0
                        ? const Color(0xFF15803D)
                        : Colors.red.shade700,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricRow(
    String label,
    String value, {
    String? sub,
    bool bold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: bold ? 13 : 12.2,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                if (sub != null)
                  Text(sub,
                      style:
                          TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

}
