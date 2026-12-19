import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class AnalyticsBackupScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const AnalyticsBackupScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<AnalyticsBackupScreen> createState() => _AnalyticsBackupScreenState();
}

class _AnalyticsBackupScreenState extends State<AnalyticsBackupScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  OrderModel? _selectedOrder;
  final TextEditingController _vehicleCtrl = TextEditingController();
  final TextEditingController _transporterCtrl = TextEditingController();
  final TextEditingController _distanceCtrl = TextEditingController(text: '50');
  final TextEditingController _gstinCheckCtrl = TextEditingController();
  String? _generatedEwayJson;
  bool _exportingBackup = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _transporterCtrl.text = widget.profile.courierName;
    final candidates = widget.orders.where((o) => !o.isDeleted && !o.isRto).toList();
    if (candidates.isNotEmpty) {
      _selectedOrder = candidates.firstWhere(
        (o) => o.totalAmount >= 50000,
        orElse: () => candidates.first,
      );
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _vehicleCtrl.dispose();
    _transporterCtrl.dispose();
    _distanceCtrl.dispose();
    _gstinCheckCtrl.dispose();
    super.dispose();
  }

  Future<void> _restoreBackupFromFile() async {
    final s = widget.s;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty) return;
      final picked = files.first;
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      final rawJson = utf8.decode(bytes);
      final preview = FirestoreService.parseBackupRestorePreview(rawJson);
      if (!mounted) return;

      bool overwrite = false;
      bool running = false;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dCtx) => StatefulBuilder(
          builder: (dCtx, setDlg) => AlertDialog(
            title: Text(s.t('restore_preview_title')),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'File: ${picked.name}\nTotal Docs: ${preview.totalDocs} · Schema v${preview.schemaVersion}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    if (preview.exportedAt.isNotEmpty)
                      Text(
                        'Exported: ${preview.exportedAt}',
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade700),
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: preview.collectionCounts.entries
                          .where((e) => e.value > 0)
                          .map((e) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.black12),
                                ),
                                child: Text(
                                  '${e.key}: ${e.value}',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600),
                                ),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(s.t('restore_mode_merge'),
                              style: const TextStyle(fontSize: 11)),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(s.t('restore_mode_overwrite'),
                              style: const TextStyle(fontSize: 11)),
                        ),
                      ],
                      selected: {overwrite},
                      onSelectionChanged: running
                          ? null
                          : (set) => setDlg(() => overwrite = set.first),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: running ? null : () => Navigator.pop(dCtx),
                child: Text(s.t('cancel')),
              ),
              FilledButton(
                onPressed: running || preview.totalDocs == 0
                    ? null
                    : () async {
                        if (running) return;
                        setDlg(() => running = true);
                        try {
                          final count =
                              await widget.service.executeBackupRestore(
                            preview,
                            overwriteExisting: overwrite,
                          );
                          if (dCtx.mounted) Navigator.pop(dCtx);
                          if (mounted) {
                            UiHelpers.showFeedback(
                              context,
                              '${s.t("restore_completed")} ($count docs)',
                            );
                          }
                        } catch (e) {
                          if (dCtx.mounted) setDlg(() => running = false);
                          if (mounted) {
                            UiHelpers.showFeedback(
                              context,
                              '${s.t("action_failed")}: $e',
                              isError: true,
                            );
                          }
                        }
                      },
                child: UiHelpers.savingButtonChild(
                  running,
                  s.t('confirm_restore_btn'),
                  spinnerColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${s.t("action_failed")}: $e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yyyy');

    final skuRows = AccountingService.buildSkuProfitability(
      orders: widget.orders,
      products: widget.products,
    );
    final channelSplit =
        AccountingService.buildPaymentModeSplit(orders: widget.orders);

    final body = Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Color(0x14000000), width: 1),
            ),
          ),
          padding: const EdgeInsets.only(right: 10),
          child: SizedBox(
            height: 42,
            child: Row(
              children: [
                Expanded(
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
                      Tab(text: s.t('tab_sku_profitability')),
                      Tab(text: s.t('tab_expiry_reorder')),
                      Tab(text: s.t('tab_eway_backup')),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                CompactExportMenu<String>(
                  label: s.t('export_menu'),
                  tooltip: s.t('export_menu'),
                  primaryColor: primary,
                  items: [
                    CompactExportEntry(
                      value: 'xlsx',
                      icon: Icons.table_view_outlined,
                      label: s.t('export_excel'),
                    ),
                    CompactExportEntry(
                      value: 'pdf',
                      icon: Icons.picture_as_pdf_outlined,
                      label: s.t('export_pdf'),
                    ),
                  ],
                  onSelected: (choice) async {
                    final batches =
                        await widget.service.watchProductionBatches().first;
                    final mats = await widget.service.watchRawMaterials().first;
                    final mvs = await widget.service.watchStockMovements().first;
                    final auditLogs = await widget.service.watchAuditLogs().first;
                    final alerts = AccountingService.buildExpiryAndReorderAlerts(
                      batches: batches,
                      rawMaterials: mats,
                      stockMovements: mvs,
                    );
                    if (!context.mounted) return;
                    if (choice == 'xlsx') {
                      final bytes =
                          ExcelExportService.buildAnalyticsAndAuditXlsx(
                        skuRows: skuRows,
                        paymentSplit: channelSplit,
                        expiryAlerts: alerts.expiryAlerts,
                        reorderSuggestions: alerts.reorderSuggestions,
                        auditLogs: auditLogs,
                      );
                      await FileExportBridge.saveOrShareExport(
                        context,
                        bytes: bytes,
                        filename: 'orderdesk_analytics_audit.xlsx',
                        mimeType: FileExportBridge.xlsxMime,
                        title: s.t('analytics_backup_title'),
                        s: s,
                      );
                    } else if (choice == 'pdf') {
                      final bytes =
                          await PdfDocumentService.buildAnalyticsAndAuditPdf(
                        skuRows: skuRows,
                        paymentSplit: channelSplit,
                        expiryAlerts: alerts.expiryAlerts,
                        reorderSuggestions: alerts.reorderSuggestions,
                        auditLogs: auditLogs,
                        profile: widget.profile,
                      );
                      if (!context.mounted) return;
                      await FileExportBridge.presentPdfActions(
                        context,
                        bytes: bytes,
                        filename: 'orderdesk_analytics_audit.pdf',
                        title: s.t('analytics_backup_title'),
                        s: s,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // Tab 1: SKU Margin & Payment Channels
              ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Text(
                    s.t('sku_profitability_title'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  if (skuRows.isEmpty)
                    _CardBox(child: Text(s.t('no_orders_yet')))
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columnSpacing: 18,
                          columns: [
                            const DataColumn(label: Text('SKU')),
                            DataColumn(label: Text(s.t('units_sold')), numeric: true),
                            DataColumn(label: Text(s.t('gross_sales')), numeric: true),
                            DataColumn(label: Text(s.t('cogs_label')), numeric: true),
                            DataColumn(label: Text(s.t('gross_profit')), numeric: true),
                            DataColumn(label: Text(s.t('margin_pct')), numeric: true),
                          ],
                          rows: skuRows.map((r) {
                            return DataRow(cells: [
                              DataCell(Text('${r.productName} (${r.packLabel})',
                                  style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Text('${r.unitsSold}')),
                              DataCell(Text(TemplateEngine.formatMoney(r.grossSales))),
                              DataCell(Text(TemplateEngine.formatMoney(r.totalCogs))),
                              DataCell(Text(
                                TemplateEngine.formatMoney(r.grossProfit),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: r.grossProfit >= 0
                                      ? Colors.green.shade800
                                      : Colors.red.shade700,
                                ),
                              )),
                              DataCell(Text('${r.marginPercent.toStringAsFixed(1)}%')),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  Text(
                    s.t('payment_channel_split'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  if (channelSplit.isEmpty)
                    _CardBox(child: Text(s.t('no_orders_yet')))
                  else
                    ...channelSplit.map((c) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            dense: true,
                            leading: Icon(Icons.payments_outlined, color: primary),
                            title: Text(c.mode,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${c.orderCount} order(s)'),
                            trailing: Text(
                              TemplateEngine.formatMoney(c.collectedAmount),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: primary,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        )),
                ],
              ),

              // Tab 2: Batch Expiry (FEFO) & Raw Material Reorder
              StreamBuilder<List<ProductionBatchModel>>(
                stream: widget.service.watchProductionBatches(),
                builder: (context, batchSnap) {
                  final batches = batchSnap.data ?? [];
                  return StreamBuilder<List<RawMaterialModel>>(
                    stream: widget.service.watchRawMaterials(),
                    builder: (context, matSnap) {
                      final mats = matSnap.data ?? [];
                      return StreamBuilder<List<StockMovementModel>>(
                        stream: widget.service.watchStockMovements(),
                        builder: (context, mvSnap) {
                          final mvs = mvSnap.data ?? [];
                          final alerts = AccountingService.buildExpiryAndReorderAlerts(
                            batches: batches,
                            rawMaterials: mats,
                            stockMovements: mvs,
                          );

                          return ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              Text(
                                s.t('expiring_batches_title'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                              const SizedBox(height: 8),
                              if (alerts.expiryAlerts.isEmpty)
                                _CardBox(
                                  child: const Text('All production batches are fresh.'),
                                )
                              else
                                ...alerts.expiryAlerts.map((a) => Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        dense: true,
                                        leading: Icon(
                                          Icons.warning_amber_rounded,
                                          color: a.isExpired
                                              ? Colors.red
                                              : Colors.orange.shade800,
                                        ),
                                        title: Text(
                                          '${a.batch.batchNumber} · ${a.batch.productName} (${a.batch.packLabel})',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        subtitle: Text(
                                          'Expiry: ${a.batch.expiryDate != null ? df.format(a.batch.expiryDate!) : "-"}',
                                        ),
                                        trailing: Text(
                                          a.isExpired
                                              ? 'EXPIRED (${a.daysRemaining}d)'
                                              : '${a.daysRemaining}d left',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: a.isExpired
                                                ? Colors.red
                                                : Colors.orange.shade800,
                                          ),
                                        ),
                                      ),
                                    )),
                              const SizedBox(height: 16),
                              Text(
                                s.t('reorder_alerts_title'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                              const SizedBox(height: 8),
                              if (alerts.reorderSuggestions.isEmpty)
                                _CardBox(
                                  child: const Text('All raw material stocks are healthy.'),
                                )
                              else
                                ...alerts.reorderSuggestions.map((r) => Card(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      child: ListTile(
                                        dense: true,
                                        leading: Icon(Icons.shopping_cart_outlined,
                                            color: Colors.deepOrange.shade700),
                                        title: Text(
                                          '${r.material.name} (${r.material.currentStock.toStringAsFixed(1)} ${r.material.unit})',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        subtitle: Text(
                                          '${s.t('avg_daily_use')}: ${r.avgDailyUsage} ${r.material.unit} · ${s.t('days_left')}: ${r.daysOfCoverLeft >= 999 ? "∞" : r.daysOfCoverLeft.toStringAsFixed(1)}',
                                        ),
                                        trailing: Text(
                                          '${s.t('suggested_buy')}: ${r.suggestedReorderQty.toStringAsFixed(1)} ${r.material.unit}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: primary,
                                          ),
                                        ),
                                      ),
                                    )),
                            ],
                          );
                        },
                      );
                    },
                  );
                },
              ),

              // Tab 3: E-Way Bill JSON, GSTIN Validator, Year-End Closing & Full Backup
              StreamBuilder<List<CashAccount>>(
                stream: widget.service.watchCashAccounts(),
                builder: (context, accSnap) {
                  final accounts = accSnap.data ?? [];
                  return StreamBuilder<List<LedgerEntry>>(
                    stream: widget.service.watchLedgerEntries(),
                    builder: (context, ledSnap) {
                      final entries = ledSnap.data ?? [];
                      return StreamBuilder<List<SupplierModel>>(
                        stream: widget.service.watchSuppliers(),
                        builder: (context, supSnap) {
                          final suppliers = supSnap.data ?? [];
                          return StreamBuilder<List<PurchaseModel>>(
                            stream: widget.service.watchPurchases(),
                            builder: (context, purSnap) {
                              final purchases = purSnap.data ?? [];
                              return StreamBuilder<List<RawMaterialModel>>(
                                stream: widget.service.watchRawMaterials(),
                                builder: (context, matSnap) {
                                  final mats = matSnap.data ?? [];
                                  return StreamBuilder<List<CreditDebitNoteModel>>(
                                    stream: widget.service.watchCreditDebitNotes(),
                                    builder: (context, noteSnap) {
                                      final notes = noteSnap.data ?? [];
                                      return StreamBuilder<List<PayrollRunModel>>(
                                        stream: widget.service.watchPayrollRuns(),
                                        builder: (context, paySnap) {
                                          final runs = paySnap.data ?? [];

                                          final pnl = AccountingService.buildPnlSummary(
                                            orders: widget.orders,
                                            entries: entries,
                                            purchases: purchases,
                                            products: widget.products,
                                            rawMaterials: mats,
                                            payrollRuns: runs,
                                            creditDebitNotes: notes,
                                          );
                                          final gstr1 = AccountingService.buildGstr1Summary(
                                            orders: widget.orders,
                                            products: widget.products,
                                            profile: widget.profile,
                                            creditDebitNotes: notes,
                                          );
                                          final gstr3b = AccountingService.buildGstr3bSummary(
                                            gstr1: gstr1,
                                            pnl: pnl,
                                            itc: AccountingService.buildPurchaseItcSummary(
                                                purchases: purchases),
                                            creditDebitNotes: notes,
                                            includePurchaseItc: widget.profile
                                                .autoIncludePurchaseItcInGstr3b,
                                            isRegularGst:
                                                widget.profile.gstRegime != 'composition',
                                          );
                                          final bs = AccountingService.buildBalanceSheetSummary(
                                            accounts: accounts,
                                            orders: widget.orders,
                                            entries: entries,
                                            suppliers: suppliers,
                                            purchases: purchases,
                                            products: widget.products,
                                            rawMaterials: mats,
                                            stockMovements: const [],
                                            staff: const [],
                                            staffAdvances: const [],
                                            payrollRuns: runs,
                                            profile: widget.profile,
                                            creditDebitNotes: notes,
                                            gstr3b: gstr3b,
                                          );
                                          final closing =
                                              AccountingService.buildYearEndClosingSummary(
                                            pnl: pnl,
                                            balanceSheet: bs,
                                            gstr3b: gstr3b,
                                          );

                                          final gstCheckClean = _gstinCheckCtrl.text.trim();
                                          final gstValid = gstCheckClean.isNotEmpty &&
                                              AccountingService.isValidGstin(gstCheckClean);

                                          return ListView(
                                            padding: const EdgeInsets.all(14),
                                            children: [
                                              // E-Way Bill JSON Generator
                                              _CardBox(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(s.t('eway_bill_title'),
                                                        style: const TextStyle(
                                                            fontWeight: FontWeight.w800,
                                                            fontSize: 14)),
                                                    const SizedBox(height: 10),
                                                    DropdownButtonFormField<String>(
                                                      initialValue: _selectedOrder?.id,
                                                      isDense: true,
                                                      decoration: InputDecoration(
                                                        labelText: s.t('tile_orders'),
                                                        border: OutlineInputBorder(
                                                            borderRadius:
                                                                BorderRadius.circular(10)),
                                                      ),
                                                      items: widget.orders
                                                          .where((o) => !o.isDeleted && !o.isRto)
                                                          .take(40)
                                                          .map((o) => DropdownMenuItem(
                                                                value: o.id,
                                                                child: Text(
                                                                  '${o.displayInvoiceNumber} · ${o.customerName} (${TemplateEngine.formatMoney(o.totalAmount)})',
                                                                  overflow:
                                                                      TextOverflow.ellipsis,
                                                                ),
                                                              ))
                                                          .toList(),
                                                      onChanged: (oid) {
                                                        setState(() {
                                                          _selectedOrder = widget.orders
                                                              .where((o) => o.id == oid)
                                                              .firstOrNull;
                                                        });
                                                      },
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: TextField(
                                                            controller: _vehicleCtrl,
                                                            textCapitalization:
                                                                TextCapitalization.characters,
                                                            decoration: InputDecoration(
                                                              labelText: s.t('vehicle_no'),
                                                              isDense: true,
                                                              border: OutlineInputBorder(
                                                                  borderRadius:
                                                                      BorderRadius.circular(10)),
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 8),
                                                        Expanded(
                                                          child: TextField(
                                                            controller: _distanceCtrl,
                                                            keyboardType: TextInputType.number,
                                                            decoration: InputDecoration(
                                                              labelText: s.t('distance_km'),
                                                              isDense: true,
                                                              border: OutlineInputBorder(
                                                                  borderRadius:
                                                                      BorderRadius.circular(10)),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 8),
                                                    TextField(
                                                      controller: _transporterCtrl,
                                                      decoration: InputDecoration(
                                                        labelText: s.t('transporter_name'),
                                                        isDense: true,
                                                        border: OutlineInputBorder(
                                                            borderRadius:
                                                                BorderRadius.circular(10)),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    FilledButton.icon(
                                                      onPressed: _selectedOrder == null
                                                          ? null
                                                          : () async {
                                                              final jsonStr = AccountingService
                                                                  .buildEwayBillJson(
                                                                order: _selectedOrder!,
                                                                profile: widget.profile,
                                                                products: widget.products,
                                                                vehicleNo: _vehicleCtrl.text,
                                                                transporterName:
                                                                    _transporterCtrl.text,
                                                                approxDistanceKm:
                                                                    double.tryParse(
                                                                          _distanceCtrl.text
                                                                              .trim(),
                                                                        ) ??
                                                                        50,
                                                              );
                                                              setState(() =>
                                                                  _generatedEwayJson = jsonStr);
                                                              if (!context.mounted) return;
                                                              await FileExportBridge.saveOrShareTextFile(
                                                                context,
                                                                content: jsonStr,
                                                                filename:
                                                                    'eway_${_selectedOrder!.displayInvoiceNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.json',
                                                                mimeType: FileExportBridge.jsonMime,
                                                                title: s.t('eway_bill_title'),
                                                                s: s,
                                                              );
                                                            },
                                                      icon: const Icon(
                                                          Icons.local_shipping_outlined,
                                                          size: 18),
                                                      label: Text(s.t('generate_eway_json')),
                                                    ),
                                                    if (_generatedEwayJson != null) ...[
                                                      const SizedBox(height: 8),
                                                      Container(
                                                        width: double.infinity,
                                                        padding: const EdgeInsets.all(8),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFF8FAFC),
                                                          borderRadius:
                                                              BorderRadius.circular(8),
                                                          border:
                                                              Border.all(color: Colors.black12),
                                                        ),
                                                        child: SelectableText(
                                                          _generatedEwayJson!,
                                                          style: const TextStyle(
                                                              fontFamily: 'monospace',
                                                              fontSize: 11),
                                                          maxLines: 8,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 12),

                                              // GSTIN Validator
                                              _CardBox(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(s.t('gstin_validator_title'),
                                                        style: const TextStyle(
                                                            fontWeight: FontWeight.w800,
                                                            fontSize: 14)),
                                                    const SizedBox(height: 8),
                                                    TextField(
                                                      controller: _gstinCheckCtrl,
                                                      onChanged: (_) => setState(() {}),
                                                      textCapitalization:
                                                          TextCapitalization.characters,
                                                      decoration: InputDecoration(
                                                        hintText: '32AABCU9603R1ZM',
                                                        isDense: true,
                                                        border: OutlineInputBorder(
                                                            borderRadius:
                                                                BorderRadius.circular(10)),
                                                        suffixIcon: gstCheckClean.isEmpty
                                                            ? null
                                                            : Icon(
                                                                gstValid
                                                                    ? Icons.check_circle
                                                                    : Icons.error_outline,
                                                                color: gstValid
                                                                    ? Colors.green
                                                                    : Colors.red,
                                                              ),
                                                      ),
                                                    ),
                                                    if (gstCheckClean.isNotEmpty) ...[
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        gstValid
                                                            ? s.t('gstin_valid')
                                                            : s.t('gstin_invalid'),
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontWeight: FontWeight.w700,
                                                          color: gstValid
                                                              ? Colors.green.shade800
                                                              : Colors.red.shade700,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 12),

                                              // Year-End Closing Snapshot
                                              _CardBox(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${s.t('year_end_closing_title')} (${closing.fiscalLabel})',
                                                      style: const TextStyle(
                                                          fontWeight: FontWeight.w800,
                                                          fontSize: 14),
                                                    ),
                                                    const SizedBox(height: 8),
                                                    _KvRow('Closing Cash & Bank',
                                                        TemplateEngine.formatMoney(closing.closingCashAndBank)),
                                                    _KvRow('Closing Inventory',
                                                        TemplateEngine.formatMoney(closing.closingInventoryValue)),
                                                    _KvRow('Receivables Due',
                                                        TemplateEngine.formatMoney(closing.closingReceivables)),
                                                    _KvRow('Payables Due',
                                                        TemplateEngine.formatMoney(closing.closingPayables)),
                                                    _KvRow('Net Operating Revenue',
                                                        TemplateEngine.formatMoney(closing.netRevenue)),
                                                    _KvRow('Estimated Net Profit',
                                                        TemplateEngine.formatMoney(closing.netProfit)),
                                                    _KvRow('Net GST Position',
                                                        TemplateEngine.formatMoney(closing.gstNetPosition)),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 12),

                                              // Full Cloud Database Backup Export
                                              _CardBox(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(s.t('full_backup_title'),
                                                        style: const TextStyle(
                                                            fontWeight: FontWeight.w800,
                                                            fontSize: 14)),
                                                    const SizedBox(height: 4),
                                                    Text(s.t('full_backup_sub'),
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            color: Colors.grey.shade700)),
                                                    const SizedBox(height: 10),
                                                    Wrap(
                                                      spacing: 8,
                                                      runSpacing: 8,
                                                      children: [
                                                        FilledButton.icon(
                                                          onPressed: _exportingBackup
                                                              ? null
                                                              : () async {
                                                                  setState(() => _exportingBackup = true);
                                                                  try {
                                                                    final jsonStr = await widget.service
                                                                        .exportFullBackupJson();
                                                                    if (!context.mounted) return;
                                                                    final stamp = DateFormat('yyyyMMdd_HHmm')
                                                                        .format(DateTime.now());
                                                                    await FileExportBridge.saveOrShareTextFile(
                                                                      context,
                                                                      content: jsonStr,
                                                                      filename: 'orderdesk_backup_$stamp.json',
                                                                      mimeType: FileExportBridge.jsonMime,
                                                                      title: s.t('full_backup_title'),
                                                                      s: s,
                                                                    );
                                                                  } finally {
                                                                    if (mounted) {
                                                                      setState(
                                                                          () => _exportingBackup = false);
                                                                    }
                                                                  }
                                                                },
                                                          icon: const Icon(Icons.backup_outlined,
                                                              size: 18),
                                                          label: Text(_exportingBackup
                                                              ? '...'
                                                              : s.t('export_full_backup')),
                                                        ),
                                                        OutlinedButton.icon(
                                                          onPressed: _restoreBackupFromFile,
                                                          icon: const Icon(
                                                              Icons.restore_page_outlined,
                                                              size: 18),
                                                          label: Text(s.t('restore_backup_json')),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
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
              ),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('analytics_backup_title'))),
      body: body,
    );
  }
}

class _CardBox extends StatelessWidget {
  final Widget child;
  const _CardBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: child,
    );
  }
}

class _KvRow extends StatelessWidget {
  final String label;
  final String value;
  const _KvRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5)),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
