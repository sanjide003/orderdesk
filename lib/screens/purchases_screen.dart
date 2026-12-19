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
import '../widgets/compact_ui.dart';

class PurchasesScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const PurchasesScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  String _statusFilter = 'all'; // all, Paid, Partial, Unpaid
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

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

  Future<SupplierModel?> _openSupplierSheet({SupplierModel? existing}) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final gstinCtrl = TextEditingController(text: existing?.gstin ?? '');
    final pinCtrl = TextEditingController(text: existing?.pincode ?? '');
    final stateCtrl = TextEditingController(text: existing?.state ?? '');
    final stateCodeCtrl =
        TextEditingController(text: existing?.stateCode ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final openCtrl = TextEditingController(
      text: existing != null && existing.openingPayable != 0
          ? existing.openingPayable.toStringAsFixed(0)
          : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    bool lookingUpPin = false;
    bool saving = false;
    SupplierModel? savedSupplier;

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
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing != null ? s.t('edit_supplier') : s.t('add_supplier'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('supplier_name'),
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
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: s.t('supplier_phone'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: gstinCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: s.t('supplier_gstin'),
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
                        controller: pinCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        onChanged: (v) async {
                          final clean = v.replaceAll(RegExp(r'[^0-9]'), '');
                          if (clean.length == 6) {
                            setModal(() => lookingUpPin = true);
                            final res = await PincodeService.lookup(clean);
                            if (ctx.mounted) {
                              setModal(() {
                                lookingUpPin = false;
                                if (res != null) {
                                  stateCtrl.text = res.state;
                                  if (res.stateCode.isNotEmpty) {
                                    stateCodeCtrl.text = res.stateCode;
                                  }
                                }
                              });
                            }
                          }
                        },
                        decoration: InputDecoration(
                          labelText: s.t('pincode'),
                          counterText: '',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                          suffixIcon: lookingUpPin
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: stateCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('state_label'),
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
                        controller: openCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('opening_payable'),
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
                        controller: stateCodeCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('business_state_code'),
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
                  controller: addrCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: s.t('address'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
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
                        onPressed: saving
                            ? null
                            : () async {
                                if (saving) return;
                                final name = nameCtrl.text.trim();
                                if (name.isEmpty) {
                                  UiHelpers.showFeedback(
                                      ctx, s.t('supplier_name'),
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
                                  final model = SupplierModel(
                                    id: existing?.id ?? '',
                                    name: name,
                                    phone: phoneCtrl.text.trim(),
                                    gstin: gstinCtrl.text.trim().toUpperCase(),
                                    pincode: pinCtrl.text.trim(),
                                    state: stateCtrl.text.trim(),
                                    stateCode: stateCodeCtrl.text.trim(),
                                    address: addrCtrl.text.trim(),
                                    openingPayable: double.tryParse(
                                            openCtrl.text.trim()) ??
                                        0,
                                    notes: notesCtrl.text.trim(),
                                    createdAt:
                                        existing?.createdAt ?? DateTime.now(),
                                  );
                                  final newId =
                                      await widget.service.saveSupplier(model);
                                  savedSupplier = model.copyWith(id: newId);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('supplier_saved'));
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
        ),
      ),
    );
    return savedSupplier;
  }

  Future<void> _openPurchaseSheet({
    PurchaseModel? existing,
    required List<SupplierModel> suppliers,
    required List<CashAccount> accounts,
    required List<RawMaterialModel> rawMaterials,
  }) async {
    final s = widget.s;
    final prof = widget.profile;

    String selectedSupplierId = existing?.supplierId ?? '';
    final supplierNameCtrl =
        TextEditingController(text: existing?.supplierName ?? '');
    final supplierGstinCtrl =
        TextEditingController(text: existing?.supplierGstin ?? '');
    final billNoCtrl = TextEditingController(text: existing?.billNumber ?? '');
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
    final paidCtrl = TextEditingController(
      text: existing != null && existing.paidAmount > 0
          ? existing.paidAmount.toStringAsFixed(0)
          : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    DateTime billDate = existing?.billDate ?? DateTime.now();
    bool isInterState = existing?.isInterState ?? false;
    String gstMode = existing?.gstMode ?? prof.defaultPurchaseGstMode;
    if (!PurchaseModel.gstModes.contains(gstMode)) gstMode = 'item_wise';

    double billGstPercent = existing?.billGstPercent ?? 5;
    bool billGstInclusive =
        existing?.billGstInclusive ?? prof.defaultPurchaseTaxInclusive;
    String paymentStatus = existing?.paymentStatus ?? 'Paid';
    String paymentMode =
        existing?.paymentMode ?? prof.defaultPurchasePaymentMode;
    if (!OrderModel.paymentModes.contains(paymentMode)) {
      paymentMode = 'Bank Transfer';
    }
    String accountId = existing?.accountId ?? prof.defaultPurchaseAccountId;
    if (accounts.isNotEmpty && !accounts.any((a) => a.id == accountId)) {
      accountId = accounts.first.id;
    }

    final draftRows = <_DraftPurchaseRow>[];
    if (existing != null && existing.items.isNotEmpty) {
      for (final item in existing.items) {
        draftRows.add(_DraftPurchaseRow.fromItem(item));
      }
    } else {
      draftRows.add(_DraftPurchaseRow(
        gstPercent: 5,
        gstInclusive: prof.defaultPurchaseTaxInclusive,
      ));
    }

    bool saving = false;

    PurchaseModel buildPreview() {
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
      return PurchaseModel.calculateAndBuild(
        id: existing?.id ?? '',
        supplierId: selectedSupplierId,
        supplierName: supplierNameCtrl.text.trim().isEmpty
            ? 'Supplier'
            : supplierNameCtrl.text.trim(),
        supplierGstin: supplierGstinCtrl.text.trim(),
        billNumber: billNoCtrl.text.trim(),
        billDate: billDate,
        placeOfSupply: posCtrl.text.trim(),
        isInterState: isInterState,
        gstMode: gstMode,
        billGstPercent: billGstPercent,
        billGstInclusive: billGstInclusive,
        items: items,
        otherCharges: double.tryParse(otherChargesCtrl.text.trim()) ?? 0,
        paymentStatus: paymentStatus,
        requestedPaidAmount: double.tryParse(paidCtrl.text.trim()) ?? 0,
        accountId: accountId,
        paymentMode: paymentMode,
        existingPayments: existing?.payments,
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
                              ? s.t('edit_purchase')
                              : s.t('add_purchase'),
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: billDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setModal(() => billDate = picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_today_outlined,
                            size: 15),
                        label: Text(DateFormat('dd MMM yyyy').format(billDate)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: suppliers
                                  .any((sup) => sup.id == selectedSupplierId)
                              ? selectedSupplierId
                              : '',
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('supplier_name'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(s.isMl
                                  ? '-- മാനുവൽ സപ്ലയർ --'
                                  : '-- Manual / One-time --'),
                            ),
                            ...suppliers.map(
                              (sup) => DropdownMenuItem(
                                value: sup.id,
                                child: Text(sup.name,
                                    overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            setModal(() {
                              selectedSupplierId = val ?? '';
                              final match = suppliers
                                  .where((x) => x.id == selectedSupplierId)
                                  .toList();
                              if (match.isNotEmpty) {
                                final sup = match.first;
                                supplierNameCtrl.text = sup.name;
                                supplierGstinCtrl.text = sup.gstin;
                                if (sup.state.isNotEmpty) {
                                  posCtrl.text = sup.state;
                                  final inter =
                                      PincodeService.verifyInterStateSupply(
                                    businessState: prof.businessState,
                                    businessStateCode: prof.businessStateCode,
                                    businessPincode: prof.businessPincode,
                                    customerState: sup.state,
                                    customerPincode: sup.pincode,
                                  );
                                  if (inter != null) isInterState = inter;
                                }
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.outlined(
                        tooltip: s.t('add_supplier'),
                        onPressed: () async {
                          final added = await _openSupplierSheet();
                          if (added != null) {
                            setModal(() {
                              selectedSupplierId = added.id;
                              supplierNameCtrl.text = added.name;
                              supplierGstinCtrl.text = added.gstin;
                              if (added.state.isNotEmpty) {
                                posCtrl.text = added.state;
                              }
                            });
                          }
                        },
                        icon: const Icon(Icons.person_add_alt_1_outlined,
                            size: 18),
                      ),
                    ],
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
                          controller: billNoCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('bill_number'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: posCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('place_of_supply'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilterChip(
                          label: Text(
                            isInterState
                                ? 'Inter-State (IGST)'
                                : 'Intra (CGST+SGST)',
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: isInterState,
                          onSelected: (v) => setModal(() => isInterState = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Manual GST Mode Selector (pre-filled from Settings!)
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                          value: 'item_wise',
                          label: Text(
                            s.isMl ? 'ഐറ്റം GST' : 'Item GST',
                            style: const TextStyle(fontSize: 11),
                          )),
                      ButtonSegment(
                          value: 'bill_level',
                          label: Text(
                            s.isMl ? 'ബിൽ GST' : 'Bill GST',
                            style: const TextStyle(fontSize: 11),
                          )),
                      ButtonSegment(
                          value: 'non_gst',
                          label: const Text('Non-GST',
                              style: TextStyle(fontSize: 11))),
                    ],
                    selected: {gstMode},
                    onSelectionChanged: (set) =>
                        setModal(() => gstMode = set.first),
                  ),
                  if (gstMode == 'bill_level') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<double>(
                            initialValue: PurchaseItem.commonGstRates
                                    .contains(billGstPercent)
                                ? billGstPercent
                                : 5,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('gst_percent'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: PurchaseItem.commonGstRates
                                .map((r) => DropdownMenuItem(
                                    value: r,
                                    child: Text('${r.toStringAsFixed(0)}%')))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModal(() => billGstPercent = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              billGstInclusive
                                  ? s.t('gst_inclusive')
                                  : s.t('gst_exclusive'),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            value: billGstInclusive,
                            onChanged: (v) =>
                                setModal(() => billGstInclusive = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.t('purchase_items'),
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      TextButton.icon(
                        onPressed: () => setModal(() {
                          draftRows.add(_DraftPurchaseRow(
                            gstPercent: 5,
                            gstInclusive: prof.defaultPurchaseTaxInclusive,
                          ));
                        }),
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(s.t('add_purchase_item'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  for (int i = 0; i < draftRows.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Column(
                        children: [
                          if (rawMaterials.isNotEmpty) ...[
                            DropdownButtonFormField<String>(
                              initialValue: rawMaterials.any(
                                      (m) => m.id == draftRows[i].rawMaterialId)
                                  ? draftRows[i].rawMaterialId
                                  : '',
                              isDense: true,
                              decoration: InputDecoration(
                                labelText: s.t('link_raw_material'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(s.t('no_raw_material_link'),
                                      style: const TextStyle(fontSize: 12)),
                                ),
                                ...rawMaterials.map(
                                  (m) => DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      '${m.name} (${m.unit})',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                final id = v ?? '';
                                setModal(() {
                                  draftRows[i].rawMaterialId = id;
                                  if (id.isNotEmpty) {
                                    final m = rawMaterials
                                        .firstWhere((x) => x.id == id);
                                    if (draftRows[i]
                                        .nameCtrl
                                        .text
                                        .trim()
                                        .isEmpty) {
                                      draftRows[i].nameCtrl.text = m.name;
                                    }
                                    draftRows[i].unit = m.unit;
                                    if (draftRows[i]
                                            .hsnCtrl
                                            .text
                                            .trim()
                                            .isEmpty &&
                                        m.hsnCode.isNotEmpty) {
                                      draftRows[i].hsnCtrl.text = m.hsnCode;
                                    }
                                    draftRows[i].gstPercent = m.gstPercent;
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
                                  controller: draftRows[i].nameCtrl,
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
                                  controller: draftRows[i].hsnCtrl,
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
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: draftRows[i].qtyCtrl,
                                  onChanged: (_) => setModal(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                    labelText: s.t('qty_label'),
                                    isDense: true,
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(8)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: PurchaseItem.commonUnits
                                          .contains(draftRows[i].unit)
                                      ? draftRows[i].unit
                                      : 'kg',
                                  isDense: true,
                                  decoration: InputDecoration(
                                    labelText: s.t('unit_label'),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(8)),
                                  ),
                                  items: PurchaseItem.commonUnits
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
                              const SizedBox(width: 6),
                              Expanded(
                                child: TextField(
                                  controller: draftRows[i].rateCtrl,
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
                            ],
                          ),
                          if (gstMode == 'item_wise') ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<double>(
                                    initialValue: PurchaseItem.commonGstRates
                                            .contains(draftRows[i].gstPercent)
                                        ? draftRows[i].gstPercent
                                        : 5,
                                    isDense: true,
                                    decoration: InputDecoration(
                                      labelText: s.t('gst_percent'),
                                      border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                    ),
                                    items: PurchaseItem.commonGstRates
                                        .map((r) => DropdownMenuItem(
                                            value: r,
                                            child: Text(
                                                '${r.toStringAsFixed(0)}%')))
                                        .toList(),
                                    onChanged: (v) {
                                      if (v != null) {
                                        setModal(
                                            () => draftRows[i].gstPercent = v);
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilterChip(
                                    label: Text(
                                      draftRows[i].gstInclusive
                                          ? s.t('gst_inclusive')
                                          : s.t('gst_exclusive'),
                                      style: const TextStyle(fontSize: 10.5),
                                    ),
                                    selected: draftRows[i].gstInclusive,
                                    onSelected: (v) => setModal(
                                        () => draftRows[i].gstInclusive = v),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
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
                                'Taxable: ${TemplateEngine.formatMoney(preview.subtotalTaxable)} · ITC: ${TemplateEngine.formatMoney(preview.totalTax)}',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.teal.shade900),
                              ),
                              Text(
                                'Total: ${TemplateEngine.formatMoney(preview.grandTotal)}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Paid', label: Text('Paid')),
                      ButtonSegment(value: 'Partial', label: Text('Partial')),
                      ButtonSegment(value: 'Unpaid', label: Text('Credit / Due')),
                    ],
                    selected: {paymentStatus},
                    onSelectionChanged: (set) =>
                        setModal(() => paymentStatus = set.first),
                  ),
                  if (paymentStatus != 'Unpaid') ...[
                    const SizedBox(height: 8),
                    if (paymentStatus == 'Partial') ...[
                      TextField(
                        controller: paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('paid_amount'),
                          prefixText: '₹',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                accounts.any((a) => a.id == accountId)
                                    ? accountId
                                    : (accounts.isNotEmpty
                                        ? accounts.first.id
                                        : 'acc_bank'),
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('voucher_account'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: accounts
                                .map((a) => DropdownMenuItem(
                                    value: a.id, child: Text(a.name)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModal(() => accountId = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: paymentMode,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('payment_mode'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: OrderModel.paymentModes
                                .where((m) => m != 'COD' && m != 'Promotion')
                                .map((m) =>
                                    DropdownMenuItem(value: m, child: Text(m)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModal(() => paymentMode = v);
                            },
                          ),
                        ),
                      ],
                    ),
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
                          onPressed: saving
                              ? null
                              : () async {
                                  if (saving) return;
                                  final built = buildPreview();
                                  if (built.items.isEmpty ||
                                      built.grandTotal <= 0) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('purchase_items'),
                                        isError: true);
                                    return;
                                  }
                                  if (AccountingService.isDateLocked(
                                      built.billDate, prof.lockedPeriodMonth)) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('period_locked_error'),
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
                                    var finalPurchase = built;
                                    if (finalPurchase.billNumber.trim().isEmpty) {
                                      final autoNo = await widget.service
                                          .allocateNextDocumentNumber(
                                        VoucherTypeKey.purchaseBill,
                                        prof,
                                        date: finalPurchase.billDate,
                                      );
                                      finalPurchase = finalPurchase.copyWith(
                                          billNumber: autoNo);
                                    }
                                    final savedId = await widget.service
                                        .savePurchase(finalPurchase);
                                    await widget.service
                                        .syncPurchaseRawMaterialStock(
                                      savedPurchase:
                                          finalPurchase.copyWith(id: savedId),
                                      previousPurchase: existing,
                                      enabled:
                                          prof.autoUpdateRawStockFromPurchases,
                                    );
                                    await widget.service.logAudit(
                                      action: existing == null
                                          ? 'CREATE_PURCHASE'
                                          : 'UPDATE_PURCHASE',
                                      entityType: 'purchase',
                                      entityId: savedId,
                                      summary:
                                          '${finalPurchase.supplierName} (${finalPurchase.billNumber}) · ₹${finalPurchase.grandTotal.toStringAsFixed(0)}',
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('purchase_saved'));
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

  Future<void> _openPayDueSheet({
    required PurchaseModel purchase,
    required List<CashAccount> accounts,
  }) async {
    final s = widget.s;
    final due = purchase.balanceDue;
    if (due <= 0) return;

    final amtCtrl = TextEditingController(
      text: due.toStringAsFixed(due == due.roundToDouble() ? 0 : 2),
    );
    final notesCtrl = TextEditingController();
    String accountId = widget.profile.defaultPurchaseAccountId;
    if (accounts.isNotEmpty && !accounts.any((a) => a.id == accountId)) {
      accountId = accounts.first.id;
    }
    String mode = widget.profile.defaultPurchasePaymentMode;
    if (!OrderModel.paymentModes.contains(mode)) mode = 'Bank Transfer';
    DateTime payDate = DateTime.now();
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
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${s.t("record_payment")} — ${purchase.supplierName}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${purchase.billNumber} · ${s.t("balance_due_label")}: ${TemplateEngine.formatMoney(due)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('voucher_amount'),
                    prefixText: '₹',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: accounts.any((a) => a.id == accountId)
                            ? accountId
                            : (accounts.isNotEmpty
                                ? accounts.first.id
                                : 'acc_bank'),
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('voucher_account'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: accounts
                            .map((a) => DropdownMenuItem(
                                value: a.id, child: Text(a.name)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => accountId = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('payment_mode'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: OrderModel.paymentModes
                            .where((m) => m != 'COD' && m != 'Promotion')
                            .map((m) =>
                                DropdownMenuItem(value: m, child: Text(m)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => mode = v);
                        },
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
                        onPressed: saving
                            ? null
                            : () async {
                                if (saving) return;
                                final amt =
                                    double.tryParse(amtCtrl.text.trim()) ?? 0;
                                if (amt <= 0) return;
                                if (AccountingService.isDateLocked(payDate,
                                    widget.profile.lockedPeriodMonth)) {
                                  UiHelpers.showFeedback(
                                      ctx, s.t('period_locked_error'),
                                      isError: true);
                                  return;
                                }
                                setModal(() => saving = true);
                                try {
                                  final paidVal = amt.clamp(0.0, due);
                                  await widget.service.recordPurchasePayment(
                                    purchase: purchase,
                                    payment: PurchasePayment(
                                      id: 'pay_${DateTime.now().millisecondsSinceEpoch}',
                                      amount: paidVal,
                                      date: payDate,
                                      accountId: accountId,
                                      paymentMode: mode,
                                      notes: notesCtrl.text.trim(),
                                    ),
                                  );
                                  await widget.service.logAudit(
                                    action: 'PAY_PURCHASE_DUE',
                                    entityType: 'purchase',
                                    entityId: purchase.id,
                                    summary:
                                        '${purchase.supplierName} (${purchase.billNumber}) · Paid ₹${paidVal.toStringAsFixed(0)}',
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('payment_recorded'));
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
                          s.t('confirm'),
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

  Future<void> _settleSupplierDues({
    required SupplierPayableSummary summary,
    required List<PurchaseModel> allPurchases,
    required List<CashAccount> accounts,
  }) async {
    final openBills = allPurchases
        .where((p) =>
            !p.isDeleted &&
            p.balanceDue > 0 &&
            ((p.supplierId.isNotEmpty && p.supplierId == summary.supplier.id) ||
                (p.supplierId.isEmpty &&
                    p.supplierName.trim().toLowerCase() ==
                        summary.supplier.name.trim().toLowerCase())))
        .toList()
      ..sort((a, b) => a.billDate.compareTo(b.billDate));

    if (openBills.isEmpty) {
      UiHelpers.showFeedback(
        context,
        widget.s.isMl
            ? 'ഈ സപ്ലയർക്ക് തുറന്ന ബില്ലുകൾ ഒന്നുമില്ല'
            : 'No open credit bills for this supplier',
      );
      return;
    }
    await _openPayDueSheet(purchase: openBills.first, accounts: accounts);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final (start, end) = _dateFilter.resolveBounds();

    return StreamBuilder<List<CashAccount>>(
      stream: widget.service.watchCashAccounts(),
      builder: (context, accSnap) {
        final accounts = accSnap.data ?? CashAccount.defaultAccounts();
        return StreamBuilder<List<RawMaterialModel>>(
          stream: widget.service.watchRawMaterials(),
          builder: (context, rawSnap) {
            final rawMaterials = rawSnap.data ?? [];
            return StreamBuilder<List<SupplierModel>>(
              stream: widget.service.watchSuppliers(),
              builder: (context, supSnap) {
                final suppliers = supSnap.data ?? [];
                return StreamBuilder<List<PurchaseModel>>(
                  stream: widget.service.watchPurchases(),
                  builder: (context, purSnap) {
                    final allPurchases = purSnap.data ?? [];
                final itcSummary = AccountingService.buildPurchaseItcSummary(
                  purchases: allPurchases,
                  start: start,
                  end: end,
                );
                final supplierSummaries =
                    AccountingService.buildSupplierSummaries(
                  suppliers: suppliers,
                  purchases: allPurchases,
                );

                final filteredBills = allPurchases.where((p) {
                  if (!AccountingService.isWithinRange(p.billDate, start, end)) {
                    return false;
                  }
                  if (_statusFilter != 'all' &&
                      p.paymentStatus != _statusFilter) {
                    return false;
                  }
                  if (_searchQuery.isNotEmpty) {
                    final q = _searchQuery.toLowerCase();
                    final hay =
                        '${p.supplierName} ${p.billNumber} ${p.supplierGstin} ${p.itemsSummary}'
                            .toLowerCase();
                    if (!hay.contains(q)) return false;
                  }
                  return true;
                }).toList();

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
                                  child: Text(
                                    '${s.t("purchases_title")} (${filteredBills.length})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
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
                                      value: 'itc_csv',
                                      icon: Icons.table_chart_outlined,
                                      label:
                                          '${s.t("tab_itc_register")} (${s.t("export_csv")})',
                                    ),
                                  ],
                                  onSelected: (choice) async {
                                    if (choice == 'xlsx') {
                                      final bytes = ExcelExportService
                                          .buildPurchasesXlsx(filteredBills);
                                      await FileExportBridge.saveOrShareExport(
                                        context,
                                        bytes: bytes,
                                        filename:
                                            'purchases_register_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                                        mimeType: FileExportBridge.xlsxMime,
                                        title:
                                            '${s.t("purchases_title")} · ${s.t("export_excel")}',
                                        s: s,
                                      );
                                    } else if (choice == 'pdf') {
                                      final bytes = await PdfDocumentService
                                          .buildPurchaseRegisterPdf(
                                        purchases: filteredBills,
                                        profile: widget.profile,
                                      );
                                      if (!context.mounted) return;
                                      await FileExportBridge.presentPdfActions(
                                        context,
                                        bytes: bytes,
                                        filename:
                                            'purchase_register_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                        title:
                                            '${s.t("purchases_title")} · ${s.t("export_pdf")}',
                                        s: s,
                                      );
                                    } else if (choice == 'itc_csv') {
                                      final csv = AccountingService
                                          .buildPurchaseItcCsv(itcSummary);
                                      await FileExportBridge
                                          .saveOrShareTextFile(
                                        context,
                                        content: csv,
                                        filename: 'orderdesk_purchase_itc.csv',
                                        mimeType: FileExportBridge.csvMime,
                                        title: s.t('tab_itc_register'),
                                        s: s,
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilledButton.icon(
                                  style: CompactButtonStyles.filled(primary),
                                  onPressed: () => _openPurchaseSheet(
                                    suppliers: suppliers,
                                    accounts: accounts,
                                    rawMaterials: rawMaterials,
                                  ),
                                  icon: const Icon(Icons.add, size: 15),
                                  label: Text(
                                    s.t('add_purchase'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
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
                              labelPadding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              labelStyle: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w800),
                              tabs: [
                                Tab(text: s.t('tab_purchase_bills')),
                                Tab(text: s.t('tab_suppliers')),
                                Tab(text: s.t('tab_itc_register')),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabCtrl,
                        children: [
                          _buildBillsTab(
                            filteredBills: filteredBills,
                            summary: itcSummary,
                            suppliers: suppliers,
                            accounts: accounts,
                            rawMaterials: rawMaterials,
                            primary: primary,
                            s: s,
                          ),
                          _buildSuppliersTab(
                            summaries: supplierSummaries,
                            allPurchases: allPurchases,
                            accounts: accounts,
                            primary: primary,
                            s: s,
                          ),
                          _buildItcTab(
                            summary: itcSummary,
                            primary: primary,
                            s: s,
                          ),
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
                    title: Text(s.t('purchases_title')),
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
  }

  Widget _buildBillsTab({
    required List<PurchaseModel> filteredBills,
    required PurchaseItcSummary summary,
    required List<SupplierModel> suppliers,
    required List<CashAccount> accounts,
    required List<RawMaterialModel> rawMaterials,
    required Color primary,
    required AppStrings s,
  }) {
    final df = DateFormat('dd MMM yyyy');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: _kpiCard(
                    s.t('total_purchases'),
                    TemplateEngine.formatMoney(summary.totalBilled),
                    primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiCard(
                    s.t('total_itc_eligible'),
                    TemplateEngine.formatMoney(summary.totalItc),
                    const Color(0xFF16A34A),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiCard(
                    s.t('total_payable_due'),
                    TemplateEngine.formatMoney(summary.totalPayable),
                    Colors.red.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: CompactSearchField(
                      controller: _searchCtrl,
                      hintText: s.isMl
                          ? 'സപ്ലയർ, ബിൽ നമ്പർ, സാധനം...'
                          : 'Search supplier, bill no., item...',
                      hasText: _searchQuery.isNotEmpty,
                      onChanged: (v) => setState(() => _searchQuery = v.trim()),
                      onClear: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  CompactDateFilterButton(
                    selection: _dateFilter,
                    onChanged: (sel) => setState(() => _dateFilter = sel),
                    s: s,
                    primaryColor: primary,
                    maxWidth: 112,
                  ),
                  const SizedBox(width: 6),
                  CompactDropdownBox<String>(
                    value: _statusFilter,
                    accentColor: primary,
                    maxWidth: 96,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All')),
                      DropdownMenuItem(value: 'Paid', child: Text('Paid')),
                      DropdownMenuItem(
                          value: 'Partial', child: Text('Partial')),
                      DropdownMenuItem(value: 'Unpaid', child: Text('Unpaid')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _statusFilter = v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (filteredBills.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.t('no_purchases_yet'),
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                    CompactDateEmptyHint(
                      s: s,
                      selection: _dateFilter,
                      primaryColor: primary,
                      onShowAllDates: () => setState(
                        () => _dateFilter = DateFilterSelection.all,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final p in filteredBills)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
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
                              '${p.supplierName}  ·  ${p.billNumber.isEmpty ? "No Bill#" : p.billNumber}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                          ),
                          Text(
                            TemplateEngine.formatMoney(p.grandTotal),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: primary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${df.format(p.billDate)} · ${p.itemsSummary}',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade700),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: p.paymentStatus == 'Paid'
                                  ? Colors.green.shade50
                                  : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              p.balanceDue > 0
                                  ? '${p.paymentStatus} · Due ${TemplateEngine.formatMoney(p.balanceDue)}'
                                  : 'Paid (${p.paymentMode})',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: p.balanceDue > 0
                                    ? Colors.red.shade800
                                    : Colors.green.shade800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (p.totalTax > 0)
                            Text(
                              'ITC: ${TemplateEngine.formatMoney(p.totalTax)}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.indigo.shade700,
                              ),
                            ),
                          if (p.sourcePoNumber.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade50,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'PO: ${p.sourcePoNumber}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.teal.shade800,
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (p.balanceDue > 0)
                            TextButton(
                              style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () => _openPayDueSheet(
                                  purchase: p, accounts: accounts),
                              child: Text(s.t('pay_due'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          IconButton(
                            tooltip: s.t('purchase_bill_pdf'),
                            icon: const Icon(Icons.picture_as_pdf_outlined,
                                size: 17),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final bytes = await PdfDocumentService
                                  .buildPurchaseBillPdf(
                                purchase: p,
                                profile: widget.profile,
                              );
                              if (!context.mounted) return;
                              await FileExportBridge.presentPdfActions(
                                context,
                                bytes: bytes,
                                filename:
                                    'purchase_${p.billNumber.isEmpty ? p.id : p.billNumber}.pdf',
                                title:
                                    '${p.supplierName} · ${s.t("purchase_bill_pdf")}',
                                s: s,
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _openPurchaseSheet(
                              existing: p,
                              suppliers: suppliers,
                              accounts: accounts,
                              rawMaterials: rawMaterials,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 17, color: Colors.red),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              if (AccountingService.isDateLocked(p.billDate,
                                  widget.profile.lockedPeriodMonth)) {
                                UiHelpers.showFeedback(
                                    context, s.t('period_locked_error'),
                                    isError: true);
                                return;
                              }
                              final ok = await UiHelpers.confirmDialog(
                                context,
                                title: s.t('delete'),
                                message: '${p.supplierName} (${p.billNumber})',
                                confirmLabel: s.t('delete'),
                                cancelLabel: s.t('cancel'),
                                isDestructive: true,
                              );
                              if (ok) {
                                await widget.service.softDeletePurchaseWithStock(
                                  p,
                                  autoStockEnabled: widget
                                      .profile.autoUpdateRawStockFromPurchases,
                                );
                                await widget.service.logAudit(
                                  action: 'DELETE_PURCHASE',
                                  entityType: 'purchase',
                                  entityId: p.id,
                                  summary:
                                      'Deleted ${p.supplierName} (${p.billNumber})',
                                );
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('purchase_deleted'));
                                }
                              }
                            },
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
  }

  Widget _buildSuppliersTab({
    required List<SupplierPayableSummary> summaries,
    required List<PurchaseModel> allPurchases,
    required List<CashAccount> accounts,
    required Color primary,
    required AppStrings s,
  }) {
    final totalDue =
        summaries.fold<double>(0, (sum, item) => sum + item.balanceDue);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.t('total_payable_due'),
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade700),
                        ),
                        Text(
                          TemplateEngine.formatMoney(totalDue),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: totalDue > 0
                                ? Colors.red.shade700
                                : const Color(0xFF16A34A),
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    style: CompactButtonStyles.filled(primary),
                    onPressed: () => _openSupplierSheet(),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: Text(
                      s.t('add_supplier'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (summaries.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Center(
                  child: Text(
                    s.t('no_suppliers_yet'),
                    style:
                        TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ),
              )
            else
              for (final item in summaries)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.supplier.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            Text(
                              '${item.billCount} Bills · Billed ${TemplateEngine.formatMoney(item.totalBilled)} · Paid ${TemplateEngine.formatMoney(item.totalPaid)}',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey.shade700),
                            ),
                            if (item.supplier.gstin.isNotEmpty)
                              Text(
                                'GSTIN: ${item.supplier.gstin} · ${item.supplier.state}',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.indigo.shade700),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            TemplateEngine.formatMoney(item.balanceDue),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: item.balanceDue > 0
                                  ? Colors.red.shade700
                                  : const Color(0xFF16A34A),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.balanceDue > 0)
                                TextButton(
                                  style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact),
                                  onPressed: () => _settleSupplierDues(
                                    summary: item,
                                    allPurchases: allPurchases,
                                    accounts: accounts,
                                  ),
                                  child: Text(s.t('settle_due'),
                                      style: const TextStyle(fontSize: 11)),
                                ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _openSupplierSheet(
                                    existing: item.supplier),
                              ),
                            ],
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
  }

  Widget _buildItcTab({
    required PurchaseItcSummary summary,
    required Color primary,
    required AppStrings s,
  }) {
    final df = DateFormat('dd MMM yy');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.t("tab_itc_register")} (${summary.itcBillCount} Bills)',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                      ),
                      CompactDateFilterButton(
                        selection: _dateFilter,
                        onChanged: (sel) => setState(() => _dateFilter = sel),
                        s: s,
                        primaryColor: primary,
                        maxWidth: 118,
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact),
                        onPressed: () async {
                          final csv =
                              AccountingService.buildPurchaseItcCsv(summary);
                          await FileExportBridge.saveOrShareTextFile(
                            context,
                            content: csv,
                            filename: 'orderdesk_purchase_itc.csv',
                            mimeType: FileExportBridge.csvMime,
                            title: s.t('tab_itc_register'),
                            s: s,
                          );
                        },
                        icon: const Icon(Icons.table_chart_outlined, size: 16),
                        label: Text(s.t('export_csv'),
                            style: const TextStyle(fontSize: 11.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _kv('Taxable Purchases',
                      TemplateEngine.formatMoney(summary.totalTaxable)),
                  _kv('CGST Input ITC',
                      TemplateEngine.formatMoney(summary.cgstItc)),
                  _kv('SGST Input ITC',
                      TemplateEngine.formatMoney(summary.sgstItc)),
                  _kv('IGST Input ITC',
                      TemplateEngine.formatMoney(summary.igstItc)),
                  const Divider(),
                  _kv(
                    'Total Eligible ITC (Table 4 GSTR-3B)',
                    TemplateEngine.formatMoney(summary.totalItc),
                    bold: true,
                    color: const Color(0xFF16A34A),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final p in summary.eligibleBills)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.black12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.supplierName} (${p.billNumber})',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                          Text(
                            '${df.format(p.billDate)} · GSTIN: ${p.supplierGstin.isEmpty ? "N/A" : p.supplierGstin}',
                            style: TextStyle(
                                fontSize: 10.5, color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'ITC ${TemplateEngine.formatMoney(p.totalTax)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                        Text(
                          p.isInterState
                              ? 'IGST ${TemplateEngine.formatMoney(p.igstTotal)}'
                              : 'C+S ${TemplateEngine.formatMoney(p.cgstTotal)}+${TemplateEngine.formatMoney(p.sgstTotal)}',
                          style: TextStyle(
                              fontSize: 10, color: Colors.grey.shade600),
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
  }

  Widget _kv(String k, String v, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(k,
                style: TextStyle(
                    fontSize: bold ? 13 : 12,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ),
          Text(
            v,
            style: TextStyle(
              fontSize: bold ? 13.5 : 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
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
    );
  }

}

class _DraftPurchaseRow {
  String rawMaterialId;
  final TextEditingController nameCtrl;
  final TextEditingController hsnCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController rateCtrl;
  String unit;
  double gstPercent;
  bool gstInclusive;

  _DraftPurchaseRow({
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

  factory _DraftPurchaseRow.fromItem(PurchaseItem item) => _DraftPurchaseRow(
        rawMaterialId: item.rawMaterialId,
        name: item.itemName,
        hsn: item.hsnCode,
        qty: item.qty.toStringAsFixed(item.qty == item.qty.roundToDouble() ? 0 : 2),
        rate: item.rate.toStringAsFixed(item.rate == item.rate.roundToDouble() ? 0 : 2),
        unit: item.unit,
        gstPercent: item.gstPercent,
        gstInclusive: item.gstInclusive,
      );

  void dispose() {
    nameCtrl.dispose();
    hsnCtrl.dispose();
    qtyCtrl.dispose();
    rateCtrl.dispose();
  }
}
