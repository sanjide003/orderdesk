import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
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

class StockLedgerScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const StockLedgerScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<StockLedgerScreen> createState() => _StockLedgerScreenState();
}

class _StockLedgerScreenState extends State<StockLedgerScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String _itemTypeFilter = 'all'; // 'all' | 'raw' | 'finished'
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

  Future<void> _openFinishedAdjustDialog(
      ProductModel product, ProductPack pack) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    String mode = 'add';
    final qtyCtrl = TextEditingController();
    final cogsCtrl = TextEditingController(
        text: pack.unitCogs > 0 ? pack.unitCogs.toStringAsFixed(2) : '');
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
                '${s.t('adjust_stock')} · ${product.name} (${pack.label})',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '${s.t('current_stock')}: ${_fmtQty(pack.finishedStock)} packs',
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
                        labelText: '${s.t('qty_label')} (packs)',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: cogsCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: InputDecoration(
                        labelText: s.t('unit_cogs'),
                        prefixText: '₹',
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
                              final cogs =
                                  double.tryParse(cogsCtrl.text.trim());
                              setModal(() => saving = true);
                              try {
                                await widget.service.adjustFinishedPackStock(
                                  product: product,
                                  packLabel: pack.label,
                                  deltaQty: delta,
                                  unitCogsOverride: cogs,
                                  reason: reasonCtrl.text.trim().isEmpty
                                      ? (mode == 'add'
                                          ? 'Opening / Manual Stock In'
                                          : 'Damaged / Wastage')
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
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);

    return StreamBuilder<List<RawMaterialModel>>(
      stream: widget.service.watchRawMaterials(),
      builder: (context, rawSnap) {
        final rawMaterials = rawSnap.data ?? [];
        return StreamBuilder<List<StockMovementModel>>(
          stream: widget.service.watchStockMovements(),
          builder: (context, mvSnap) {
            final movements = mvSnap.data ?? [];
            final summary = InventoryService.buildInventorySummary(
              rawMaterials: rawMaterials,
              products: widget.products,
              orders: widget.orders,
              movements: movements,
              promoStart: monthStart,
              promoEnd: now,
            );

            final activeProds =
                widget.products.where((p) => !p.isDeleted).toList();
            final qLower = _search.toLowerCase();
            final filteredMovements = movements.where((mv) {
              if (!_dateFilter.matches(mv.date)) return false;
              if (_itemTypeFilter == 'raw' && mv.itemType != 'raw') {
                return false;
              }
              if (_itemTypeFilter == 'finished' &&
                  mv.itemType != 'finished') {
                return false;
              }
              if (qLower.isNotEmpty) {
                return mv.itemName.toLowerCase().contains(qLower) ||
                    mv.packLabel.toLowerCase().contains(qLower) ||
                    mv.sourceType.toLowerCase().contains(qLower) ||
                    mv.notes.toLowerCase().contains(qLower);
              }
              return true;
            }).toList();

            final body = Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      child: Row(
                        children: [
                          _kpi(
                            s.t('raw_stock_value'),
                            TemplateEngine.formatMoney(summary.rawStockValue),
                            Colors.brown.shade700,
                          ),
                          const SizedBox(width: 6),
                          _kpi(
                            s.t('finished_stock_value'),
                            TemplateEngine.formatMoney(
                                summary.finishedStockValue),
                            primary,
                          ),
                          const SizedBox(width: 6),
                          _kpi(
                            s.t('total_inventory_value'),
                            TemplateEngine.formatMoney(
                                summary.totalInventoryValue),
                            Colors.indigo.shade700,
                          ),
                          const SizedBox(width: 6),
                          _kpi(
                            s.t('promo_sample_cost'),
                            TemplateEngine.formatMoney(summary.promoSampleCost),
                            Colors.deepOrange.shade700,
                          ),
                        ],
                      ),
                    ),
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
                                  Tab(text: s.t('tab_finished_goods')),
                                  Tab(text: s.t('tab_movement_history')),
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
                                final bytes =
                                    ExcelExportService.buildStockLedgerXlsx(
                                  rawMaterials: rawMaterials,
                                  products: activeProds,
                                  movements: filteredMovements,
                                );
                                if (!context.mounted) return;
                                await FileExportBridge.saveOrShareExport(
                                  context,
                                  bytes: bytes,
                                  filename: 'orderdesk_stock_ledger.xlsx',
                                  mimeType: FileExportBridge.xlsxMime,
                                  title: s.t('stock_ledger_title'),
                                  s: s,
                                );
                              } else if (choice == 'pdf') {
                                final bytes = await PdfDocumentService
                                    .buildStockValuationAndLedgerPdf(
                                  rawMaterials: rawMaterials,
                                  products: activeProds,
                                  movements: filteredMovements,
                                  profile: widget.profile,
                                );
                                if (!context.mounted) return;
                                await FileExportBridge.presentPdfActions(
                                  context,
                                  bytes: bytes,
                                  filename: 'orderdesk_stock_ledger.pdf',
                                  title: s.t('stock_ledger_title'),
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
                          // Tab 1: Finished Goods Stock
                          ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                            itemCount: activeProds.length,
                            itemBuilder: (ctx, i) {
                              final prod = activeProds[i];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.black12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      prod.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14),
                                    ),
                                    const SizedBox(height: 8),
                                    for (final pk in prod.packs)
                                      Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: pk.finishedStock <= 0
                                                ? Colors.red.shade200
                                                : (pk.finishedStock <= 5
                                                    ? Colors.amber.shade300
                                                    : Colors.black12),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${pk.label} · ${TemplateEngine.formatMoney(pk.price)}',
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 12.5),
                                                  ),
                                                  Text(
                                                    '${s.t('unit_cogs')}: ${TemplateEngine.formatMoney(pk.unitCogs)}  ·  Value: ${TemplateEngine.formatMoney((pk.finishedStock > 0 ? pk.finishedStock : 0) * pk.unitCogs)}',
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        color: Colors
                                                            .grey.shade600),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              '${_fmtQty(pk.finishedStock)} packs',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                                color: pk.finishedStock <= 0
                                                    ? Colors.red.shade700
                                                    : (pk.finishedStock <= 5
                                                        ? Colors.amber.shade800
                                                        : Colors
                                                            .green.shade700),
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              onPressed: () =>
                                                  _openFinishedAdjustDialog(
                                                      prod, pk),
                                              child: Text(s.t('adjust_stock'),
                                                  style: const TextStyle(
                                                      fontSize: 11)),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),

                          // Tab 2: Stock Movement History
                          Column(
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 8, 12, 6),
                                child: SizedBox(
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
                                            setState(() => _search = '');
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      CompactDateFilterButton(
                                        selection: _dateFilter,
                                        onChanged: (sel) =>
                                            setState(() => _dateFilter = sel),
                                        s: s,
                                        primaryColor: primary,
                                        maxWidth: 112,
                                      ),
                                      const SizedBox(width: 6),
                                      CompactDropdownBox<String>(
                                        value: _itemTypeFilter,
                                        accentColor: primary,
                                        maxWidth: 105,
                                        items: [
                                          DropdownMenuItem(
                                              value: 'all',
                                              child: Text(s.t('all_items'))),
                                          DropdownMenuItem(
                                              value: 'raw',
                                              child: Text(
                                                  s.t('tile_raw_materials'))),
                                          DropdownMenuItem(
                                              value: 'finished',
                                              child: Text(
                                                  s.t('tab_finished_goods'))),
                                        ],
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _itemTypeFilter = v);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                child: filteredMovements.isEmpty
                                    ? Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(s.t('no_movements_yet'),
                                                style: TextStyle(
                                                    color:
                                                        Colors.grey.shade600)),
                                            CompactDateEmptyHint(
                                              s: s,
                                              selection: _dateFilter,
                                              primaryColor: primary,
                                              onShowAllDates: () => setState(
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
                                        itemCount: filteredMovements.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 6),
                                        itemBuilder: (ctx, i) {
                                          final mv = filteredMovements[i];
                                          final isIn = mv.direction == 'IN';
                                          final badgeColor = isIn
                                              ? Colors.green.shade700
                                              : Colors.red.shade700;
                                          return Container(
                                            padding: const EdgeInsets.all(10),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                  color: Colors.black12),
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: badgeColor
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Text(
                                                    mv.direction,
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 11,
                                                      color: badgeColor,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        '${mv.itemName}${mv.packLabel.isNotEmpty ? " (${mv.packLabel})" : ""}',
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 13),
                                                      ),
                                                      Text(
                                                        '${DateFormat('dd MMM yy, hh:mm a').format(mv.date)} · ${mv.sourceType}${mv.notes.isNotEmpty ? " · ${mv.notes}" : ""}',
                                                        style: TextStyle(
                                                            fontSize: 11,
                                                            color: Colors
                                                                .grey.shade600),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.end,
                                                  children: [
                                                    Text(
                                                      '${isIn ? "+" : "-"}${_fmtQty(mv.qty)} ${mv.unit}',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 13,
                                                        color: badgeColor,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures()
                                                        ],
                                                      ),
                                                    ),
                                                    if (mv.totalValue > 0)
                                                      Text(
                                                        TemplateEngine
                                                            .formatMoney(
                                                                mv.totalValue),
                                                        style: TextStyle(
                                                            fontSize: 11,
                                                            color: Colors.grey
                                                                .shade700),
                                                      ),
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
                title: Text(s.t('stock_ledger_title')),
                backgroundColor: primary,
                foregroundColor: Colors.white,
              ),
              body: body,
            );
          },
        );
      },
    );
  }

  Widget _kpi(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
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
                  fontSize: 10,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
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
