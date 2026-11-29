import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/business_profile.dart';
import '../models/delivery_rules.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/message_history_view.dart';
import 'bin_screen.dart';

class OrdersScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final List<ProductModel> products;
  final List<TemplateModel> templates;
  final List<OrderModel> orders;
  final AppStrings s;
  final VoidCallback? onOpenBin;
  final VoidCallback? onOpenBulkPending;

  const OrdersScreen({
    super.key,
    required this.service,
    required this.profile,
    this.rules = const DeliveryRules(),
    required this.products,
    required this.templates,
    required this.orders,
    required this.s,
    this.onOpenBin,
    this.onOpenBulkPending,
  });

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _filterStatus = ''; // '' = All Order Statuses
  String _filterPayment = ''; // '' = All Payment Statuses
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openStatusDialog(OrderModel order) async {
    final s = widget.s;
    String selectedStatus = OrderModel.statuses.contains(order.status)
        ? order.status
        : OrderModel.statuses.first;
    final trackingCtrl = TextEditingController(text: order.trackingId);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.t('change_status_title'),
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('order_status_label'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: OrderModel.statuses
                      .map((st) => DropdownMenuItem(value: st, child: Text(st)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() => selectedStatus = v);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: trackingCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('tracking_id'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.t('change_status_q'),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('confirm')),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await widget.service.updateOrderStatus(
          orderId: order.id,
          status: selectedStatus,
          trackingId: trackingCtrl.text.trim(),
        );
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('status_updated'));
        }
      } catch (_) {
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
        }
      }
    }
  }

  Future<void> _openPaymentDialog(OrderModel order) async {
    final s = widget.s;
    String selectedPay = OrderModel.paymentStatuses.contains(order.paymentStatus)
        ? order.paymentStatus
        : 'Pending';
    String selectedMode = OrderModel.paymentModes.contains(order.paymentMode)
        ? order.paymentMode
        : 'UPI';
    final paidCtrl = TextEditingController(
      text: order.paidAmount > 0 ? '${order.paidAmount.toInt()}' : '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.t('change_payment_title'),
              style:
                  const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${s.t("total")}: ${TemplateEngine.formatMoney(order.totalAmount)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedPay,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('payment_status'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: OrderModel.paymentStatuses
                      .map((st) => DropdownMenuItem(value: st, child: Text(st)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        selectedPay = v;
                        if (v == 'Paid') {
                          paidCtrl.text = '${order.totalAmount.toInt()}';
                        } else if (v == 'Pending') {
                          paidCtrl.text = '0';
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedMode,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('payment_mode'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: OrderModel.paymentModes
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() => selectedMode = v);
                    }
                  },
                ),
                if (selectedPay == 'Partial') ...[
                  const SizedBox(height: 10),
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
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.t('confirm')),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final paidAmt = selectedPay == 'Paid'
          ? order.totalAmount
          : (selectedPay == 'Partial'
              ? (double.tryParse(paidCtrl.text.trim()) ?? 0)
                  .clamp(0.0, order.totalAmount)
              : 0.0);
      try {
        await widget.service.updateOrderPayment(
          orderId: order.id,
          paymentStatus: selectedPay,
          paidAmount: paidAmt,
          paymentMode: selectedMode,
        );
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('payment_updated'));
        }
      } catch (_) {
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
        }
      }
    }
  }

  Future<void> _openEditOrderSheet(OrderModel order) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: order.customerName);
    final phoneCtrl = TextEditingController(text: order.phone);
    final addrCtrl = TextEditingController(text: order.address);
    final pinCtrl = TextEditingController(text: order.pincode);
    final distCtrl = TextEditingController(text: order.district);
    final supplyCtrl = TextEditingController(text: order.placeOfSupply);
    final gstinCtrl = TextEditingController(text: order.customerGstin);
    final trackCtrl = TextEditingController(text: order.trackingId);
    final notesCtrl = TextEditingController(text: order.notes);
    final discPctCtrl = TextEditingController(
      text: order.discountPercent > 0
          ? (order.discountPercent == order.discountPercent.roundToDouble()
              ? '${order.discountPercent.toInt()}'
              : order.discountPercent.toStringAsFixed(1))
          : '',
    );
    final discFlatCtrl = TextEditingController(
      text: (order.discountPercent <= 0 && order.discountAmount > 0)
          ? (order.discountAmount == order.discountAmount.roundToDouble()
              ? '${order.discountAmount.toInt()}'
              : order.discountAmount.toStringAsFixed(2))
          : '',
    );

    final baseCalc = DeliveryCalculator.calculate(
      items: order.items,
      rules: widget.rules,
      discountPercent: order.discountPercent > 0 ? order.discountPercent : null,
      discountFlatAmount:
          (order.discountPercent <= 0 && order.discountAmount > 0)
              ? order.discountAmount
              : null,
    );
    final hasCustomDelivery =
        (baseCalc.deliveryCharge - order.deliveryCharge).abs() > 0.01;
    final deliveryOverrideCtrl = TextEditingController(
      text: hasCustomDelivery
          ? (order.deliveryCharge == order.deliveryCharge.roundToDouble()
              ? '${order.deliveryCharge.toInt()}'
              : order.deliveryCharge.toStringAsFixed(2))
          : '',
    );

    final editItems = List<OrderItem>.from(order.items);
    final qtyCtrls = editItems
        .map((it) => TextEditingController(text: '${it.quantity}'))
        .toList();

    String editOrderStatus = OrderModel.statuses.contains(order.status)
        ? order.status
        : OrderModel.statuses.first;
    String editPayStatus =
        OrderModel.paymentStatuses.contains(order.paymentStatus)
            ? order.paymentStatus
            : 'Pending';
    String editPayMode = OrderModel.paymentModes.contains(order.paymentMode)
        ? order.paymentMode
        : 'UPI';

    bool? initialVerified = PincodeService.verifyInterStateSupply(
      businessState: widget.profile.businessState,
      businessStateCode: widget.profile.businessStateCode,
      businessPincode: widget.profile.businessPincode,
      customerState: order.placeOfSupply,
      customerPincode: order.pincode,
    );
    bool editInterState = initialVerified ?? false;
    bool supplyVerified = initialVerified != null;
    bool lookingUpPin = false;
    final paidAmtCtrl = TextEditingController(
      text: order.paidAmount > 0 ? '${order.paidAmount.toInt()}' : '',
    );

    void syncEditSupply() {
      final verified = PincodeService.verifyInterStateSupply(
        businessState: widget.profile.businessState,
        businessStateCode: widget.profile.businessStateCode,
        businessPincode: widget.profile.businessPincode,
        customerState: supplyCtrl.text,
        customerPincode: pinCtrl.text,
      );
      if (verified != null) {
        editInterState = verified;
        supplyVerified = true;
      } else {
        editInterState = false;
        supplyVerified = false;
      }
    }

    PriceBreakdown computeEditCalc() {
      final activeItems = editItems.where((it) => it.quantity > 0).toList();
      return DeliveryCalculator.calculate(
        items: activeItems,
        rules: widget.rules,
        manualDeliveryOverride:
            double.tryParse(deliveryOverrideCtrl.text.trim()),
        discountPercent: double.tryParse(discPctCtrl.text.trim()),
        discountFlatAmount: double.tryParse(discFlatCtrl.text.trim()),
      );
    }

    Future<void> pickProductToAdd(
        BuildContext sheetCtx, StateSetter setModalState) async {
      final activeProducts = widget.products.where((p) => p.active).toList();
      final picked = await showModalBottomSheet<(ProductModel, ProductPack)>(
        context: sheetCtx,
        useSafeArea: true,
        builder: (pCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.t('add_product_item'),
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: activeProducts.isEmpty
                      ? Center(child: Text(s.t('no_products')))
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final prod in activeProducts)
                              for (final pack in prod.packs)
                                ListTile(
                                  dense: true,
                                  title: Text('${prod.name} (${pack.label})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13)),
                                  subtitle: Text(
                                    '${TemplateEngine.formatMoney(pack.price)} · ${pack.deliveryCharge <= 0 ? s.t("free_delivery") : "+${TemplateEngine.formatMoney(pack.deliveryCharge)}"}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: const Icon(
                                      Icons.add_circle_outline,
                                      size: 18),
                                  onTap: () => Navigator.pop(pCtx, (prod, pack)),
                                ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      );
      if (picked == null) return;
      final (prod, pack) = picked;
      setModalState(() {
        final existingIdx = editItems.indexWhere(
          (it) => it.productId == prod.id && it.packLabel == pack.label,
        );
        if (existingIdx >= 0) {
          final nextQty = editItems[existingIdx].quantity + 1;
          editItems[existingIdx] =
              editItems[existingIdx].copyWith(quantity: nextQty);
          qtyCtrls[existingIdx].text = '$nextQty';
        } else {
          editItems.add(
            OrderItem(
              productId: prod.id,
              productName: prod.name,
              packLabel: pack.label,
              unitPrice: pack.price,
              packDeliveryCharge: pack.deliveryCharge,
              quantity: 1,
              hsnCode: prod.hsnCode,
              gstPercent: prod.gstPercent,
              gstInclusive: prod.gstInclusive,
            ),
          );
          qtyCtrls.add(TextEditingController(text: '1'));
        }
      });
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final editCalc = computeEditCalc();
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
                    s.t('edit_order'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('customer_name'),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: s.t('whatsapp_number'),
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: addrCtrl,
                    maxLines: 2,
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
                          controller: pinCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          onChanged: (v) async {
                            final clean = v.replaceAll(RegExp(r'[^0-9]'), '');
                            if (clean.length == 6) {
                              setModalState(() => lookingUpPin = true);
                              final res = await PincodeService.lookup(clean);
                              if (!ctx.mounted) return;
                              setModalState(() {
                                lookingUpPin = false;
                                if (res != null) {
                                  if (res.district.isNotEmpty) {
                                    distCtrl.text = res.district;
                                  }
                                  supplyCtrl.text = res.state;
                                }
                                syncEditSupply();
                              });
                            } else {
                              setModalState(syncEditSupply);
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
                          controller: distCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('district'),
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
                          controller: supplyCtrl,
                          onChanged: (_) => setModalState(syncEditSupply),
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
                        child: TextField(
                          controller: gstinCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('customer_gstin'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          supplyVerified
                              ? Icons.verified_outlined
                              : Icons.location_on_outlined,
                          size: 14,
                          color: supplyVerified && editInterState
                              ? Colors.indigo.shade700
                              : Colors.teal.shade700,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            supplyVerified
                                ? (editInterState
                                    ? s.t('supply_verified_inter')
                                    : s.t('supply_verified_intra'))
                                : s.t('supply_default_intra'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: supplyVerified && editInterState
                                  ? Colors.indigo.shade700
                                  : Colors.teal.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Editable Products & Packs Section
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.t('order_items_edit'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 28),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () =>
                                  pickProductToAdd(ctx, setModalState),
                              icon: const Icon(Icons.add, size: 14),
                              label: Text(s.t('add_product_item'),
                                  style: const TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        for (int idx = 0; idx < editItems.length; idx++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${editItems[idx].productName} (${editItems[idx].packLabel})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      Text(
                                        '${TemplateEngine.formatMoney(editItems[idx].unitPrice)} × ${editItems[idx].quantity} = ${TemplateEngine.formatMoney(editItems[idx].lineSubtotal)}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 58,
                                  child: TextField(
                                    controller: qtyCtrls[idx],
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                    onChanged: (v) {
                                      setModalState(() {
                                        final q = int.tryParse(v.trim()) ?? 0;
                                        editItems[idx] = editItems[idx]
                                            .copyWith(quantity: q);
                                      });
                                    },
                                    decoration: InputDecoration(
                                      hintText: '0',
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 6),
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                      minWidth: 28, minHeight: 28),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.close,
                                      size: 16, color: Colors.red),
                                  onPressed: () {
                                    setModalState(() {
                                      qtyCtrls[idx].dispose();
                                      qtyCtrls.removeAt(idx);
                                      editItems.removeAt(idx);
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: discPctCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                onChanged: (v) {
                                  if (v.trim().isNotEmpty &&
                                      discFlatCtrl.text.isNotEmpty) {
                                    discFlatCtrl.clear();
                                  }
                                  setModalState(() {});
                                },
                                decoration: InputDecoration(
                                  labelText: s.t('discount_percent'),
                                  hintText: '0',
                                  suffixText: '%',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: discFlatCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                onChanged: (v) {
                                  if (v.trim().isNotEmpty &&
                                      discPctCtrl.text.isNotEmpty) {
                                    discPctCtrl.clear();
                                  }
                                  setModalState(() {});
                                },
                                decoration: InputDecoration(
                                  labelText: s.t('discount_amount'),
                                  hintText: '0',
                                  prefixText: '₹',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: deliveryOverrideCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                onChanged: (_) => setModalState(() {}),
                                decoration: InputDecoration(
                                  labelText: s.t('override_delivery'),
                                  hintText: 'Auto',
                                  prefixText: '₹',
                                  isDense: true,
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${s.t("items_total")}: ${TemplateEngine.formatMoney(editCalc.subtotal)}  ·  ${s.t("delivery")}: ${TemplateEngine.formatMoney(editCalc.deliveryCharge)}  ·  ${s.t("total")}: ${TemplateEngine.formatMoney(editCalc.total)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: editOrderStatus,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('order_status_label'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: OrderModel.statuses
                              .map((st) =>
                                  DropdownMenuItem(value: st, child: Text(st)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() => editOrderStatus = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: editPayStatus,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('payment_status'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: OrderModel.paymentStatuses
                              .map((st) =>
                                  DropdownMenuItem(value: st, child: Text(st)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() => editPayStatus = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: editPayMode,
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('payment_mode'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: OrderModel.paymentModes
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setModalState(() => editPayMode = v);
                      }
                    },
                  ),
                  if (editPayStatus == 'Partial') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: paidAmtCtrl,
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
                  ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: trackCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('tracking_id'),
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
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(s.t('cancel')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () async {
                            final ok = await UiHelpers.confirmDialog(
                              ctx,
                              title: s.t('confirm_save'),
                              message: s.t('save_changes_q'),
                              confirmLabel: s.t('save'),
                              cancelLabel: s.t('cancel'),
                            );
                            if (!ok) return;
                            final finalCalc = computeEditCalc();
                            final finalTotal = finalCalc.total;
                            final resolvedPaidAmt = editPayStatus == 'Paid'
                                ? finalTotal
                                : (editPayStatus == 'Partial'
                                    ? (double.tryParse(
                                                paidAmtCtrl.text.trim()) ??
                                            0)
                                        .clamp(0.0, finalTotal)
                                    : 0.0);
                            try {
                              await widget.service.saveOrder(order.copyWith(
                                customerName: nameCtrl.text.trim().isEmpty
                                    ? order.customerName
                                    : nameCtrl.text.trim(),
                                phone: phoneCtrl.text.trim(),
                                address: addrCtrl.text.trim(),
                                pincode: pinCtrl.text.trim(),
                                district: distCtrl.text.trim(),
                                placeOfSupply: supplyCtrl.text.trim(),
                                customerGstin:
                                    gstinCtrl.text.trim().toUpperCase(),
                                isInterState: editInterState,
                                items: finalCalc.resolvedItems,
                                subtotal: finalCalc.subtotal,
                                taxableSubtotal: finalCalc.taxableTotal,
                                totalTax: finalCalc.taxTotal,
                                discountPercent: finalCalc.discountPercent,
                                discountAmount: finalCalc.discountAmount,
                                deliveryCharge: finalCalc.deliveryCharge,
                                totalAmount: finalTotal,
                                status: editOrderStatus,
                                paymentStatus: editPayStatus,
                                paymentMode: editPayMode,
                                paidAmount: resolvedPaidAmt,
                                paidAt: editPayStatus == 'Pending'
                                    ? null
                                    : (order.paidAt ?? DateTime.now()),
                                trackingId: trackCtrl.text.trim(),
                                notes: notesCtrl.text.trim(),
                              ));
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                UiHelpers.showFeedback(
                                    context, s.t('order_updated'));
                              }
                            } catch (_) {
                              if (mounted) {
                                UiHelpers.showFeedback(
                                    context, s.t('action_failed'),
                                    isError: true);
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
    nameCtrl.dispose();
    phoneCtrl.dispose();
    addrCtrl.dispose();
    pinCtrl.dispose();
    distCtrl.dispose();
    supplyCtrl.dispose();
    gstinCtrl.dispose();
    trackCtrl.dispose();
    notesCtrl.dispose();
    discPctCtrl.dispose();
    discFlatCtrl.dispose();
    deliveryOverrideCtrl.dispose();
    paidAmtCtrl.dispose();
    for (final c in qtyCtrls) {
      c.dispose();
    }
  }

  Future<void> _openStageWhatsApp(
    OrderModel order,
    String stage, {
    String? trackingIdOverride,
  }) async {
    final s = widget.s;
    if (order.phone.trim().isEmpty) {
      UiHelpers.showFeedback(context, s.t('enter_phone_first'), isError: true);
      return;
    }
    final lang = widget.profile.appLanguage;
    final built = TemplateEngine.buildOrderStatusMessage(
      profile: widget.profile,
      products: widget.products,
      templates: widget.templates,
      lang: lang,
      orderStatus: order.status,
      paymentStatus: order.paymentStatus,
      paymentMode: order.paymentMode,
      orderItems: order.items,
      subtotal: order.subtotal,
      discountAmount: order.discountAmount,
      discountPercent: order.discountPercent,
      taxAmount: order.totalTax,
      deliveryCharge: order.deliveryCharge,
      totalAmount: order.totalAmount,
      paidAmount: order.effectivePaidAmount,
      balanceDue: order.balanceDue,
      customerName: order.customerName,
      customerPhone: order.phone,
      customerAddress: order.address,
      invoiceNumber: order.displayInvoiceNumber,
      packSummary: order.itemsSummary,
      trackingId: trackingIdOverride ?? order.trackingId,
      stageOverride: stage,
    );
    await WhatsAppService.openDirectChat(
      phone: order.phone,
      message: built.message,
      logMeta: WhatsAppLogMeta(
        recipientName: order.customerName,
        orderId: order.id,
        templateId: built.template?.id ?? 'cod_confirm',
        templateTitle: built.template?.title ?? 'COD Confirmation',
        stage: built.stage,
        lang: lang,
        mode: 'order_stage',
      ),
    );
  }

  Future<void> _openOrderPdfChooser({
    required String title,
    required String filename,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    final s = widget.s;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'download'),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: Text(s.t('download_pdf')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'print'),
                icon: const Icon(Icons.print_rounded, size: 18),
                label: Text(s.t('print_preview_a4')),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    try {
      final bytes = await buildBytes();
      if (action == 'download') {
        await PdfDocumentService.downloadOrSharePdf(bytes, filename);
      } else {
        await PdfDocumentService.printOrPreviewA4(bytes, filename);
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _quickSendPayment(OrderModel order) async {
    await _openStageWhatsApp(order, 'payment');
  }

  Future<void> _quickMarkPaid(OrderModel order) async {
    final s = widget.s;
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('mark_paid'),
      message: s.t('confirm_mark_paid_q'),
      confirmLabel: s.t('confirm'),
      cancelLabel: s.t('cancel'),
    );
    if (!ok) return;
    try {
      await widget.service.updateOrderPayment(
        orderId: order.id,
        paymentStatus: 'Paid',
        paidAmount: order.totalAmount,
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('payment_updated'));
      }
      await _openStageWhatsApp(order, 'paid');
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _quickDispatch(OrderModel order) async {
    final s = widget.s;
    final trackingCtrl = TextEditingController(text: order.trackingId);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.t('dispatch_order'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: trackingCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: s.t('tracking_id'),
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('save_and_whatsapp')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final trackingId = trackingCtrl.text.trim();
    try {
      await widget.service.updateOrderStatus(
        orderId: order.id,
        status: 'Dispatched',
        trackingId: trackingId,
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('status_updated'));
      }
      await _openStageWhatsApp(
        order,
        'dispatched',
        trackingIdOverride: trackingId,
      );
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _quickSendReview(OrderModel order) async {
    final s = widget.s;
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('send_review'),
      message: s.t('confirm_send_review_q'),
      confirmLabel: s.t('confirm'),
      cancelLabel: s.t('cancel'),
    );
    if (!ok) return;
    try {
      await widget.service.updateOrderStatus(
        orderId: order.id,
        status: 'Review Sent',
        reviewSent: true,
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('status_updated'));
      }
      await _openStageWhatsApp(order, 'review');
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Color _orderStatusColor(String status) {
    switch (status) {
      case 'Confirmed':
        return Colors.blue;
      case 'Dispatched':
        return Colors.purple;
      case 'Delivered':
        return Colors.green;
      case 'Review Sent':
        return Colors.teal;
      default:
        return Colors.orange.shade800;
    }
  }

  Color _paymentStatusColor(String payStatus) {
    switch (payStatus) {
      case 'Paid':
        return Colors.green.shade700;
      case 'Partial':
        return Colors.amber.shade900;
      default:
        return Colors.red.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final pendingCount = widget.orders.where((o) => o.isPaymentPending).length;

    final filteredOrders = widget.orders.where((o) {
      if (_filterStatus.isNotEmpty && o.status != _filterStatus) {
        return false;
      }
      if (_filterPayment.isNotEmpty && o.paymentStatus != _filterPayment) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = o.customerName.toLowerCase().contains(q);
        final matchPhone = o.phone.contains(q);
        final matchId = o.id.toLowerCase().contains(q);
        final matchTrack = o.trackingId.toLowerCase().contains(q);
        if (!matchName && !matchPhone && !matchId && !matchTrack) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                        decoration: InputDecoration(
                          labelText: s.t('search_orders_label'),
                          hintText: s.t('search_orders_hint'),
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    if (widget.onOpenBulkPending != null &&
                        pendingCount > 0) ...[
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: widget.onOpenBulkPending,
                        icon: const Icon(Icons.campaign_rounded, size: 16),
                        label: Text(
                          '${s.t("bulk_remind_due")} ($pendingCount)',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      tooltip: s.t('bin_title'),
                      onPressed: () {
                        if (widget.onOpenBin != null) {
                          widget.onOpenBin!();
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  BinScreen(service: widget.service),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _paymentFilterChip('', s.t('all_payments'), primary),
                      const SizedBox(width: 6),
                      for (final ps in OrderModel.paymentStatuses)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _paymentFilterChip(
                              ps, 'Pay: $ps', _paymentStatusColor(ps)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('', s.t('all')),
                      const SizedBox(width: 6),
                      for (final st in OrderModel.statuses)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _filterChip(st, st),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: filteredOrders.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 10),
                        Text(
                          s.t('no_orders_found'),
                          style: TextStyle(
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 80),
                    itemCount: filteredOrders.length,
                    itemBuilder: (ctx, i) {
                      final order = filteredOrders[i];
                      final statusColor = _orderStatusColor(order.status);
                      final payColor =
                          _paymentStatusColor(order.paymentStatus);
                      final canDispatch = order.status != 'Dispatched' &&
                          order.status != 'Delivered' &&
                          order.status != 'Review Sent';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          childrenPadding:
                              const EdgeInsets.fromLTRB(12, 0, 12, 12),
                          leading: CircleAvatar(
                            backgroundColor: primary.withValues(alpha: 0.12),
                            child: Text(
                              order.customerName.isNotEmpty
                                  ? order.customerName[0].toUpperCase()
                                  : 'C',
                              style: TextStyle(
                                  color: primary, fontWeight: FontWeight.w800),
                            ),
                          ),
                          title: Text(
                            order.customerName,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${order.phone} · ${TemplateEngine.formatMoney(order.totalAmount)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700),
                                  children: [
                                    TextSpan(
                                      text: 'Order: ${order.status}',
                                      style: TextStyle(color: statusColor),
                                    ),
                                    TextSpan(
                                      text: '  ·  ',
                                      style: TextStyle(
                                          color: Colors.grey.shade500),
                                    ),
                                    TextSpan(
                                      text: order.isPartialPaid
                                          ? 'Pay: Partial (${TemplateEngine.formatMoney(order.effectivePaidAmount)}/${TemplateEngine.formatMoney(order.totalAmount)})${order.paymentMode.isNotEmpty ? " · ${order.paymentMode}" : ""}'
                                          : 'Pay: ${order.paymentStatus}${order.paymentMode.isNotEmpty ? " · ${order.paymentMode}" : ""}',
                                      style: TextStyle(color: payColor),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          children: [
                            const Divider(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                    '${s.t('date')}: ${order.createdAt.toLocal().toString().substring(0, 16)}',
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey)),
                                if (order.trackingId.isNotEmpty)
                                  Text('Track: ${order.trackingId}',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...order.items.map((item) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                          '${item.productName} (${item.packLabel}) x${item.quantity}',
                                          style:
                                              const TextStyle(fontSize: 12)),
                                      Text(
                                          '₹${item.lineSubtotal.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                )),
                            if (order.discountAmount > 0)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(s.t('discount'),
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xFF0F766E),
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                      TemplateEngine.formatDiscount(
                                        order.discountAmount,
                                        discountPercent: order.discountPercent,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF0F766E),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(s.t('delivery'),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade700)),
                                  Text(
                                    order.deliveryCharge <= 0
                                        ? s.t('free_delivery')
                                        : TemplateEngine.formatMoney(
                                            order.deliveryCharge),
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            if (order.isPaymentPending)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(s.t('balance_due'),
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.red.shade700)),
                                    Text(
                                      TemplateEngine.formatMoney(
                                          order.balanceDue),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.red.shade700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (order.address.isNotEmpty ||
                                order.pincode.isNotEmpty ||
                                order.placeOfSupply.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Address: ${[
                                    if (order.address.isNotEmpty) order.address,
                                    if (order.district.isNotEmpty) order.district,
                                    if (order.placeOfSupply.isNotEmpty)
                                      order.placeOfSupply,
                                    if (order.pincode.isNotEmpty)
                                      'PIN: ${order.pincode}',
                                  ].join(', ')}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                            if (order.notes.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text('${s.t('notes')}: ${order.notes}',
                                    style: const TextStyle(fontSize: 11.5)),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Builder(builder: (context) {
                              final compactOutlined = OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              );
                              ButtonStyle compactFilled(Color bg) =>
                                  FilledButton.styleFrom(
                                    backgroundColor: bg,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                  );
                              const compactIconConstraints = BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              );

                              final defaultStage =
                                  TemplateEngine.resolveOrderStage(
                                orderStatus: order.status,
                                paymentStatus: order.paymentStatus,
                                paymentMode: order.paymentMode,
                                hasItems: order.items.isNotEmpty,
                              );

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (order.isPaymentPending) ...[
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  const Color(0xFF0F766E),
                                              side: const BorderSide(
                                                  color: Color(0xFF0F766E)),
                                              minimumSize: const Size(0, 32),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: () =>
                                                _quickSendPayment(order),
                                            icon: const Icon(
                                                Icons.qr_code_2_rounded,
                                                size: 14),
                                            label: Text(s.t('send_payment'),
                                                style: const TextStyle(
                                                    fontSize: 11)),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: FilledButton.icon(
                                            style: compactFilled(
                                                Colors.blue.shade700),
                                            onPressed: () =>
                                                _quickMarkPaid(order),
                                            icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 14),
                                            label: Text(s.t('mark_paid'),
                                                style: const TextStyle(
                                                    fontSize: 11)),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  if (canDispatch) ...[
                                    FilledButton.icon(
                                      style:
                                          compactFilled(Colors.purple.shade700),
                                      onPressed: () => _quickDispatch(order),
                                      icon: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 14),
                                      label: Text(s.t('dispatch_order'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                    const SizedBox(height: 6),
                                  ] else if ((order.status == 'Dispatched' ||
                                          order.status == 'Delivered') &&
                                      !order.reviewSent) ...[
                                    FilledButton.icon(
                                      style:
                                          compactFilled(Colors.teal.shade700),
                                      onPressed: () => _quickSendReview(order),
                                      icon: const Icon(
                                          Icons.star_outline_rounded,
                                          size: 14),
                                      label: Text(s.t('send_review'),
                                          style: const TextStyle(fontSize: 11)),
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: compactOutlined,
                                          onPressed: () =>
                                              _openOrderPdfChooser(
                                            title:
                                                '${s.t("gst_invoice_pdf")} (${order.displayInvoiceNumber})',
                                            filename:
                                                '${order.displayInvoiceNumber}_invoice.pdf',
                                            buildBytes: () => PdfDocumentService
                                                .buildGstTaxInvoicesPdf(
                                              orders: [order],
                                              profile: widget.profile,
                                              products: widget.products,
                                            ),
                                          ),
                                          icon: const Icon(
                                              Icons.picture_as_pdf_outlined,
                                              size: 14),
                                          label: Text(s.t('gst_invoice_pdf'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: compactOutlined,
                                          onPressed: () =>
                                              _openOrderPdfChooser(
                                            title:
                                                '${s.t("packing_slip_pdf")} (${order.displayInvoiceNumber})',
                                            filename:
                                                '${order.displayInvoiceNumber}_packing_slip.pdf',
                                            buildBytes: () => PdfDocumentService
                                                .buildPackingSlipsPdf(
                                              orders: [order],
                                              profile: widget.profile,
                                              twoPerPage: false,
                                            ),
                                          ),
                                          icon: const Icon(
                                              Icons.local_shipping_outlined,
                                              size: 14),
                                          label: Text(s.t('packing_slip_pdf'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: compactOutlined,
                                          onPressed: () =>
                                              _openPaymentDialog(order),
                                          icon: const Icon(
                                              Icons.payments_outlined,
                                              size: 14),
                                          label: Text(s.t('update_payment'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: compactOutlined,
                                          onPressed: () =>
                                              _openStatusDialog(order),
                                          icon: const Icon(Icons.swap_horiz,
                                              size: 14),
                                          label: Text(s.t('update_status'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          style: compactFilled(
                                              const Color(0xFF16A34A)),
                                          onPressed: () => _openStageWhatsApp(
                                            order,
                                            defaultStage,
                                          ),
                                          icon: const Icon(Icons.send_rounded,
                                              size: 14),
                                          label: Text(s.t('send_whatsapp'),
                                              style: const TextStyle(
                                                  fontSize: 11)),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: compactIconConstraints,
                                        padding: const EdgeInsets.all(4),
                                        tooltip: s.t('view_msg_logs'),
                                        onPressed: () =>
                                            showOrderMessageHistorySheet(
                                          context: context,
                                          service: widget.service,
                                          s: s,
                                          primaryColor: primary,
                                          orderId: order.id,
                                          customerName: order.customerName,
                                          phone: order.phone,
                                          order: order,
                                          profile: widget.profile,
                                          products: widget.products,
                                          templates: widget.templates,
                                        ),
                                        icon: const Icon(Icons.history_rounded,
                                            size: 18),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: compactIconConstraints,
                                        padding: const EdgeInsets.all(4),
                                        tooltip: s.t('edit'),
                                        onPressed: () =>
                                            _openEditOrderSheet(order),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 17),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        constraints: compactIconConstraints,
                                        padding: const EdgeInsets.all(4),
                                        tooltip: s.t('delete'),
                                        onPressed: () async {
                                          final confirm =
                                              await UiHelpers.confirmDialog(
                                            context,
                                            title: s.t('confirm_delete'),
                                            message: s.t('delete_order_q'),
                                            confirmLabel: s.t('delete'),
                                            cancelLabel: s.t('cancel'),
                                            isDestructive: true,
                                          );
                                          if (!confirm) return;
                                          try {
                                            await widget.service
                                                .softDeleteOrder(order.id);
                                            if (context.mounted) {
                                              UiHelpers.showFeedback(context,
                                                  s.t('order_moved_bin'));
                                            }
                                          } catch (_) {
                                            if (context.mounted) {
                                              UiHelpers.showFeedback(context,
                                                  s.t('action_failed'),
                                                  isError: true);
                                            }
                                          }
                                        },
                                        icon: const Icon(Icons.delete_outline,
                                            size: 17, color: Colors.red),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            }),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String status, String label) {
    final selected = _filterStatus == status;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              fontSize: 11, color: selected ? Colors.white : Colors.black87)),
      selected: selected,
      selectedColor: Color(widget.profile.primaryColorHex),
      backgroundColor: Colors.grey.shade200,
      onSelected: (bool val) {
        setState(() => _filterStatus = val ? status : '');
      },
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _paymentFilterChip(String payStatus, String label, Color color) {
    final selected = _filterPayment == payStatus;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              fontSize: 11, color: selected ? Colors.white : Colors.black87)),
      selected: selected,
      selectedColor: color,
      backgroundColor: Colors.grey.shade100,
      onSelected: (bool val) {
        setState(() => _filterPayment = val ? payStatus : '');
      },
      visualDensity: VisualDensity.compact,
    );
  }
}
