import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/expansion_models.dart';
import '../models/product_model.dart';
import '../models/voucher_models.dart';
import '../services/app_strings.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/ui_helpers.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/compact_ui.dart';

class BranchTransfersScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<ProductModel> products;
  final AppStrings s;
  final bool embedded;

  const BranchTransfersScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.products,
    required this.s,
    this.embedded = false,
  });

  @override
  State<BranchTransfersScreen> createState() => _BranchTransfersScreenState();
}

class _BranchTransfersScreenState extends State<BranchTransfersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedUnitId = '';
  String _transferFilter = 'all'; // all | draft | dispatched | received
  String _reqFilter = 'open'; // open | all

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanSearchStock() async {
    final primary = Color(widget.profile.primaryColorHex);
    final code = await BarcodeScannerSheet.scanCode(
      context,
      s: widget.s,
      primaryColor: primary,
    );
    if (code == null || !mounted) return;
    final match = findPackByBarcode(widget.products, code);
    setState(() {
      _searchCtrl.text = match?.product.name ?? code;
    });
  }

  Future<void> _openAdjustUnitStockDialog({
    required BusinessUnitModel unit,
    required ProductModel product,
    required ProductPack pack,
  }) async {
    final s = widget.s;
    final currentQty = pack.exactBranchStock(unit.id);
    final qtyCtrl = TextEditingController(text: currentQty.toStringAsFixed(0));
    final noteCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(
          '${s.t('adjust_unit_stock')} · ${unit.name}',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${product.name} (${pack.label})',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: qtyCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: s.t('new_stock_qty'),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: s.t('notes'),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(s.t('save')),
          ),
        ],
      ),
    );

    if (ok == true) {
      final newQty = (double.tryParse(qtyCtrl.text.trim()) ?? currentQty)
          .clamp(0.0, 999999.0);
      try {
        await widget.service.adjustUnitBranchStock(
          product: product,
          packLabel: pack.label,
          unitId: unit.id,
          newQty: newQty,
          notes: noteCtrl.text.trim().isNotEmpty
              ? noteCtrl.text.trim()
              : 'Adjusted for ${unit.name}',
        );
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('unit_stock_updated'));
        }
      } catch (_) {
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
        }
      }
    }
    qtyCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _openCreateTransferSheet({
    required List<BusinessUnitModel> units,
    String? prefillFromUnitId,
    String? prefillToUnitId,
    List<StockTransferItem>? prefillItems,
    String? linkedReqId,
  }) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    if (units.length < 2) {
      UiHelpers.showFeedback(
        context,
        s.t('need_two_units_transfer'),
        isError: true,
      );
      return;
    }

    String fromId = (prefillFromUnitId != null &&
            units.any((u) => u.id == prefillFromUnitId))
        ? prefillFromUnitId
        : (units.any((u) => u.unitType == 'production')
            ? units.firstWhere((u) => u.unitType == 'production').id
            : units.first.id);
    String toId =
        (prefillToUnitId != null && units.any((u) => u.id == prefillToUnitId))
            ? prefillToUnitId
            : units.firstWhere((u) => u.id != fromId, orElse: () => units.last).id;

    final vehicleCtrl = TextEditingController();
    final driverCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final items = List<StockTransferItem>.from(prefillItems ?? const []);
    final activeProducts = widget.products
        .where((p) => !p.isDeleted && p.active && p.packs.isNotEmpty)
        .toList();
    ProductModel? pickedProd =
        activeProducts.isNotEmpty ? activeProducts.first : null;
    ProductPack? pickedPack =
        pickedProd != null ? pickedProd.packs.first : null;
    final addQtyCtrl = TextEditingController(text: '10');
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (mCtx) => StatefulBuilder(
        builder: (mCtx, setM) {
          void addOrIncrementItem(ProductModel p, ProductPack pk, double q) {
            if (q <= 0) return;
            final idx = items.indexWhere(
                (i) => i.productId == p.id && i.packLabel == pk.label);
            setM(() {
              if (idx >= 0) {
                final existing = items[idx];
                items[idx] = existing.copyWith(
                  dispatchedQty: existing.dispatchedQty + q,
                  receivedQty: existing.receivedQty + q,
                );
              } else {
                items.add(StockTransferItem(
                  productId: p.id,
                  productName: p.name,
                  packLabel: pk.label,
                  dispatchedQty: q,
                  receivedQty: q,
                  unitCogs: pk.unitCogs,
                ));
              }
            });
          }

          Future<void> saveTransfer({required bool dispatchImmediately}) async {
            if (saving) return;
            if (items.isEmpty) {
              UiHelpers.showFeedback(mCtx, s.t('add_transfer_item_first'),
                  isError: true);
              return;
            }
            if (fromId == toId) {
              UiHelpers.showFeedback(mCtx, s.t('from_to_unit_must_differ'),
                  isError: true);
              return;
            }
            setM(() => saving = true);
            try {
              final fromUnit = units.firstWhere((u) => u.id == fromId);
              final toUnit = units.firstWhere((u) => u.id == toId);
              final now = DateTime.now();
              final trNo = await widget.service.allocateNextDocumentNumber(
                VoucherTypeKey.stockTransfer,
                widget.profile,
                date: now,
              );
              final userEmail =
                  FirebaseAuth.instance.currentUser?.email ?? '';
              final model = StockTransferModel(
                id: '',
                transferNumber: trNo,
                fromUnitId: fromUnit.id,
                fromUnitName: fromUnit.name,
                toUnitId: toUnit.id,
                toUnitName: toUnit.name,
                items: items,
                status: 'draft',
                vehicleOrCourier: vehicleCtrl.text.trim(),
                driverName: driverCtrl.text.trim(),
                notes: notesCtrl.text.trim(),
                linkedRequestId: linkedReqId ?? '',
                createdByEmail: userEmail,
                createdAt: now,
              );
              final savedId = await widget.service.saveStockTransfer(model);
              if (dispatchImmediately) {
                await widget.service.dispatchStockTransfer(
                  transfer: model.copyWith(id: savedId),
                  actorEmail: userEmail,
                );
              }
              if (linkedReqId != null && linkedReqId.isNotEmpty) {
                await widget.service.updateProductionRequestStatus(
                  requestId: linkedReqId,
                  status: dispatchImmediately ? 'dispatched' : 'scheduled',
                  linkedTransferId: savedId,
                );
              }
              if (mCtx.mounted) Navigator.pop(mCtx);
              if (mounted) {
                UiHelpers.showFeedback(
                  context,
                  dispatchImmediately
                      ? s.t('transfer_dispatched_ok')
                      : s.t('transfer_saved_draft'),
                );
              }
            } catch (_) {
              if (mCtx.mounted) setM(() => saving = false);
              if (mounted) {
                UiHelpers.showFeedback(context, s.t('action_failed'),
                    isError: true);
              }
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 6,
              bottom: MediaQuery.of(mCtx).viewInsets.bottom + 18,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.t('new_stock_transfer'),
                    style: const TextStyle(
                        fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: fromId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('from_unit'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: units
                              .map((u) => DropdownMenuItem(
                                    value: u.id,
                                    child: Text(u.name,
                                        overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setM(() => fromId = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: toId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('to_unit'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: units
                              .map((u) => DropdownMenuItem(
                                    value: u.id,
                                    child: Text(u.name,
                                        overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setM(() => toId = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (pickedProd != null && pickedPack != null) ...[
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                '${pickedProd!.id}::${pickedPack!.label}',
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('product_pack_label'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: [
                              for (final p in activeProducts)
                                for (final pk in p.packs)
                                  DropdownMenuItem(
                                    value: '${p.id}::${pk.label}',
                                    child: Text(
                                      '${p.name} (${pk.label}) [${pk.exactBranchStock(fromId).toInt()}]',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                            ],
                            onChanged: (val) {
                              if (val == null) return;
                              final parts = val.split('::');
                              final foundP = activeProducts.firstWhere(
                                (p) => p.id == parts.first,
                              );
                              final foundPk = foundP.packs.firstWhere(
                                (pk) => pk.label == parts.last,
                              );
                              setM(() {
                                pickedProd = foundP;
                                pickedPack = foundPk;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 68,
                          child: TextField(
                            controller: addQtyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.t('qty_short'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: primary),
                          onPressed: () {
                            final q =
                                double.tryParse(addQtyCtrl.text.trim()) ?? 1;
                            if (pickedProd != null && pickedPack != null) {
                              addOrIncrementItem(pickedProd!, pickedPack!, q);
                            }
                          },
                          icon: const Icon(Icons.add, size: 19),
                        ),
                        IconButton.outlined(
                          tooltip: s.t('scan_barcode_btn'),
                          onPressed: () async {
                            final code = await BarcodeScannerSheet.scanCode(
                              mCtx,
                              s: s,
                              primaryColor: primary,
                            );
                            if (code == null) return;
                            final match =
                                findPackByBarcode(widget.products, code);
                            if (match != null) {
                              addOrIncrementItem(match.product, match.pack, 1);
                            } else if (mCtx.mounted) {
                              UiHelpers.showFeedback(
                                mCtx,
                                '${s.t('barcode_not_found')}: $code',
                                isError: true,
                              );
                            }
                          },
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              size: 19),
                        ),
                      ],
                    ),
                  ],
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...items.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final it = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F7F6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${it.productName} (${it.packLabel}) × ${it.dispatchedQty.toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setM(() => items.removeAt(idx)),
                              icon: const Icon(Icons.delete_outline,
                                  size: 17, color: Colors.red),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: vehicleCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('vehicle_driver_label'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: driverCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('driver_name_label'),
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
                    controller: notesCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('notes'),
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
                          onPressed: saving
                              ? null
                              : () => saveTransfer(dispatchImmediately: false),
                          child: UiHelpers.savingButtonChild(
                            saving,
                            s.t('save_draft'),
                            spinnerColor: primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: CompactButtonStyles.filled(primary),
                          onPressed: saving
                              ? null
                              : () => saveTransfer(dispatchImmediately: true),
                          icon: saving
                              ? UiHelpers.buttonSpinner(color: Colors.white)
                              : const Icon(Icons.local_shipping_outlined,
                                  size: 17),
                          label: Text(s.t('dispatch_now')),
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
    vehicleCtrl.dispose();
    driverCtrl.dispose();
    notesCtrl.dispose();
    addQtyCtrl.dispose();
  }

  Future<void> _openCreateProductionRequestDialog(
      List<BusinessUnitModel> units) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    if (units.isEmpty) return;

    String unitId = _selectedUnitId.isNotEmpty &&
            units.any((u) => u.id == _selectedUnitId)
        ? _selectedUnitId
        : units.first.id;
    String urgency = 'normal';
    final DateTime neededBy = DateTime.now().add(const Duration(days: 1));
    final notesCtrl = TextEditingController();
    final items = <ProductionRequestItem>[];
    final activeProducts = widget.products
        .where((p) => !p.isDeleted && p.active && p.packs.isNotEmpty)
        .toList();
    ProductModel? pickedProd =
        activeProducts.isNotEmpty ? activeProducts.first : null;
    ProductPack? pickedPack =
        pickedProd != null ? pickedProd.packs.first : null;
    final qtyCtrl = TextEditingController(text: '20');
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (mCtx) => StatefulBuilder(
        builder: (mCtx, setM) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 6,
            bottom: MediaQuery.of(mCtx).viewInsets.bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.t('new_production_request'),
                  style: const TextStyle(
                      fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: unitId,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('requesting_unit'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: units
                      .map((u) => DropdownMenuItem(
                            value: u.id,
                            child: Text(u.name),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setM(() => unitId = v);
                  },
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    ButtonSegment(
                        value: 'normal', label: Text(s.t('priority_normal'))),
                    ButtonSegment(
                        value: 'urgent', label: Text(s.t('priority_urgent'))),
                  ],
                  selected: {urgency},
                  onSelectionChanged: (sel) =>
                      setM(() => urgency = sel.first),
                ),
                const SizedBox(height: 8),
                if (pickedProd != null && pickedPack != null)
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          initialValue:
                              '${pickedProd!.id}::${pickedPack!.label}',
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('product_pack_label'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: [
                            for (final p in activeProducts)
                              for (final pk in p.packs)
                                DropdownMenuItem(
                                  value: '${p.id}::${pk.label}',
                                  child: Text('${p.name} (${pk.label})',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12)),
                                ),
                          ],
                          onChanged: (val) {
                            if (val == null) return;
                            final parts = val.split('::');
                            final foundP = activeProducts
                                .firstWhere((p) => p.id == parts.first);
                            final foundPk = foundP.packs
                                .firstWhere((pk) => pk.label == parts.last);
                            setM(() {
                              pickedProd = foundP;
                              pickedPack = foundPk;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 68,
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('qty_short'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: primary),
                        onPressed: () {
                          final q = double.tryParse(qtyCtrl.text.trim()) ?? 1;
                          if (q <= 0 ||
                              pickedProd == null ||
                              pickedPack == null) {
                            return;
                          }
                          setM(() {
                            items.add(ProductionRequestItem(
                              productId: pickedProd!.id,
                              productName: pickedProd!.name,
                              packLabel: pickedPack!.label,
                              requestedQty: q,
                            ));
                          });
                        },
                        icon: const Icon(Icons.add, size: 19),
                      ),
                    ],
                  ),
                if (items.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ...items.asMap().entries.map((entry) {
                    final it = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F7F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${it.productName} (${it.packLabel}) × ${it.requestedQty.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setM(() => items.removeAt(entry.key)),
                            icon: const Icon(Icons.delete_outline,
                                size: 17, color: Colors.red),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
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
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: CompactButtonStyles.filled(primary),
                  onPressed: saving || items.isEmpty
                      ? null
                      : () async {
                          if (saving) return;
                          setM(() => saving = true);
                          try {
                            final unit =
                                units.firstWhere((u) => u.id == unitId);
                            final now = DateTime.now();
                            final reqNo = await widget.service
                                .allocateNextDocumentNumber(
                              VoucherTypeKey.productionRequest,
                              widget.profile,
                              date: now,
                            );
                            final req = ProductionRequestModel(
                              id: '',
                              requestNumber: reqNo,
                              requestingUnitId: unit.id,
                              requestingUnitName: unit.name,
                              channelType: unit.channelType,
                              requestedByEmail:
                                  FirebaseAuth.instance.currentUser?.email ??
                                      '',
                              neededByDate: neededBy,
                              urgency: urgency,
                              status: 'pending',
                              items: items,
                              notes: notesCtrl.text.trim(),
                              createdAt: now,
                              updatedAt: now,
                            );
                            await widget.service.saveProductionRequest(req);
                            if (mCtx.mounted) Navigator.pop(mCtx);
                            if (mounted) {
                              UiHelpers.showFeedback(
                                  context, s.t('production_request_saved'));
                            }
                          } catch (_) {
                            if (mCtx.mounted) setM(() => saving = false);
                            if (mounted) {
                              UiHelpers.showFeedback(
                                  context, s.t('action_failed'),
                                  isError: true);
                            }
                          }
                        },
                  icon: saving
                      ? UiHelpers.buttonSpinner(color: Colors.white)
                      : const Icon(Icons.send_rounded, size: 17),
                  label: Text(s.t('submit_production_request')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    notesCtrl.dispose();
    qtyCtrl.dispose();
  }

  Future<void> _confirmReceiveTransfer(StockTransferModel transfer) async {
    final s = widget.s;
    final ctrls = <String, TextEditingController>{};
    for (final it in transfer.items) {
      final key = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
      ctrls[key] = TextEditingController(
        text: it.dispatchedQty.toStringAsFixed(0),
      );
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(
          '${s.t('confirm_receipt_title')} · ${transfer.transferNumber}',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${transfer.fromUnitName} → ${transfer.toUnitName}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 10),
              ...transfer.items.map((it) {
                final key =
                    '${it.productId}__${it.packLabel.trim().toLowerCase()}';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${it.productName} (${it.packLabel})\nSent: ${it.dispatchedQty.toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 78,
                        child: TextField(
                          controller: ctrls[key],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('received_qty_label'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(s.t('confirm_receipt_btn')),
          ),
        ],
      ),
    );

    if (ok == true) {
      final qtyMap = <String, double>{};
      for (final it in transfer.items) {
        final key = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
        qtyMap[key] =
            double.tryParse(ctrls[key]?.text.trim() ?? '') ?? it.dispatchedQty;
      }
      try {
        await widget.service.receiveStockTransfer(
          transfer: transfer,
          receivedQuantitiesByKey: qtyMap,
          receiverEmail: FirebaseAuth.instance.currentUser?.email ?? '',
        );
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('transfer_received_ok'));
        }
      } catch (_) {
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
        }
      }
    }
    for (final c in ctrls.values) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);

    return Scaffold(
      backgroundColor:
          widget.embedded ? Colors.transparent : const Color(0xFFF4F7F6),
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(s.t('tile_branch_transfers')),
              backgroundColor: primary,
              foregroundColor: Colors.white,
            ),
      body: StreamBuilder<List<BusinessUnitModel>>(
        stream: widget.service.watchBusinessUnits(),
        builder: (context, unitSnap) {
          final units = (unitSnap.data ?? const <BusinessUnitModel>[])
              .where((u) => u.active)
              .toList();
          if (units.isNotEmpty &&
              (_selectedUnitId.isEmpty ||
                  !units.any((u) => u.id == _selectedUnitId))) {
            _selectedUnitId = units.first.id;
          }

          return Column(
            children: [
              Container(
                color: Colors.white,
                child: TabBar(
                  controller: _tabCtrl,
                  labelColor: primary,
                  unselectedLabelColor: Colors.grey.shade700,
                  indicatorColor: primary,
                  labelStyle: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800),
                  tabs: [
                    Tab(text: s.t('tab_unit_stock')),
                    Tab(text: s.t('tab_stock_transfers')),
                    Tab(text: s.t('tab_production_queue')),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _buildUnitStockTab(units, primary),
                    _buildTransfersTab(units, primary),
                    _buildProductionRequestsTab(units, primary),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildUnitStockTab(List<BusinessUnitModel> units, Color primary) {
    final s = widget.s;
    final activeUnit = units.isEmpty
        ? null
        : units.firstWhere(
            (u) => u.id == _selectedUnitId,
            orElse: () => units.first,
          );
    final q = _searchCtrl.text.trim().toLowerCase();
    final filteredProducts = widget.products.where((p) {
      if (p.isDeleted) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.hsnCode.toLowerCase().contains(q) ||
          p.packs.any((pk) => pk.barcode.toLowerCase().contains(q));
    }).toList();

    return Column(
      children: [
        CompactHeaderBar(
          line1Left: activeUnit == null
              ? Text(s.t('no_business_units_yet'),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700))
              : DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: activeUnit.id,
                    isDense: true,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                    items: units
                        .map((u) => DropdownMenuItem(
                              value: u.id,
                              child: Text('${u.name} (${u.unitType})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedUnitId = v);
                    },
                  ),
                ),
          line1Trailing: [
            if (units.length >= 2)
              FilledButton.tonalIcon(
                style: CompactButtonStyles.filledTonal(primary),
                onPressed: () => _openCreateTransferSheet(
                  units: units,
                  prefillFromUnitId: activeUnit?.id,
                ),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: Text(s.t('new_stock_transfer')),
              ),
          ],
          searchField: Row(
            children: [
              Expanded(
                child: CompactSearchField(
                  controller: _searchCtrl,
                  hintText: s.t('search_product_or_barcode'),
                  hasText: _searchCtrl.text.isNotEmpty,
                  onChanged: (_) => setState(() {}),
                  onClear: () {
                    _searchCtrl.clear();
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: s.t('scan_barcode_btn'),
                onPressed: _scanSearchStock,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
              ),
            ],
          ),
        ),
        Expanded(
          child: activeUnit == null || filteredProducts.isEmpty
              ? Center(
                  child: Text(
                    s.t('no_products'),
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filteredProducts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final p = filteredProducts[idx];
                    return Container(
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
                            p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...p.packs.map((pk) {
                            final unitQty = pk.exactBranchStock(activeUnit.id);
                            final low = unitQty <= 5;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          pk.label,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (pk.barcode.trim().isNotEmpty)
                                          Text(
                                            'SKU: ${pk.barcode}',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: low
                                          ? Colors.orange.shade50
                                          : Colors.teal.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${unitQty.toStringAsFixed(0)} pcs',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: low
                                            ? Colors.orange.shade900
                                            : primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: s.t('adjust_unit_stock'),
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () =>
                                        _openAdjustUnitStockDialog(
                                      unit: activeUnit,
                                      product: p,
                                      pack: pk,
                                    ),
                                    icon: const Icon(Icons.tune_rounded,
                                        size: 18),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTransfersTab(List<BusinessUnitModel> units, Color primary) {
    final s = widget.s;
    final df = DateFormat('dd MMM yy, hh:mm a');
    return StreamBuilder<List<StockTransferModel>>(
      stream: widget.service.watchStockTransfers(),
      builder: (context, snap) {
        final all = snap.data ?? const <StockTransferModel>[];
        final list = all.where((t) {
          if (_transferFilter == 'all') return true;
          if (_transferFilter == 'dispatched') return t.isInTransit;
          return t.status == _transferFilter;
        }).toList();

        return Column(
          children: [
            CompactHeaderBar(
              line1Left: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in const ['all', 'draft', 'dispatched', 'received']) ...[
                      ChoiceChip(
                        label: Text(
                          s.t('transfer_status_$f'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF0F172A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        selected: _transferFilter == f,
                        onSelected: (_) => setState(() => _transferFilter = f),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              line1Trailing: [
                FilledButton.icon(
                  style: CompactButtonStyles.filled(primary),
                  onPressed: () => _openCreateTransferSheet(units: units),
                  icon: const Icon(Icons.add, size: 17),
                  label: Text(s.t('new_stock_transfer')),
                ),
              ],
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        s.t('no_stock_transfers'),
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final tr = list[idx];
                        final isReceived = tr.status == 'received';
                        final isDraft = tr.status == 'draft';
                        final Color badgeColor = isReceived
                            ? Colors.green.shade700
                            : (tr.isInTransit
                                ? Colors.blue.shade700
                                : Colors.orange.shade800);
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr.transferNumber.isNotEmpty
                                          ? tr.transferNumber
                                          : tr.id,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color:
                                          badgeColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      tr.status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${tr.fromUnitName} → ${tr.toUnitName}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  color: primary,
                                ),
                              ),
                              Text(
                                df.format(tr.createdAt),
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade600),
                              ),
                              const SizedBox(height: 6),
                              ...tr.items.map((it) => Text(
                                    '• ${it.productName} (${it.packLabel}): ${it.dispatchedQty.toStringAsFixed(0)} pcs${isReceived ? " (Rec: ${it.receivedQty.toStringAsFixed(0)})" : ""}',
                                    style: const TextStyle(fontSize: 12),
                                  )),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if (isDraft)
                                    FilledButton.tonalIcon(
                                      style: CompactButtonStyles.filledTonal(
                                          primary),
                                      onPressed: () async {
                                        await widget.service
                                            .dispatchStockTransfer(
                                          transfer: tr,
                                          actorEmail: FirebaseAuth.instance
                                                  .currentUser?.email ??
                                              '',
                                        );
                                        if (mounted) {
                                          UiHelpers.showFeedback(context,
                                              s.t('transfer_dispatched_ok'));
                                        }
                                      },
                                      icon: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 16),
                                      label: Text(s.t('dispatch_now')),
                                    ),
                                  if (tr.isInTransit && !tr.destinationCredited)
                                    FilledButton.icon(
                                      style: CompactButtonStyles.filled(
                                          Colors.green.shade700),
                                      onPressed: () =>
                                          _confirmReceiveTransfer(tr),
                                      icon: const Icon(
                                          Icons.inventory_rounded,
                                          size: 16),
                                      label: Text(s.t('confirm_receipt_btn')),
                                    ),
                                  OutlinedButton.icon(
                                    style: CompactButtonStyles.outlined(
                                        fg: primary),
                                    onPressed: () async {
                                      final bytes = await PdfDocumentService
                                          .buildStockTransferSlipPdf(
                                        transfer: tr,
                                        profile: widget.profile,
                                      );
                                      if (!context.mounted) return;
                                      await FileExportBridge.presentPdfActions(
                                        context,
                                        bytes: bytes,
                                        filename:
                                            '${tr.transferNumber}_slip.pdf',
                                        title: tr.transferNumber,
                                        s: s,
                                      );
                                    },
                                    icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 16),
                                    label: Text(s.t('transfer_slip_pdf')),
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
        );
      },
    );
  }

  Widget _buildProductionRequestsTab(
      List<BusinessUnitModel> units, Color primary) {
    final s = widget.s;
    final df = DateFormat('dd MMM yy');
    return StreamBuilder<List<ProductionRequestModel>>(
      stream: widget.service.watchProductionRequests(),
      builder: (context, snap) {
        final all = snap.data ?? const <ProductionRequestModel>[];
        final list = all.where((r) {
          if (_reqFilter == 'open') return r.isOpen;
          return true;
        }).toList();

        return Column(
          children: [
            CompactHeaderBar(
              line1Left: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(
                        s.t('open_requests_only'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: _reqFilter == 'open',
                      onSelected: (_) => setState(() => _reqFilter = 'open'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: Text(
                        s.t('all'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: _reqFilter == 'all',
                      onSelected: (_) => setState(() => _reqFilter = 'all'),
                    ),
                  ],
                ),
              ),
              line1Trailing: [
                FilledButton.icon(
                  style: CompactButtonStyles.filled(primary),
                  onPressed: () => _openCreateProductionRequestDialog(units),
                  icon: const Icon(Icons.add, size: 17),
                  label: Text(s.t('new_production_request')),
                ),
              ],
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        s.t('no_production_requests'),
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final req = list[idx];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: req.isUrgent
                                  ? Colors.red.shade300
                                  : Colors.black12,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${req.requestNumber} · ${req.requestingUnitName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  if (req.isUrgent)
                                    Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        s.t('priority_urgent').toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.red.shade700,
                                        ),
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      req.status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (req.neededByDate != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '${s.t('needed_by')}: ${df.format(req.neededByDate!)}',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey.shade600),
                                ),
                              ],
                              const SizedBox(height: 6),
                              ...req.items.map((it) => Text(
                                    '• ${it.productName} (${it.packLabel}) × ${it.effectiveQty.toStringAsFixed(0)}',
                                    style: const TextStyle(fontSize: 12),
                                  )),
                              if (req.isOpen) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (req.status == 'pending')
                                      OutlinedButton(
                                        style: CompactButtonStyles.outlined(
                                            fg: primary),
                                        onPressed: () => widget.service
                                            .updateProductionRequestStatus(
                                          requestId: req.id,
                                          status: 'in_production',
                                        ),
                                        child: Text(s.t('mark_in_production')),
                                      ),
                                    if (req.status == 'pending' ||
                                        req.status == 'in_production' ||
                                        req.status == 'scheduled')
                                      OutlinedButton(
                                        style: CompactButtonStyles.outlined(
                                            fg: Colors.green.shade700),
                                        onPressed: () => widget.service
                                            .updateProductionRequestStatus(
                                          requestId: req.id,
                                          status: 'scheduled',
                                        ),
                                        child: Text(s.t('mark_scheduled')),
                                      ),
                                    if (units.length >= 2)
                                      FilledButton.tonalIcon(
                                        style: CompactButtonStyles.filledTonal(
                                            primary),
                                        onPressed: () {
                                          _openCreateTransferSheet(
                                            units: units,
                                            prefillToUnitId:
                                                req.requestingUnitId,
                                            linkedReqId: req.id,
                                            prefillItems: req.items
                                                .map((it) => StockTransferItem(
                                                      productId: it.productId,
                                                      productName:
                                                          it.productName,
                                                      packLabel: it.packLabel,
                                                      dispatchedQty:
                                                          it.effectiveQty,
                                                      receivedQty:
                                                          it.effectiveQty,
                                                    ))
                                                .toList(),
                                          );
                                        },
                                        icon: const Icon(
                                            Icons.local_shipping_outlined,
                                            size: 16),
                                        label: Text(
                                            s.t('create_dispatch_transfer')),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
