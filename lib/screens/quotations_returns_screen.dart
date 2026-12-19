import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/manufacturing_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/excel_export_service.dart';
import '../services/excel_import_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class QuotationsReturnsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;
  final int initialTabIndex;
  final String? lockedNoteType; // 'credit_note' | 'debit_note' | null
  final bool hideTabBarWhenLocked;

  const QuotationsReturnsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
    this.initialTabIndex = 0,
    this.lockedNoteType,
    this.hideTabBarWhenLocked = false,
  });

  @override
  State<QuotationsReturnsScreen> createState() =>
      _QuotationsReturnsScreenState();
}

class _QuotationsReturnsScreenState extends State<QuotationsReturnsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final Set<String> _selectedCodIds = {};
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
      vsync: this,
    );
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _openQuotationSheet({
    QuotationModel? existing,
    required List<CustomerModel> customers,
  }) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: existing?.customerName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final pinCtrl = TextEditingController(text: existing?.pincode ?? '');
    final distCtrl = TextEditingController(text: existing?.district ?? '');
    final gstinCtrl = TextEditingController(text: existing?.customerGstin ?? '');
    final posCtrl = TextEditingController(
      text: existing?.placeOfSupply.isNotEmpty == true
          ? existing!.placeOfSupply
          : widget.profile.businessState,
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
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    String pricingTier = existing?.pricingTier ?? 'retail';
    String status = existing?.status ?? 'Draft';
    DateTime validUntil =
        existing?.validUntil ?? DateTime.now().add(const Duration(days: 7));
    final items = <OrderItem>[...(existing?.items ?? const [])];
    bool saving = false;

    void recomputeTierPrices() {
      for (int i = 0; i < items.length; i++) {
        final it = items[i];
        final prod = widget.products.where((p) => p.id == it.productId).firstOrNull;
        if (prod == null) continue;
        final pk = prod.packs
            .where((x) => x.label.trim().toLowerCase() == it.packLabel.trim().toLowerCase())
            .firstOrNull;
        if (pk == null) continue;
        final nextPrice = pk.effectivePriceFor(pricingTier, quantity: it.quantity);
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
              widget.profile.businessState.trim().isNotEmpty &&
              posCtrl.text.trim().toLowerCase() !=
                  widget.profile.businessState.trim().toLowerCase();
          final breakdown = DeliveryCalculator.calculate(
            items: items,
            rules: widget.rules,
            manualDeliveryOverride: delCtrl.text.trim().isNotEmpty
                ? double.tryParse(delCtrl.text.trim())
                : null,
            discountPercent: double.tryParse(discCtrl.text.trim()),
          );

          Future<void> addProductDialog() async {
            final activeProducts =
                widget.products.where((p) => p.active && p.packs.isNotEmpty).toList();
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
                                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: (id) {
                          final found = activeProducts.where((p) => p.id == id).firstOrNull;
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
                          final found =
                              chosenProd.packs.where((x) => x.label == lbl).firstOrNull;
                          if (found != null) setDlg(() => chosenPack = found);
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Text('Qty: '),
                          IconButton(
                            onPressed: qty > 1 ? () => setDlg(() => qty--) : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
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
                  Text(
                    existing == null ? s.t('new_quotation') : s.t('edit_quotation'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  if (customers.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: null,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: s.t('tile_customers'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: customers
                          .map((c) => DropdownMenuItem(
                                value: c.id,
                                child: Text('${c.name} (${c.phone})'),
                              ))
                          .toList(),
                      onChanged: (cid) {
                        final c = customers.where((x) => x.id == cid).firstOrNull;
                        if (c == null) return;
                        setModal(() {
                          nameCtrl.text = c.name;
                          phoneCtrl.text = c.phone;
                          addrCtrl.text = c.address;
                          pinCtrl.text = c.pincode;
                          distCtrl.text = c.district;
                          gstinCtrl.text = c.customerGstin;
                          pricingTier = c.priceTier;
                          if (c.state.isNotEmpty) posCtrl.text = c.state;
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
                            labelText: s.t('phone'),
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
                          initialValue: pricingTier,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('pricing_tier'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: [
                            DropdownMenuItem(value: 'retail', child: Text(s.t('tier_retail'))),
                            DropdownMenuItem(value: 'wholesale', child: Text(s.t('tier_wholesale'))),
                            DropdownMenuItem(value: 'distributor', child: Text(s.t('tier_distributor'))),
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
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: status,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('status'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: QuotationModel.statuses
                              .map((st) => DropdownMenuItem(value: st, child: Text(st)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModal(() => status = v);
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
                          controller: gstinCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: s.t('customer_gstin'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: posCtrl,
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Place of Supply',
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
                      labelText: s.t('address'),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Items (${items.length})',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      OutlinedButton.icon(
                        onPressed: addProductDialog,
                        icon: const Icon(Icons.add, size: 16),
                        label: Text(s.t('add_item')),
                      ),
                    ],
                  ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ...items.asMap().entries.map((e) {
                      final idx = e.key;
                      final it = e.value;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${it.productName} (${it.packLabel})',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        subtitle: Text(
                          '${it.quantity} × ${TemplateEngine.formatMoney(it.unitPrice)} = ${TemplateEngine.formatMoney(it.lineSubtotal)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                          onPressed: () => setModal(() => items.removeAt(idx)),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: discCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Discount %',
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
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Delivery Override',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: validUntil,
                              firstDate: DateTime.now().subtract(const Duration(days: 30)),
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) setModal(() => validUntil = picked);
                          },
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: s.t('valid_until'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(DateFormat('dd MMM yy').format(validUntil),
                                style: const TextStyle(fontSize: 12)),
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
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Tax: ${TemplateEngine.formatMoney(breakdown.taxTotal)}',
                            style: const TextStyle(fontSize: 12)),
                        Text(
                          'Total: ${TemplateEngine.formatMoney(breakdown.total)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (saving) return;
                            if (nameCtrl.text.trim().isEmpty || items.isEmpty) {
                              UiHelpers.showFeedback(
                                  ctx, s.t('fill_required_fields'),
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
                              final pinText = pinCtrl.text.trim();
                              final resolvedPos = posCtrl.text.trim().isNotEmpty
                                  ? posCtrl.text.trim()
                                  : ((pinText.length == 6
                                          ? (await PincodeService.lookup(
                                                  pinText))
                                              ?.state
                                          : null) ??
                                      widget.profile.businessState);
                              final resolvedQuoteNo =
                                  (existing?.quoteNumber ?? '').trim().isNotEmpty
                                      ? existing!.quoteNumber
                                      : await widget.service
                                          .allocateNextDocumentNumber(
                                          VoucherTypeKey.quotation,
                                          widget.profile,
                                          date: DateTime.now(),
                                        );
                              final q = QuotationModel(
                                id: existing?.id ?? '',
                                quoteNumber: resolvedQuoteNo,
                                customerName: nameCtrl.text.trim(),
                                phone: phoneCtrl.text.trim(),
                                address: addrCtrl.text.trim(),
                                pincode: pinText,
                                district: distCtrl.text.trim(),
                                customerGstin: gstinCtrl.text.trim().toUpperCase(),
                                placeOfSupply: resolvedPos,
                                isInterState: isInterState,
                                pricingTier: pricingTier,
                                items: breakdown.resolvedItems,
                                subtotal: breakdown.subtotal,
                                taxableSubtotal: breakdown.taxableTotal,
                                totalTax: breakdown.taxTotal,
                                discountPercent: breakdown.discountPercent,
                                discountAmount: breakdown.discountAmount,
                                deliveryCharge: breakdown.deliveryCharge,
                                totalAmount: breakdown.total,
                                validUntil: validUntil,
                                status: status,
                                convertedOrderId: existing?.convertedOrderId ?? '',
                                notes: notesCtrl.text.trim(),
                                createdAt: existing?.createdAt ?? DateTime.now(),
                              );
                              await widget.service.saveQuotation(q);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                UiHelpers.showFeedback(context, s.t('quotation_saved'));
                              }
                            } catch (_) {
                              if (mounted) {
                                UiHelpers.showFeedback(context, s.t('action_failed'),
                                    isError: true);
                              }
                            } finally {
                              if (ctx.mounted) setModal(() => saving = false);
                            }
                          },
                    child: UiHelpers.savingButtonChild(
                      saving,
                      s.t('save'),
                      spinnerColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openNoteSheet({
    required String noteType,
    required List<CashAccount> accounts,
    required List<PurchaseModel> purchases,
    required List<RawMaterialModel> rawMaterials,
  }) async {
    final s = widget.s;
    final isCredit = noteType == 'credit_note';
    final partyCtrl = TextEditingController();
    final gstinCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final posCtrl = TextEditingController(text: widget.profile.businessState);
    final qtyCtrl = TextEditingController(text: '1');
    final rateCtrl = TextEditingController(text: '0');
    final gstCtrl = TextEditingController(text: '5');
    final notesCtrl = TextEditingController();

    String reason = isCredit ? 'Sales Return' : 'Purchase Return';
    bool restoreToStock = true;
    bool settledViaCash = true;
    String accountId = accounts.any((a) => a.id == 'acc_bank')
        ? 'acc_bank'
        : (accounts.isNotEmpty ? accounts.first.id : 'acc_bank');
    String paymentMode = 'Bank Transfer';
    DateTime noteDate = DateTime.now();

    OrderModel? linkedOrder;
    PurchaseModel? linkedPurchase;
    ProductModel? chosenProd = widget.products.isNotEmpty ? widget.products.first : null;
    ProductPack? chosenPack =
        chosenProd != null && chosenProd.packs.isNotEmpty ? chosenProd.packs.first : null;
    RawMaterialModel? chosenMat =
        rawMaterials.isNotEmpty ? rawMaterials.first : null;
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
          final rate = double.tryParse(rateCtrl.text.trim()) ?? 0;
          final gstPct = double.tryParse(gstCtrl.text.trim()) ?? 0;
          final taxable = ((qty * rate) * 100).roundToDouble() / 100.0;
          final tax = ((taxable * (gstPct / 100.0)) * 100).roundToDouble() / 100.0;
          final total = ((taxable + tax) * 100).roundToDouble() / 100.0;
          final isInterState = posCtrl.text.trim().isNotEmpty &&
              widget.profile.businessState.trim().isNotEmpty &&
              posCtrl.text.trim().toLowerCase() !=
                  widget.profile.businessState.trim().toLowerCase();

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
                  Text(
                    isCredit ? s.t('new_credit_note') : s.t('new_debit_note'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  if (isCredit && widget.orders.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: linkedOrder?.id,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: 'Link Order (Optional)',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: widget.orders
                          .where((o) => !o.isDeleted)
                          .take(40)
                          .map((o) => DropdownMenuItem(
                                value: o.id,
                                child: Text('${o.displayInvoiceNumber} · ${o.customerName}'),
                              ))
                          .toList(),
                      onChanged: (oid) {
                        final ord = widget.orders.where((o) => o.id == oid).firstOrNull;
                        if (ord == null) return;
                        setModal(() {
                          linkedOrder = ord;
                          partyCtrl.text = ord.customerName;
                          gstinCtrl.text = ord.customerGstin;
                          refCtrl.text = ord.displayInvoiceNumber;
                          if (ord.placeOfSupply.isNotEmpty) {
                            posCtrl.text = ord.placeOfSupply;
                          }
                          if (ord.items.isNotEmpty) {
                            final first = ord.items.first;
                            final matchedP = widget.products
                                .where((p) => p.id == first.productId)
                                .firstOrNull;
                            if (matchedP != null) {
                              chosenProd = matchedP;
                              chosenPack = matchedP.packs
                                  .where((x) => x.label == first.packLabel)
                                  .firstOrNull ??
                                  (matchedP.packs.isNotEmpty ? matchedP.packs.first : null);
                            }
                            qtyCtrl.text = '${first.quantity}';
                            rateCtrl.text = first.unitPrice.toStringAsFixed(2);
                            gstCtrl.text = first.gstPercent.toStringAsFixed(0);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                  ] else if (!isCredit && purchases.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: linkedPurchase?.id,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: 'Link Purchase Bill (Optional)',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: purchases
                          .where((p) => !p.isDeleted)
                          .take(40)
                          .map((p) => DropdownMenuItem(
                                value: p.id,
                                child: Text('${p.billNumber} · ${p.supplierName}'),
                              ))
                          .toList(),
                      onChanged: (pid) {
                        final pur = purchases.where((p) => p.id == pid).firstOrNull;
                        if (pur == null) return;
                        setModal(() {
                          linkedPurchase = pur;
                          partyCtrl.text = pur.supplierName;
                          gstinCtrl.text = pur.supplierGstin;
                          refCtrl.text = pur.billNumber;
                          if (pur.placeOfSupply.isNotEmpty) {
                            posCtrl.text = pur.placeOfSupply;
                          }
                          if (pur.items.isNotEmpty) {
                            final first = pur.items.first;
                            chosenMat = rawMaterials
                                .where((m) => m.id == first.rawMaterialId)
                                .firstOrNull;
                            qtyCtrl.text = first.qty.toStringAsFixed(1);
                            rateCtrl.text = first.rate.toStringAsFixed(2);
                            gstCtrl.text = first.gstPercent.toStringAsFixed(0);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: partyCtrl,
                          decoration: InputDecoration(
                            labelText: isCredit ? s.t('customer_name') : 'Supplier Name',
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
                            labelText: 'Party GSTIN',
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
                          initialValue: reason,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('note_reason'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: CreditDebitNoteModel.reasons
                              .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModal(() => reason = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: noteDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now().add(const Duration(days: 30)),
                            );
                            if (d != null) setModal(() => noteDate = d);
                          },
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: s.t('date'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(DateFormat('dd MMM yyyy').format(noteDate),
                                style: const TextStyle(fontSize: 12.5)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (isCredit && widget.products.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: chosenProd?.id,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('tile_products'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: widget.products
                                .map((p) => DropdownMenuItem(
                                      value: p.id,
                                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (id) {
                              final p = widget.products.where((x) => x.id == id).firstOrNull;
                              if (p != null) {
                                setModal(() {
                                  chosenProd = p;
                                  chosenPack = p.packs.isNotEmpty ? p.packs.first : null;
                                  if (chosenPack != null) {
                                    rateCtrl.text = chosenPack!.price.toStringAsFixed(2);
                                  }
                                  gstCtrl.text = p.gstPercent.toStringAsFixed(0);
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (chosenProd != null && chosenProd!.packs.isNotEmpty)
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: chosenPack?.label,
                              isDense: true,
                              decoration: InputDecoration(
                                labelText: 'Pack',
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              items: chosenProd!.packs
                                  .map((pk) => DropdownMenuItem(
                                        value: pk.label,
                                        child: Text(pk.label),
                                      ))
                                  .toList(),
                              onChanged: (lbl) {
                                final pk = chosenProd!.packs
                                    .where((x) => x.label == lbl)
                                    .firstOrNull;
                                if (pk != null) {
                                  setModal(() {
                                    chosenPack = pk;
                                    rateCtrl.text = pk.price.toStringAsFixed(2);
                                  });
                                }
                              },
                            ),
                          ),
                      ],
                    )
                  else if (!isCredit && rawMaterials.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: chosenMat?.id,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText: s.t('tile_raw_materials'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: rawMaterials
                          .map((m) => DropdownMenuItem(
                                value: m.id,
                                child: Text('${m.name} (${m.unit})'),
                              ))
                          .toList(),
                      onChanged: (id) {
                        final mat = rawMaterials.where((x) => x.id == id).firstOrNull;
                        if (mat != null) {
                          setModal(() {
                            chosenMat = mat;
                            rateCtrl.text = mat.weightedAvgCost.toStringAsFixed(2);
                          });
                        }
                      },
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Qty',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: rateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'Taxable Rate',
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
                          controller: gstCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setModal(() {}),
                          decoration: InputDecoration(
                            labelText: 'GST %',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.t('restore_to_stock'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    value: restoreToStock,
                    onChanged: (v) => setModal(() => restoreToStock = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      settledViaCash ? s.t('settled_via_cash') : s.t('adjusted_in_ledger'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    value: settledViaCash,
                    onChanged: (v) => setModal(() => settledViaCash = v),
                  ),
                  if (settledViaCash && accounts.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: accountId,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('account'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: accounts
                                .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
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
                              labelText: 'Mode',
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: OrderModel.paymentModes
                                .where((m) => m != 'Promotion')
                                .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModal(() => paymentMode = v);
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
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Taxable: ${TemplateEngine.formatMoney(taxable)}  |  GST: ${TemplateEngine.formatMoney(tax)}',
                            style: const TextStyle(fontSize: 12)),
                        Text(
                          TemplateEngine.formatMoney(total),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (AccountingService.isDateLocked(
                                noteDate, widget.profile.lockedPeriodMonth)) {
                              UiHelpers.showFeedback(
                                  ctx, s.t('period_locked_error'),
                                  isError: true);
                              return;
                            }
                            if (saving) return;
                            if (partyCtrl.text.trim().isEmpty || total <= 0) {
                              UiHelpers.showFeedback(
                                  ctx, s.t('fill_required_fields'),
                                  isError: true);
                              return;
                            }
                            setModal(() => saving = true);
                            try {
                              final halfTax = ((tax / 2) * 100).roundToDouble() / 100.0;
                              final item = NoteReturnItem(
                                itemId: isCredit
                                    ? (chosenProd?.id ?? '')
                                    : (chosenMat?.id ?? ''),
                                itemName: isCredit
                                    ? (chosenProd?.name ?? reason)
                                    : (chosenMat?.name ?? reason),
                                packLabel: isCredit ? (chosenPack?.label ?? '') : '',
                                qty: qty,
                                unit: isCredit ? 'packs' : (chosenMat?.unit ?? 'kg'),
                                rate: rate,
                                gstPercent: gstPct,
                                taxableAmount: taxable,
                                taxAmount: tax,
                                restoreToStock: restoreToStock,
                              );
                              final note = CreditDebitNoteModel(
                                id: '',
                                noteNumber: '',
                                noteType: noteType,
                                referenceId: isCredit
                                    ? (linkedOrder?.id ?? '')
                                    : (linkedPurchase?.id ?? ''),
                                referenceNumber: refCtrl.text.trim(),
                                partyName: partyCtrl.text.trim(),
                                partyGstin: gstinCtrl.text.trim().toUpperCase(),
                                placeOfSupply: posCtrl.text.trim(),
                                isInterState: isInterState,
                                reason: reason,
                                items: [item],
                                subtotalTaxable: taxable,
                                cgstTotal: isInterState ? 0 : halfTax,
                                sgstTotal: isInterState ? 0 : ((tax - halfTax) * 100).roundToDouble() / 100.0,
                                igstTotal: isInterState ? tax : 0,
                                totalTax: tax,
                                totalAmount: total,
                                settledViaCash: settledViaCash,
                                accountId: accountId,
                                paymentMode: paymentMode,
                                date: noteDate,
                                notes: notesCtrl.text.trim(),
                                createdAt: DateTime.now(),
                              );
                              await widget.service.saveCreditDebitNoteWithStock(note);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                UiHelpers.showFeedback(context, s.t('note_saved'));
                              }
                            } catch (_) {
                              if (mounted) {
                                UiHelpers.showFeedback(context, s.t('action_failed'),
                                    isError: true);
                              }
                            } finally {
                              if (ctx.mounted) setModal(() => saving = false);
                            }
                          },
                    child: UiHelpers.savingButtonChild(
                      saving,
                      s.t('save'),
                      spinnerColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openMarkRtoDialog() async {
    final s = widget.s;
    final candidates = widget.orders
        .where((o) => !o.isDeleted && !o.isRto && o.status != 'Cancelled')
        .toList();
    if (candidates.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_orders_found'));
      return;
    }
    OrderModel chosen = candidates.first;
    final lossCtrl = TextEditingController(text: '120');
    bool restoreStock = true;
    bool saving = false;

    await showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDlg) => AlertDialog(
          title: Text(s.t('mark_order_rto')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: chosen.id,
                isDense: true,
                decoration: InputDecoration(
                  labelText: s.t('tile_orders'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                items: candidates
                    .take(50)
                    .map((o) => DropdownMenuItem(
                          value: o.id,
                          child: Text(
                            '${o.displayInvoiceNumber} · ${o.customerName} (${TemplateEngine.formatMoney(o.totalAmount)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (oid) {
                  final found = candidates.where((o) => o.id == oid).firstOrNull;
                  if (found != null) setDlg(() => chosen = found);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: lossCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.t('rto_freight_loss'),
                  prefixText: '₹',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(s.t('restore_to_stock'),
                    style: const TextStyle(fontSize: 13)),
                value: restoreStock,
                onChanged: (v) => setDlg(() => restoreStock = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dCtx),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (saving) return;
                      if (AccountingService.isDateLocked(
                          chosen.createdAt, widget.profile.lockedPeriodMonth)) {
                        UiHelpers.showFeedback(
                            dCtx, s.t('period_locked_error'),
                            isError: true);
                        return;
                      }
                      setDlg(() => saving = true);
                      try {
                        await widget.service.recordRtoOrder(
                          chosen,
                          rtoLossCharge: double.tryParse(lossCtrl.text.trim()) ?? 0,
                          restoreStock: restoreStock,
                        );
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        if (mounted) {
                          UiHelpers.showFeedback(context, s.t('rto_recorded'));
                        }
                      } catch (_) {
                        if (dCtx.mounted) setDlg(() => saving = false);
                        if (mounted) {
                          UiHelpers.showFeedback(context, s.t('action_failed'),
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
          ],
        ),
      ),
    );
  }

  Future<void> _openCodCsvReconcileDialog() async {
    final s = widget.s;
    final parsed = await ExcelImportService.pickAndParseGenericTable();
    if (parsed == null || !mounted) return;
    final rows = AccountingService.reconcileCodCsvRows(
      table: parsed.table,
      orders: widget.orders,
    );
    if (rows.isEmpty) {
      UiHelpers.showFeedback(context, s.t('excel_no_rows'), isError: true);
      return;
    }

    final matched = rows.where((r) => r.status == 'matched').toList();
    final mismatched = rows.where((r) => r.status == 'amount_mismatch').toList();
    final settled = rows.where((r) => r.status == 'already_settled').toList();
    final unmatched = rows.where((r) => r.status == 'unmatched').toList();

    String mode = 'Bank Transfer';
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setD) => AlertDialog(
          title: Text(
            s.t('cod_csv_reconcile'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          content: SizedBox(
            width: 540,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  parsed.fileName,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _reconcileChip(
                        '${s.t("cod_matched_badge")}: ${matched.length}',
                        Colors.green.shade700),
                    _reconcileChip(
                        '${s.t("cod_mismatch_badge")}: ${mismatched.length}',
                        Colors.orange.shade800),
                    _reconcileChip(
                        '${s.t("cod_settled_badge")}: ${settled.length}',
                        Colors.blueGrey),
                    _reconcileChip(
                        '${s.t("cod_unmatched_badge")}: ${unmatched.length}',
                        Colors.red.shade700),
                  ],
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final color = r.status == 'matched'
                          ? Colors.green.shade700
                          : (r.status == 'amount_mismatch'
                              ? Colors.orange.shade800
                              : (r.status == 'already_settled'
                                  ? Colors.blueGrey
                                  : Colors.red.shade700));
                      final label = r.status == 'matched'
                          ? s.t('cod_matched_badge')
                          : (r.status == 'amount_mismatch'
                              ? s.t('cod_mismatch_badge')
                              : (r.status == 'already_settled'
                                  ? s.t('cod_settled_badge')
                                  : s.t('cod_unmatched_badge')));
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${r.trackingOrRef}${r.matchedOrder != null ? " -> ${r.matchedOrder!.displayInvoiceNumber} (${r.matchedOrder!.customerName})" : ""}',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'CSV: ${TemplateEngine.formatMoney(r.csvAmount)}${r.matchedOrder != null ? " · Order: ${TemplateEngine.formatMoney(r.matchedOrder!.totalAmount)}" : ""}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: Text(
                          label,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: color),
                        ),
                      );
                    },
                  ),
                ),
                if (matched.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: mode,
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('payment_mode'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'Bank Transfer',
                          child: Text('Bank Transfer')),
                      DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                      DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                    ],
                    onChanged: (v) {
                      if (v != null) setD(() => mode = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dCtx),
              child: Text(s.t('cancel')),
            ),
            FilledButton.icon(
              onPressed: busy || matched.isEmpty
                  ? null
                  : () async {
                      if (busy) return;
                      setD(() => busy = true);
                      try {
                        final ordersToSettle = matched
                            .map((r) => r.matchedOrder)
                            .whereType<OrderModel>()
                            .toList();
                        await widget.service.markCodOrdersRemitted(
                          ordersToSettle,
                          paymentMode: mode,
                        );
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        if (mounted) {
                          UiHelpers.showFeedback(
                            context,
                            '${s.t("cod_remitted_done")} (${ordersToSettle.length})',
                          );
                        }
                      } catch (_) {
                        if (dCtx.mounted) setD(() => busy = false);
                        if (mounted) {
                          UiHelpers.showFeedback(
                              context, s.t('action_failed'),
                              isError: true);
                        }
                      }
                    },
              icon: busy
                  ? UiHelpers.buttonSpinner(color: Colors.white)
                  : const Icon(Icons.done_all_rounded, size: 17),
              label:
                  Text('${s.t("settle_matched_cod")} (${matched.length})'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reconcileChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yyyy');

    return StreamBuilder<List<QuotationModel>>(
      stream: widget.service.watchQuotations(),
      builder: (context, quoteSnap) {
        final quotations = quoteSnap.data ?? [];
        return StreamBuilder<List<CreditDebitNoteModel>>(
          stream: widget.service.watchCreditDebitNotes(),
          builder: (context, noteSnap) {
            final notes = noteSnap.data ?? [];
            return StreamBuilder<List<CustomerModel>>(
              stream: widget.service.watchCustomers(),
              builder: (context, custSnap) {
                final customers = custSnap.data ?? [];
                return StreamBuilder<List<CashAccount>>(
                  stream: widget.service.watchCashAccounts(),
                  builder: (context, accSnap) {
                    final accounts = accSnap.data ?? [];
                    return StreamBuilder<List<PurchaseModel>>(
                      stream: widget.service.watchPurchases(),
                      builder: (context, purSnap) {
                        final purchases = purSnap.data ?? [];
                        return StreamBuilder<List<RawMaterialModel>>(
                          stream: widget.service.watchRawMaterials(),
                          builder: (context, matSnap) {
                            final rawMaterials = matSnap.data ?? [];

                            final qLower = _search.toLowerCase();
                            final filteredQuotations = quotations.where((q) {
                              if (!_dateFilter.matches(q.createdAt)) {
                                return false;
                              }
                              if (qLower.isNotEmpty) {
                                return q.displayQuoteNumber
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    q.customerName
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    q.phone.toLowerCase().contains(qLower);
                              }
                              return true;
                            }).toList();

                            final codPending = widget.orders.where((o) {
                              if (o.isDeleted ||
                                  o.isRto ||
                                  o.codRemitted ||
                                  o.paymentMode.trim().toLowerCase() != 'cod' ||
                                  o.balanceDue <= 0) {
                                return false;
                              }
                              if (!_dateFilter.matches(o.createdAt)) {
                                return false;
                              }
                              if (qLower.isNotEmpty) {
                                return o.displayInvoiceNumber
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    o.customerName
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    o.phone.toLowerCase().contains(qLower);
                              }
                              return true;
                            }).toList();

                            final rtoOrders = widget.orders.where((o) {
                              if (o.isDeleted || !o.isRto) return false;
                              if (!_dateFilter.matches(o.createdAt)) {
                                return false;
                              }
                              if (qLower.isNotEmpty) {
                                return o.displayInvoiceNumber
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    o.customerName
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    o.phone.toLowerCase().contains(qLower);
                              }
                              return true;
                            }).toList();

                            final rawVisibleNotes = widget.lockedNoteType == null
                                ? notes
                                : notes
                                    .where((n) =>
                                        n.noteType == widget.lockedNoteType)
                                    .toList();
                            final visibleNotes = rawVisibleNotes.where((n) {
                              if (!_dateFilter.matches(n.date)) return false;
                              if (qLower.isNotEmpty) {
                                return n.noteNumber
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    n.partyName
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    n.reason.toLowerCase().contains(qLower) ||
                                    n.referenceNumber
                                        .toLowerCase()
                                        .contains(qLower);
                              }
                              return true;
                            }).toList();

                            final focusedTitle = widget.lockedNoteType ==
                                    'credit_note'
                                ? '${s.t("tile_sale_return")} (${visibleNotes.length})'
                                : (widget.lockedNoteType == 'debit_note'
                                    ? '${s.t("tile_purchase_return")} (${visibleNotes.length})'
                                    : '${s.t("tile_estimate_quotation")} (${filteredQuotations.length})');

                            final body = Column(
                              children: [
                                Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    border: Border(
                                      bottom: BorderSide(
                                          color: Color(0x14000000), width: 1),
                                    ),
                                  ),
                                  padding: EdgeInsets.fromLTRB(
                                      widget.hideTabBarWhenLocked ? 12 : 0,
                                      widget.hideTabBarWhenLocked ? 6 : 0,
                                      12,
                                      widget.hideTabBarWhenLocked ? 6 : 0),
                                  child: Row(
                                    children: [
                                      if (widget.hideTabBarWhenLocked)
                                        Expanded(
                                          child: Text(
                                            focusedTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        )
                                      else
                                        Expanded(
                                          child: SizedBox(
                                            height: 40,
                                            child: TabBar(
                                              controller: _tabCtrl,
                                              isScrollable: true,
                                              tabAlignment: TabAlignment.start,
                                              labelColor: primary,
                                              indicatorColor: primary,
                                              labelStyle: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                              tabs: [
                                                Tab(
                                                    text:
                                                        '${s.t('tab_quotations')} (${filteredQuotations.length})'),
                                                Tab(
                                                    text:
                                                        '${s.t('tab_credit_debit_notes')} (${visibleNotes.length})'),
                                                Tab(
                                                    text:
                                                        '${s.t('tab_cod_rto')} (${codPending.length}/${rtoOrders.length})'),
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
                                            icon:
                                                Icons.picture_as_pdf_outlined,
                                            label: s.t('export_pdf'),
                                          ),
                                        ],
                                        onSelected: (choice) async {
                                          if (choice == 'xlsx') {
                                            final bytes = ExcelExportService
                                                .buildQuotationsAndNotesXlsx(
                                              quotations: filteredQuotations,
                                              notes: visibleNotes,
                                              rtoOrders: rtoOrders,
                                            );
                                            await FileExportBridge
                                                .saveOrShareExport(
                                              context,
                                              bytes: bytes,
                                              filename:
                                                  'quotations_returns_cod_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                                              mimeType:
                                                  FileExportBridge.xlsxMime,
                                              title:
                                                  '${s.t("quotations_returns_title")} · ${s.t("export_excel")}',
                                              s: s,
                                            );
                                          } else if (choice == 'pdf') {
                                            final bytes = await PdfDocumentService
                                                .buildReturnsAndRtoSummaryPdf(
                                              quotations: filteredQuotations,
                                              notes: visibleNotes,
                                              rtoOrders: rtoOrders,
                                              profile: widget.profile,
                                            );
                                            if (!context.mounted) return;
                                            await FileExportBridge
                                                .presentPdfActions(
                                              context,
                                              bytes: bytes,
                                              filename:
                                                  'returns_rto_summary_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                              title:
                                                  '${s.t("quotations_returns_title")} · ${s.t("export_pdf")}',
                                              s: s,
                                            );
                                          }
                                        },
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
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 6, 12, 8),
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
                                          onChanged: (sel) => setState(
                                              () => _dateFilter = sel),
                                          s: s,
                                          primaryColor: primary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: TabBarView(
                                    controller: _tabCtrl,
                                    physics: widget.hideTabBarWhenLocked
                                        ? const NeverScrollableScrollPhysics()
                                        : null,
                                    children: [
                                      // Tab 1: Quotations
                                      ListView(
                                        padding: const EdgeInsets.all(12),
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${filteredQuotations.length} ${s.t('tab_quotations')}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                              ),
                                              FilledButton.icon(
                                                style: CompactButtonStyles
                                                    .filled(primary),
                                                onPressed: () =>
                                                    _openQuotationSheet(
                                                        customers: customers),
                                                icon: const Icon(Icons.add,
                                                    size: 16),
                                                label: CompactButtonStyles
                                                    .singleLineLabel(
                                                        s.t('new_quotation')),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          if (filteredQuotations.isEmpty)
                                            _EmptyCard(
                                              label: s.t('no_quotations_yet'),
                                              hint: CompactDateEmptyHint(
                                                s: s,
                                                selection: _dateFilter,
                                                primaryColor: primary,
                                                onShowAllDates: () => setState(
                                                  () => _dateFilter =
                                                      DateFilterSelection.all,
                                                ),
                                              ),
                                            )
                                          else
                                            ...filteredQuotations.map((q) {
                                              final converted = q.status == 'Converted';
                                              return Card(
                                                margin: const EdgeInsets.only(bottom: 10),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(12),
                                                  side: const BorderSide(color: Colors.black12),
                                                ),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(12),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              '${q.displayQuoteNumber} · ${q.customerName}',
                                                              style: const TextStyle(
                                                                  fontWeight: FontWeight.w800,
                                                                  fontSize: 14),
                                                            ),
                                                          ),
                                                          Text(
                                                            TemplateEngine.formatMoney(q.totalAmount),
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
                                                        '${q.status} · ${q.pricingTier.toUpperCase()} · ${s.t('valid_until')}: ${df.format(q.validUntil)} · ${q.items.length} item(s)',
                                                        style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: Colors.grey.shade700),
                                                      ),
                                                      const SizedBox(height: 8),
                                                      Wrap(
                                                        spacing: 8,
                                                        runSpacing: 6,
                                                        children: [
                                                          OutlinedButton.icon(
                                                            onPressed: () async {
                                                              final bytes = await PdfDocumentService
                                                                  .buildQuotationPdf(
                                                                quotation: q,
                                                                profile: widget.profile,
                                                              );
                                                              if (!context.mounted) return;
                                                              await FileExportBridge
                                                                  .presentPdfActions(
                                                                context,
                                                                bytes: bytes,
                                                                filename:
                                                                    '${q.displayQuoteNumber}.pdf',
                                                                title:
                                                                    q.displayQuoteNumber,
                                                                s: s,
                                                              );
                                                            },
                                                            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                                                            label: Text(s.t('download_quote_pdf')),
                                                          ),
                                                          if (!converted) ...[
                                                            OutlinedButton.icon(
                                                              onPressed: () =>
                                                                  _openQuotationSheet(
                                                                existing: q,
                                                                customers: customers,
                                                              ),
                                                              icon: const Icon(Icons.edit_outlined, size: 16),
                                                              label: Text(s.t('edit')),
                                                            ),
                                                             PopupMenuButton<String>(
                                                              enabled: !_busy,
                                                              onSelected: (act) async {
                                                                if (_busy) return;
                                                                setState(() => _busy = true);
                                                                try {
                                                                  if (act == 'invoice') {
                                                                    await widget.service.convertQuotationToOrder(
                                                                      quotation: q,
                                                                      autoDeductStock: widget.profile.autoDeductStockOnOrderConfirm,
                                                                    );
                                                                  } else {
                                                                    await widget.service.convertQuotationToSaleDocument(
                                                                      quotation: q,
                                                                      targetDocType: act,
                                                                      profile: widget.profile,
                                                                      autoDeductStock: widget.profile.autoDeductStockOnOrderConfirm,
                                                                    );
                                                                  }
                                                                  if (mounted) {
                                                                    UiHelpers.showFeedback(
                                                                      context,
                                                                      s.t('quotation_converted'),
                                                                    );
                                                                  }
                                                                } finally {
                                                                  if (mounted) {
                                                                    setState(() => _busy = false);
                                                                  }
                                                                }
                                                              },
                                                              itemBuilder: (_) => [
                                                                PopupMenuItem(
                                                                  value: SaleDocumentModel.typeProforma,
                                                                  child: Text(s.t('convert_to_proforma')),
                                                                ),
                                                                PopupMenuItem(
                                                                  value: SaleDocumentModel.typeSaleOrder,
                                                                  child: Text(s.t('convert_to_sale_order')),
                                                                ),
                                                                PopupMenuItem(
                                                                  value: SaleDocumentModel.typeDeliveryChallan,
                                                                  child: Text(s.t('convert_to_challan')),
                                                                ),
                                                                PopupMenuItem(
                                                                  value: 'invoice',
                                                                  child: Text(s.t('convert_to_invoice')),
                                                                ),
                                                              ],
                                                              child: Container(
                                                                height: CompactButtonStyles.controlHeight,
                                                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                                                decoration: BoxDecoration(
                                                                  color: primary,
                                                                  borderRadius: BorderRadius.circular(9),
                                                                ),
                                                                child: Row(
                                                                  mainAxisSize: MainAxisSize.min,
                                                                  children: [
                                                                    const Icon(
                                                                      Icons.shopping_cart_checkout_rounded,
                                                                      size: 16,
                                                                      color: Colors.white,
                                                                    ),
                                                                    const SizedBox(width: 5),
                                                                    Text(
                                                                      s.t('convert_document'),
                                                                      style: const TextStyle(
                                                                        fontSize: 12,
                                                                        fontWeight: FontWeight.w700,
                                                                        color: Colors.white,
                                                                      ),
                                                                    ),
                                                                    const Icon(
                                                                      Icons.arrow_drop_down,
                                                                      size: 16,
                                                                      color: Colors.white,
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                          IconButton(
                                                            tooltip: s.t('delete'),
                                                            onPressed: () async {
                                                              final ok = await UiHelpers.confirmDialog(
                                                                context,
                                                                title: s.t('confirm_delete'),
                                                                message: 'Move ${q.displayQuoteNumber} to Recycle Bin?',
                                                                confirmLabel: s.t('delete'),
                                                                cancelLabel: s.t('cancel'),
                                                                isDestructive: true,
                                                              );
                                                              if (!ok) return;
                                                              await widget.service
                                                                  .softDeleteQuotation(q.id);
                                                            },
                                                            icon: const Icon(Icons.delete_outline,
                                                                color: Colors.red, size: 19),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            }),
                                        ],
                                      ),

                                      // Tab 2: Credit / Debit Notes
                                      ListView(
                                        padding: const EdgeInsets.all(12),
                                        children: [
                                          Row(
                                            children: [
                                              if (widget.lockedNoteType == null ||
                                                  widget.lockedNoteType == 'credit_note')
                                                Expanded(
                                                  child: FilledButton.icon(
                                                    style: CompactButtonStyles
                                                        .filled(primary),
                                                    onPressed: () =>
                                                        _openNoteSheet(
                                                      noteType: 'credit_note',
                                                      accounts: accounts,
                                                      purchases: purchases,
                                                      rawMaterials: rawMaterials,
                                                    ),
                                                    icon: const Icon(
                                                        Icons
                                                            .assignment_return_outlined,
                                                        size: 15),
                                                    label: CompactButtonStyles
                                                        .singleLineLabel(s.t(
                                                            'new_credit_note')),
                                                  ),
                                                ),
                                              if (widget.lockedNoteType == null)
                                                const SizedBox(width: 8),
                                              if (widget.lockedNoteType == null ||
                                                  widget.lockedNoteType == 'debit_note')
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    style: CompactButtonStyles
                                                        .outlined(fg: primary),
                                                    onPressed: () =>
                                                        _openNoteSheet(
                                                      noteType: 'debit_note',
                                                      accounts: accounts,
                                                      purchases: purchases,
                                                      rawMaterials: rawMaterials,
                                                    ),
                                                    icon: const Icon(
                                                        Icons.receipt_outlined,
                                                        size: 15),
                                                    label: CompactButtonStyles
                                                        .singleLineLabel(
                                                            s.t('new_debit_note')),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          if (visibleNotes.isEmpty)
                                            _EmptyCard(
                                              label: s.t('no_notes_yet'),
                                              hint: CompactDateEmptyHint(
                                                s: s,
                                                selection: _dateFilter,
                                                primaryColor: primary,
                                                onShowAllDates: () => setState(
                                                  () => _dateFilter =
                                                      DateFilterSelection.all,
                                                ),
                                              ),
                                            )
                                          else
                                            ...visibleNotes.map((n) {
                                              final color = n.isCreditNote
                                                  ? Colors.orange.shade800
                                                  : Colors.indigo.shade700;
                                              return Card(
                                                margin: const EdgeInsets.only(bottom: 10),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(12),
                                                  side: const BorderSide(color: Colors.black12),
                                                ),
                                                child: ListTile(
                                                  title: Text(
                                                    '${n.noteNumber} · ${n.partyName}',
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 13.5),
                                                  ),
                                                  subtitle: Text(
                                                    '${n.isCreditNote ? s.t('credit_note') : s.t('debit_note')} · ${n.reason} · ${df.format(n.date)}',
                                                    style: const TextStyle(fontSize: 11.5),
                                                  ),
                                                  trailing: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        TemplateEngine.formatMoney(n.totalAmount),
                                                        style: TextStyle(
                                                          fontWeight: FontWeight.w800,
                                                          color: color,
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures()
                                                          ],
                                                        ),
                                                      ),
                                                      IconButton(
                                                        tooltip: s.t('download_note_pdf'),
                                                        onPressed: () async {
                                                          final bytes = await PdfDocumentService
                                                              .buildCreditDebitNotePdf(
                                                            note: n,
                                                            profile: widget.profile,
                                                          );
                                                          if (!context.mounted) return;
                                                          await FileExportBridge
                                                              .presentPdfActions(
                                                            context,
                                                            bytes: bytes,
                                                            filename:
                                                                '${n.noteNumber}.pdf',
                                                            title: n.noteNumber,
                                                            s: s,
                                                          );
                                                        },
                                                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
                                                      ),
                                                      IconButton(
                                                        tooltip: s.t('delete'),
                                                        onPressed: () async {
                                                          if (AccountingService.isDateLocked(
                                                              n.date,
                                                              widget.profile.lockedPeriodMonth)) {
                                                            UiHelpers.showFeedback(
                                                                context,
                                                                s.t('period_locked_error'),
                                                                isError: true);
                                                            return;
                                                          }
                                                          final ok = await UiHelpers.confirmDialog(
                                                            context,
                                                            title: s.t('confirm_delete'),
                                                            message: 'Move ${n.noteNumber} to Recycle Bin?',
                                                            confirmLabel: s.t('delete'),
                                                            cancelLabel: s.t('cancel'),
                                                            isDestructive: true,
                                                          );
                                                          if (!ok) return;
                                                          await widget.service
                                                              .softDeleteCreditDebitNote(n.id);
                                                        },
                                                        icon: const Icon(Icons.delete_outline,
                                                            color: Colors.red, size: 19),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            }),
                                        ],
                                      ),

                                      // Tab 3: COD & RTO Tracker
                                      ListView(
                                        padding: const EdgeInsets.all(12),
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  s.t('cod_pending_title'),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              CompactExportMenu<String>(
                                                primaryColor: primary,
                                                icon: Icons.tune_rounded,
                                                label: s.t('more_actions'),
                                                tooltip: s.t('more_actions'),
                                                items: [
                                                  CompactExportEntry(
                                                    value: 'cod_csv',
                                                    icon: Icons
                                                        .upload_file_rounded,
                                                    label: s.t(
                                                        'cod_csv_reconcile'),
                                                  ),
                                                  CompactExportEntry(
                                                    value: 'mark_rto',
                                                    icon: Icons
                                                        .assignment_returned_outlined,
                                                    label:
                                                        s.t('mark_order_rto'),
                                                    color: Colors
                                                        .deepOrange.shade800,
                                                  ),
                                                ],
                                                onSelected: (choice) {
                                                  if (choice == 'cod_csv') {
                                                    _openCodCsvReconcileDialog();
                                                  } else if (choice ==
                                                      'mark_rto') {
                                                    _openMarkRtoDialog();
                                                  }
                                                },
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          if (codPending.isEmpty)
                                            _EmptyCard(
                                              label:
                                                  'No pending COD collections',
                                              hint: CompactDateEmptyHint(
                                                s: s,
                                                selection: _dateFilter,
                                                primaryColor: primary,
                                                onShowAllDates: () => setState(
                                                  () => _dateFilter =
                                                      DateFilterSelection.all,
                                                ),
                                              ),
                                            )
                                          else ...[
                                            ...codPending.map((o) {
                                              final checked = _selectedCodIds.contains(o.id);
                                              return CheckboxListTile(
                                                dense: true,
                                                value: checked,
                                                onChanged: (v) {
                                                  setState(() {
                                                    if (v == true) {
                                                      _selectedCodIds.add(o.id);
                                                    } else {
                                                      _selectedCodIds.remove(o.id);
                                                    }
                                                  });
                                                },
                                                title: Text(
                                                  '${o.displayInvoiceNumber} · ${o.customerName}',
                                                  style: const TextStyle(
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 13),
                                                ),
                                                subtitle: Text(
                                                  '${o.status} · ${df.format(o.createdAt)}',
                                                  style: const TextStyle(fontSize: 11.5),
                                                ),
                                                secondary: Text(
                                                  TemplateEngine.formatMoney(o.balanceDue),
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    color: primary,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures()
                                                    ],
                                                  ),
                                                ),
                                              );
                                            }),
                                            const SizedBox(height: 6),
                                            FilledButton.icon(
                                              onPressed: _selectedCodIds.isEmpty || _busy
                                                  ? null
                                                  : () async {
                                                      if (_busy) return;
                                                      setState(() => _busy = true);
                                                      try {
                                                        final chosen = codPending
                                                            .where((o) =>
                                                                _selectedCodIds.contains(o.id))
                                                            .toList();
                                                        await widget.service.markCodOrdersRemitted(
                                                          chosen,
                                                          paymentMode: 'Bank Transfer',
                                                        );
                                                        _selectedCodIds.clear();
                                                        if (mounted) {
                                                          UiHelpers.showFeedback(
                                                            context,
                                                            s.t('cod_remitted_done'),
                                                          );
                                                        }
                                                      } finally {
                                                        if (mounted) {
                                                          setState(() => _busy = false);
                                                        }
                                                      }
                                                    },
                                              icon: _busy
                                                  ? UiHelpers.buttonSpinner(color: Colors.white)
                                                  : const Icon(Icons.done_all_rounded, size: 18),
                                              label: Text(s.t('mark_cod_remitted')),
                                            ),
                                          ],
                                          const SizedBox(height: 18),
                                          Text(
                                            s.t('rto_history'),
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800, fontSize: 14),
                                          ),
                                          const SizedBox(height: 8),
                                          if (rtoOrders.isEmpty)
                                            _EmptyCard(
                                              label: 'No RTO orders recorded',
                                              hint: CompactDateEmptyHint(
                                                s: s,
                                                selection: _dateFilter,
                                                primaryColor: primary,
                                                onShowAllDates: () => setState(
                                                  () => _dateFilter =
                                                      DateFilterSelection.all,
                                                ),
                                              ),
                                            )
                                          else
                                            ...rtoOrders.map((o) => Card(
                                                  margin: const EdgeInsets.only(bottom: 8),
                                                  child: ListTile(
                                                    dense: true,
                                                    leading: const Icon(
                                                        Icons.keyboard_return_rounded,
                                                        color: Colors.red),
                                                    title: Text(
                                                        '${o.displayInvoiceNumber} · ${o.customerName}',
                                                        style: const TextStyle(
                                                            fontWeight: FontWeight.w700)),
                                                    subtitle: Text(
                                                        'Order Value: ${TemplateEngine.formatMoney(o.totalAmount)} · ${df.format(o.createdAt)}'),
                                                    trailing: Text(
                                                      'Loss: ${TemplateEngine.formatMoney(o.rtoLossCharge)}',
                                                      style: const TextStyle(
                                                          fontWeight: FontWeight.w800,
                                                          color: Colors.red),
                                                    ),
                                                  ),
                                                )),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );

                            if (widget.embedded) return body;
                            return Scaffold(
                              appBar: AppBar(title: Text(s.t('quotations_returns_title'))),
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
          },
        );
      },
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String label;
  final Widget? hint;
  const _EmptyCard({required this.label, this.hint});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5)),
            if (hint != null) hint!,
          ],
        ),
      ),
    );
  }
}
