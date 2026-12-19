import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/product_model.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/excel_import_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/compact_ui.dart';
import 'bin_screen.dart';

class ProductsScreen extends StatelessWidget {
  final FirestoreService service;
  final List<ProductModel> initialProducts;
  final AppStrings initialStrings;
  final bool embedded;
  final VoidCallback? onOpenBin;

  const ProductsScreen({
    super.key,
    required this.service,
    required this.initialProducts,
    required this.initialStrings,
    this.embedded = false,
    this.onOpenBin,
  });

  Future<void> _confirmDelete(
      BuildContext context, AppStrings s, ProductModel p) async {
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('confirm_delete'),
      message: s.t('delete_product_q'),
      confirmLabel: s.t('delete'),
      cancelLabel: s.t('cancel'),
      isDestructive: true,
    );
    if (!ok) return;
    try {
      await service.softDeleteProduct(p);
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('product_moved_bin'));
      }
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _exportCatalogExcel(
    BuildContext context,
    AppStrings s,
    List<ProductModel> products,
  ) async {
    if (products.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_products'));
      return;
    }
    final bytes = ExcelExportService.buildProductsCatalogXlsx(products);
    await FileExportBridge.saveOrShareExport(
      context,
      bytes: bytes,
      filename:
          'products_catalog_${DateTime.now().millisecondsSinceEpoch}.xlsx',
      mimeType: FileExportBridge.xlsxMime,
      title: '${s.t("products_title")} · ${s.t("export_excel")}',
      s: s,
    );
  }

  Future<void> _exportCatalogPdf(
    BuildContext context,
    AppStrings s,
    List<ProductModel> products,
    BusinessProfile profile,
  ) async {
    if (products.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_products'));
      return;
    }
    final bytes = await PdfDocumentService.buildProductCatalogPdf(
      products: products,
      profile: profile,
    );
    if (!context.mounted) return;
    await FileExportBridge.presentPdfActions(
      context,
      bytes: bytes,
      filename: 'price_list_${DateTime.now().millisecondsSinceEpoch}.pdf',
      title: '${s.t("products_title")} · ${s.t("export_pdf")}',
      s: s,
    );
  }

  Future<void> _openBarcodeLabelsDialog(
    BuildContext context,
    AppStrings s,
    List<ProductModel> products,
    BusinessProfile profile,
  ) async {
    if (products.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_products'));
      return;
    }
    final entries = <({ProductModel prod, ProductPack pack, String key})>[];
    final counts = <String, int>{};
    for (final p in products) {
      for (final pk in p.packs) {
        final key = '${p.id}::${pk.label}';
        entries.add((prod: p, pack: pk, key: key));
        counts[key] = p.active ? 1 : 0;
      }
    }
    if (entries.isEmpty) return;

    int columns = 3; // 3x8 = 24-up; 2x6 = 12-up
    String filter = '';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final visible = entries.where((e) {
            if (filter.isEmpty) return true;
            final q = filter.toLowerCase();
            return e.prod.name.toLowerCase().contains(q) ||
                e.pack.label.toLowerCase().contains(q);
          }).toList();
          final totalLabels =
              counts.values.fold<int>(0, (sum, c) => sum + c);
          return AlertDialog(
            title: Text(
              s.t('barcode_stickers_pdf'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<int>(
                    style:
                        const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [
                      ButtonSegment(
                        value: 3,
                        label: Text(s.t('layout_24_up'),
                            style: const TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: 2,
                        label: Text(s.t('layout_12_up'),
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: {columns},
                    onSelectionChanged: (v) => setD(() => columns = v.first),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setD(() => filter = v.trim()),
                    decoration: InputDecoration(
                      hintText: s.t('select_barcode_items'),
                      prefixIcon: const Icon(Icons.search, size: 17),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final item = visible[idx];
                        final qty = counts[item.key] ?? 0;
                        return Row(
                          children: [
                            Checkbox(
                              visualDensity: VisualDensity.compact,
                              value: qty > 0,
                              onChanged: (v) => setD(() {
                                counts[item.key] = (v == true) ? 1 : 0;
                              }),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item.prod.name} (${item.pack.label})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700),
                                  ),
                                  Text(
                                    TemplateEngine.formatMoney(item.pack.price),
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade700),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: qty > 0
                                  ? () => setD(() => counts[item.key] = qty - 1)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                            ),
                            Text(
                              '$qty',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setD(() => counts[item.key] = qty + 1),
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${s.t("copies_label")}: $totalLabels',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.t('cancel')),
              ),
              FilledButton.icon(
                onPressed:
                    totalLabels > 0 ? () => Navigator.pop(ctx, true) : null,
                icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                label: Text(s.t('export_pdf')),
              ),
            ],
          );
        },
      ),
    );
    if (confirm != true || !context.mounted) return;

    final labels = <BarcodeLabelRequest>[];
    for (final e in entries) {
      final qty = counts[e.key] ?? 0;
      if (qty <= 0) continue;
      final skuCode = e.pack.barcode.trim().isNotEmpty
          ? e.pack.barcode.trim()
          : (e.prod.hsnCode.isNotEmpty
              ? '${e.prod.hsnCode}-${e.pack.label.replaceAll(' ', '')}'
              : '${e.prod.id.substring(0, e.prod.id.length.clamp(0, 6)).toUpperCase()}-${e.pack.label.replaceAll(' ', '')}');
      labels.add(
        BarcodeLabelRequest(
          productName: e.prod.name,
          packLabel: e.pack.label,
          skuCode: skuCode,
          price: e.pack.price,
          hsnCode: e.prod.hsnCode,
          copies: qty,
          subtitle: e.prod.gstPercent > 0
              ? 'Incl. ${e.prod.gstPercent.toStringAsFixed(0)}% GST'
              : '',
        ),
      );
    }
    final bytes = await PdfDocumentService.buildProductBarcodeLabelsPdf(
      labels: labels,
      profile: profile,
      columns: columns,
    );
    if (!context.mounted) return;
    await FileExportBridge.presentPdfActions(
      context,
      bytes: bytes,
      filename:
          'barcode_stickers_${DateTime.now().millisecondsSinceEpoch}.pdf',
      title: s.t('barcode_stickers_pdf'),
      s: s,
    );
  }

  Future<void> _openProductExcelImportDialog(
    BuildContext context,
    AppStrings s,
    List<ProductModel> existingProducts,
  ) async {
    ProductExcelImportResult? parsed;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
            s.t('import_products_excel'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          content: SizedBox(
            width: 480,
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
                                  .generateProductTemplateBytes();
                              await FileExportBridge.saveOrShareExport(
                                ctx,
                                bytes: bytes,
                                filename: 'orderdesk_products_template.xlsx',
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
                                  .pickAndParseProductFile();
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
                    'Columns: Product Name, Pack Size, Retail Price, Wholesale Price, Wholesale Min Qty, Distributor Price, Delivery, HSN, GST%, GST Inclusive, Stock, COGS, Origin',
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
                          '${r.productName} (${r.packLabel})${r.mrp > 0 ? " · MRP ₹${r.mrp.toStringAsFixed(0)}" : ""} · ₹${r.retailPrice.toStringAsFixed(0)}${r.wholesalePrice > 0 ? " · W:₹${r.wholesalePrice.toStringAsFixed(0)}" : ""} · Stock ${r.finishedStock.toInt()}',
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
                        final count = await service.importProductExcelRows(
                          parsed!.rows,
                          existingProducts: existingProducts,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          UiHelpers.showFeedback(
                            context,
                            '${s.t("import_success")} ($count)',
                          );
                        }
                      } catch (_) {
                        if (ctx.mounted) setD(() => busy = false);
                        if (context.mounted) {
                          UiHelpers.showFeedback(
                            context,
                            s.t('action_failed'),
                            isError: true,
                          );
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

  Future<ProductPack?> _showPackDialog(
    BuildContext context,
    AppStrings s, {
    ProductPack? existingPack,
  }) {
    final labelC = TextEditingController(text: existingPack?.label ?? '');
    final mrpC = TextEditingController(
      text: existingPack != null && existingPack.mrp > 0
          ? (existingPack.mrp == existingPack.mrp.roundToDouble()
              ? '${existingPack.mrp.toInt()}'
              : '${existingPack.mrp}')
          : '',
    );
    final priceC = TextEditingController(
      text: existingPack != null
          ? (existingPack.price == existingPack.price.roundToDouble()
              ? '${existingPack.price.toInt()}'
              : '${existingPack.price}')
          : '',
    );
    final wholesaleC = TextEditingController(
      text: existingPack != null && existingPack.wholesalePrice > 0
          ? '${existingPack.wholesalePrice.toInt()}'
          : '',
    );
    final distributorC = TextEditingController(
      text: existingPack != null && existingPack.distributorPrice > 0
          ? '${existingPack.distributorPrice.toInt()}'
          : '',
    );
    final minQtyC = TextEditingController(
      text: existingPack != null ? '${existingPack.wholesaleMinQty}' : '1',
    );
    final taxC = TextEditingController(
      text: existingPack?.taxNote ?? '5% GST incl.',
    );
    final delC = TextEditingController(
      text: existingPack != null ? '${existingPack.deliveryCharge.toInt()}' : '0',
    );
    final barcodeC = TextEditingController(text: existingPack?.barcode ?? '');
    return showDialog<ProductPack>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(
          existingPack == null ? s.t('add_pack') : s.t('edit_pack'),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelC,
                decoration: InputDecoration(
                  labelText: s.t('pack_size'),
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
                      controller: mrpC,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.t('mrp_price'),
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
                      controller: priceC,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: '${s.t('price_inr')} (${s.t('tier_retail')})',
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
                      controller: wholesaleC,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.t('wholesale_price'),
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
                      controller: minQtyC,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.t('wholesale_min_qty'),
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
                controller: distributorC,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: s.t('distributor_price'),
                  prefixText: '₹',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: taxC,
                decoration: InputDecoration(
                  labelText: s.t('tax_note'),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: delC,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: s.t('pack_delivery'),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: barcodeC,
                decoration: InputDecoration(
                  labelText: s.t('pack_barcode_sku'),
                  hintText: 'EAN-13 / Code128 / SKU',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  suffixIcon: IconButton(
                    tooltip: s.t('scan_barcode_btn'),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    onPressed: () async {
                      final scanned = await BarcodeScannerSheet.scanCode(
                        dCtx,
                        s: s,
                        primaryColor: const Color(0xFF0F766E),
                      );
                      if (scanned != null && scanned.isNotEmpty) {
                        barcodeC.text = scanned;
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dCtx,
              ProductPack(
                label: labelC.text.trim(),
                mrp: double.tryParse(mrpC.text) ?? 0,
                price: double.tryParse(priceC.text) ?? 0,
                wholesalePrice: double.tryParse(wholesaleC.text) ?? 0,
                distributorPrice: double.tryParse(distributorC.text) ?? 0,
                wholesaleMinQty:
                    (int.tryParse(minQtyC.text) ?? 1).clamp(1, 10000),
                taxNote: taxC.text.trim(),
                deliveryCharge: double.tryParse(delC.text) ?? 0,
                finishedStock: existingPack?.finishedStock ?? 0,
                unitCogs: existingPack?.unitCogs ?? 0,
                branchStocks: existingPack?.branchStocks ?? const {},
                barcode: barcodeC.text.trim(),
              ),
            ),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditor(
      BuildContext context, AppStrings s, [ProductModel? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final originCtrl = TextEditingController(text: existing?.origin ?? '');
    final hsnCtrl = TextEditingController(text: existing?.hsnCode ?? '');
    final gstCtrl = TextEditingController(
      text: existing != null && existing.gstPercent > 0
          ? (existing.gstPercent == existing.gstPercent.roundToDouble()
              ? '${existing.gstPercent.toInt()}'
              : '${existing.gstPercent}')
          : '0',
    );
    final highlightsCtrl =
        TextEditingController(text: existing?.highlights.join('\n') ?? '');
    final packs = List<ProductPack>.from(existing?.packs ??
        [const ProductPack(label: '500g', price: 500, deliveryCharge: 50)]);
    bool active = existing?.active ?? true;
    bool gstInclusive = existing?.gstInclusive ?? true;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
                  existing == null ? s.t('new_product') : s.t('edit_product'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('product_name'),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: originCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('origin_subtitle'),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                Text(s.t('gst_settings'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: hsnCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('hsn_code'),
                          hintText: '2103',
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: gstCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('gst_percent'),
                          suffixText: '%',
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [0, 5, 12, 18, 28].map((rate) {
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text('$rate%', style: const TextStyle(fontSize: 11)),
                      onPressed: () =>
                          setModalState(() => gstCtrl.text = '$rate'),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: [
                      ButtonSegment(
                        value: true,
                        label: Text(s.t('gst_inclusive'),
                            style: const TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(s.t('gst_exclusive'),
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: {gstInclusive},
                    onSelectionChanged: (set) =>
                        setModalState(() => gstInclusive = set.first),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('active_in_list'),
                      style: const TextStyle(fontSize: 13)),
                  value: active,
                  onChanged: (v) => setModalState(() => active = v),
                ),
                Text(s.t('packs_variants'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 4),
                ...packs.asMap().entries.map((entry) {
                  final i = entry.key;
                  final p = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F7F6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.black87),
                              children: [
                                TextSpan(text: '${p.label} • '),
                                if (p.mrp > 0) ...[
                                  TextSpan(
                                    text: TemplateEngine.formatMoney(p.mrp),
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  const TextSpan(text: ' '),
                                ],
                                TextSpan(
                                  text: [
                                    TemplateEngine.formatMoney(p.price),
                                    if (p.wholesalePrice > 0)
                                      'W:${TemplateEngine.formatMoney(p.wholesalePrice)}${p.wholesaleMinQty > 1 ? " (${p.wholesaleMinQty}+)" : ""}',
                                    if (p.distributorPrice > 0)
                                      'D:${TemplateEngine.formatMoney(p.distributorPrice)}',
                                    '(${p.deliveryCharge <= 0 ? s.t("free_delivery") : "+₹${p.deliveryCharge.toInt()}"})',
                                  ].join(' · '),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: s.t('edit'),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            final edited = await _showPackDialog(
                              ctx,
                              s,
                              existingPack: p,
                            );
                            if (edited != null && edited.label.isNotEmpty) {
                              setModalState(() => packs[i] = edited);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: s.t('delete'),
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: Colors.red),
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            final ok = await UiHelpers.confirmDialog(
                              ctx,
                              title: s.t('delete'),
                              message: s.t('delete_pack_q'),
                              confirmLabel: s.t('delete'),
                              cancelLabel: s.t('cancel'),
                              isDestructive: true,
                            );
                            if (ok) {
                              setModalState(() => packs.removeAt(i));
                            }
                          },
                        ),
                      ],
                    ),
                  );
                }),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      final added = await _showPackDialog(ctx, s);
                      if (added != null && added.label.isNotEmpty) {
                        setModalState(() => packs.add(added));
                      }
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(s.t('add_pack')),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: highlightsCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: s.t('highlights_label'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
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
                        onPressed: saving
                            ? null
                            : () async {
                                if (saving) return;
                                if (nameCtrl.text.trim().isEmpty) return;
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
                                setModalState(() => saving = true);
                                final model = ProductModel(
                                  id: existing?.id ?? '',
                                  name: nameCtrl.text.trim(),
                                  origin: originCtrl.text.trim(),
                                  active: active,
                                  hsnCode: hsnCtrl.text.trim(),
                                  gstPercent:
                                      double.tryParse(gstCtrl.text.trim()) ?? 0,
                                  gstInclusive: gstInclusive,
                                  packs: packs,
                                  highlights: highlightsCtrl.text
                                      .split('\n')
                                      .map((e) => e.trim())
                                      .where((e) => e.isNotEmpty)
                                      .toList(),
                                );
                                try {
                                  await service.saveProduct(model);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('product_saved'));
                                  }
                                } catch (_) {
                                  if (ctx.mounted) {
                                    setModalState(() => saving = false);
                                  }
                                  if (context.mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('action_failed'),
                                        isError: true);
                                  }
                                }
                              },
                        child: UiHelpers.savingButtonChild(
                          saving,
                          s.t('save_product'),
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

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: service.languageNotifier,
      builder: (context, langOverride, _) {
        return StreamBuilder<BusinessProfile>(
          stream: service.watchBusinessProfile(),
          builder: (context, profSnap) {
            final profile = profSnap.data ?? LakfaSeedData.profile;
            final s = AppStrings(
                langOverride ?? profSnap.data?.appLanguage ?? initialStrings.lang);
            final primary =
                Color(service.colorNotifier.value ?? profile.primaryColorHex);

            return StreamBuilder<List<ProductModel>>(
              stream: service.watchProducts(),
              initialData: initialProducts,
              builder: (context, prodSnap) {
                final products = prodSnap.data ?? [];

                Widget buildProductCard(ProductModel p) {
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14)),
                                  if (p.origin.isNotEmpty)
                                    Text(p.origin,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600)),
                                  if (p.gstPercent > 0 || p.hsnCode.isNotEmpty)
                                    Text(
                                      'GST ${p.gstPercent == p.gstPercent.roundToDouble() ? p.gstPercent.toInt() : p.gstPercent}% (${p.gstInclusive ? "Incl." : "Excl."})${p.hsnCode.isNotEmpty ? " · HSN ${p.hsnCode}" : ""}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: primary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Switch(
                              value: p.active,
                              onChanged: (v) async {
                                try {
                                  await service.toggleProductActive(p, v);
                                  if (context.mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('product_saved'));
                                  }
                                } catch (_) {
                                  if (context.mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('action_failed'),
                                        isError: true);
                                  }
                                }
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _openEditor(context, s, p),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  size: 18, color: Colors.red),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _confirmDelete(context, s, p),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: p.packs
                              .map((pk) => Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F4),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text.rich(
                                      TextSpan(
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black87),
                                        children: [
                                          TextSpan(text: '${pk.label} • '),
                                          if (pk.mrp > 0) ...[
                                            TextSpan(
                                              text: TemplateEngine.formatMoney(
                                                  pk.mrp),
                                              style: TextStyle(
                                                color: Colors.grey.shade600,
                                                decoration:
                                                    TextDecoration.lineThrough,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            const TextSpan(text: ' '),
                                          ],
                                          TextSpan(
                                            text: [
                                              TemplateEngine.formatMoney(
                                                  pk.price),
                                              if (pk.wholesalePrice > 0)
                                                'W:${TemplateEngine.formatMoney(pk.wholesalePrice)}',
                                              if (pk.distributorPrice > 0)
                                                'D:${TemplateEngine.formatMoney(pk.distributorPrice)}',
                                              if (pk.barcode.trim().isNotEmpty)
                                                'SKU:${pk.barcode.trim()}',
                                              if (pk.branchStocks.isNotEmpty)
                                                'Stk:${pk.branchStocks.values.fold<double>(0, (s, v) => s + v).toStringAsFixed(0)}',
                                            ].join(' | '),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                  );
                }

                return Scaffold(
                  backgroundColor: embedded
                      ? Colors.transparent
                      : const Color(0xFFF4F7F6),
                  appBar: embedded
                      ? null
                      : AppBar(
                          title: Text(s.t('products_title')),
                          backgroundColor: primary,
                          foregroundColor: Colors.white,
                          actions: [
                            PopupMenuButton<String>(
                              tooltip: s.t('export_excel'),
                              icon: const Icon(Icons.download_rounded),
                              onSelected: (choice) {
                                if (choice == 'xlsx') {
                                  _exportCatalogExcel(context, s, products);
                                } else if (choice == 'pdf') {
                                  _exportCatalogPdf(
                                      context, s, products, profile);
                                } else if (choice == 'barcodes') {
                                  _openBarcodeLabelsDialog(
                                      context, s, products, profile);
                                } else if (choice == 'import') {
                                  _openProductExcelImportDialog(
                                      context, s, products);
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'xlsx',
                                  child: Text(s.t('export_excel')),
                                ),
                                PopupMenuItem(
                                  value: 'pdf',
                                  child: Text(s.t('export_pdf')),
                                ),
                                PopupMenuItem(
                                  value: 'barcodes',
                                  child: Text(s.t('barcode_stickers_pdf')),
                                ),
                                PopupMenuItem(
                                  value: 'import',
                                  child: Text(s.t('import_products_excel')),
                                ),
                              ],
                            ),
                            IconButton(
                              tooltip: s.t('bin_title'),
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => BinScreen(service: service),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                  body: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 760;
                          return Column(
                            children: [
                              if (embedded)
                                CompactHeaderBar(
                                  line1Left: Text(
                                    '${s.t("products_title")} (${products.length})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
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
                                          value: 'barcodes',
                                          icon: Icons.qr_code_2_rounded,
                                          label: s.t('barcode_stickers_pdf'),
                                        ),
                                        CompactExportEntry(
                                          value: 'import',
                                          icon: Icons.upload_file_rounded,
                                          label: s.t('import_products_excel'),
                                        ),
                                        if (onOpenBin != null)
                                          CompactExportEntry(
                                            value: 'bin',
                                            icon: Icons.delete_outline_rounded,
                                            label: s.t('bin_title'),
                                          ),
                                      ],
                                      onSelected: (choice) {
                                        if (choice == 'xlsx') {
                                          _exportCatalogExcel(
                                              context, s, products);
                                        } else if (choice == 'pdf') {
                                          _exportCatalogPdf(
                                              context, s, products, profile);
                                        } else if (choice == 'barcodes') {
                                          _openBarcodeLabelsDialog(
                                              context, s, products, profile);
                                        } else if (choice == 'import') {
                                          _openProductExcelImportDialog(
                                              context, s, products);
                                        } else if (choice == 'bin' &&
                                            onOpenBin != null) {
                                          onOpenBin!();
                                        }
                                      },
                                    ),
                                    FilledButton.icon(
                                      style:
                                          CompactButtonStyles.filled(primary),
                                      onPressed: () => _openEditor(context, s),
                                      icon: const Icon(Icons.add, size: 16),
                                      label:
                                          CompactButtonStyles.singleLineLabel(
                                        s.t('add_product'),
                                      ),
                                    ),
                                  ],
                                ),
                              Expanded(
                                child: products.isEmpty
                                    ? Center(child: Text(s.t('no_products')))
                                    : isWide
                                        ? GridView.builder(
                                            padding: const EdgeInsets.fromLTRB(
                                                16, 16, 16, 80),
                                            gridDelegate:
                                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                              maxCrossAxisExtent: 460,
                                              mainAxisSpacing: 10,
                                              crossAxisSpacing: 10,
                                              mainAxisExtent: 168,
                                            ),
                                            itemCount: products.length,
                                            itemBuilder: (ctx, i) =>
                                                buildProductCard(products[i]),
                                          )
                                        : ListView.separated(
                                            padding: const EdgeInsets.fromLTRB(
                                                12, 12, 12, 80),
                                            itemCount: products.length,
                                            separatorBuilder: (_, __) =>
                                                const SizedBox(height: 10),
                                            itemBuilder: (ctx, i) =>
                                                buildProductCard(products[i]),
                                          ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  floatingActionButton: embedded
                      ? null
                      : FloatingActionButton.extended(
                          onPressed: () => _openEditor(context, s),
                          icon: const Icon(Icons.add),
                          label: Text(s.t('add_product')),
                        ),
                );
              },
            );
          },
        );
      },
    );
  }
}
