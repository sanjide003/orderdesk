import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const PurchaseOrdersScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  String _statusFilter = 'all';
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  bool _busy = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openPoEditor({
    PurchaseOrderModel? existing,
    required List<SupplierModel> suppliers,
    required List<RawMaterialModel> rawMaterials,
  }) async {
    final s = widget.s;
    final prof = widget.profile;

    String selectedSupplierId = existing?.supplierId ?? '';
    final supplierNameCtrl =
        TextEditingController(text: existing?.supplierName ?? '');
    final supplierGstinCtrl =
        TextEditingController(text: existing?.supplierGstin ?? '');
    final posCtrl = TextEditingController(
      text: existing?.placeOfSupply.isNotEmpty == true
          ? existing!.placeOfSupply
          : prof.businessState,
    );
    final otherChargesCtrl = TextEditingController(
      text: existing != null && existing.otherCharges > 0
          ? existing.otherCharges.toStringAsFixed(0)
          : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    DateTime poDate = existing?.poDate ?? DateTime.now();
    DateTime expectedDate =
        existing?.expectedDate ?? DateTime.now().add(const Duration(days: 5));
    bool isInterState = existing?.isInterState ?? false;
    String gstMode = existing?.gstMode ?? prof.defaultPurchaseGstMode;
    if (!PurchaseModel.gstModes.contains(gstMode)) gstMode = 'item_wise';
    double billGstPercent = existing?.billGstPercent ?? 5;
    bool billGstInclusive =
        existing?.billGstInclusive ?? prof.defaultPurchaseTaxInclusive;
    String status = existing?.status ?? 'Open';

    final draftRows = <_DraftPoRow>[];
    if (existing != null && existing.items.isNotEmpty) {
      for (final item in existing.items) {
        draftRows.add(_DraftPoRow.fromItem(item));
      }
    } else {
      draftRows.add(_DraftPoRow(
        gstPercent: 5,
        gstInclusive: prof.defaultPurchaseTaxInclusive,
      ));
    }
    bool saving = false;

    PurchaseOrderModel buildPreview() {
      final items = draftRows
          .where((r) => r.nameCtrl.text.trim().isNotEmpty)
          .map((r) => PurchaseItem(
                itemName: r.nameCtrl.text.trim(),
                rawMaterialId: r.rawMaterialId,
                hsnCode: r.hsnCtrl.text.trim(),
                qty: double.tryParse(r.qtyCtrl.text.trim()) ?? 0,
                unit: r.unit,
                rate: double.tryParse(r.rateCtrl.text.trim()) ?? 0,
                gstPercent: r.gstPercent,
                gstInclusive: r.gstInclusive,
              ))
          .toList();
      return PurchaseOrderModel.calculateAndBuild(
        id: existing?.id ?? '',
        poNumber: existing?.poNumber ?? '',
        supplierId: selectedSupplierId,
        supplierName: supplierNameCtrl.text.trim().isEmpty
            ? 'Supplier'
            : supplierNameCtrl.text.trim(),
        supplierGstin: supplierGstinCtrl.text.trim(),
        poDate: poDate,
        expectedDate: expectedDate,
        placeOfSupply: posCtrl.text.trim(),
        isInterState: isInterState,
        gstMode: gstMode,
        billGstPercent: billGstPercent,
        billGstInclusive: billGstInclusive,
        items: items,
        otherCharges: double.tryParse(otherChargesCtrl.text.trim()) ?? 0,
        status: status,
        convertedPurchaseId: existing?.convertedPurchaseId ?? '',
        convertedBillNumber: existing?.convertedBillNumber ?? '',
        notes: notesCtrl.text.trim(),
        createdAt: existing?.createdAt,
      );
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final preview = buildPreview();
          return Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: 14,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          existing != null
                              ? '${s.t("edit")} ${existing.displayPoNumber}'
                              : s.t('new_po'),
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: poDate,
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setModal(() => poDate = picked);
                        },
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 15),
                        label: Text(DateFormat('dd MMM yy').format(poDate)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: suppliers.any((x) => x.id == selectedSupplierId)
                        ? selectedSupplierId
                        : '',
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('supplier_name'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('-- Manual Supplier --'),
                      ),
                      ...suppliers.map((sup) => DropdownMenuItem(
                            value: sup.id,
                            child: Text(sup.name,
                                overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (val) {
                      setModal(() {
                        selectedSupplierId = val ?? '';
                        final match = suppliers
                            .where((x) => x.id == selectedSupplierId)
                            .firstOrNull;
                        if (match != null) {
                          supplierNameCtrl.text = match.name;
                          supplierGstinCtrl.text = match.gstin;
                          if (match.state.isNotEmpty) {
                            posCtrl.text = match.state;
                            final inter =
                                PincodeService.verifyInterStateSupply(
                              businessState: prof.businessState,
                              businessStateCode: prof.businessStateCode,
                              businessPincode: prof.businessPincode,
                              customerState: match.state,
                              customerPincode: match.pincode,
                            );
                            if (inter != null) isInterState = inter;
                          }
                        }
                      });
                    },
                  ),
                  if (selectedSupplierId.isEmpty) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: supplierNameCtrl,
                      decoration: InputDecoration(
                        labelText: s.t('supplier_name'),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: supplierGstinCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: s.t('supplier_gstin'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: gstMode,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: 'GST Mode',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: 'item_wise', child: Text('Item-wise GST')),
                            DropdownMenuItem(
                                value: 'bill_level', child: Text('Bill-level GST')),
                            DropdownMenuItem(
                                value: 'non_gst', child: Text('Non-GST')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModal(() => gstMode = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: expectedDate,
                              firstDate: DateTime(2022),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) {
                              setModal(() => expectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.event, size: 15),
                          label: Text(
                              'Expected: ${DateFormat('dd MMM').format(expectedDate)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(isInterState ? 'IGST' : 'CGST+SGST'),
                        selected: isInterState,
                        onSelected: (v) => setModal(() => isInterState = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.t('purchase_items')} (${draftRows.length})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => setModal(() => draftRows.add(
                              _DraftPoRow(
                                gstPercent: 5,
                                gstInclusive: prof.defaultPurchaseTaxInclusive,
                              ),
                            )),
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(s.t('add_purchase_item')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...draftRows.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final r = entry.value;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          children: [
                            if (rawMaterials.isNotEmpty) ...[
                              DropdownButtonFormField<String>(
                                initialValue: rawMaterials
                                        .any((m) => m.id == r.rawMaterialId)
                                    ? r.rawMaterialId
                                    : '',
                                isDense: true,
                                decoration: InputDecoration(
                                  labelText: s.t('link_raw_material'),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: '',
                                    child: Text('-- Custom Item --'),
                                  ),
                                  ...rawMaterials.map((m) => DropdownMenuItem(
                                        value: m.id,
                                        child: Text('${m.name} (${m.unit})',
                                            overflow: TextOverflow.ellipsis),
                                      )),
                                ],
                                onChanged: (val) {
                                  setModal(() {
                                    r.rawMaterialId = val ?? '';
                                    final found = rawMaterials
                                        .where((m) => m.id == r.rawMaterialId)
                                        .firstOrNull;
                                    if (found != null) {
                                      r.nameCtrl.text = found.name;
                                      r.unit = found.unit;
                                      r.hsnCtrl.text = found.hsnCode;
                                      if (found.gstPercent > 0) {
                                        r.gstPercent = found.gstPercent;
                                      }
                                      if (found.weightedAvgCost > 0 &&
                                          r.rateCtrl.text.trim().isEmpty) {
                                        r.rateCtrl.text = found.weightedAvgCost
                                            .toStringAsFixed(2);
                                      }
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 6),
                            ],
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: r.nameCtrl,
                                    onChanged: (_) => setModal(() {}),
                                    decoration: InputDecoration(
                                      labelText: s.t('item_name'),
                                      isDense: true,
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: r.hsnCtrl,
                                    decoration: InputDecoration(
                                      labelText: 'HSN',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                    ),
                                  ),
                                ),
                                if (draftRows.length > 1)
                                  IconButton(
                                    onPressed: () =>
                                        setModal(() => draftRows.removeAt(idx)),
                                    icon: const Icon(Icons.close,
                                        size: 18, color: Colors.red),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: r.qtyCtrl,
                                    onChanged: (_) => setModal(() {}),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                      labelText: '${s.t("qty_label")} (${r.unit})',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: r.rateCtrl,
                                    onChanged: (_) => setModal(() {}),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                      labelText: s.t('rate_label'),
                                      prefixText: '₹',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                    ),
                                  ),
                                ),
                                if (gstMode == 'item_wise') ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: DropdownButtonFormField<double>(
                                      initialValue: [0.0, 5.0, 12.0, 18.0, 28.0]
                                              .contains(r.gstPercent)
                                          ? r.gstPercent
                                          : 5.0,
                                      isDense: true,
                                      decoration: InputDecoration(
                                        labelText: 'GST%',
                                        border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                      ),
                                      items: const [0.0, 5.0, 12.0, 18.0, 28.0]
                                          .map((g) => DropdownMenuItem(
                                                value: g,
                                                child: Text('${g.toInt()}%'),
                                              ))
                                          .toList(),
                                      onChanged: (v) {
                                        if (v != null) {
                                          setModal(() => r.gstPercent = v);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: otherChargesCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('other_charges'),
                            prefixText: '₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Tax: ${TemplateEngine.formatMoney(preview.totalTax)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              Text(
                                'Total: ${TemplateEngine.formatMoney(preview.grandTotal)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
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
                                  final built = buildPreview();
                                  if (built.items.isEmpty ||
                                      built.grandTotal <= 0) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      'Add PO items with valid amount',
                                      isError: true,
                                    );
                                    return;
                                  }
                                  if (AccountingService.isDateLocked(
                                      built.poDate, prof.lockedPeriodMonth)) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      s.t('period_locked_error'),
                                      isError: true,
                                    );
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
                                    await widget.service.savePurchaseOrder(
                                      built,
                                      profile: prof,
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, 'Purchase Order saved');
                                    }
                                  } catch (_) {
                                    if (ctx.mounted) {
                                      setModal(() => saving = false);
                                    }
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('action_failed'),
                                          isError: true);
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
          );
        },
      ),
    );
  }

  Future<void> _convertToPurchaseBill(
    PurchaseOrderModel po,
    List<CashAccount> accounts,
  ) async {
    final s = widget.s;
    final billNoCtrl = TextEditingController();
    final paidCtrl = TextEditingController(
      text: po.grandTotal.toStringAsFixed(0),
    );
    String payStatus = 'Unpaid';
    String payMode = widget.profile.defaultPurchasePaymentMode;
    if (!OrderModel.paymentModes.contains(payMode) ||
        payMode == 'COD' ||
        payMode == 'Promotion') {
      payMode = 'Bank Transfer';
    }
    String accountId = widget.profile.defaultPurchaseAccountId;
    if (accounts.isNotEmpty && !accounts.any((a) => a.id == accountId)) {
      accountId = accounts.first.id;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setD) => AlertDialog(
          title: Text('${po.displayPoNumber} -> ${s.t("tile_purchase_bills")}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: billNoCtrl,
                decoration: InputDecoration(
                  labelText: '${s.t("bill_number")} (Optional / Auto)',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Unpaid', label: Text('Credit')),
                  ButtonSegment(value: 'Partial', label: Text('Partial')),
                  ButtonSegment(value: 'Paid', label: Text('Paid')),
                ],
                selected: {payStatus},
                onSelectionChanged: (v) => setD(() => payStatus = v.first),
              ),
              if (payStatus != 'Unpaid') ...[
                const SizedBox(height: 8),
                if (payStatus == 'Partial')
                  TextField(
                    controller: paidCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.t('paid_amount'),
                      prefixText: '₹',
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: accounts.any((a) => a.id == accountId)
                      ? accountId
                      : (accounts.isNotEmpty ? accounts.first.id : 'acc_bank'),
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('voucher_account'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: accounts
                      .map((a) =>
                          DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setD(() => accountId = v);
                  },
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: Text(s.t('convert_to_purchase_bill')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || _busy) return;

    setState(() => _busy = true);
    try {
      await widget.service.convertPurchaseOrderToPurchaseBill(
        po: po,
        profile: widget.profile,
        overrideBillNumber: billNoCtrl.text.trim(),
        paymentStatus: payStatus,
        paidAmount: double.tryParse(paidCtrl.text.trim()) ?? 0,
        accountId: accountId,
        paymentMode: payMode,
      );
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${po.displayPoNumber} converted to Purchase Bill!',
        );
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yyyy');

    return StreamBuilder<List<PurchaseOrderModel>>(
      stream: widget.service.watchPurchaseOrders(),
      builder: (context, poSnap) {
        final pos = poSnap.data ?? [];
        return StreamBuilder<List<SupplierModel>>(
          stream: widget.service.watchSuppliers(),
          builder: (context, supSnap) {
            final suppliers = supSnap.data ?? [];
            return StreamBuilder<List<RawMaterialModel>>(
              stream: widget.service.watchRawMaterials(),
              builder: (context, matSnap) {
                final rawMaterials = matSnap.data ?? [];
                return StreamBuilder<List<CashAccount>>(
                  stream: widget.service.watchCashAccounts(),
                  builder: (context, accSnap) {
                    final accounts = accSnap.data ?? [];

                    final filtered = pos.where((p) {
                      if (!_dateFilter.matches(p.poDate)) {
                        return false;
                      }
                      if (_statusFilter != 'all' && p.status != _statusFilter) {
                        return false;
                      }
                      if (_search.isNotEmpty) {
                        final q = _search.toLowerCase();
                        return p.displayPoNumber.toLowerCase().contains(q) ||
                            p.supplierName.toLowerCase().contains(q) ||
                            p.itemsSummary.toLowerCase().contains(q);
                      }
                      return true;
                    }).toList();

                    final totVal =
                        filtered.fold<double>(0, (sum, p) => sum + p.grandTotal);

                    final body = Column(
                      children: [
                        CompactHeaderBar(
                          line1Left: Text(
                            '${s.t("tile_purchase_order")} (${filtered.length}) · ${TemplateEngine.formatMoney(totVal)}',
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
                                  value: 'pdf',
                                  icon: Icons.picture_as_pdf_outlined,
                                  label: s.t('export_pdf'),
                                ),
                                CompactExportEntry(
                                  value: 'xlsx',
                                  icon: Icons.table_view_outlined,
                                  label: s.t('export_excel'),
                                ),
                              ],
                              onSelected: (choice) async {
                                if (choice == 'pdf') {
                                  final bytes = await PdfDocumentService
                                      .buildPurchaseOrdersRegisterPdf(
                                    pos: filtered,
                                    profile: widget.profile,
                                  );
                                  if (!context.mounted) return;
                                  await FileExportBridge.presentPdfActions(
                                    context,
                                    bytes: bytes,
                                    filename:
                                        'purchase_orders_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                    title: s.t('tile_purchase_order'),
                                    s: s,
                                  );
                                } else if (choice == 'xlsx') {
                                  final bytes = ExcelExportService
                                      .buildPurchaseOrdersXlsx(filtered);
                                  await FileExportBridge.saveOrShareExport(
                                    context,
                                    bytes: bytes,
                                    filename:
                                        'purchase_orders_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                                    mimeType: FileExportBridge.xlsxMime,
                                    title: s.t('tile_purchase_order'),
                                    s: s,
                                  );
                                }
                              },
                            ),
                            FilledButton.icon(
                              style: CompactButtonStyles.filled(primary),
                              onPressed: () => _openPoEditor(
                                suppliers: suppliers,
                                rawMaterials: rawMaterials,
                              ),
                              icon: const Icon(Icons.add, size: 16),
                              label: CompactButtonStyles.singleLineLabel(
                                  s.t('new_po')),
                            ),
                          ],
                          searchField: CompactSearchField(
                            controller: _searchCtrl,
                            hintText: s.isMl
                                ? 'PO നമ്പർ, സപ്ലയർ, ഐറ്റം...'
                                : 'Search PO no, supplier, item...',
                            hasText: _search.isNotEmpty,
                            onChanged: (v) =>
                                setState(() => _search = v.trim()),
                            onClear: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          ),
                          line2Trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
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
                                value: _statusFilter,
                                accentColor: primary,
                                maxWidth: 112,
                                items: [
                                  const DropdownMenuItem(
                                      value: 'all', child: Text('All')),
                                  ...PurchaseOrderModel.statuses.map(
                                    (st) => DropdownMenuItem(
                                        value: st, child: Text(st)),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _statusFilter = v);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: filtered.isEmpty
                                  ? ListView(
                                      padding: const EdgeInsets.all(16),
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                                color: Colors.black12),
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'No Purchase Orders yet',
                                                style: TextStyle(
                                                    color: Colors.grey.shade600,
                                                    fontSize: 13),
                                              ),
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
                                        ),
                                      ],
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 10, 12, 24),
                                      itemCount: filtered.length,
                                      itemBuilder: (_, i) {
                                        final po = filtered[i];
                                        final converted =
                                            po.status == 'Converted';
                                        final matchedSup = suppliers
                                            .where((x) => x.id == po.supplierId)
                                            .firstOrNull;
                                        return Card(
                                          margin:
                                              const EdgeInsets.only(bottom: 10),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            side: const BorderSide(
                                                color: Colors.black12),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        '${po.displayPoNumber} · ${po.supplierName}',
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 14),
                                                      ),
                                                    ),
                                                    Text(
                                                      TemplateEngine
                                                          .formatMoney(
                                                              po.grandTotal),
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 14.5,
                                                        color: primary,
                                                        fontFeatures: const [
                                                          FontFeature
                                                              .tabularFigures()
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  '${df.format(po.poDate)} · Exp: ${df.format(po.expectedDate)} · ${po.status} · ${po.items.length} item(s)',
                                                  style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          Colors.grey.shade700),
                                                ),
                                                if (po.convertedBillNumber
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          Colors.green.shade50,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      'Converted -> ${po.convertedBillNumber}',
                                                      style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: Colors
                                                              .green.shade800),
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(height: 8),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 6,
                                                  children: [
                                                    OutlinedButton.icon(
                                                      style: CompactButtonStyles
                                                          .outlined(
                                                              fg: primary),
                                                      onPressed: () async {
                                                        final bytes =
                                                            await PdfDocumentService
                                                                .buildPurchaseOrderPdf(
                                                          po: po,
                                                          profile:
                                                              widget.profile,
                                                        );
                                                        if (!context.mounted) {
                                                          return;
                                                        }
                                                        await FileExportBridge
                                                            .presentPdfActions(
                                                          context,
                                                          bytes: bytes,
                                                          filename:
                                                              '${po.displayPoNumber}.pdf',
                                                          title:
                                                              po.displayPoNumber,
                                                          s: s,
                                                        );
                                                      },
                                                      icon: const Icon(
                                                          Icons
                                                              .picture_as_pdf_outlined,
                                                          size: 15),
                                                      label: CompactButtonStyles
                                                          .singleLineLabel(
                                                              'PDF'),
                                                    ),
                                                    OutlinedButton.icon(
                                                      style: CompactButtonStyles
                                                          .outlined(
                                                              fg: const Color(
                                                                  0xFF15803D)),
                                                      onPressed: () {
                                                        final supplierPhone =
                                                            matchedSup?.phone ??
                                                                '';
                                                        final fallbackMsg =
                                                            '*PURCHASE ORDER (${po.displayPoNumber})*\n'
                                                            'To: ${po.supplierName}\n'
                                                            'Date: ${df.format(po.poDate)}\n'
                                                            'Items: ${po.itemsSummary}\n'
                                                            '*Total: ${TemplateEngine.formatMoney(po.grandTotal)}*\n'
                                                            '— ${widget.profile.brandName}';
                                                        final built = TemplateEngine
                                                            .buildModuleMessage(
                                                          templates: widget
                                                              .service
                                                              .currentTemplates,
                                                          stage:
                                                              'purchase_order',
                                                          fallbackBody:
                                                              fallbackMsg,
                                                          profile:
                                                              widget.profile,
                                                          totalAmount:
                                                              po.grandTotal,
                                                          customerName:
                                                              po.supplierName,
                                                          customerPhone:
                                                              supplierPhone,
                                                          invoiceNumber:
                                                              po.displayPoNumber,
                                                          packSummary:
                                                              po.itemsSummary,
                                                          extraTokens: {
                                                            '{{doc_number}}': po
                                                                .displayPoNumber,
                                                            '{{party_name}}':
                                                                po.supplierName,
                                                            '{{doc_date}}':
                                                                df.format(
                                                                    po.poDate),
                                                          },
                                                        );
                                                        WhatsAppService
                                                            .sendOrderMessage(
                                                          phone: supplierPhone,
                                                          message:
                                                              built.message,
                                                          profile:
                                                              widget.profile,
                                                          attachPaymentQr: built
                                                              .includePaymentQr,
                                                          attachBrandLogo: built
                                                              .includeBrandLogo,
                                                          logMeta:
                                                              WhatsAppLogMeta(
                                                            recipientName:
                                                                po.supplierName,
                                                            templateId: built
                                                                    .template
                                                                    ?.id ??
                                                                '',
                                                            templateTitle: built
                                                                    .template
                                                                    ?.title ??
                                                                'Purchase Order',
                                                            stage:
                                                                'purchase_order',
                                                            lang: widget.profile
                                                                .appLanguage,
                                                            mode:
                                                                'purchase_order',
                                                          ),
                                                        );
                                                      },
                                                      icon: const Icon(
                                                          Icons.chat_outlined,
                                                          size: 15),
                                                      label: CompactButtonStyles
                                                          .singleLineLabel(s.t(
                                                              'send_whatsapp')),
                                                    ),
                                                    if (!converted) ...[
                                                      OutlinedButton.icon(
                                                        style:
                                                            CompactButtonStyles
                                                                .outlined(),
                                                        onPressed: () =>
                                                            _openPoEditor(
                                                          existing: po,
                                                          suppliers: suppliers,
                                                          rawMaterials:
                                                              rawMaterials,
                                                        ),
                                                        icon: const Icon(
                                                            Icons.edit_outlined,
                                                            size: 15),
                                                        label:
                                                            CompactButtonStyles
                                                                .singleLineLabel(
                                                                    s.t('edit')),
                                                      ),
                                                      FilledButton.icon(
                                                        style:
                                                            CompactButtonStyles
                                                                .filled(
                                                                    primary),
                                                        onPressed: _busy
                                                            ? null
                                                            : () =>
                                                                _convertToPurchaseBill(
                                                                  po,
                                                                  accounts,
                                                                ),
                                                        icon: const Icon(
                                                            Icons
                                                                .receipt_long_outlined,
                                                            size: 15),
                                                        label:
                                                            CompactButtonStyles
                                                                .singleLineLabel(
                                                          s.t('convert_to_purchase_bill'),
                                                        ),
                                                      ),
                                                    ],
                                                    IconButton(
                                                      tooltip: s.t('delete'),
                                                      onPressed: () async {
                                                        final ok =
                                                            await UiHelpers
                                                                .confirmDialog(
                                                          context,
                                                          title: s.t(
                                                              'confirm_delete'),
                                                          message:
                                                              'Move ${po.displayPoNumber} to Recycle Bin?',
                                                          confirmLabel:
                                                              s.t('delete'),
                                                          cancelLabel:
                                                              s.t('cancel'),
                                                          isDestructive: true,
                                                        );
                                                        if (!ok) return;
                                                        await widget.service
                                                            .softDeletePurchaseOrder(
                                                                po.id);
                                                      },
                                                      icon: const Icon(
                                                        Icons.delete_outline,
                                                        color: Colors.red,
                                                        size: 18,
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
                            ),
                          ),
                        ),
                      ],
                    );

                    if (widget.embedded) return body;
                    return Scaffold(
                      backgroundColor: const Color(0xFFF4F7F6),
                      appBar: AppBar(
                        title: Text(s.t('tile_purchase_order')),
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
      },
    );
  }
}

class _DraftPoRow {
  String rawMaterialId;
  final TextEditingController nameCtrl;
  final TextEditingController hsnCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController rateCtrl;
  String unit;
  double gstPercent;
  bool gstInclusive;

  _DraftPoRow({
    this.rawMaterialId = '',
    String name = '',
    String hsn = '',
    String qty = '1',
    String rate = '',
    this.unit = 'kg',
    this.gstPercent = 5,
    this.gstInclusive = false,
  })  : nameCtrl = TextEditingController(text: name),
        hsnCtrl = TextEditingController(text: hsn),
        qtyCtrl = TextEditingController(text: qty),
        rateCtrl = TextEditingController(text: rate);

  factory _DraftPoRow.fromItem(PurchaseItem item) => _DraftPoRow(
        rawMaterialId: item.rawMaterialId,
        name: item.itemName,
        hsn: item.hsnCode,
        qty: item.qty.toString(),
        rate: item.rate.toString(),
        unit: item.unit,
        gstPercent: item.gstPercent,
        gstInclusive: item.gstInclusive,
      );
}
