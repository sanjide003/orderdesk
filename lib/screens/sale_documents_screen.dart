import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/compact_ui.dart';

class SaleDocumentsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final List<ProductModel> products;
  final AppStrings s;
  final String docType; // proforma | sale_order | delivery_challan
  final bool embedded;

  const SaleDocumentsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.products,
    required this.s,
    required this.docType,
    this.embedded = false,
  });

  @override
  State<SaleDocumentsScreen> createState() => _SaleDocumentsScreenState();
}

class _SaleDocumentsScreenState extends State<SaleDocumentsScreen> {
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

  String _titleLabel(AppStrings s) {
    switch (widget.docType) {
      case SaleDocumentModel.typeProforma:
        return s.t('tile_proforma_invoice');
      case SaleDocumentModel.typeSaleOrder:
        return s.t('tile_sale_order');
      case SaleDocumentModel.typeDeliveryChallan:
        return s.t('tile_delivery_challan');
      default:
        return 'Sale Documents';
    }
  }

  String _newButtonLabel(AppStrings s) {
    switch (widget.docType) {
      case SaleDocumentModel.typeProforma:
        return s.t('new_proforma');
      case SaleDocumentModel.typeSaleOrder:
        return s.t('new_sale_order');
      case SaleDocumentModel.typeDeliveryChallan:
        return s.t('new_challan');
      default:
        return s.t('add');
    }
  }

