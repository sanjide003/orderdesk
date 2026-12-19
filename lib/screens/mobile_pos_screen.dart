import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/voucher_models.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/thermal_printer_service.dart';
import '../services/ui_helpers.dart';
import '../services/upi_verification_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/compact_ui.dart';
import '../widgets/upi_verify_sheet.dart';

class MobilePosScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final List<ProductModel> products;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const MobilePosScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.products,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<MobilePosScreen> createState() => _MobilePosScreenState();
}

class _MobilePosScreenState extends State<MobilePosScreen> {
  final _searchCtrl = TextEditingController();
  final _custNameCtrl = TextEditingController(text: 'Walk-in Customer');
  final _custPhoneCtrl = TextEditingController();
  final _discPctCtrl = TextEditingController();
  final _cashTenderCtrl = TextEditingController();
  final _splitCashCtrl = TextEditingController();
  final _splitUpiCtrl = TextEditingController();
  final _splitCardCtrl = TextEditingController();

  String _search = '';
  String _selectedCat = 'all';
  String _pricingTier = 'retail';
  String _payMode = 'Cash'; // Cash | UPI | Card/Swipe | Split
  DateFilterSelection _recentDateFilter = DateFilterSelection.today;
  bool _saving = false;

  // key: '${productId}__${packLabel}' -> qty
  final Map<String, int> _cart = {};
  final Map<String, ({ProductModel product, ProductPack pack})> _cartMeta = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    _custNameCtrl.dispose();
    _custPhoneCtrl.dispose();
    _discPctCtrl.dispose();
    _cashTenderCtrl.dispose();
    _splitCashCtrl.dispose();
    _splitUpiCtrl.dispose();
    _splitCardCtrl.dispose();
    super.dispose();
  }

  String _keyFor(ProductModel p, ProductPack pk) => '${p.id}__${pk.label}';

  void _addToCart(ProductModel p, ProductPack pk, {int delta = 1}) {
    final k = _keyFor(p, pk);
    setState(() {
      _cartMeta[k] = (product: p, pack: pk);
      final next = (_cart[k] ?? 0) + delta;
      if (next <= 0) {
        _cart.remove(k);
        _cartMeta.remove(k);
      } else {
        _cart[k] = next;
      }
    });
  }

  void _clearCart() {
    setState(() {
      _cart.clear();
      _cartMeta.clear();
      _discPctCtrl.clear();
      _cashTenderCtrl.clear();
      _splitCashCtrl.clear();
      _splitUpiCtrl.clear();
      _splitCardCtrl.clear();
      _custNameCtrl.text = widget.s.t('walk_in_customer');
      _custPhoneCtrl.clear();
      _pricingTier = 'retail';
      _payMode = 'Cash';
    });
  }

  List<OrderItem> _buildCartItems() {
    final list = <OrderItem>[];
    for (final entry in _cart.entries) {
      final meta = _cartMeta[entry.key];
      if (meta == null || entry.value <= 0) continue;
      final p = meta.product;
      final pk = meta.pack;
      final qty = entry.value;
      final unitPrice = pk.effectivePriceFor(_pricingTier, quantity: qty);
      list.add(OrderItem(
        productId: p.id,
        productName: p.name,
        packLabel: pk.label,
        unitPrice: unitPrice,
        packDeliveryCharge: 0,
        quantity: qty,
        hsnCode: p.hsnCode,
        gstPercent: p.gstPercent,
        gstInclusive: p.gstInclusive,
      ));
    }
    return list;
  }

  ({double subtotal, double taxable, double tax, double discount, double total})
      _computeTotals(List<OrderItem> items) {
    final discPct =
        (double.tryParse(_discPctCtrl.text.trim()) ?? 0).clamp(0.0, 99.0);
    double sub = 0;
    for (final it in items) {
      sub += it.lineSubtotal;
    }
    sub = (sub * 100).roundToDouble() / 100.0;
    final discAmt = ((sub * discPct / 100.0) * 100).roundToDouble() / 100.0;
    final discountFactor = sub > 0 ? ((sub - discAmt) / sub) : 1.0;

    double taxableSum = 0;
    double taxSum = 0;
    double exclusiveTaxAdded = 0;
    for (final it in items) {
      final afterDisc =
          ((it.lineSubtotal * discountFactor) * 100).roundToDouble() / 100.0;
      if (it.gstPercent > 0) {
        if (it.gstInclusive) {
          final taxable = ((afterDisc / (1 + it.gstPercent / 100.0)) * 100)
                  .roundToDouble() /
              100.0;
          taxableSum += taxable;
          taxSum += ((afterDisc - taxable) * 100).roundToDouble() / 100.0;
        } else {
          final tax = ((afterDisc * it.gstPercent / 100.0) * 100)
                  .roundToDouble() /
              100.0;
          taxableSum += afterDisc;
          taxSum += tax;
          exclusiveTaxAdded += tax;
        }
      } else {
        taxableSum += afterDisc;
      }
    }
    final grand = ((sub - discAmt + exclusiveTaxAdded) * 100).roundToDouble() /
        100.0;
    return (
      subtotal: sub,
      taxable: (taxableSum * 100).roundToDouble() / 100.0,
      tax: (taxSum * 100).roundToDouble() / 100.0,
      discount: discAmt,
      total: grand,
    );
  }

  void _onSearchSubmitted(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) return;
    final matched = findPackByBarcode(widget.products, raw);
    if (matched != null) {
      _addToCart(matched.product, matched.pack);
      _searchCtrl.clear();
      setState(() => _search = '');
      UiHelpers.showFeedback(
        context,
        '+1 ${matched.product.name} (${matched.pack.label})',
      );
      return;
    }
    for (final p in widget.products) {
      if (!p.active || p.packs.isEmpty) continue;
      for (final pk in p.packs) {
        if (pk.barcode.trim().toLowerCase() == q ||
            pk.label.trim().toLowerCase() == q ||
            p.hsnCode.trim().toLowerCase() == q ||
            p.name.trim().toLowerCase() == q) {
          _addToCart(p, pk);
          _searchCtrl.clear();
          setState(() => _search = '');
          UiHelpers.showFeedback(context, '+1 ${p.name} (${pk.label})');
          return;
        }
      }
    }
  }

  Future<void> _scanBarcodeToCart() async {
    final code = await BarcodeScannerSheet.scanCode(
      context,
      s: widget.s,
      primaryColor: Color(widget.profile.primaryColorHex),
    );
    if (code == null || !mounted) return;
    final matched = findPackByBarcode(widget.products, code);
    if (matched != null) {
      _addToCart(matched.product, matched.pack);
      UiHelpers.showFeedback(
        context,
        '+1 ${matched.product.name} (${matched.pack.label})',
      );
    } else {
      _searchCtrl.text = code;
      setState(() => _search = code);
      UiHelpers.showFeedback(
        context,
        '${widget.s.t("barcode_not_matched")}: $code',
        isError: true,
      );
    }
  }

  Future<void> _showPostSaleReceiptDialog(OrderModel order) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    await showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${s.t("checkout_complete")} · ${order.displayInvoiceNumber}',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.teal.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.customerName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Total: ${TemplateEngine.formatMoney(order.totalAmount)} · ${order.paymentMode}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.profile.showPaymentQrOnBills &&
                  widget.profile.hasAnyPaymentQr) ...[
                const SizedBox(height: 10),
                PaymentQrCard(
                  profile: widget.profile,
                  s: s,
                  amount: order.balanceDue > 0.01
                      ? order.balanceDue
                      : order.totalAmount,
                note: 'POS ${order.displayInvoiceNumber}',
                trRef: order.upiRefId.isNotEmpty
                    ? order.upiRefId
                    : order.displayInvoiceNumber,
                qrSize: 132,
                compact: true,
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              style: CompactButtonStyles.filled(primary),
              onPressed: () async {
                await ThermalPrinterService.printOrderReceipt(
                  dCtx,
                  order: order,
                  profile: widget.profile,
                  s: s,
                );
              },
              icon: const Icon(Icons.bluetooth_connected_rounded, size: 17),
              label: Text(
                '${s.t("thermal_print_direct")} (${widget.profile.thermalPaperWidthMm}mm)',
              ),
            ),
            if (order.paymentMode.contains('UPI') ||
                order.paymentMode == 'Split' ||
                order.isPaymentPending) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                style: CompactButtonStyles.outlined(fg: Colors.indigo.shade700),
                onPressed: () async {
                  await UpiVerifySheet.open(
                    dCtx,
                    service: widget.service,
                    order: order,
                    profile: widget.profile,
                    s: s,
                  );
                },
                icon: const Icon(Icons.verified_outlined, size: 17),
                label: Text(
                  order.upiVerificationStatus != 'unverified'
                      ? '${s.t("upi_verified_badge")} (${order.upiTransactionUtr})'
                      : s.t('verify_upi_payment'),
                ),
              ),
            ],
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final bytes = await PdfDocumentService.buildThermalPosReceiptPdf(
                  order: order,
                  profile: widget.profile,
                  paperWidthMm: 80,
                );
                if (!dCtx.mounted) return;
                await FileExportBridge.presentPdfActions(
                  dCtx,
                  bytes: bytes,
                  filename: '${order.displayInvoiceNumber}_80mm.pdf',
                  title: '${order.displayInvoiceNumber} (80mm)',
                  s: s,
                );
              },
              icon: const Icon(Icons.receipt_long_outlined, size: 17),
              label: Text(s.t('thermal_80mm')),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final bytes = await PdfDocumentService.buildThermalPosReceiptPdf(
                  order: order,
                  profile: widget.profile,
                  paperWidthMm: 58,
                );
                if (!dCtx.mounted) return;
                await FileExportBridge.presentPdfActions(
                  dCtx,
                  bytes: bytes,
                  filename: '${order.displayInvoiceNumber}_58mm.pdf',
                  title: '${order.displayInvoiceNumber} (58mm)',
                  s: s,
                );
              },
              icon: const Icon(Icons.print_outlined, size: 17),
              label: Text(s.t('thermal_58mm')),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final bytes = await PdfDocumentService.buildGstTaxInvoicesPdf(
                  orders: [order],
                  products: widget.products,
                  profile: widget.profile,
                );
                if (!dCtx.mounted) return;
                await FileExportBridge.presentPdfActions(
                  dCtx,
                  bytes: bytes,
                  filename: '${order.displayInvoiceNumber}_A4.pdf',
                  title: '${order.displayInvoiceNumber} (A4)',
                  s: s,
                );
              },
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
              label: Text(s.t('a4_invoice')),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              style: CompactButtonStyles.outlined(fg: const Color(0xFF15803D)),
              onPressed: () {
                final billBlock = TemplateEngine.buildOrderBillBlock(
                  items: order.items,
                  subtotal: order.subtotal,
                  discountAmount: order.discountAmount,
                  discountPercent: order.discountPercent,
                  taxAmount: order.totalTax,
                  deliveryCharge: 0,
                  totalAmount: order.totalAmount,
                  paidAmount: order.effectivePaidAmount,
                  paymentStatus: order.paymentStatus,
                  paymentMode: order.paymentMode,
                  customerName: order.customerName,
                );
                final upiUri = widget.profile.buildUpiUri(
                  amount: order.balanceDue > 0.01
                      ? order.balanceDue
                      : order.totalAmount,
                  note: 'POS ${order.displayInvoiceNumber}',
                  trRef: order.displayInvoiceNumber,
                );
                final upiLine = upiUri.isNotEmpty
                    ? '\n\n*UPI Pay:* ${widget.profile.upiId.trim()}\n$upiUri'
                    : '';
                final built = TemplateEngine.buildModuleMessage(
                  templates: widget.service.currentTemplates,
                  stage: 'pos_receipt',
                  fallbackBody:
                      '*${widget.profile.brandName}*\nBill: ${order.displayInvoiceNumber}\n\n$billBlock$upiLine',
                  profile: widget.profile,
                  products: widget.products,
                  orderItems: order.items,
                  subtotal: order.subtotal,
                  discountAmount: order.discountAmount,
                  discountPercent: order.discountPercent,
                  taxAmount: order.totalTax,
                  deliveryCharge: 0,
                  totalAmount: order.totalAmount,
                  paidAmount: order.effectivePaidAmount,
                  balanceDue: order.balanceDue,
                  paymentStatus: order.paymentStatus,
                  paymentMode: order.paymentMode,
                  customerName: order.customerName,
                  customerPhone: order.phone,
                  customerAddress: order.address,
                  invoiceNumber: order.displayInvoiceNumber,
                  extraTokens: {
                    '{{doc_number}}': order.displayInvoiceNumber,
                    '{{party_name}}': order.customerName,
                  },
                );
                WhatsAppService.sendOrderMessage(
                  phone: order.phone,
                  message: built.message,
                  profile: widget.profile,
                  attachPaymentQr: built.includePaymentQr,
                  attachBrandLogo: built.includeBrandLogo,
                  qrAmount: order.balanceDue > 0.01
                      ? order.balanceDue
                      : order.totalAmount,
                  qrNote: 'POS ${order.displayInvoiceNumber}',
                  qrTrRef: order.displayInvoiceNumber,
                  logMeta: WhatsAppLogMeta(
                    recipientName: order.customerName,
                    orderId: order.id,
                    templateId: built.template?.id ?? '',
                    templateTitle:
                        built.template?.title ?? 'POS Bill Receipt',
                    stage: 'pos_receipt',
                    lang: widget.profile.appLanguage,
                    mode: 'pos_receipt',
                  ),
                );
              },
              icon: const Icon(Icons.chat_outlined, size: 17),
              label: Text(s.t('whatsapp_receipt')),
            ),
          ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('New Bill'),
          ),
        ],
      ),
    );
  }

  Future<void> _completePosCheckout({
    required List<CustomerModel> customers,
  }) async {
    if (_saving) return;
    final s = widget.s;
    final items = _buildCartItems();
    if (items.isEmpty) {
      UiHelpers.showFeedback(context, s.t('pos_cart_empty'), isError: true);
      return;
    }
    final totals = _computeTotals(items);

    Map<String, double> breakdown = {};
    double paidTotal = totals.total;
    if (_payMode == 'Split') {
      final c = double.tryParse(_splitCashCtrl.text.trim()) ?? 0;
      final u = double.tryParse(_splitUpiCtrl.text.trim()) ?? 0;
      final k = double.tryParse(_splitCardCtrl.text.trim()) ?? 0;
      if (c > 0) breakdown['Cash'] = c;
      if (u > 0) breakdown['UPI'] = u;
      if (k > 0) breakdown['Card/Swipe'] = k;
      paidTotal = ((c + u + k) * 100).roundToDouble() / 100.0;
      if (paidTotal <= 0) {
        UiHelpers.showFeedback(
          context,
          'Enter Split Cash / UPI / Card amounts',
          isError: true,
        );
        return;
      }
      if (paidTotal > totals.total + 0.01) {
        UiHelpers.showFeedback(
          context,
          'Split total exceeds Bill Total!',
          isError: true,
        );
        return;
      }
    } else {
      breakdown[_payMode] = totals.total;
    }

    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final posNo = await widget.service.allocateNextDocumentNumber(
        VoucherTypeKey.mobilePos,
        widget.profile,
        date: now,
      );
      final payStatus = (totals.total - paidTotal) <= 0.01
          ? 'Paid'
          : (paidTotal > 0 ? 'Partial' : 'Pending');

      final isUpiMode =
          _payMode == 'UPI' || (_payMode == 'Split' && (double.tryParse(_splitUpiCtrl.text.trim()) ?? 0) > 0);
      final generatedUpiRef = isUpiMode
          ? UpiVerificationService.generateUpiRef(posNo, now)
          : '';

      final rawOrder = OrderModel(
        id: '',
        customerName: _custNameCtrl.text.trim().isEmpty
            ? s.t('walk_in_customer')
            : _custNameCtrl.text.trim(),
        phone: _custPhoneCtrl.text.trim(),
        placeOfSupply: widget.profile.businessState,
        invoiceNumber: posNo,
        items: items,
        subtotal: totals.subtotal,
        taxableSubtotal: totals.taxable,
        totalTax: totals.tax,
        discountPercent:
            double.tryParse(_discPctCtrl.text.trim()) ?? 0,
        discountAmount: totals.discount,
        deliveryCharge: 0,
        totalAmount: totals.total,
        paidAmount: paidTotal,
        status: 'Delivered',
        paymentStatus: payStatus,
        paymentMode: _payMode,
        pricingTier: _pricingTier,
        isPosOrder: true,
        paymentBreakdown: breakdown,
        upiRefId: generatedUpiRef,
        createdAt: now,
        paidAt: now,
        dispatchedAt: now,
      );

      final orderId = await widget.service.createOrder(rawOrder);
      final savedOrder = rawOrder.copyWith(id: orderId);
      await widget.service.syncOrderFinishedStock(
        orderId: orderId,
        autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
      );
      if (rawOrder.phone.trim().isNotEmpty) {
        await widget.service.upsertCustomerFromDetails(
          name: rawOrder.customerName,
          phone: rawOrder.phone,
          state: widget.profile.businessState,
          source: 'mobile_pos',
        );
      }
      await widget.service.logAudit(
        action: 'POS_BILL',
        entityType: 'order',
        entityId: orderId,
        summary:
            'POS $posNo · ${rawOrder.customerName} · ₹${totals.total.toStringAsFixed(0)} ($_payMode)',
      );

      _clearCart();
      if (widget.profile.autoPrintReceiptOnPos && mounted) {
        await ThermalPrinterService.printOrderReceipt(
          context,
          order: savedOrder,
          profile: widget.profile,
          s: s,
        );
      }
      if (mounted) {
        await _showPostSaleReceiptDialog(savedOrder);
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openRecentPosSheet() {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final allPosOrders = widget.orders
        .where((o) => !o.isDeleted && o.isPosOrder)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final df = DateFormat('dd MMM hh:mm a');
    final sheetSearchCtrl = TextEditingController();
    String sheetQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filteredPos = allPosOrders.where((o) {
            if (!_recentDateFilter.matches(o.createdAt)) return false;
            if (sheetQuery.isNotEmpty) {
              final q = sheetQuery.toLowerCase();
              return o.customerName.toLowerCase().contains(q) ||
                  o.phone.toLowerCase().contains(q) ||
                  o.displayInvoiceNumber.toLowerCase().contains(q) ||
                  o.paymentMode.toLowerCase().contains(q);
            }
            return true;
          }).toList();

          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s.t("pos_recent_bills")} (${filteredPos.length})',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                    ),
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
                        if (filteredPos.isEmpty) {
                          UiHelpers.showFeedback(
                              context, s.t('no_orders_found'));
                          return;
                        }
                        if (choice == 'pdf') {
                          final bytes =
                              await PdfDocumentService.buildSalesRegisterPdf(
                            orders: filteredPos,
                            profile: widget.profile,
                          );
                          if (!context.mounted) return;
                          await FileExportBridge.presentPdfActions(
                            context,
                            bytes: bytes,
                            filename:
                                'pos_register_${DateTime.now().millisecondsSinceEpoch}.pdf',
                            title: s.t('pos_recent_bills'),
                            s: s,
                          );
                        } else if (choice == 'xlsx') {
                          final bytes =
                              ExcelExportService.buildOrdersRegisterXlsx(
                                  filteredPos);
                          await FileExportBridge.saveOrShareExport(
                            context,
                            bytes: bytes,
                            filename:
                                'pos_register_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                            mimeType: FileExportBridge.xlsxMime,
                            title: s.t('pos_recent_bills'),
                            s: s,
                          );
                        }
                      },
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      Expanded(
                        child: CompactSearchField(
                          controller: sheetSearchCtrl,
                          hintText: s.t('search'),
                          hasText: sheetQuery.isNotEmpty,
                          onChanged: (v) =>
                              setSheetState(() => sheetQuery = v.trim()),
                          onClear: () {
                            sheetSearchCtrl.clear();
                            setSheetState(() => sheetQuery = '');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      CompactDateFilterButton(
                        selection: _recentDateFilter,
                        onChanged: (sel) {
                          setState(() => _recentDateFilter = sel);
                          setSheetState(() {});
                        },
                        s: s,
                        primaryColor: primary,
                        maxWidth: 124,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 380,
                  child: filteredPos.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.t('no_records_for_date'),
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                              CompactDateEmptyHint(
                                s: s,
                                selection: _recentDateFilter,
                                primaryColor: primary,
                                onShowAllDates: () {
                                  setState(() =>
                                      _recentDateFilter = DateFilterSelection.all);
                                  setSheetState(() {});
                                },
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: filteredPos.take(60).length,
                          itemBuilder: (_, i) {
                            final o = filteredPos[i];
                            return Card(
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  '${o.displayInvoiceNumber} · ${o.customerName}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                                subtitle: Text(
                                  '${df.format(o.createdAt)} · ${o.paymentMode} · ${o.items.length} item(s)',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      TemplateEngine.formatMoney(o.totalAmount),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.print_outlined,
                                          size: 18),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _showPostSaleReceiptDialog(o);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(sheetSearchCtrl.dispose);
  }

  Widget _buildCartPanel(List<CustomerModel> customers, Color primary,
      {bool inBottomSheet = false, VoidCallback? onDone}) {
    final s = widget.s;
    final items = _buildCartItems();
    final totals = _computeTotals(items);
    final cashRec = double.tryParse(_cashTenderCtrl.text.trim()) ?? 0;
    final changeReturn = cashRec > totals.total ? cashRec - totals.total : 0.0;

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'POS Cart (${items.fold<int>(0, (s, i) => s + i.quantity)})',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
                if (customers.isNotEmpty)
                  PopupMenuButton<CustomerModel>(
                    tooltip: s.t('tile_customers'),
                    onSelected: (c) => setState(() {
                      _custNameCtrl.text = c.name;
                      _custPhoneCtrl.text = c.phone;
                      _pricingTier = c.priceTier;
                    }),
                    itemBuilder: (_) => customers
                        .take(25)
                        .map((c) => PopupMenuItem(
                              value: c,
                              child: Text('${c.name} (${c.phone})'),
                            ))
                        .toList(),
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.black26),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_search, size: 15, color: primary),
                          const SizedBox(width: 4),
                          const Text('Pick Customer',
                              style: TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                if (_cart.isNotEmpty)
                  IconButton(
                    tooltip: s.t('clear'),
                    onPressed: _clearCart,
                    icon: const Icon(Icons.delete_sweep_outlined,
                        color: Colors.red, size: 19),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _custNameCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('customer_name'),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9)),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _custPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Phone',
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        s.t('pos_cart_empty'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5, color: Colors.grey.shade600),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    itemCount: _cart.length,
                    itemBuilder: (_, idx) {
                      final entry = _cart.entries.elementAt(idx);
                      final meta = _cartMeta[entry.key]!;
                      final qty = entry.value;
                      final rate = meta.pack
                          .effectivePriceFor(_pricingTier, quantity: qty);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${meta.product.name} (${meta.pack.label})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5),
                                  ),
                                  Text(
                                    '${TemplateEngine.formatMoney(rate)} × $qty = ${TemplateEngine.formatMoney(rate * qty)}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade700),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  _addToCart(meta.product, meta.pack, delta: -1),
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                            ),
                            Text('$qty',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  _addToCart(meta.product, meta.pack, delta: 1),
                              icon: Icon(Icons.add_circle_outline,
                                  size: 18, color: primary),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: Colors.black12)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 82,
                      child: TextField(
                        controller: _discPctCtrl,
                        onChanged: (_) => setState(() {}),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Disc %',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'Cash', label: Text('Cash')),
                          ButtonSegment(value: 'UPI', label: Text('UPI')),
                          ButtonSegment(
                              value: 'Card/Swipe', label: Text('Card')),
                          ButtonSegment(value: 'Split', label: Text('Split')),
                        ],
                        selected: {_payMode},
                        onSelectionChanged: (v) =>
                            setState(() => _payMode = v.first),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_payMode == 'Cash')
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _cashTenderCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('cash_tendered'),
                            prefixText: '₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Text(
                          'Change: ${TemplateEngine.formatMoney(changeReturn)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: changeReturn > 0
                                ? Colors.teal.shade800
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (_payMode == 'Split')
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _splitCashCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Cash ₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _splitUpiCtrl,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'UPI ₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _splitCardCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Card ₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ),
                    ],
                  ),
                if ((_payMode == 'UPI' || _payMode == 'Split') &&
                    totals.total > 0 &&
                    widget.profile.hasAnyPaymentQr) ...[
                  const SizedBox(height: 8),
                  PaymentQrCard(
                    profile: widget.profile,
                    s: s,
                    amount: _payMode == 'Split'
                        ? (double.tryParse(_splitUpiCtrl.text.trim()) ??
                                totals.total)
                            .clamp(0.0, totals.total)
                        : totals.total,
                    note: 'POS Checkout (${widget.profile.brandName})',
                    trRef: 'POS${DateTime.now().millisecondsSinceEpoch % 100000}',
                    qrSize: 118,
                    compact: true,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Taxable: ${TemplateEngine.formatMoney(totals.taxable)} · GST: ${TemplateEngine.formatMoney(totals.tax)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    Text(
                      TemplateEngine.formatMoney(totals.total),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: CompactButtonStyles.filled(primary),
                  onPressed: _saving || items.isEmpty
                      ? null
                      : () async {
                          if (_saving) return;
                          if (inBottomSheet && onDone != null) onDone();
                          await _completePosCheckout(customers: customers);
                        },
                  icon: _saving
                      ? UiHelpers.buttonSpinner(color: Colors.white)
                      : const Icon(Icons.point_of_sale_rounded, size: 18),
                  label: Text(
                    '${s.t("pos_checkout_btn")} · ${TemplateEngine.formatMoney(totals.total)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return StreamBuilder<List<CustomerModel>>(
      stream: widget.service.watchCustomers(),
      builder: (context, custSnap) {
        final customers = custSnap.data ?? [];
        final activeProducts =
            widget.products.where((p) => p.active && p.packs.isNotEmpty).toList();
        final categories = <String>{
          'all',
          ...activeProducts
              .map((p) => p.origin.trim())
              .where((c) => c.isNotEmpty),
        }.toList();

        final q = _search.toLowerCase();
        final filteredPacks =
            <({ProductModel product, ProductPack pack})>[];
        for (final p in activeProducts) {
          if (_selectedCat != 'all' &&
              p.origin.trim().toLowerCase() != _selectedCat.toLowerCase()) {
            continue;
          }
          for (final pk in p.packs) {
            if (q.isEmpty ||
                p.name.toLowerCase().contains(q) ||
                pk.label.toLowerCase().contains(q) ||
                p.origin.toLowerCase().contains(q) ||
                p.hsnCode.toLowerCase().contains(q)) {
              filteredPacks.add((product: p, pack: pk));
            }
          }
        }

        final posOrders = widget.orders
            .where((o) =>
                !o.isDeleted &&
                o.isPosOrder &&
                _recentDateFilter.matches(o.createdAt))
            .toList();
        final allPosCount =
            widget.orders.where((o) => !o.isDeleted && o.isPosOrder).length;
        final cartItems = _buildCartItems();
        final totals = _computeTotals(cartItems);
        final cartCount =
            cartItems.fold<int>(0, (sum, i) => sum + i.quantity);

        final catalogWidget = Column(
          children: [
            CompactHeaderBar(
              line1Left: Text(
                '${s.t("tile_mobile_pos")} (${filteredPacks.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              line1Trailing: [
                CompactExportMenu<String>(
                  primaryColor: primary,
                  label: s.t('export_menu'),
                  tooltip: s.t('export_menu'),
                  items: [
                    CompactExportEntry(
                      value: 'recent',
                      icon: Icons.history_rounded,
                      label:
                          '${s.t("pos_recent_bills")} (${posOrders.length}/$allPosCount)',
                    ),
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
                    if (choice == 'recent') {
                      _openRecentPosSheet();
                    } else if (choice == 'pdf') {
                      final bytes =
                          await PdfDocumentService.buildSalesRegisterPdf(
                        orders: posOrders,
                        profile: widget.profile,
                      );
                      if (!context.mounted) return;
                      await FileExportBridge.presentPdfActions(
                        context,
                        bytes: bytes,
                        filename:
                            'pos_register_${DateTime.now().millisecondsSinceEpoch}.pdf',
                        title: s.t('tile_mobile_pos'),
                        s: s,
                      );
                    } else if (choice == 'xlsx') {
                      final bytes =
                          ExcelExportService.buildOrdersRegisterXlsx(posOrders);
                      await FileExportBridge.saveOrShareExport(
                        context,
                        bytes: bytes,
                        filename:
                            'pos_register_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                        mimeType: FileExportBridge.xlsxMime,
                        title: s.t('tile_mobile_pos'),
                        s: s,
                      );
                    }
                  },
                ),
              ],
              searchField: SizedBox(
                height: CompactButtonStyles.searchHeight,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _search = v.trim()),
                        onSubmitted: _onSearchSubmitted,
                        style: const TextStyle(fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: s.isMl
                              ? 'ബാർകോഡ് / SKU / പേര്...'
                              : 'Scan barcode/SKU or search...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 17),
                          suffixIcon: _search.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 15),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _search = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      height: CompactButtonStyles.searchHeight,
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _scanBarcodeToCart,
                        icon: const Icon(Icons.qr_code_scanner_rounded,
                            size: 16),
                        label: Text(
                          s.t('scan_barcode_btn'),
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              line2Trailing: CompactDropdownBox<String>(
                value: categories.contains(_selectedCat) ? _selectedCat : 'all',
                accentColor: primary,
                items: categories
                    .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c == 'all' ? 'All' : c),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCat = v);
                },
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 84),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: isWide ? 3 : 2,
                  childAspectRatio: isWide ? 1.55 : 1.45,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: filteredPacks.length,
                itemBuilder: (_, i) {
                  final entry = filteredPacks[i];
                  final p = entry.product;
                  final pk = entry.pack;
                  final k = _keyFor(p, pk);
                  final qtyInCart = _cart[k] ?? 0;
                  final price = pk.effectivePriceFor(_pricingTier);

                  return InkWell(
                    onTap: () => _addToCart(p, pk),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: qtyInCart > 0 ? primary : Colors.black12,
                          width: qtyInCart > 0 ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              if (qtyInCart > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: primary,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'x$qtyInCart',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            '${pk.label}${p.hsnCode.isNotEmpty ? " · HSN ${p.hsnCode}" : ""}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey.shade600),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                TemplateEngine.formatMoney(price),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: primary,
                                ),
                              ),
                              Text(
                                'Stk: ${pk.finishedStock.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: pk.finishedStock <= 0
                                      ? Colors.red
                                      : Colors.grey.shade600,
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
          ],
        );

        final body = isWide
            ? Row(
                children: [
                  Expanded(flex: 6, child: catalogWidget),
                  const VerticalDivider(width: 1),
                  Expanded(
                    flex: 4,
                    child: _buildCartPanel(customers, primary),
                  ),
                ],
              )
            : Stack(
                children: [
                  catalogWidget,
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(14),
                      color: primary,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (mCtx) => SizedBox(
                              height: MediaQuery.sizeOf(mCtx).height * 0.82,
                              child: StatefulBuilder(
                                builder: (mCtx, setM) => _buildCartPanel(
                                  customers,
                                  primary,
                                  inBottomSheet: true,
                                  onDone: () => Navigator.pop(mCtx),
                                ),
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.shopping_bag_outlined,
                                  color: Colors.white),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '$cartCount item(s) · ${TemplateEngine.formatMoney(totals.total)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Text(
                                s.t('pos_checkout_btn'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right,
                                  color: Colors.white),
                            ],
                          ),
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
            title: Text(s.t('tile_mobile_pos')),
            backgroundColor: primary,
            foregroundColor: Colors.white,
          ),
          body: body,
        );
      },
    );
  }
}
