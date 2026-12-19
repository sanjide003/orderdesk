import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/manufacturing_models.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/excel_import_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/inventory_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class RawMaterialsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const RawMaterialsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<RawMaterialsScreen> createState() => _RawMaterialsScreenState();
}

class _RawMaterialsScreenState extends State<RawMaterialsScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  bool _lowStockOnly = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _fmtQty(double q) =>
      q.toStringAsFixed(q == q.roundToDouble() ? 0 : 2);

  Future<void> _exportRawMaterials(
    String choice,
    List<RawMaterialModel> materials,
  ) async {
    final s = widget.s;
    final boms = await widget.service.watchProductBoms().first;
    final batches = await widget.service.watchProductionBatches().first;
    if (!mounted) return;
    if (choice == 'xlsx') {
      final bytes = ExcelExportService.buildRawMaterialsAndProductionXlsx(
        rawMaterials: materials,
        boms: boms,
        batches: batches,
      );
      await FileExportBridge.saveOrShareExport(
        context,
        bytes: bytes,
        filename:
            'raw_materials_stock_${DateTime.now().millisecondsSinceEpoch}.xlsx',
        mimeType: FileExportBridge.xlsxMime,
        title: '${s.t("raw_materials_title")} · ${s.t("export_excel")}',
        s: s,
      );
    } else if (choice == 'pdf') {
      final bytes = await PdfDocumentService.buildRawMaterialsAndBomPdf(
        rawMaterials: materials,
        boms: boms,
        batches: batches,
        profile: widget.profile,
      );
      if (!mounted) return;
      await FileExportBridge.presentPdfActions(
        context,
        bytes: bytes,
        filename:
            'raw_materials_report_${DateTime.now().millisecondsSinceEpoch}.pdf',
        title: '${s.t("raw_materials_title")} · ${s.t("export_pdf")}',
        s: s,
      );
    }
  }

  Future<void> _openRawExcelImportDialog(
    List<RawMaterialModel> existingMaterials,
  ) async {
    final s = widget.s;
    RawMaterialExcelImportResult? parsed;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
            s.t('import_raw_excel'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final bytes = ExcelImportService
                                  .generateRawMaterialTemplateBytes();
                              await FileExportBridge.saveOrShareExport(
                                ctx,
                                bytes: bytes,
                                filename:
                                    'orderdesk_raw_materials_template.xlsx',
                                mimeType: FileExportBridge.xlsxMime,
                                title: s.t('download_sample_excel'),
                                s: s,
                              );
                            },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: Text(s.t('download_sample_excel')),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: busy
                          ? null
                          : () async {
                              final res = await ExcelImportService
                                  .pickAndParseRawMaterialFile();
                              if (res != null && ctx.mounted) {
                                setD(() => parsed = res);
                              }
                            },
                      icon: const Icon(Icons.upload_file_rounded, size: 17),
                      label: Text(s.t('upload_excel')),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (parsed == null)
                  Text(
                    'Columns: Material Name, SKU, Unit, Current Stock, Min Stock Alert, Weighted Avg Cost, HSN, GST%',
                    style:
                        TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                  )
                else if (parsed!.rows.isEmpty)
                  Text(
                    s.t('excel_no_rows'),
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  )
                else ...[
                  Text(
                    '${parsed!.fileName} · ${parsed!.rows.length} ${s.t("rows_detected")}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Colors.teal.shade800,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount:
                          parsed!.rows.length > 8 ? 8 : parsed!.rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 6),
                      itemBuilder: (_, i) {
                        final r = parsed!.rows[i];
                        return Text(
                          '${r.name} · ${_fmtQty(r.currentStock)} ${r.unit} · ₹${r.weightedAvgCost.toStringAsFixed(0)}/${r.unit}',
                          style: const TextStyle(fontSize: 11.5),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: Text(s.t('cancel')),
            ),
            FilledButton.icon(
              onPressed: busy || parsed == null || parsed!.rows.isEmpty
                  ? null
                  : () async {
                      if (busy) return;
                      setD(() => busy = true);
                      try {
                        final count =
                            await widget.service.importRawMaterialExcelRows(
                          parsed!.rows,
                          existingMaterials: existingMaterials,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          UiHelpers.showFeedback(
                            context,
                            '${s.t("import_success")} ($count)',
                          );
                        }
                      } catch (_) {
                        if (ctx.mounted) setD(() => busy = false);
                        if (mounted) {
                          UiHelpers.showFeedback(
                              context, s.t('action_failed'),
                              isError: true);
                        }
                      }
                    },
              icon: busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check, size: 17),
              label: Text(s.t('import_now')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMaterialSheet({RawMaterialModel? existing}) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final stockCtrl = TextEditingController(
        text: existing != null ? _fmtQty(existing.currentStock) : '0');
    final minCtrl = TextEditingController(
        text: existing != null ? _fmtQty(existing.minStockAlert) : '0');
    final costCtrl = TextEditingController(
        text: existing != null && existing.weightedAvgCost > 0
            ? existing.weightedAvgCost.toStringAsFixed(2)
            : '0');
    final hsnCtrl = TextEditingController(text: existing?.hsnCode ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String unit = RawMaterialModel.commonUnits.contains(existing?.unit)
        ? existing!.unit
        : 'kg';
    double gstPct = existing?.gstPercent ?? 5;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null
                      ? s.t('add_raw_material')
                      : s.t('edit_raw_material'),
                  style: const TextStyle(
                      fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('material_name'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: skuCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('sku_code'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: unit,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('unit_label'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: RawMaterialModel.commonUnits
                            .map((u) =>
                                DropdownMenuItem(value: u, child: Text(u)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => unit = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: InputDecoration(
                          labelText: existing == null
                              ? s.t('opening_stock')
                              : s.t('current_stock'),
                          suffixText: unit,
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('min_stock_alert'),
                          suffixText: unit,
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: '${s.t('weighted_avg_cost')} (/$unit)',
                          prefixText: '₹',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: hsnCtrl,
                        decoration: InputDecoration(
                          labelText: 'HSN',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<double>(
                  initialValue: [0.0, 5.0, 12.0, 18.0, 28.0].contains(gstPct)
                      ? gstPct
                      : 5.0,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('gst_percent'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: const [0.0, 5.0, 12.0, 18.0, 28.0]
                      .map((r) => DropdownMenuItem(
                          value: r, child: Text('${r.toStringAsFixed(0)}%')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => gstPct = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('notes'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: saving ? null : () => Navigator.pop(ctx),
                        child: Text(s.t('cancel')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: primary),
                        onPressed: saving
                            ? null
                            : () async {
                                if (saving) return;
                                final name = nameCtrl.text.trim();
                                if (name.isEmpty) {
                                  UiHelpers.showFeedback(
                                      ctx, s.t('material_name'),
                                      isError: true);
                                  return;
                                }
                                if (existing != null) {
                                  final ok = await UiHelpers.confirmDialog(
                                    ctx,
                                    title: s.t('confirm_save'),
                                    message: s.t('save_changes_q'),
                                    confirmLabel: s.t('save'),
                                    cancelLabel: s.t('cancel'),
                                  );
                                  if (!ok || saving) return;
                                }
                                setModal(() => saving = true);
                                try {
                                  final now = DateTime.now();
                                  final mat = RawMaterialModel(
                                    id: existing?.id ?? '',
                                    name: name,
                                    sku: skuCtrl.text.trim(),
                                    unit: unit,
                                    currentStock:
                                        double.tryParse(stockCtrl.text.trim()) ??
                                            0,
                                    minStockAlert:
                                        double.tryParse(minCtrl.text.trim()) ??
                                            0,
                                    weightedAvgCost:
                                        double.tryParse(costCtrl.text.trim()) ??
                                            0,
                                    hsnCode: hsnCtrl.text.trim(),
                                    gstPercent: gstPct,
                                    notes: notesCtrl.text.trim(),
                                    createdAt: existing?.createdAt ?? now,
                                    updatedAt: now,
                                  );
                                  await widget.service.saveRawMaterial(mat);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('material_saved'));
                                  }
                                } catch (_) {
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('action_failed'),
                                        isError: true);
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModal(() => saving = false);
                                  }
                                }
                              },
                        child: UiHelpers.savingButtonChild(
                          saving,
                          s.t('save'),
                          spinnerColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAdjustDialog(RawMaterialModel mat) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    String mode = 'add'; // 'add' | 'reduce'
    final qtyCtrl = TextEditingController();
    final costCtrl = TextEditingController(
        text: mat.weightedAvgCost > 0
            ? mat.weightedAvgCost.toStringAsFixed(2)
            : '');
    final reasonCtrl = TextEditingController();
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${s.t('adjust_stock')} · ${mat.name}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${s.t('current_stock')}: ${_fmtQty(mat.currentStock)} ${mat.unit}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                      value: 'add', label: Text(s.t('add_stock_in'))),
                  ButtonSegment(
                      value: 'reduce', label: Text(s.t('reduce_wastage_out'))),
                ],
                selected: {mode},
                onSelectionChanged: (set) =>
                    setModal(() => mode = set.first),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: InputDecoration(
                        labelText: '${s.t('qty_label')} (${mat.unit})',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  if (mode == 'add') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: '${s.t('rate_label')} (/${mat.unit})',
                          prefixText: '₹',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: s.t('stock_adjustment_reason'),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: saving ? null : () => Navigator.pop(ctx),
                      child: Text(s.t('cancel')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: primary),
                      onPressed: saving
                          ? null
                          : () async {
                              if (saving) return;
                              final qty =
                                  double.tryParse(qtyCtrl.text.trim()) ?? 0;
                              if (qty <= 0) return;
                              final delta = mode == 'add' ? qty : -qty;
                              final cost =
                                  double.tryParse(costCtrl.text.trim());
                              setModal(() => saving = true);
                              try {
                                await widget.service.adjustRawMaterialStock(
                                  material: mat,
                                  deltaQty: delta,
                                  unitCostOverride: cost,
                                  reason: reasonCtrl.text.trim().isEmpty
                                      ? (mode == 'add'
                                          ? 'Manual Stock In'
                                          : 'Wastage / Reduction')
                                      : reasonCtrl.text.trim(),
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('stock_adjusted'));
                                }
                              } catch (_) {
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('action_failed'),
                                      isError: true);
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setModal(() => saving = false);
                                }
                              }
                            },
                      child: UiHelpers.savingButtonChild(
                        saving,
                        s.t('save'),
                        spinnerColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);

    return StreamBuilder<List<RawMaterialModel>>(
      stream: widget.service.watchRawMaterials(),
      builder: (context, snap) {
        final all = snap.data ?? [];
        final summary = InventoryService.buildInventorySummary(
          rawMaterials: all,
          products: const [],
        );
        final q = _search.trim().toLowerCase();
        final filtered = all.where((m) {
          if (_lowStockOnly && !m.isLowStock) return false;
          if (q.isEmpty) return true;
          return m.name.toLowerCase().contains(q) ||
              m.sku.toLowerCase().contains(q) ||
              m.hsnCode.toLowerCase().contains(q);
        }).toList();

        final content = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                  child: Row(
                    children: [
                      _kpiCard(
                        label: s.t('raw_materials_title'),
                        value: '${summary.rawMaterialCount}',
                        color: primary,
                      ),
                      const SizedBox(width: 8),
                      _kpiCard(
                        label: s.t('low_stock_badge'),
                        value: '${summary.lowStockRawCount}',
                        color: summary.lowStockRawCount > 0
                            ? Colors.red.shade700
                            : Colors.green.shade700,
                      ),
                      const SizedBox(width: 8),
                      _kpiCard(
                        label: s.t('raw_stock_value'),
                        value: TemplateEngine.formatMoney(
                            summary.rawStockValue),
                        color: Colors.brown.shade700,
                      ),
                    ],
                  ),
                ),
                CompactHeaderBar(
                  line1Left: Text(
                    '${filtered.length} ${s.t("raw_materials_title")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  line1Trailing: [
                    CompactExportMenu<String>(
                      primaryColor: primary,
                      label: s.t('export_menu'),
                      tooltip: s.t('export_menu'),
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
                        CompactExportEntry(
                          value: 'import',
                          icon: Icons.upload_file_rounded,
                          label: s.t('import_raw_excel'),
                        ),
                      ],
                      onSelected: (choice) {
                        if (choice == 'import') {
                          _openRawExcelImportDialog(all);
                        } else {
                          _exportRawMaterials(choice, all);
                        }
                      },
                    ),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: () => _openMaterialSheet(),
                      icon: const Icon(Icons.add, size: 15),
                      label: CompactButtonStyles.singleLineLabel(
                        s.t('add_raw_material'),
                      ),
                    ),
                  ],
                  searchField: CompactSearchField(
                    controller: _searchCtrl,
                    hintText: s.t('search'),
                    hasText: _search.isNotEmpty,
                    onChanged: (v) => setState(() => _search = v),
                    onClear: () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    },
                  ),
                  line2Trailing: CompactFilterChipButton(
                    label:
                        '${s.t("low_stock_badge")} (${summary.lowStockRawCount})',
                    selected: _lowStockOnly,
                    color: Colors.red.shade700,
                    onTap: () =>
                        setState(() => _lowStockOnly = !_lowStockOnly),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            s.t('no_raw_materials_yet'),
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (ctx, i) {
                            final m = filtered[i];
                            final isNeg = m.currentStock < 0;
                            final statusColor = isNeg || m.isLowStock
                                ? Colors.red.shade700
                                : Colors.green.shade700;
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: m.isLowStock || isNeg
                                      ? Colors.red.shade200
                                      : Colors.black12,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.grain_rounded,
                                        color: statusColor, size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                m.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (m.isLowStock || isNeg) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.red.shade50,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                      color:
                                                          Colors.red.shade200),
                                                ),
                                                child: Text(
                                                  s.t('low_stock_badge'),
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.red.shade800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${s.t('weighted_avg_cost')}: ${TemplateEngine.formatMoney(m.weightedAvgCost)}/${m.unit}  ·  Min: ${_fmtQty(m.minStockAlert)} ${m.unit}${m.sku.isNotEmpty ? "  ·  ${m.sku}" : ""}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${_fmtQty(m.currentStock)} ${m.unit}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                          color: statusColor,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                      Text(
                                        TemplateEngine.formatMoney(
                                            m.stockValue),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),
                                  PopupMenuButton<String>(
                                    onSelected: (act) async {
                                      if (act == 'adjust') {
                                        await _openAdjustDialog(m);
                                      } else if (act == 'edit') {
                                        await _openMaterialSheet(existing: m);
                                      } else if (act == 'delete') {
                                        final ok =
                                            await UiHelpers.confirmDialog(
                                          context,
                                          title: s.t('delete'),
                                          message:
                                              '${s.t('delete')} "${m.name}"?',
                                          confirmLabel: s.t('delete'),
                                          cancelLabel: s.t('cancel'),
                                          isDestructive: true,
                                        );
                                        if (ok) {
                                          await widget.service
                                              .softDeleteRawMaterial(m.id);
                                          if (context.mounted) {
                                            UiHelpers.showFeedback(context,
                                                s.t('material_deleted'));
                                          }
                                        }
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      PopupMenuItem(
                                          value: 'adjust',
                                          child: Text(s.t('adjust_stock'))),
                                      PopupMenuItem(
                                          value: 'edit',
                                          child: Text(s.t('edit'))),
                                      PopupMenuItem(
                                          value: 'delete',
                                          child: Text(s.t('delete'),
                                              style: const TextStyle(
                                                  color: Colors.red))),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );

        if (widget.embedded) return content;
        return Scaffold(
          backgroundColor: const Color(0xFFF4F7F6),
          appBar: AppBar(
            title: Text(s.t('raw_materials_title')),
            backgroundColor: primary,
            foregroundColor: Colors.white,
          ),
          body: content,
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