  Future<void> _openEditor({
    SaleDocumentModel? existing,
    required List<CustomerModel> customers,
  }) async {
    final s = widget.s;
    final prof = widget.profile;
    final nameCtrl = TextEditingController(text: existing?.customerName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final pinCtrl = TextEditingController(text: existing?.pincode ?? '');
    final distCtrl = TextEditingController(text: existing?.district ?? '');
    final gstinCtrl = TextEditingController(text: existing?.customerGstin ?? '');
    final posCtrl = TextEditingController(
      text: existing?.placeOfSupply.isNotEmpty == true
          ? existing!.placeOfSupply
          : prof.businessState,
    );
    final discCtrl = TextEditingController(
      text: existing != null && existing.discountPercent > 0
          ? existing.discountPercent.toStringAsFixed(0)
          : '',
    );
    final delCtrl = TextEditingController(
      text: existing != null && existing.deliveryCharge > 0
          ? existing.deliveryCharge.toStringAsFixed(0)
          : '',
    );
    final vehicleCtrl =
        TextEditingController(text: existing?.vehicleNumber ?? '');
    final transporterCtrl =
        TextEditingController(text: existing?.transporterName ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    String customerId = existing?.customerId ?? '';
    String pricingTier = existing?.pricingTier ?? 'retail';
    String status = existing?.status ??
        (widget.docType == SaleDocumentModel.typeDeliveryChallan
            ? 'Dispatched'
            : 'Open');
    DateTime docDate = existing?.docDate ?? DateTime.now();
    DateTime dueDate =
        existing?.dueDate ?? DateTime.now().add(const Duration(days: 7));
    bool hidePriceOnChallan = existing?.hidePriceOnChallan ?? false;
    final items = <OrderItem>[...(existing?.items ?? const [])];
    bool saving = false;

    void recomputeTierPrices() {
      for (int i = 0; i < items.length; i++) {
        final it = items[i];
        final prod =
            widget.products.where((p) => p.id == it.productId).firstOrNull;
        if (prod == null) continue;
        final pk = prod.packs
            .where((x) =>
                x.label.trim().toLowerCase() ==
                it.packLabel.trim().toLowerCase())
            .firstOrNull;
        if (pk == null) continue;
        final nextPrice =
            pk.effectivePriceFor(pricingTier, quantity: it.quantity);
        items[i] = it.copyWith(unitPrice: nextPrice);
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final isInterState = posCtrl.text.trim().isNotEmpty &&
              prof.businessState.trim().isNotEmpty &&
              posCtrl.text.trim().toLowerCase() !=
                  prof.businessState.trim().toLowerCase();
          final breakdown = DeliveryCalculator.calculate(
            items: items,
            rules: widget.rules,
            manualDeliveryOverride: delCtrl.text.trim().isNotEmpty
                ? double.tryParse(delCtrl.text.trim())
                : null,
            discountPercent: double.tryParse(discCtrl.text.trim()),
          );

          Future<void> addProductDialog() async {
            final activeProducts = widget.products
                .where((p) => p.active && p.packs.isNotEmpty)
                .toList();
            if (activeProducts.isEmpty) return;
            ProductModel chosenProd = activeProducts.first;
            ProductPack chosenPack = chosenProd.packs.first;
            int qty = 1;

            await showDialog(
              context: ctx,
              builder: (dCtx) => StatefulBuilder(
                builder: (dCtx, setDlg) => AlertDialog(
                  title: Text(s.t('add_item')),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: chosenProd.id,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('tile_products'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: activeProducts
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(p.name,
                                      overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (id) {
                          final found = activeProducts
                              .where((p) => p.id == id)
                              .firstOrNull;
                          if (found != null) {
                            setDlg(() {
                              chosenProd = found;
                              chosenPack = found.packs.first;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: chosenPack.label,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'Pack',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: chosenProd.packs
                            .map((pk) => DropdownMenuItem(
                                  value: pk.label,
                                  child: Text(
                                    '${pk.label} (${TemplateEngine.formatMoney(pk.effectivePriceFor(pricingTier, quantity: qty))})',
                                  ),
                                ))
                            .toList(),
                        onChanged: (lbl) {
                          final found = chosenProd.packs
                              .where((x) => x.label == lbl)
                              .firstOrNull;
                          if (found != null) setDlg(() => chosenPack = found);
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Qty: '),
                          IconButton(
                            onPressed:
                                qty > 1 ? () => setDlg(() => qty--) : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('$qty',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          IconButton(
                            onPressed: () => setDlg(() => qty++),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx),
                      child: Text(s.t('cancel')),
                    ),
                    FilledButton(
                      onPressed: () {
                        final unitPrice = chosenPack.effectivePriceFor(
                          pricingTier,
                          quantity: qty,
                        );
                        setModal(() {
                          items.add(OrderItem(
                            productId: chosenProd.id,
                            productName: chosenProd.name,
                            packLabel: chosenPack.label,
                            unitPrice: unitPrice,
                            packDeliveryCharge: chosenPack.deliveryCharge,
                            quantity: qty,
                            hsnCode: chosenProd.hsnCode,
                            gstPercent: chosenProd.gstPercent,
                            gstInclusive: chosenProd.gstInclusive,
                          ));
                        });
                        Navigator.pop(dCtx);
                      },
                      child: Text(s.t('add')),
                    ),
                  ],
                ),
              ),
            );
          }

          return Padding(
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          existing == null
                              ? _newButtonLabel(s)
                              : '${s.t("edit")} ${existing.displayDocNumber}',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: docDate,
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setModal(() => docDate = picked);
                        },
                        icon: const Icon(Icons.calendar_today, size: 15),
                        label: Text(DateFormat('dd MMM yy').format(docDate)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (customers.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue:
                          customers.any((c) => c.id == customerId)
                              ? customerId
                              : null,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: s.t('tile_customers'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: customers
                          .map((c) => DropdownMenuItem(
                                value: c.id,
                                child: Text('${c.name} (${c.phone})',
                                    overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (id) {
                        final c =
                            customers.where((x) => x.id == id).firstOrNull;
                        if (c == null) return;
                        setModal(() {
                          customerId = c.id;
                          nameCtrl.text = c.name;
                          phoneCtrl.text = c.phone;
                          addrCtrl.text = c.address;
                          pinCtrl.text = c.pincode;
                          distCtrl.text = c.district;
                          gstinCtrl.text = c.customerGstin;
                          posCtrl.text = c.state.isNotEmpty
                              ? c.state
                              : prof.businessState;
                          pricingTier = c.priceTier;
                          recomputeTierPrices();
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('customer_name'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: s.t('whatsapp_number'),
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
                    decoration: InputDecoration(
                      labelText: s.t('delivery_address'),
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
                          controller: gstinCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: 'Customer GSTIN',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: pricingTier,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('pricing_tier'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: [
                            DropdownMenuItem(
                                value: 'retail',
                                child: Text(s.t('tier_retail'))),
                            DropdownMenuItem(
                                value: 'wholesale',
                                child: Text(s.t('tier_wholesale'))),
                            DropdownMenuItem(
                                value: 'distributor',
                                child: Text(s.t('tier_distributor'))),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setModal(() {
                              pricingTier = v;
                              recomputeTierPrices();
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  if (widget.docType == SaleDocumentModel.typeDeliveryChallan) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: vehicleCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: s.t('vehicle_no_label'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: transporterCtrl,
                            decoration: InputDecoration(
                              labelText: s.t('transporter_label'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: hidePriceOnChallan,
                      title: Text(s.t('hide_price_challan'),
                          style: const TextStyle(fontSize: 12.5)),
                      onChanged: (v) =>
                          setModal(() => hidePriceOnChallan = v),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.t('select_items')} (${items.length})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: addProductDialog,
                        icon: const Icon(Icons.add, size: 17),
                        label: Text(s.t('add_item')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text('Add at least one item',
                          textAlign: TextAlign.center),
                    )
                  else
                    ...items.asMap().entries.map((e) {
                      final it = e.value;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          title: Text('${it.productName} (${it.packLabel})',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text(
                              '${TemplateEngine.formatMoney(it.unitPrice)} × ${it.quantity} = ${TemplateEngine.formatMoney(it.lineSubtotal)}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red, size: 18),
                            onPressed: () =>
                                setModal(() => items.removeAt(e.key)),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: discCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('discount_percent'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: delCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('override_delivery'),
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
                        child: DropdownButtonFormField<String>(
                          initialValue: status,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: 'Status',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: SaleDocumentModel.statuses
                              .map((st) =>
                                  DropdownMenuItem(value: st, child: Text(st)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModal(() => status = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: dueDate,
                              firstDate: DateTime(2022),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) setModal(() => dueDate = picked);
                          },
                          icon: const Icon(Icons.event, size: 16),
                          label: Text(DateFormat('dd MMM yy').format(dueDate)),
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
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Taxable: ${TemplateEngine.formatMoney(breakdown.taxableTotal)} · GST: ${TemplateEngine.formatMoney(breakdown.taxTotal)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          TemplateEngine.formatMoney(breakdown.total),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(prof.primaryColorHex),
                          ),
                        ),
                      ],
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
                                  if (nameCtrl.text.trim().isEmpty ||
                                      items.isEmpty) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      'Enter customer name & add items',
                                      isError: true,
                                    );
                                    return;
                                  }
                                  if (AccountingService.isDateLocked(
                                      docDate, prof.lockedPeriodMonth)) {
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
                                    final doc = SaleDocumentModel(
                                      id: existing?.id ?? '',
                                      docNumber: existing?.docNumber ?? '',
                                      docType: widget.docType,
                                      customerId: customerId,
                                      customerName: nameCtrl.text.trim(),
                                      phone: phoneCtrl.text.trim(),
                                      address: addrCtrl.text.trim(),
                                      pincode: pinCtrl.text.trim(),
                                      district: distCtrl.text.trim(),
                                      customerGstin:
                                          gstinCtrl.text.trim().toUpperCase(),
                                      placeOfSupply: posCtrl.text.trim(),
                                      isInterState: isInterState,
                                      pricingTier: pricingTier,
                                      items: items,
                                      subtotal: breakdown.subtotal,
                                      taxableSubtotal:
                                          breakdown.taxableTotal,
                                      totalTax: breakdown.taxTotal,
                                      discountPercent:
                                          breakdown.discountPercent,
                                      discountAmount: breakdown.discountAmount,
                                      deliveryCharge: breakdown.deliveryCharge,
                                      totalAmount: breakdown.total,
                                      docDate: docDate,
                                      dueDate: dueDate,
                                      status: status,
                                      stockDeducted:
                                          existing?.stockDeducted ?? false,
                                      stockDeductedItems:
                                          existing?.stockDeductedItems ??
                                              const [],
                                      sourceDocId: existing?.sourceDocId ?? '',
                                      sourceDocType:
                                          existing?.sourceDocType ?? '',
                                      sourceDocNumber:
                                          existing?.sourceDocNumber ?? '',
                                      convertedToDocId:
                                          existing?.convertedToDocId ?? '',
                                      convertedToDocNumber:
                                          existing?.convertedToDocNumber ?? '',
                                      convertedToType:
                                          existing?.convertedToType ?? '',
                                      vehicleNumber: vehicleCtrl.text.trim(),
                                      transporterName:
                                          transporterCtrl.text.trim(),
                                      hidePriceOnChallan: hidePriceOnChallan,
                                      notes: notesCtrl.text.trim(),
                                      createdAt:
                                          existing?.createdAt ?? DateTime.now(),
                                    );
                                    await widget.service
                                        .saveSaleDocumentWithStock(
                                      doc: doc,
                                      autoDeductEnabled: prof
                                          .autoDeductStockOnOrderConfirm,
                                      profile: prof,
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                        context,
                                        'Saved ${widget.docType.replaceAll("_", " ")}',
                                      );
                                    }
                                  } catch (_) {
                                    setModal(() => saving = false);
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

  Future<void> _convertDocument(
    SaleDocumentModel doc,
    String action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (action == 'invoice') {
        await widget.service.convertSaleDocumentToOrder(
          source: doc,
          profile: widget.profile,
          autoDeductStock: widget.profile.autoDeductStockOnOrderConfirm,
        );
      } else {
        await widget.service.convertSaleDocumentToSaleDocument(
          source: doc,
          targetDocType: action,
          profile: widget.profile,
          autoDeductStock: widget.profile.autoDeductStockOnOrderConfirm,
        );
      }
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${doc.displayDocNumber} converted!',
        );
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, widget.s.t('action_failed'),
            isError: true);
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

    return StreamBuilder<List<SaleDocumentModel>>(
      stream: widget.service.watchSaleDocuments(docType: widget.docType),
      builder: (context, docSnap) {
        final docs = docSnap.data ?? [];
        return StreamBuilder<List<CustomerModel>>(
          stream: widget.service.watchCustomers(),
          builder: (context, custSnap) {
            final customers = custSnap.data ?? [];
            final filtered = docs.where((d) {
              if (!_dateFilter.matches(d.docDate)) {
                return false;
              }
              if (_statusFilter != 'all' && d.status != _statusFilter) {
                return false;
              }
              if (_search.isNotEmpty) {
                final q = _search.toLowerCase();
                return d.displayDocNumber.toLowerCase().contains(q) ||
                    d.customerName.toLowerCase().contains(q) ||
                    d.phone.toLowerCase().contains(q) ||
                    d.itemsSummary.toLowerCase().contains(q);
              }
              return true;
            }).toList();

            final totalValue =
                filtered.fold<double>(0, (sum, d) => sum + d.totalAmount);

            final body = Column(
              children: [
                CompactHeaderBar(
                  line1Left: Text(
                    '${_titleLabel(s)} (${filtered.length}) · ${TemplateEngine.formatMoney(totalValue)}',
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
                              .buildSaleDocumentsRegisterPdf(
                            docType: widget.docType,
                            docs: filtered,
                            profile: widget.profile,
                          );
                          if (!context.mounted) return;
                          await FileExportBridge.presentPdfActions(
                            context,
                            bytes: bytes,
                            filename:
                                '${widget.docType}_${DateTime.now().millisecondsSinceEpoch}.pdf',
                            title: _titleLabel(s),
                            s: s,
                          );
                        } else if (choice == 'xlsx') {
                          final bytes =
                              ExcelExportService.buildSaleDocumentsXlsx(
                            docType: widget.docType,
                            docs: filtered,
                          );
                          await FileExportBridge.saveOrShareExport(
                            context,
                            bytes: bytes,
                            filename:
                                '${widget.docType}_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                            mimeType: FileExportBridge.xlsxMime,
                            title: _titleLabel(s),
                            s: s,
                          );
                        }
                      },
                    ),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: () => _openEditor(customers: customers),
                      icon: const Icon(Icons.add, size: 16),
                      label: CompactButtonStyles.singleLineLabel(
                          _newButtonLabel(s)),
                    ),
                  ],
                  searchField: CompactSearchField(
                    controller: _searchCtrl,
                    hintText: s.isMl
                        ? 'നമ്പർ, കസ്റ്റമർ, ഐറ്റം...'
                        : 'Search doc no, customer, item...',
                    hasText: _search.isNotEmpty,
                    onChanged: (v) => setState(() => _search = v.trim()),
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
                        onChanged: (sel) => setState(() => _dateFilter = sel),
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
                          ...SaleDocumentModel.statuses.map(
                            (st) => DropdownMenuItem(value: st, child: Text(st)),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _statusFilter = v);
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
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.black12),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'No ${_titleLabel(s)} yet',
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
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final d = filtered[i];
                                final converted = d.status == 'Converted';
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side:
                                        const BorderSide(color: Colors.black12),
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
                                                '${d.displayDocNumber} · ${d.customerName}',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14),
                                              ),
                                            ),
                                            Text(
                                              TemplateEngine.formatMoney(
                                                  d.totalAmount),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                                color: primary,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${df.format(d.docDate)} · ${d.status} · ${d.items.length} item(s)${d.vehicleNumber.isNotEmpty ? " · Veh: ${d.vehicleNumber}" : ""}',
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: Colors.grey.shade700),
                                        ),
                                        if (d.sourceDocNumber.isNotEmpty ||
                                            d.convertedToDocNumber.isNotEmpty ||
                                            d.stockDeducted) ...[
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              if (d.sourceDocNumber.isNotEmpty)
                                                _badge(
                                                    'From ${d.sourceDocNumber}',
                                                    Colors.blueGrey.shade700),
                                              if (d.stockDeducted)
                                                _badge(
                                                    s.t('stock_deducted_badge'),
                                                    Colors.teal.shade700),
                                              if (d.convertedToDocNumber
                                                  .isNotEmpty)
                                                _badge(
                                                    '-> ${d.convertedToDocNumber}',
                                                    Colors.green.shade700),
                                            ],
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            OutlinedButton.icon(
                                              style:
                                                  CompactButtonStyles.outlined(
                                                      fg: primary),
                                              onPressed: () async {
                                                final bytes =
                                                    await PdfDocumentService
                                                        .buildSaleDocumentPdf(
                                                  doc: d,
                                                  profile: widget.profile,
                                                );
                                                if (!context.mounted) return;
                                                await FileExportBridge
                                                    .presentPdfActions(
                                                  context,
                                                  bytes: bytes,
                                                  filename:
                                                      '${d.displayDocNumber}.pdf',
                                                  title: d.displayDocNumber,
                                                  s: s,
                                                );
                                              },
                                              icon: const Icon(
                                                  Icons.picture_as_pdf_outlined,
                                                  size: 15),
                                              label: CompactButtonStyles
                                                  .singleLineLabel('PDF'),
                                            ),
                                            OutlinedButton.icon(
                                              style:
                                                  CompactButtonStyles.outlined(
                                                      fg: const Color(
                                                          0xFF15803D)),
                                              onPressed: () {
                                                final upiUri = d.isProforma
                                                    ? widget.profile.buildUpiUri(
                                                        amount: d.totalAmount,
                                                        note:
                                                            'Proforma ${d.displayDocNumber}',
                                                        trRef:
                                                            d.displayDocNumber,
                                                      )
                                                    : '';
                                                final upiBlock = upiUri
                                                        .isNotEmpty
                                                    ? '\n\n*UPI ID:* ${widget.profile.upiId.trim()}\n*Pay via UPI:* $upiUri'
                                                    : '';
                                                final fallbackMsg =
                                                    '*${_titleLabel(s)} (${d.displayDocNumber})*\n'
                                                    'Party: ${d.customerName}\n'
                                                    'Date: ${df.format(d.docDate)}\n'
                                                    'Items: ${d.itemsSummary}\n'
                                                    '*Total: ${TemplateEngine.formatMoney(d.totalAmount)}*\n'
                                                    '— ${widget.profile.brandName}$upiBlock';
                                                final built = TemplateEngine
                                                    .buildModuleMessage(
                                                  templates: widget.service
                                                      .currentTemplates,
                                                  stage: 'sale_document',
                                                  fallbackBody: fallbackMsg,
                                                  profile: widget.profile,
                                                  products: widget.products,
                                                  totalAmount: d.totalAmount,
                                                  balanceDue: d.isProforma
                                                      ? d.totalAmount
                                                      : 0,
                                                  customerName: d.customerName,
                                                  customerPhone: d.phone,
                                                  invoiceNumber:
                                                      d.displayDocNumber,
                                                  packSummary: d.itemsSummary,
                                                  extraTokens: {
                                                    '{{doc_type}}':
                                                        _titleLabel(s),
                                                    '{{doc_number}}':
                                                        d.displayDocNumber,
                                                    '{{party_name}}':
                                                        d.customerName,
                                                    '{{doc_date}}':
                                                        df.format(d.docDate),
                                                    if (!d.isProforma)
                                                      '{{upi_pay_link}}': '',
                                                  },
                                                );
                                                WhatsAppService
                                                    .sendOrderMessage(
                                                  phone: d.phone,
                                                  message: built.message,
                                                  profile: widget.profile,
                                                  attachPaymentQr:
                                                      built.includePaymentQr &&
                                                          d.isProforma,
                                                  attachBrandLogo:
                                                      built.includeBrandLogo,
                                                  qrAmount: d.totalAmount,
                                                  qrNote:
                                                      'Proforma ${d.displayDocNumber}',
                                                  qrTrRef: d.displayDocNumber,
                                                  logMeta: WhatsAppLogMeta(
                                                    recipientName:
                                                        d.customerName,
                                                    customerId: d.customerId,
                                                    templateId:
                                                        built.template?.id ??
                                                            '',
                                                    templateTitle: built
                                                            .template?.title ??
                                                        _titleLabel(s),
                                                    stage: 'sale_document',
                                                    lang: widget
                                                        .profile.appLanguage,
                                                    mode: 'sale_document',
                                                  ),
                                                );
                                              },
                                              icon: const Icon(
                                                  Icons.chat_outlined,
                                                  size: 15),
                                              label: CompactButtonStyles
                                                  .singleLineLabel(
                                                      s.t('send_whatsapp')),
                                            ),
                                            if (d.isProforma &&
                                                widget.profile.hasAnyPaymentQr)
                                              OutlinedButton.icon(
                                                style: CompactButtonStyles
                                                    .outlined(
                                                        fg: const Color(
                                                            0xFF0F766E)),
                                                onPressed: () {
                                                  showDialog(
                                                    context: context,
                                                    builder: (qCtx) =>
                                                        AlertDialog(
                                                      title: Text(
                                                          '${_titleLabel(s)} · ${d.displayDocNumber}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          )),
                                                      content: PaymentQrCard(
                                                        profile:
                                                            widget.profile,
                                                        s: s,
                                                        amount: d.totalAmount,
                                                        note:
                                                            'Proforma ${d.displayDocNumber}',
                                                        trRef:
                                                            d.displayDocNumber,
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                  qCtx),
                                                          child: Text(
                                                              s.t('close')),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                },
                                                icon: const Icon(
                                                    Icons.qr_code_2_rounded,
                                                    size: 15),
                                                label: CompactButtonStyles
                                                    .singleLineLabel('QR'),
                                              ),
                                            if (!converted) ...[
                                              OutlinedButton.icon(
                                                style: CompactButtonStyles
                                                    .outlined(),
                                                onPressed: () => _openEditor(
                                                  existing: d,
                                                  customers: customers,
                                                ),
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 15),
                                                label: CompactButtonStyles
                                                    .singleLineLabel(
                                                        s.t('edit')),
                                              ),
                                              PopupMenuButton<String>(
                                                onSelected: (act) =>
                                                    _convertDocument(d, act),
                                                itemBuilder: (_) => [
                                                  if (d.isProforma)
                                                    PopupMenuItem(
                                                      value: SaleDocumentModel
                                                          .typeSaleOrder,
                                                      child: Text(s.t(
                                                          'convert_to_sale_order')),
                                                    ),
                                                  if (d.isProforma ||
                                                      d.isSaleOrder)
                                                    PopupMenuItem(
                                                      value: SaleDocumentModel
                                                          .typeDeliveryChallan,
                                                      child: Text(s.t(
                                                          'convert_to_challan')),
                                                    ),
                                                  PopupMenuItem(
                                                    value: 'invoice',
                                                    child: Text(s.t(
                                                        'convert_to_invoice')),
                                                  ),
                                                ],
                                                child: Container(
                                                  height: CompactButtonStyles
                                                      .controlHeight,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 10),
                                                  decoration: BoxDecoration(
                                                    color: primary,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            9),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                          Icons
                                                              .swap_horiz_rounded,
                                                          size: 16,
                                                          color: Colors.white),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        s.t('convert_document'),
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                      const Icon(
                                                          Icons
                                                              .arrow_drop_down,
                                                          size: 16,
                                                          color: Colors.white),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                            IconButton(
                                              tooltip: s.t('delete'),
                                              onPressed: () async {
                                                if (AccountingService
                                                    .isDateLocked(
                                                        d.docDate,
                                                        widget.profile
                                                            .lockedPeriodMonth)) {
                                                  UiHelpers.showFeedback(
                                                      context,
                                                      s.t(
                                                          'period_locked_error'),
                                                      isError: true);
                                                  return;
                                                }
                                                final ok = await UiHelpers
                                                    .confirmDialog(
                                                  context,
                                                  title: s.t('confirm_delete'),
                                                  message:
                                                      'Move ${d.displayDocNumber} to Recycle Bin?',
                                                  confirmLabel: s.t('delete'),
                                                  cancelLabel: s.t('cancel'),
                                                  isDestructive: true,
                                                );
                                                if (!ok) return;
                                                await widget.service
                                                    .softDeleteSaleDocument(
                                                  d,
                                                  autoDeductEnabled: widget
                                                      .profile
                                                      .autoDeductStockOnOrderConfirm,
                                                );
                                              },
                                              icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: Colors.red,
                                                  size: 18),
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
                title: Text(_titleLabel(s)),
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

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
