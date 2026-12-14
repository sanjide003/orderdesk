import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/manufacturing_models.dart';
import '../models/product_model.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/inventory_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class _DraftBomRow {
  String rawMaterialId;
  final TextEditingController qtyCtrl;
  String unit;

  _DraftBomRow({
    required this.rawMaterialId,
    double qty = 0,
    this.unit = 'g',
  }) : qtyCtrl = TextEditingController(
            text: qty > 0
                ? qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2)
                : '');

  void dispose() => qtyCtrl.dispose();
}

class ProductionScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final AppStrings s;
  final bool embedded;

  const ProductionScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.s,
    this.embedded = false,
  });

  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  String _fmtQty(double q) =>
      q.toStringAsFixed(q == q.roundToDouble() ? 0 : 2);

  Future<void> _openBomSheet({
    ProductBomModel? existing,
    required List<RawMaterialModel> rawMaterials,
  }) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final activeProds = widget.products.where((p) => !p.isDeleted).toList();
    if (activeProds.isEmpty || rawMaterials.isEmpty) {
      UiHelpers.showFeedback(
        context,
        rawMaterials.isEmpty
            ? s.t('no_raw_materials_yet')
            : s.t('no_products'),
        isError: true,
      );
      return;
    }

    String selectedProdId = existing?.productId ?? activeProds.first.id;
    ProductModel currentProd = activeProds.firstWhere(
      (p) => p.id == selectedProdId,
      orElse: () => activeProds.first,
    );
    selectedProdId = currentProd.id;
    String selectedPack = existing != null &&
            currentProd.packs.any((pk) => pk.label == existing.packLabel)
        ? existing.packLabel
        : (currentProd.packs.isNotEmpty ? currentProd.packs.first.label : '');

    final yieldCtrl = TextEditingController(
        text: existing != null ? _fmtQty(existing.yieldQty) : '1');
    final overheadCtrl = TextEditingController(
        text: existing != null
            ? existing.overheadCostPerPack.toStringAsFixed(2)
            : '0');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    final draftRows = <_DraftBomRow>[
      if (existing != null && existing.ingredients.isNotEmpty)
        for (final ing in existing.ingredients)
          _DraftBomRow(
            rawMaterialId: rawMaterials.any((r) => r.id == ing.rawMaterialId)
                ? ing.rawMaterialId
                : rawMaterials.first.id,
            qty: ing.qtyRequired,
            unit: ing.unit,
          )
      else
        _DraftBomRow(
          rawMaterialId: rawMaterials.first.id,
          qty: 0,
          unit: rawMaterials.first.unit == 'kg'
              ? 'g'
              : (rawMaterials.first.unit == 'litre'
                  ? 'ml'
                  : rawMaterials.first.unit),
        ),
    ];

    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final prod = activeProds.firstWhere(
            (p) => p.id == selectedProdId,
            orElse: () => activeProds.first,
          );
          final packs = prod.packs;
          if (packs.isNotEmpty && !packs.any((pk) => pk.label == selectedPack)) {
            selectedPack = packs.first.label;
          }

          return Padding(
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
                    s.t('add_bom_recipe'),
                    style: const TextStyle(
                        fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedProdId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('tile_products'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: activeProds
                              .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(p.name,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: existing != null
                              ? null
                              : (v) {
                                  if (v == null) return;
                                  setModal(() {
                                    selectedProdId = v;
                                    final nextP = activeProds
                                        .firstWhere((p) => p.id == v);
                                    selectedPack = nextP.packs.isNotEmpty
                                        ? nextP.packs.first.label
                                        : '';
                                  });
                                },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedPack.isNotEmpty
                              ? selectedPack
                              : null,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('pack'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: packs
                              .map((pk) => DropdownMenuItem(
                                  value: pk.label, child: Text(pk.label)))
                              .toList(),
                          onChanged: existing != null
                              ? null
                              : (v) {
                                  if (v != null) {
                                    setModal(() => selectedPack = v);
                                  }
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
                          controller: yieldCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('yield_qty'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: overheadCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('overhead_per_pack'),
                            prefixText: '₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.t('ingredients_required'),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      TextButton.icon(
                        onPressed: () => setModal(() {
                          draftRows.add(_DraftBomRow(
                            rawMaterialId: rawMaterials.first.id,
                            unit: rawMaterials.first.unit == 'kg'
                                ? 'g'
                                : (rawMaterials.first.unit == 'litre'
                                    ? 'ml'
                                    : rawMaterials.first.unit),
                          ));
                        }),
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(s.t('add_ingredient'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  for (int i = 0; i < draftRows.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: DropdownButtonFormField<String>(
                              initialValue: draftRows[i].rawMaterialId,
                              isDense: true,
                              decoration: InputDecoration(
                                labelText: s.t('material_name'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              items: rawMaterials
                                  .map((m) => DropdownMenuItem(
                                      value: m.id,
                                      child: Text('${m.name} (${m.unit})',
                                          overflow: TextOverflow.ellipsis)))
                                  .toList(),
                              onChanged: (v) {
                                if (v == null) return;
                                final m = rawMaterials
                                    .firstWhere((x) => x.id == v);
                                setModal(() {
                                  draftRows[i].rawMaterialId = v;
                                  if (!InventoryService.areUnitsCompatible(
                                      draftRows[i].unit, m.unit)) {
                                    draftRows[i].unit = m.unit;
                                  }
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: draftRows[i].qtyCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: s.t('qty_label'),
                                isDense: true,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: RawMaterialModel.commonUnits
                                      .contains(draftRows[i].unit)
                                  ? draftRows[i].unit
                                  : 'g',
                              isDense: true,
                              decoration: InputDecoration(
                                labelText: s.t('unit_label'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              items: RawMaterialModel.commonUnits
                                  .map((u) => DropdownMenuItem(
                                      value: u, child: Text(u)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setModal(() => draftRows[i].unit = v);
                                }
                              },
                            ),
                          ),
                          if (draftRows.length > 1)
                            IconButton(
                              icon: const Icon(Icons.close,
                                  size: 16, color: Colors.red),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setModal(() {
                                draftRows[i].dispose();
                                draftRows.removeAt(i);
                              }),
                            ),
                        ],
                      ),
                    ),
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
                          style:
                              FilledButton.styleFrom(backgroundColor: primary),
                          onPressed: saving
                              ? null
                              : () async {
                                  final ings = <BomIngredient>[];
                                  for (final r in draftRows) {
                                    final qty =
                                        double.tryParse(r.qtyCtrl.text.trim()) ??
                                            0;
                                    if (qty <= 0) continue;
                                    final m = rawMaterials.firstWhere(
                                        (x) => x.id == r.rawMaterialId);
                                    ings.add(BomIngredient(
                                      rawMaterialId: m.id,
                                      rawMaterialName: m.name,
                                      qtyRequired: qty,
                                      unit: r.unit,
                                    ));
                                  }
                                  if (ings.isEmpty) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('ingredients_required'),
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
                                    if (!ok) return;
                                  }
                                  if (existing != null) {
                                    final ok = await UiHelpers.confirmDialog(
                                      ctx,
                                      title: s.t('confirm_save'),
                                      message: s.t('save_changes_q'),
                                      confirmLabel: s.t('save'),
                                      cancelLabel: s.t('cancel'),
                                    );
                                    if (!ok) return;
                                  }
                                  setModal(() => saving = true);
                                  try {
                                    final bom = ProductBomModel(
                                      id: existing?.id ??
                                          ProductBomModel.buildDocId(
                                              prod.id, selectedPack),
                                      productId: prod.id,
                                      productName: prod.name,
                                      packLabel: selectedPack,
                                      yieldQty: (double.tryParse(
                                                  yieldCtrl.text.trim()) ??
                                              1)
                                          .clamp(0.1, 100000),
                                      ingredients: ings,
                                      overheadCostPerPack: double.tryParse(
                                              overheadCtrl.text.trim()) ??
                                          0,
                                      notes: notesCtrl.text.trim(),
                                      updatedAt: DateTime.now(),
                                    );
                                    await widget.service.saveProductBom(bom);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('bom_saved'));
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
                          child: Text(s.t('save')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    for (final r in draftRows) {
      r.dispose();
    }
  }

  Future<void> _openBatchSheet({
    required List<ProductBomModel> boms,
    required List<RawMaterialModel> rawMaterials,
  }) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final activeProds = widget.products.where((p) => !p.isDeleted).toList();
    if (activeProds.isEmpty) return;

    String selectedProdId = activeProds.first.id;
    String selectedPack = activeProds.first.packs.isNotEmpty
        ? activeProds.first.packs.first.label
        : '';
    DateTime prodDate = DateTime.now();
    DateTime? expiryDate;

    final batchNoCtrl = TextEditingController(
      text: 'BATCH-${DateFormat('yyMMdd-HHmm').format(prodDate)}',
    );
    final plannedCtrl = TextEditingController(text: '20');
    final producedCtrl = TextEditingController(text: '20');
    final wastageCtrl = TextEditingController(text: '0');
    final overheadCtrl = TextEditingController(text: '');
    final notesCtrl = TextEditingController();
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final prod = activeProds.firstWhere(
            (p) => p.id == selectedProdId,
            orElse: () => activeProds.first,
          );
          final packs = prod.packs;
          if (packs.isNotEmpty && !packs.any((pk) => pk.label == selectedPack)) {
            selectedPack = packs.first.label;
          }

          final bomId = ProductBomModel.buildDocId(prod.id, selectedPack);
          final bomMatches = boms.where((b) =>
              b.id == bomId ||
              (b.productId == prod.id &&
                  b.packLabel.toLowerCase() == selectedPack.toLowerCase()));
          final bom = bomMatches.isNotEmpty ? bomMatches.first : null;

          final planned = double.tryParse(plannedCtrl.text.trim()) ?? 0;
          final produced = double.tryParse(producedCtrl.text.trim()) ?? 0;
          final wastage = double.tryParse(wastageCtrl.text.trim()) ?? 0;
          final overheadOverride = overheadCtrl.text.trim().isNotEmpty
              ? double.tryParse(overheadCtrl.text.trim())
              : null;

          final preview = InventoryService.previewBatchPlan(
            bom: bom,
            rawMaterials: rawMaterials,
            plannedQty: planned,
            producedQty: produced,
            overheadTotalOverride: overheadOverride,
          );

          return Padding(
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.t('add_batch'),
                        style: const TextStyle(
                            fontSize: 16.5, fontWeight: FontWeight.w800),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: prodDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setModal(() => prodDate = picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 14),
                        label: Text(DateFormat('dd MMM yyyy').format(prodDate)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedProdId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('tile_products'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: activeProds
                              .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(p.name,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setModal(() {
                              selectedProdId = v;
                              final np =
                                  activeProds.firstWhere((x) => x.id == v);
                              selectedPack = np.packs.isNotEmpty
                                  ? np.packs.first.label
                                  : '';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          initialValue:
                              selectedPack.isNotEmpty ? selectedPack : null,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('pack'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: packs
                              .map((pk) => DropdownMenuItem(
                                  value: pk.label, child: Text(pk.label)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModal(() => selectedPack = v);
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
                          controller: batchNoCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('batch_number'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: expiryDate ??
                                  prodDate.add(const Duration(days: 180)),
                              firstDate: prodDate,
                              lastDate: DateTime(2040),
                            );
                            if (picked != null) {
                              setModal(() => expiryDate = picked);
                            }
                          },
                          icon: const Icon(Icons.event_available, size: 15),
                          label: Text(
                            expiryDate == null
                                ? s.t('expiry_date')
                                : DateFormat('dd MMM yy').format(expiryDate!),
                            style: const TextStyle(fontSize: 11),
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
                          controller: plannedCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('planned_qty'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: producedCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('produced_qty'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: wastageCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('wastage_qty'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: overheadCtrl,
                    onChanged: (_) => setModal(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          '${s.t('overhead_cost')} (Default: ₹${((bom?.overheadCostPerPack ?? 0) * planned).toStringAsFixed(0)})',
                      prefixText: '₹',
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (bom == null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline,
                              color: Colors.amber.shade800, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.isMl
                                  ? 'ഈ പാക്കിന് BOM റെസിപ്പി സെറ്റ് ചെയ്തിട്ടില്ല. വേണമെങ്കിൽ നേരിട്ട് ബാച്ച് സേവ് ചെയ്യാം അല്ലെങ്കിൽ റെസിപ്പി ചേർക്കാം.'
                                  : 'No BOM recipe mapped for this pack yet. You can still log output or create a BOM recipe.',
                              style: TextStyle(
                                  fontSize: 11.5, color: Colors.amber.shade900),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openBomSheet(rawMaterials: rawMaterials);
                            },
                            child: Text(s.t('add_bom_recipe'),
                                style: const TextStyle(fontSize: 11)),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: preview.hasAnyShortage
                            ? Colors.orange.shade50
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: preview.hasAnyShortage
                              ? Colors.orange.shade300
                              : Colors.black12,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                s.t('ingredients_required'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 12),
                              ),
                              Text(
                                preview.hasAnyShortage
                                    ? (widget.profile.blockInsufficientStock
                                        ? s.t('shortage_blocked')
                                        : s.t('shortage_warning'))
                                    : s.t('sufficient_stock'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: preview.hasAnyShortage
                                      ? Colors.red.shade700
                                      : Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          for (final c in preview.checks)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    c.hasShortage
                                        ? Icons.warning_amber_rounded
                                        : Icons.check_circle_outline,
                                    size: 14,
                                    color: c.hasShortage
                                        ? Colors.red.shade700
                                        : Colors.green.shade700,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      c.rawMaterial?.name ??
                                          c.ingredient.rawMaterialName,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                  Text(
                                    'Need ${_fmtQty(c.requiredInRawUnit)} / Avail ${_fmtQty(c.availableInRawUnit)} ${c.rawMaterial?.unit ?? c.ingredient.unit}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: c.hasShortage
                                          ? Colors.red.shade700
                                          : Colors.grey.shade700,
                                      fontWeight: c.hasShortage
                                          ? FontWeight.w700
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s.t('raw_cost_total')}: ${TemplateEngine.formatMoney(preview.rawCostTotal)}',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.teal.shade900),
                            ),
                            Text(
                              '${s.t('overhead_cost')}: ${TemplateEngine.formatMoney(preview.overheadCostTotal)}',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.teal.shade900),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${s.t('unit_cogs')}: ${TemplateEngine.formatMoney(preview.unitCogs)}',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.teal.shade900,
                              ),
                            ),
                            Text(
                              'Total: ${TemplateEngine.formatMoney(preview.totalBatchCost)}',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.teal.shade800),
                            ),
                          ],
                        ),
                      ],
                    ),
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
                          style:
                              FilledButton.styleFrom(backgroundColor: primary),
                          onPressed: saving
                              ? null
                              : () async {
                                  if (produced <= 0) return;
                                  if (preview.hasAnyShortage &&
                                      widget.profile.blockInsufficientStock) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('shortage_blocked'),
                                        isError: true);
                                    return;
                                  }
                                  setModal(() => saving = true);
                                  try {
                                    final batchModel = ProductionBatchModel(
                                      id: '',
                                      batchNumber: batchNoCtrl.text.trim().isEmpty
                                          ? 'BATCH-${DateFormat('yyMMddHHmm').format(prodDate)}'
                                          : batchNoCtrl.text.trim(),
                                      productionDate: prodDate,
                                      expiryDate: expiryDate,
                                      productId: prod.id,
                                      productName: prod.name,
                                      packLabel: selectedPack,
                                      plannedQty: planned,
                                      producedQty: produced,
                                      wastageQty: wastage,
                                      consumedIngredients:
                                          preview.consumedSnapshots,
                                      rawCostTotal: preview.rawCostTotal,
                                      overheadCostTotal:
                                          preview.overheadCostTotal,
                                      unitCogs: preview.unitCogs,
                                      notes: notesCtrl.text.trim(),
                                      createdAt: DateTime.now(),
                                    );
                                    await widget.service
                                        .saveProductionBatch(batchModel);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                        context,
                                        preview.hasAnyShortage
                                            ? '${s.t('batch_saved')} (${s.t('shortage_warning')})'
                                            : s.t('batch_saved'),
                                      );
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
                          child: Text(s.t('save')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);

    return StreamBuilder<List<RawMaterialModel>>(
      stream: widget.service.watchRawMaterials(),
      builder: (context, rawSnap) {
        final rawMaterials = rawSnap.data ?? [];
        return StreamBuilder<List<ProductBomModel>>(
          stream: widget.service.watchProductBoms(),
          builder: (context, bomSnap) {
            final boms = bomSnap.data ?? [];
            return StreamBuilder<List<ProductionBatchModel>>(
              stream: widget.service.watchProductionBatches(),
              builder: (context, batchSnap) {
                final qLower = _search.toLowerCase();
                final batches = (batchSnap.data ?? []).where((b) {
                  if (!_dateFilter.matches(b.productionDate)) return false;
                  if (qLower.isNotEmpty) {
                    return b.batchNumber.toLowerCase().contains(qLower) ||
                        b.productName.toLowerCase().contains(qLower) ||
                        b.packLabel.toLowerCase().contains(qLower);
                  }
                  return true;
                }).toList();
                final totalProduced = batches.fold<double>(
                    0, (sum, b) => sum + b.producedQty);
                final totalCost = batches.fold<double>(
                    0, (sum, b) => sum + b.totalBatchCost);

                final body = Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(
                      children: [
                        Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              bottom: BorderSide(
                                  color: Color(0x14000000), width: 1),
                            ),
                          ),
                          padding: const EdgeInsets.only(right: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 40,
                                  child: TabBar(
                                    controller: _tabCtrl,
                                    labelColor: primary,
                                    indicatorColor: primary,
                                    labelStyle: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    tabs: [
                                      Tab(text: s.t('tab_batches')),
                                      Tab(text: s.t('tab_bom_recipes')),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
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
                                ],
                                onSelected: (choice) async {
                                  if (choice == 'xlsx') {
                                    final bytes = ExcelExportService
                                        .buildRawMaterialsAndProductionXlsx(
                                      rawMaterials: rawMaterials,
                                      boms: boms,
                                      batches: batches,
                                    );
                                    await FileExportBridge.saveOrShareExport(
                                      context,
                                      bytes: bytes,
                                      filename:
                                          'production_bom_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                                      mimeType: FileExportBridge.xlsxMime,
                                      title:
                                          '${s.t("production_title")} · ${s.t("export_excel")}',
                                      s: s,
                                    );
                                  } else if (choice == 'pdf') {
                                    final bytes = await PdfDocumentService
                                        .buildRawMaterialsAndBomPdf(
                                      rawMaterials: rawMaterials,
                                      boms: boms,
                                      batches: batches,
                                      profile: widget.profile,
                                    );
                                    if (!context.mounted) return;
                                    await FileExportBridge.presentPdfActions(
                                      context,
                                      bytes: bytes,
                                      filename:
                                          'production_bom_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                      title:
                                          '${s.t("production_title")} · ${s.t("export_pdf")}',
                                      s: s,
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: TabBarView(
                            controller: _tabCtrl,
                            children: [
                              // Tab 1: Production Batches
                              Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        12, 8, 12, 6),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            _kpi(s.t('tab_batches'),
                                                '${batches.length}', primary),
                                            const SizedBox(width: 8),
                                            _kpi(
                                                s.t('produced_qty'),
                                                _fmtQty(totalProduced),
                                                Colors.teal.shade700),
                                            const SizedBox(width: 8),
                                            _kpi(
                                                s.t('raw_cost_total'),
                                                TemplateEngine.formatMoney(
                                                    totalCost),
                                                Colors.indigo.shade700),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        SizedBox(
                                          height: 36,
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: CompactSearchField(
                                                  controller: _searchCtrl,
                                                  hintText: s.t('search'),
                                                  hasText: _search.isNotEmpty,
                                                  onChanged: (v) => setState(
                                                      () => _search = v.trim()),
                                                  onClear: () {
                                                    _searchCtrl.clear();
                                                    setState(
                                                        () => _search = '');
                                                  },
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              CompactDateFilterButton(
                                                selection: _dateFilter,
                                                onChanged: (sel) => setState(
                                                    () => _dateFilter = sel),
                                                s: s,
                                                primaryColor: primary,
                                                maxWidth: 112,
                                              ),
                                              const SizedBox(width: 6),
                                              FilledButton.icon(
                                                style:
                                                    CompactButtonStyles.filled(
                                                        primary),
                                                onPressed: () =>
                                                    _openBatchSheet(
                                                  boms: boms,
                                                  rawMaterials: rawMaterials,
                                                ),
                                                icon: const Icon(Icons.add,
                                                    size: 15),
                                                label: CompactButtonStyles
                                                    .singleLineLabel(
                                                        s.t('add_batch')),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: batches.isEmpty
                                        ? Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(s.t('no_batches_yet'),
                                                    style: TextStyle(
                                                        color: Colors
                                                            .grey.shade600)),
                                                CompactDateEmptyHint(
                                                  s: s,
                                                  selection: _dateFilter,
                                                  primaryColor: primary,
                                                  onShowAllDates: () =>
                                                      setState(
                                                    () => _dateFilter =
                                                        DateFilterSelection.all,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        : ListView.separated(
                                            padding: const EdgeInsets.fromLTRB(
                                                12, 4, 12, 24),
                                            itemCount: batches.length,
                                            separatorBuilder: (_, __) =>
                                                const SizedBox(height: 8),
                                            itemBuilder: (ctx, i) {
                                              final b = batches[i];
                                              return Container(
                                                padding:
                                                    const EdgeInsets.all(12),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                      color: Colors.black12),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            '${b.batchNumber} · ${b.productName} (${b.packLabel})',
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              fontSize: 13.5,
                                                            ),
                                                          ),
                                                        ),
                                                        Text(
                                                          '${_fmtQty(b.producedQty)} packs',
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: primary,
                                                          ),
                                                        ),
                                                        IconButton(
                                                          tooltip: s.t(
                                                              'batch_barcode_pdf'),
                                                          icon: const Icon(
                                                            Icons
                                                                .qr_code_2_rounded,
                                                            size: 19,
                                                          ),
                                                          onPressed: () async {
                                                            final prod = widget
                                                                .products
                                                                .where((p) =>
                                                                    p.id ==
                                                                    b.productId)
                                                                .firstOrNull;
                                                            final pack = prod
                                                                ?.packs
                                                                .where((pk) =>
                                                                    pk.label ==
                                                                    b.packLabel)
                                                                .firstOrNull;
                                                            final copies = b
                                                                .producedQty
                                                                .round()
                                                                .clamp(1, 24);
                                                            final expStr = b
                                                                        .expiryDate !=
                                                                    null
                                                                ? 'Exp ${DateFormat("MM/yy").format(b.expiryDate!)}'
                                                                : '';
                                                            final bytes =
                                                                await PdfDocumentService
                                                                    .buildProductBarcodeLabelsPdf(
                                                              labels: [
                                                                BarcodeLabelRequest(
                                                                  productName: b
                                                                      .productName,
                                                                  packLabel:
                                                                      b.packLabel,
                                                                  skuCode: b
                                                                      .batchNumber,
                                                                  price: pack
                                                                          ?.price ??
                                                                      0,
                                                                  copies:
                                                                      copies,
                                                                  subtitle:
                                                                      'Batch ${b.batchNumber}${expStr.isNotEmpty ? " · $expStr" : ""}',
                                                                ),
                                                              ],
                                                              profile: widget
                                                                  .profile,
                                                            );
                                                            if (!context
                                                                .mounted) {
                                                              return;
                                                            }
                                                            await FileExportBridge
                                                                .presentPdfActions(
                                                              context,
                                                              bytes: bytes,
                                                              filename:
                                                                  'batch_${b.batchNumber}_labels.pdf',
                                                              title:
                                                                  '${b.batchNumber} · ${s.t("batch_barcode_pdf")}',
                                                              s: s,
                                                            );
                                                          },
                                                        ),
                                                        IconButton(
                                                          icon: const Icon(
                                                            Icons
                                                                .delete_outline,
                                                            size: 18,
                                                            color: Colors.red,
                                                          ),
                                                          onPressed: () async {
                                                            final ok = await UiHelpers
                                                                .confirmDialog(
                                                              context,
                                                              title: s.t(
                                                                  'delete'),
                                                              message:
                                                                  '${s.t('delete')} ${b.batchNumber}?',
                                                              confirmLabel:
                                                                  s.t('delete'),
                                                              cancelLabel:
                                                                  s.t('cancel'),
                                                              isDestructive:
                                                                  true,
                                                            );
                                                            if (ok) {
                                                              await widget
                                                                  .service
                                                                  .softDeleteProductionBatch(
                                                                      b);
                                                              if (context
                                                                  .mounted) {
                                                                UiHelpers.showFeedback(
                                                                    context,
                                                                    s.t('batch_deleted'));
                                                              }
                                                            }
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                    Text(
                                                      '${DateFormat('dd MMM yyyy').format(b.productionDate)}  ·  ${s.t('unit_cogs')}: ${TemplateEngine.formatMoney(b.unitCogs)}  ·  Total: ${TemplateEngine.formatMoney(b.totalBatchCost)}${b.wastageQty > 0 ? "  ·  Wastage: ${_fmtQty(b.wastageQty)}" : ""}',
                                                      style: TextStyle(
                                                          fontSize: 11.5,
                                                          color: Colors
                                                              .grey.shade700),
                                                    ),
                                                    if (b.consumedIngredients
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 6),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        children: b
                                                            .consumedIngredients
                                                            .map((ing) =>
                                                                Container(
                                                                  padding: const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          7,
                                                                      vertical:
                                                                          3),
                                                                  decoration:
                                                                      BoxDecoration(
                                                                    color: const Color(
                                                                        0xFFF1F5F9),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                            6),
                                                                  ),
                                                                  child: Text(
                                                                    '${ing.rawMaterialName}: ${_fmtQty(ing.qtyConsumedInBaseUnit)} ${ing.rawUnit}',
                                                                    style: const TextStyle(
                                                                        fontSize:
                                                                            10.5),
                                                                  ),
                                                                ))
                                                            .toList(),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),

                              // Tab 2: BOM Recipes
                              Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        12, 8, 12, 6),
                                    child: SizedBox(
                                      height: 36,
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${boms.length} ${s.t('tab_bom_recipes')}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5),
                                            ),
                                          ),
                                          FilledButton.icon(
                                            style: CompactButtonStyles.filled(
                                                primary),
                                            onPressed: () => _openBomSheet(
                                                rawMaterials: rawMaterials),
                                            icon: const Icon(Icons.add,
                                                size: 15),
                                            label: CompactButtonStyles
                                                .singleLineLabel(
                                                    s.t('add_bom_recipe')),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: boms.isEmpty
                                        ? Center(
                                            child: Text(s.t('no_boms_yet'),
                                                style: TextStyle(
                                                    color:
                                                        Colors.grey.shade600)),
                                          )
                                        : ListView.separated(
                                            padding: const EdgeInsets.fromLTRB(
                                                12, 4, 12, 24),
                                            itemCount: boms.length,
                                            separatorBuilder: (_, __) =>
                                                const SizedBox(height: 8),
                                            itemBuilder: (ctx, i) {
                                              final bom = boms[i];
                                              final est = InventoryService
                                                  .previewBatchPlan(
                                                bom: bom,
                                                rawMaterials: rawMaterials,
                                                plannedQty: bom.yieldQty,
                                                producedQty: bom.yieldQty,
                                              );
                                              return Container(
                                                padding:
                                                    const EdgeInsets.all(12),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                      color: Colors.black12),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            '${bom.productName} (${bom.packLabel})',
                                                            style:
                                                                const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              fontSize: 13.5,
                                                            ),
                                                          ),
                                                        ),
                                                        Text(
                                                          'Est COGS: ${TemplateEngine.formatMoney(est.unitCogs)}',
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 12,
                                                            color: primary,
                                                          ),
                                                        ),
                                                        IconButton(
                                                          icon: const Icon(
                                                              Icons
                                                                  .edit_outlined,
                                                              size: 18),
                                                          onPressed: () =>
                                                              _openBomSheet(
                                                            existing: bom,
                                                            rawMaterials:
                                                                rawMaterials,
                                                          ),
                                                        ),
                                                        IconButton(
                                                          icon: const Icon(
                                                            Icons
                                                                .delete_outline,
                                                            size: 18,
                                                            color: Colors.red,
                                                          ),
                                                          onPressed: () async {
                                                            final ok = await UiHelpers
                                                                .confirmDialog(
                                                              context,
                                                              title: s.t(
                                                                  'confirm_delete'),
                                                              message:
                                                                  'Delete BOM for ${bom.productName} (${bom.packLabel})?',
                                                              confirmLabel:
                                                                  s.t('delete'),
                                                              cancelLabel:
                                                                  s.t('cancel'),
                                                              isDestructive:
                                                                  true,
                                                            );
                                                            if (!ok) return;
                                                            await widget.service
                                                                .deleteProductBom(
                                                                    bom.id);
                                                            if (context
                                                                .mounted) {
                                                              UiHelpers.showFeedback(
                                                                  context,
                                                                  s.t('bom_deleted'));
                                                            }
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                    Text(
                                                      'Yield: ${_fmtQty(bom.yieldQty)} packs  ·  Overhead: ${TemplateEngine.formatMoney(bom.overheadCostPerPack)}/pack',
                                                      style: TextStyle(
                                                          fontSize: 11,
                                                          color: Colors
                                                              .grey.shade600),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: bom.ingredients
                                                          .map((ing) =>
                                                              Container(
                                                                padding: const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        7,
                                                                    vertical:
                                                                        3),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: Colors
                                                                      .teal
                                                                      .shade50,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                          6),
                                                                ),
                                                                child: Text(
                                                                  '${ing.rawMaterialName}: ${_fmtQty(ing.qtyRequired)} ${ing.unit}',
                                                                  style: TextStyle(
                                                                      fontSize:
                                                                          10.5,
                                                                      color: Colors
                                                                          .teal
                                                                          .shade900),
                                                                ),
                                                              ))
                                                          .toList(),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                if (widget.embedded) return body;
                return Scaffold(
                  backgroundColor: const Color(0xFFF4F7F6),
                  appBar: AppBar(
                    title: Text(s.t('production_title')),
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                  ),
                  body: body,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _kpi(String label, String value, Color color) {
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
                  fontWeight: FontWeight.w600),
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
