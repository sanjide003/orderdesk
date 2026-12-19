import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/business_profile.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/inventory_service.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/thermal_printer_service.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/compact_ui.dart';
import '../widgets/message_history_view.dart';
import '../widgets/upi_verify_sheet.dart';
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
  final String currentRole;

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
    this.currentRole = 'owner',
  });

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  String _filterStatus = ''; // '' = All Order Statuses
  String _filterPayment = ''; // '' = All Payment Statuses
  String _filterChannel = ''; // '' | 'direct' | 'retail' | 'wholesale' | 'distributor'
  String _filterApproval = ''; // '' | 'pending_approval' | 'approved' | 'rejected'
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  DateFilterSelection _dateFilter = DateFilterSelection.today;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StockShortageWarning> _checkShortagesFor(
    OrderModel existing, {
    required String targetStatus,
    required List<OrderItem> targetItems,
    bool? isApprovedOverride,
  }) {
    return InventoryService.checkOrderStockShortages(
      targetStatus: targetStatus,
      isDeleted: false,
      targetItems: targetItems,
      products: widget.products,
      previouslyDeducted: existing.stockDeducted,
      previousDeductedItems: existing.stockDeductedItems,
      autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
      isApprovedOrder: isApprovedOverride ?? existing.isApprovedOrder,
    );
  }

  String _formatShortageMessage(
      AppStrings s, List<StockShortageWarning> shortages) {
    final detail = shortages
        .map((e) =>
            '${e.productName} (${e.packLabel}): ${e.availableStock.toInt()}/${e.requiredDelta.toInt()}')
        .join(', ');
    return '${s.t('shortage_blocked')} [$detail]';
  }

  bool _checkPeriodLocked(OrderModel order) {
    if (AccountingService.isDateLocked(
        order.createdAt, widget.profile.lockedPeriodMonth)) {
      UiHelpers.showFeedback(context, widget.s.t('period_locked_error'),
          isError: true);
      return true;
    }
    return false;
  }

  Future<void> _openStatusDialog(OrderModel order) async {
    if (_checkPeriodLocked(order)) return;
    final s = widget.s;
    String selectedStatus = OrderModel.statuses.contains(order.status)
        ? order.status
        : OrderModel.statuses.first;
    final trackingCtrl = TextEditingController(text: order.trackingId);
    final rtoLossCtrl = TextEditingController(
      text: order.rtoLossCharge > 0 ? order.rtoLossCharge.toStringAsFixed(0) : '',
    );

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
                if (selectedStatus == 'RTO') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: rtoLossCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.t('rto_freight_loss'),
                      prefixText: '₹',
                      hintText: '0',
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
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

    final newTrack = trackingCtrl.text.trim();
    final rtoLoss = double.tryParse(rtoLossCtrl.text.trim()) ?? 0;
    rtoLossCtrl.dispose();
    trackingCtrl.dispose();

    if (confirmed == true) {
      if (selectedStatus == 'RTO') {
        try {
          await widget.service.recordRtoOrder(
            order,
            rtoLossCharge: rtoLoss,
            restoreStock: widget.profile.autoDeductStockOnOrderConfirm,
          );
          if (newTrack.isNotEmpty && newTrack != order.trackingId) {
            await widget.service.updateOrderStatus(
              orderId: order.id,
              status: 'RTO',
              trackingId: newTrack,
            );
          }
          await widget.service.logAudit(
            action: 'MARK_RTO',
            entityType: 'order',
            entityId: order.id,
            summary:
                '${order.displayInvoiceNumber} -> RTO (Freight loss ₹${rtoLoss.toStringAsFixed(0)})',
          );
          if (mounted) {
            UiHelpers.showFeedback(context, s.t('rto_recorded'));
          }
          await _promptStatusWhatsApp(
            order.copyWith(
              status: 'RTO',
              trackingId: newTrack,
              rtoLossCharge: rtoLoss,
            ),
          );
        } catch (_) {
          if (mounted) {
            UiHelpers.showFeedback(context, s.t('action_failed'),
                isError: true);
          }
        }
        return;
      }

      final shortages = _checkShortagesFor(
        order,
        targetStatus: selectedStatus,
        targetItems: order.items,
      );
      if (shortages.isNotEmpty && widget.profile.blockInsufficientStock) {
        if (mounted) {
          UiHelpers.showFeedback(
            context,
            _formatShortageMessage(s, shortages),
            isError: true,
          );
        }
        return;
      }
      try {
        await widget.service.updateOrderStatus(
          orderId: order.id,
          status: selectedStatus,
          trackingId: newTrack,
        );
        await widget.service.syncOrderFinishedStock(
          orderId: order.id,
          autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
        );
        await widget.service.logAudit(
          action: 'UPDATE_STATUS',
          entityType: 'order',
          entityId: order.id,
          summary: '${order.displayInvoiceNumber} -> $selectedStatus',
        );
        if (mounted) {
          final msg = shortages.isNotEmpty
              ? '${s.t('status_updated')} — ${s.t('shortage_warning')}'
              : s.t('status_updated');
          UiHelpers.showFeedback(context, msg);
        }
        await _promptStatusWhatsApp(
          order.copyWith(
            status: selectedStatus,
            trackingId: newTrack,
            reviewSent:
                selectedStatus == 'Review Sent' ? true : order.reviewSent,
          ),
        );
      } catch (_) {
        if (mounted) {
          UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
        }
      }
    }
  }

  Future<void> _promptStatusWhatsApp(OrderModel updatedOrder) async {
    if (!mounted || updatedOrder.phone.trim().isEmpty) return;
    final s = widget.s;
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('send_status_whatsapp_title'),
      message:
          '${s.t("send_status_whatsapp_msg")} "${updatedOrder.status}" -> ${updatedOrder.customerName}?',
      confirmLabel: s.t('send_whatsapp'),
      cancelLabel: s.t('later'),
    );
    if (!ok || !mounted) return;
    final stage = TemplateEngine.resolveOrderStage(
      orderStatus: updatedOrder.status,
      paymentStatus: updatedOrder.paymentStatus,
      paymentMode: updatedOrder.paymentMode,
      hasItems: updatedOrder.items.isNotEmpty,
      isPromotional: updatedOrder.isPromotional,
    );
    await _openStageWhatsApp(
      updatedOrder,
      stage,
      trackingIdOverride: updatedOrder.trackingId,
    );
  }

  Future<void> _openPaymentDialog(OrderModel order) async {
    if (_checkPeriodLocked(order)) return;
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
        await widget.service.logAudit(
          action: 'UPDATE_PAYMENT',
          entityType: 'order',
          entityId: order.id,
          summary:
              '${order.displayInvoiceNumber} · $selectedPay ($selectedMode) ₹${paidAmt.toStringAsFixed(0)}',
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
    if (_checkPeriodLocked(order)) return;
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
    bool editPromotional = order.isPromotional;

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

    bool saving = false;
    OrderModel? savedUpdatedOrder;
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

                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: editPromotional
                          ? Colors.purple.shade50
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: editPromotional
                            ? Colors.purple.shade300
                            : Colors.black12,
                      ),
                    ),
                    child: SwitchListTile(
                      dense: true,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 10),
                      activeThumbColor: Colors.purple.shade700,
                      secondary: Icon(
                        Icons.card_giftcard_rounded,
                        color: editPromotional
                            ? Colors.purple.shade700
                            : Colors.grey.shade600,
                      ),
                      title: Text(
                        s.t('promo_toggle_title'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: editPromotional
                              ? Colors.purple.shade800
                              : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        s.t('promo_toggle_sub'),
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      value: editPromotional,
                      onChanged: (val) =>
                          setModalState(() => editPromotional = val),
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
                                        editPromotional
                                            ? '${s.t("btn_free")} × ${editItems[idx].quantity} = ₹0'
                                            : '${TemplateEngine.formatMoney(editItems[idx].unitPrice)} × ${editItems[idx].quantity} = ${TemplateEngine.formatMoney(editItems[idx].lineSubtotal)}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: editPromotional
                                              ? Colors.purple.shade700
                                              : Colors.grey.shade700,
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
                        if (!editPromotional) ...[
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
                        ] else ...[
                          const SizedBox(height: 8),
                          Text(
                            '${s.t("promo_badge")}  ·  ${s.t("total")}: ₹0',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.purple.shade800,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (editPromotional)
                    DropdownButtonFormField<String>(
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
                    )
                  else ...[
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
                          .map(
                              (m) => DropdownMenuItem(value: m, child: Text(m)))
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
                    ],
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
                          onPressed: saving ? null : () => Navigator.pop(ctx),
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
                          onPressed: saving
                              ? null
                              : () async {
                                  if (saving) return;
                                  final ok = await UiHelpers.confirmDialog(
                                    ctx,
                                    title: s.t('confirm_save'),
                                    message: s.t('save_changes_q'),
                                    confirmLabel: s.t('save'),
                                    cancelLabel: s.t('cancel'),
                                  );
                                  if (!ok || saving) return;
                            final finalCalc = computeEditCalc();
                            final finalTotal =
                                editPromotional ? 0.0 : finalCalc.total;
                            final resolvedPayStatus =
                                editPromotional ? 'Paid' : editPayStatus;
                            final resolvedPayMode = editPromotional
                                ? 'Promotion'
                                : (editPayMode == 'Promotion'
                                    ? 'UPI'
                                    : editPayMode);
                            final resolvedPaidAmt = editPromotional
                                ? 0.0
                                : (resolvedPayStatus == 'Paid'
                                    ? finalTotal
                                    : (resolvedPayStatus == 'Partial'
                                        ? (double.tryParse(
                                                    paidAmtCtrl.text.trim()) ??
                                                0)
                                            .clamp(0.0, finalTotal)
                                        : 0.0));
                            final shortages = _checkShortagesFor(
                              order,
                              targetStatus: editOrderStatus,
                              targetItems: finalCalc.resolvedItems,
                            );
                            if (shortages.isNotEmpty &&
                                widget.profile.blockInsufficientStock) {
                              if (mounted) {
                                UiHelpers.showFeedback(
                                  context,
                                  _formatShortageMessage(s, shortages),
                                  isError: true,
                                );
                              }
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              final updated = order.copyWith(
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
                                isPromotional: editPromotional,
                                items: finalCalc.resolvedItems,
                                subtotal:
                                    editPromotional ? 0.0 : finalCalc.subtotal,
                                taxableSubtotal: editPromotional
                                    ? 0.0
                                    : finalCalc.taxableTotal,
                                totalTax:
                                    editPromotional ? 0.0 : finalCalc.taxTotal,
                                discountPercent: editPromotional
                                    ? 0.0
                                    : finalCalc.discountPercent,
                                discountAmount: editPromotional
                                    ? 0.0
                                    : finalCalc.discountAmount,
                                deliveryCharge: editPromotional
                                    ? 0.0
                                    : finalCalc.deliveryCharge,
                                totalAmount: finalTotal,
                                status: editOrderStatus,
                                paymentStatus: resolvedPayStatus,
                                paymentMode: resolvedPayMode,
                                paidAmount: resolvedPaidAmt,
                                paidAt:
                                    (editPromotional ||
                                            resolvedPayStatus == 'Pending')
                                        ? null
                                        : (order.paidAt ?? DateTime.now()),
                                trackingId: trackCtrl.text.trim(),
                                notes: notesCtrl.text.trim(),
                              );
                              await widget.service.saveOrder(updated);
                              await widget.service.syncOrderFinishedStock(
                                orderId: order.id,
                                autoDeductEnabled:
                                    widget.profile.autoDeductStockOnOrderConfirm,
                              );
                              await widget.service.logAudit(
                                action: 'UPDATE_ORDER',
                                entityType: 'order',
                                entityId: order.id,
                                summary:
                                    '${order.displayInvoiceNumber} · ${nameCtrl.text.trim()} · ₹${finalTotal.toStringAsFixed(0)}',
                              );
                              savedUpdatedOrder = updated;
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                final msg = shortages.isNotEmpty
                                    ? '${s.t('order_updated')} — ${s.t('shortage_warning')}'
                                    : s.t('order_updated');
                                UiHelpers.showFeedback(context, msg);
                              }
                            } catch (_) {
                              if (ctx.mounted) {
                                setModalState(() => saving = false);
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
    if (savedUpdatedOrder != null && savedUpdatedOrder!.status != order.status) {
      await _promptStatusWhatsApp(savedUpdatedOrder!);
    }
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
    bool forceTextOnly = false,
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
      isPromotional: order.isPromotional,
    );
    final dueAmt =
        order.balanceDue > 0.01 ? order.balanceDue : order.totalAmount;
    final fallbackMeta = TemplateEngine.defaultStageMetadata(built.stage);
    await WhatsAppService.sendOrderMessage(
      phone: order.phone,
      message: built.message,
      profile: widget.profile,
      attachPaymentQr: !forceTextOnly &&
          (built.includePaymentQr || stage == 'payment') &&
          widget.profile.hasAnyPaymentQr,
      attachBrandLogo: !forceTextOnly && built.includeBrandLogo,
      qrAmount: dueAmt,
      qrNote: 'Invoice ${order.displayInvoiceNumber}',
      qrTrRef: order.upiRefId.isNotEmpty
          ? order.upiRefId
          : order.displayInvoiceNumber,
      logMeta: WhatsAppLogMeta(
        recipientName: order.customerName,
        orderId: order.id,
        templateId: built.template?.id ?? fallbackMeta.id,
        templateTitle: built.template?.title ?? fallbackMeta.title,
        stage: built.stage,
        lang: lang,
        mode: 'order_stage',
      ),
    );
  }

  Future<void> _openOrderSendComposer(OrderModel order) async {
    final s = widget.s;
    if (order.phone.trim().isEmpty) {
      UiHelpers.showFeedback(context, s.t('enter_phone_first'), isError: true);
      return;
    }

    final defaultStage = TemplateEngine.resolveOrderStage(
      orderStatus: order.status,
      paymentStatus: order.paymentStatus,
      paymentMode: order.paymentMode,
      hasItems: order.items.isNotEmpty,
      isPromotional: order.isPromotional,
    );

    const statusStages = <({String stage, String label})>[
      (stage: 'inquiry', label: 'Status: New Inquiry'),
      (stage: 'address', label: 'Status: Address Received'),
      (stage: 'confirmed', label: 'Status: Confirmed'),
      (stage: 'dispatched', label: 'Status: Dispatched'),
      (stage: 'delivered', label: 'Status: Delivered'),
      (stage: 'review', label: 'Status: Review Sent'),
      (stage: 'rto', label: 'Status: RTO'),
      (stage: 'payment', label: 'Payment Request & QR'),
      (stage: 'paid', label: 'Payment Received'),
      (stage: 'cod', label: 'COD Confirmation'),
      (stage: 'promotion', label: 'Promotion / Free Sample'),
    ];

    final primaryProdId = order.items.isNotEmpty ? order.items.first.productId : '';
    final choiceItems = <({String key, String label, String stage, TemplateModel? template})>[];
    final representedTplIds = <String>{};

    final sortedTemplates = List<TemplateModel>.from(widget.templates)
      ..sort((a, b) {
        if (a.isStarred != b.isStarred) return a.isStarred ? -1 : 1;
        final cmp = a.order.compareTo(b.order);
        return cmp != 0 ? cmp : a.title.compareTo(b.title);
      });

    for (final st in statusStages) {
      final matched = TemplateEngine.findTemplateForStage(
        sortedTemplates,
        st.stage,
        productId: primaryProdId,
        allowFallbackToFirst: false,
      );
      if (matched != null && matched.productId.isEmpty) {
        representedTplIds.add(matched.id);
      }
      final starPrefix = (matched != null && matched.isStarred) ? '★ ' : '';
      final label = matched != null
          ? '$starPrefix${st.label} (${matched.title})'
          : st.label;
      choiceItems.add((
        key: 'stage:${st.stage}',
        label: label,
        stage: st.stage,
        template: matched,
      ));
    }

    for (final tpl in sortedTemplates) {
      if (representedTplIds.contains(tpl.id)) continue;
      if (tpl.productId.isNotEmpty &&
          primaryProdId.isNotEmpty &&
          tpl.productId != primaryProdId) {
        continue;
      }
      choiceItems.add((
        key: 'tpl:${tpl.id}',
        label: '${tpl.isStarred ? "★ " : ""}Template: ${tpl.title}',
        stage: tpl.stage,
        template: tpl,
      ));
    }

    String selectedKey = 'stage:$defaultStage';
    if (!choiceItems.any((c) => c.key == selectedKey) && choiceItems.isNotEmpty) {
      selectedKey = choiceItems.first.key;
    }
    String selectedLang = widget.profile.appLanguage;
    if (selectedLang != 'ml' &&
        selectedLang != 'en' &&
        selectedLang != 'manglish') {
      selectedLang = 'en';
    }

    ({
      String stage,
      TemplateModel? template,
      String message,
      bool includePaymentQr,
      bool includeBrandLogo,
    }) buildForSelection(String key, String lang) {
      final item = choiceItems.firstWhere(
        (c) => c.key == key,
        orElse: () => choiceItems.first,
      );
      if (key.startsWith('tpl:') && item.template != null) {
        return TemplateEngine.renderTemplateMessageForOrder(
          rawBody: item.template!.bodyForLang(lang),
          stage: item.template!.stage,
          template: item.template,
          profile: widget.profile,
          products: widget.products,
          lang: lang,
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
          trackingId: order.trackingId,
        );
      }
      return TemplateEngine.buildOrderStatusMessage(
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
        trackingId: order.trackingId,
        stageOverride: item.stage,
        isPromotional: order.isPromotional,
      );
    }

    var currentBuilt = buildForSelection(selectedKey, selectedLang);
    final msgCtrl = TextEditingController(text: currentBuilt.message);
    bool attachQr = currentBuilt.includePaymentQr && widget.profile.hasAnyPaymentQr;
    bool attachLogo = currentBuilt.includeBrandLogo && widget.profile.hasCustomLogo;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void refreshRendered() {
            currentBuilt = buildForSelection(selectedKey, selectedLang);
            msgCtrl.text = currentBuilt.message;
            attachQr =
                currentBuilt.includePaymentQr && widget.profile.hasAnyPaymentQr;
            attachLogo =
                currentBuilt.includeBrandLogo && widget.profile.hasCustomLogo;
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('choose_message_template'),
                              style: const TextStyle(
                                  fontSize: 15.5, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '${order.customerName} · ${order.phone}',
                              style: TextStyle(
                                  fontSize: 11.5, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.t('close'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedKey,
                    isDense: true,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.t('select_template_or_stage'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: choiceItems
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.key,
                            child: Text(
                              c.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setModalState(() {
                        selectedKey = v;
                        refreshRendered();
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      textStyle: WidgetStateProperty.all(
                        const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    segments: [
                      ButtonSegment(value: 'ml', label: Text(s.t('lang_ml'))),
                      ButtonSegment(value: 'en', label: Text(s.t('lang_en'))),
                      ButtonSegment(
                          value: 'manglish', label: Text(s.t('lang_manglish'))),
                    ],
                    selected: {selectedLang},
                    onSelectionChanged: (sel) {
                      setModalState(() {
                        selectedLang = sel.first;
                        refreshRendered();
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: msgCtrl,
                    minLines: 6,
                    maxLines: 11,
                    style: const TextStyle(fontSize: 12.5, height: 1.38),
                    decoration: InputDecoration(
                      labelText: s.t('edit_message_before_send'),
                      filled: true,
                      fillColor: const Color(0xFFE7FFDB),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (widget.profile.hasAnyPaymentQr ||
                      widget.profile.hasCustomLogo) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (widget.profile.hasAnyPaymentQr)
                          FilterChip(
                            label: Text(s.t('attach_qr_opt'),
                                style: const TextStyle(fontSize: 11.5)),
                            selected: attachQr,
                            onSelected: (v) =>
                                setModalState(() => attachQr = v),
                          ),
                        if (widget.profile.hasCustomLogo)
                          FilterChip(
                            label: Text(s.t('attach_logo_opt'),
                                style: const TextStyle(fontSize: 11.5)),
                            selected: attachLogo,
                            onSelected: (v) =>
                                setModalState(() => attachLogo = v),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () async {
                          await WhatsAppService.copyMessage(msgCtrl.text);
                          if (ctx.mounted) {
                            UiHelpers.showFeedback(ctx, s.t('copied'));
                          }
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: Text(s.t('btn_copy'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () =>
                            WhatsAppService.shareMessage(msgCtrl.text),
                        icon: const Icon(Icons.share_rounded, size: 15),
                        label: Text(s.t('btn_share'),
                            style: const TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: () async {
                            final bodyText = msgCtrl.text.trim();
                            if (bodyText.isEmpty) return;
                            final fallbackMeta =
                                TemplateEngine.defaultStageMetadata(
                                    currentBuilt.stage);
                            final dueAmt = order.balanceDue > 0.01
                                ? order.balanceDue
                                : order.totalAmount;
                            await WhatsAppService.sendOrderMessage(
                              phone: order.phone,
                              message: bodyText,
                              profile: widget.profile,
                              attachPaymentQr:
                                  attachQr && widget.profile.hasAnyPaymentQr,
                              attachBrandLogo: attachLogo,
                              qrAmount: dueAmt,
                              qrNote: 'Invoice ${order.displayInvoiceNumber}',
                              qrTrRef: order.upiRefId.isNotEmpty
                                  ? order.upiRefId
                                  : order.displayInvoiceNumber,
                              logMeta: WhatsAppLogMeta(
                                recipientName: order.customerName,
                                orderId: order.id,
                                templateId: currentBuilt.template?.id ??
                                    fallbackMeta.id,
                                templateTitle: currentBuilt.template?.title ??
                                    fallbackMeta.title,
                                stage: currentBuilt.stage,
                                lang: selectedLang,
                                mode: 'order_composer',
                              ),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.send_rounded, size: 16),
                          label: Text(s.t('send_whatsapp'),
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700)),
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
    msgCtrl.dispose();
  }

  Future<void> _openOrderPdfChooser({
    required String title,
    required String filename,
    required Future<Uint8List> Function() buildBytes,
    OrderModel? thermalOrder,
  }) async {
    final s = widget.s;
    final action = await FileExportBridge.showCenteredActionDialog<String>(
      context,
      title: title,
      subtitle: filename,
      closeTooltip: s.t('close'),
      actions: [
        if (thermalOrder != null)
          CenteredRowDialogAction<String>(
            value: 'thermal',
            icon: Icons.bluetooth_connected_rounded,
            label:
                '${s.t("btn_thermal")} ${widget.profile.thermalPaperWidthMm}mm',
            filled: true,
          ),
        CenteredRowDialogAction<String>(
          value: 'download',
          icon: Icons.download_rounded,
          label: s.t('btn_download'),
          filled: thermalOrder == null,
        ),
        CenteredRowDialogAction<String>(
          value: 'print',
          icon: Icons.print_rounded,
          label: s.t('btn_print'),
        ),
      ],
    );
    if (action == null) return;
    if (action == 'thermal' && thermalOrder != null && mounted) {
      await ThermalPrinterService.printOrderReceipt(
        context,
        order: thermalOrder,
        profile: widget.profile,
        s: s,
      );
      return;
    }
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
    final s = widget.s;
    final hasQr = widget.profile.hasAnyPaymentQr;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${order.customerName} · ${order.displayInvoiceNumber}',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (hasQr) ...[
                FilledButton.icon(
                  style: CompactButtonStyles.filled(const Color(0xFF16A34A)),
                  onPressed: () => Navigator.pop(ctx, 'whatsapp_qr'),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: Text(s.t('send_whatsapp_with_qr')),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'whatsapp_text'),
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: Text(hasQr
                    ? s.t('send_whatsapp_text_only')
                    : s.t('send_whatsapp')),
              ),
              if (hasQr) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'qr'),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: Text(s.t('scan_and_pay_upi')),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style:
                      CompactButtonStyles.outlined(fg: Colors.indigo.shade700),
                  onPressed: () => Navigator.pop(ctx, 'verify_upi'),
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: Text(s.t('verify_upi_payment')),
                ),
              ],
              if (order.isPaymentPending) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: CompactButtonStyles.filled(Colors.blue.shade700),
                  onPressed: () => Navigator.pop(ctx, 'mark_paid'),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(s.t('mark_paid_now')),
                ),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'edit_payment'),
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: Text(s.t('change_payment_title')),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == 'whatsapp_qr') {
      await _openStageWhatsApp(order, 'payment');
    } else if (choice == 'whatsapp_text') {
      await _openStageWhatsApp(order, 'payment', forceTextOnly: true);
    } else if (choice == 'mark_paid' && mounted) {
      await _quickMarkPaid(order);
    } else if (choice == 'edit_payment' && mounted) {
      await _openPaymentDialog(order);
    } else if (choice == 'verify_upi' && mounted) {
      await UpiVerifySheet.open(
        context,
        service: widget.service,
        order: order,
        profile: widget.profile,
        s: s,
      );
    } else if (choice == 'qr' && mounted) {
      await showDialog(
        context: context,
        builder: (qCtx) => AlertDialog(
          title: Text(
            '${order.displayInvoiceNumber} · ${order.customerName}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          content: PaymentQrCard(
            profile: widget.profile,
            s: s,
            amount: order.balanceDue > 0.01
                ? order.balanceDue
                : order.totalAmount,
            note: 'Invoice ${order.displayInvoiceNumber}',
            trRef: order.upiRefId.isNotEmpty
                ? order.upiRefId
                : order.displayInvoiceNumber,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(qCtx),
              child: Text(s.t('close')),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _quickMarkPaid(OrderModel order) async {
    if (_checkPeriodLocked(order)) return;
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
      await widget.service.logAudit(
        action: 'MARK_PAID',
        entityType: 'order',
        entityId: order.id,
        summary:
            '${order.displayInvoiceNumber} · Paid ₹${order.totalAmount.toStringAsFixed(0)}',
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
    if (_checkPeriodLocked(order)) return;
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
    final shortages = _checkShortagesFor(
      order,
      targetStatus: 'Dispatched',
      targetItems: order.items,
    );
    if (shortages.isNotEmpty && widget.profile.blockInsufficientStock) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          _formatShortageMessage(s, shortages),
          isError: true,
        );
      }
      return;
    }
    try {
      await widget.service.updateOrderStatus(
        orderId: order.id,
        status: 'Dispatched',
        trackingId: trackingId,
      );
      await widget.service.syncOrderFinishedStock(
        orderId: order.id,
        autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
      );
      await widget.service.logAudit(
        action: 'DISPATCH_ORDER',
        entityType: 'order',
        entityId: order.id,
        summary: '${order.displayInvoiceNumber} -> Dispatched ($trackingId)',
      );
      if (mounted) {
        final msg = shortages.isNotEmpty
            ? '${s.t('status_updated')} — ${s.t('shortage_warning')}'
            : s.t('status_updated');
        UiHelpers.showFeedback(context, msg);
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
      case 'RTO':
        return Colors.deepOrange.shade800;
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

  String _channelLabel(AppStrings s, String channelType) {
    switch (channelType) {
      case 'retail':
        return s.t('channel_retail');
      case 'wholesale':
        return s.t('channel_wholesale');
      case 'distributor':
        return s.t('channel_distributor');
      default:
        return s.t('channel_direct');
    }
  }

  String _approvalLabel(AppStrings s, String approvalStatus) {
    switch (approvalStatus) {
      case 'pending_approval':
        return s.t('pending_approval');
      case 'rejected':
        return s.t('rejected_badge');
      default:
        return s.t('approved_badge');
    }
  }

  Future<void> _approveOutletOrder(OrderModel order) async {
    if (_checkPeriodLocked(order)) return;
    final s = widget.s;
    final shortages = _checkShortagesFor(
      order,
      targetStatus: 'Confirmed',
      targetItems: order.items,
      isApprovedOverride: true,
    );
    if (shortages.isNotEmpty && widget.profile.blockInsufficientStock) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          _formatShortageMessage(s, shortages),
          isError: true,
        );
      }
      return;
    }
    final ok = await UiHelpers.confirmDialog(
      context,
      title: s.t('approve_confirm'),
      message:
          '${order.unitName.isNotEmpty ? order.unitName : order.customerName} · ${TemplateEngine.formatMoney(order.totalAmount)}',
      confirmLabel: s.t('approve_confirm'),
      cancelLabel: s.t('cancel'),
    );
    if (!ok) return;
    try {
      await widget.service.approveOutletOrder(
        order: order,
        profile: widget.profile,
        actorRole: widget.currentRole,
      );
      if (mounted) {
        final msg = shortages.isNotEmpty
            ? '${s.t('order_approved_msg')} — ${s.t('shortage_warning')}'
            : s.t('order_approved_msg');
        UiHelpers.showFeedback(context, msg);
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _rejectOutletOrder(OrderModel order) async {
    if (_checkPeriodLocked(order)) return;
    final s = widget.s;
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.t('reject_order'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: s.t('rejection_reason'),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('reject_order')),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true) return;
    try {
      await widget.service.rejectOutletOrder(
        order: order,
        actorRole: widget.currentRole,
        reason: reason,
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('order_rejected_msg'));
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final pendingCount = widget.orders.where((o) => o.isPaymentPending).length;

    final filteredOrders = widget.orders.where((o) {
      if (!_dateFilter.matches(o.createdAt)) {
        return false;
      }
      if (_filterStatus.isNotEmpty && o.status != _filterStatus) {
        return false;
      }
      if (_filterPayment == 'Promotion') {
        if (!o.isPromotional) return false;
      } else if (_filterPayment.isNotEmpty) {
        if (o.isPromotional || o.paymentStatus != _filterPayment) {
          return false;
        }
      }
      if (_filterChannel.isNotEmpty && o.channelType != _filterChannel) {
        return false;
      }
      if (_filterApproval.isNotEmpty && o.approvalStatus != _filterApproval) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = o.customerName.toLowerCase().contains(q);
        final matchPhone = o.phone.contains(q);
        final matchId = o.id.toLowerCase().contains(q);
        final matchTrack = o.trackingId.toLowerCase().contains(q);
        final matchUnit = o.unitName.toLowerCase().contains(q);
        final matchChannel = o.channelType.toLowerCase().contains(q);
        if (!matchName &&
            !matchPhone &&
            !matchId &&
            !matchTrack &&
            !matchUnit &&
            !matchChannel) {
          return false;
        }
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: Column(
        children: [
          CompactHeaderBar(
            line1Left: Row(
              children: [
                Flexible(
                  child: Text(
                    '${filteredOrders.length} / ${widget.orders.length} ${s.t("nav_orders")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: Color(0xFF0F172A),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (widget.onOpenBulkPending != null && pendingCount > 0) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: CompactButtonStyles.outlined(fg: primary),
                    onPressed: widget.onOpenBulkPending,
                    icon: const Icon(Icons.campaign_rounded, size: 15),
                    label: CompactButtonStyles.singleLineLabel(
                      '${s.t("pending_pay")} ($pendingCount)',
                    ),
                  ),
                ],
              ],
            ),
            line1Trailing: [
              CompactExportMenu<String>(
                primaryColor: primary,
                label: s.t('export_menu'),
                tooltip: s.t('export_menu'),
                items: [
                  CompactExportEntry(
                    value: 'xlsx',
                    icon: Icons.table_chart_outlined,
                    label: s.t('export_excel'),
                  ),
                  CompactExportEntry(
                    value: 'pdf',
                    icon: Icons.picture_as_pdf_outlined,
                    label: s.t('export_pdf'),
                  ),
                ],
                onSelected: (choice) async {
                  if (filteredOrders.isEmpty) {
                    UiHelpers.showFeedback(context, s.t('no_orders_found'));
                    return;
                  }
                  if (choice == 'xlsx') {
                    final bytes = ExcelExportService.buildOrdersRegisterXlsx(
                      filteredOrders,
                    );
                    await FileExportBridge.saveOrShareExport(
                      context,
                      bytes: bytes,
                      filename:
                          'orders_register_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                      mimeType: FileExportBridge.xlsxMime,
                      title: '${s.t("nav_orders")} · ${s.t("export_excel")}',
                      s: s,
                    );
                  } else if (choice == 'pdf') {
                    final bytes =
                        await PdfDocumentService.buildSalesRegisterPdf(
                      orders: filteredOrders,
                      profile: widget.profile,
                    );
                    if (!context.mounted) return;
                    await FileExportBridge.presentPdfActions(
                      context,
                      bytes: bytes,
                      filename:
                          'sales_register_${DateTime.now().millisecondsSinceEpoch}.pdf',
                      title: '${s.t("nav_orders")} · ${s.t("export_pdf")}',
                      s: s,
                    );
                  }
                },
              ),
              IconButton.outlined(
                style: CompactButtonStyles.iconBox(),
                tooltip: s.t('bin_title'),
                onPressed: () {
                  if (widget.onOpenBin != null) {
                    widget.onOpenBin!();
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BinScreen(service: widget.service),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
            searchField: CompactSearchField(
              controller: _searchCtrl,
              hintText: s.t('search_orders_hint'),
              hasText: _searchQuery.isNotEmpty,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              onClear: () {
                _searchCtrl.clear();
                setState(() => _searchQuery = '');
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
                _buildCompactFilterTrigger(s, primary),
              ],
            ),
          ),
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
                          order.status != 'Review Sent' &&
                          order.status != 'RTO';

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
                                order.isPromotional
                                    ? '${order.phone} · ₹0 (${s.t("promo_badge")})'
                                    : '${order.phone} · ${TemplateEngine.formatMoney(order.totalAmount)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: order.isPromotional
                                      ? Colors.purple.shade700
                                      : Colors.grey.shade700,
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
                                    if (order.isPromotional)
                                      TextSpan(
                                        text: s.t('promo_badge'),
                                        style: TextStyle(
                                            color: Colors.purple.shade700),
                                      )
                                      else
                                        TextSpan(
                                          text: order.isPartialPaid
                                              ? 'Pay: Partial (${TemplateEngine.formatMoney(order.effectivePaidAmount)}/${TemplateEngine.formatMoney(order.totalAmount)})${order.paymentMode.isNotEmpty ? " · ${order.paymentMode}" : ""}'
                                              : 'Pay: ${order.paymentStatus}${order.paymentMode.isNotEmpty ? " · ${order.paymentMode}" : ""}',
                                          style: TextStyle(color: payColor),
                                        ),
                                    ],
                                  ),
                                ),
                                if (order.isOutletOrder ||
                                    order.unitName.isNotEmpty ||
                                    order.isPendingApproval ||
                                    order.isRejectedOrder) ...[
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (order.isOutletOrder ||
                                          order.unitName.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: primary.withValues(alpha: 0.1),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            order.unitName.isNotEmpty
                                                ? '${_channelLabel(s, order.channelType)} · ${order.unitName}'
                                                : _channelLabel(
                                                    s, order.channelType),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: primary,
                                            ),
                                          ),
                                        ),
                                      if (order.isPendingApproval)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.amber.shade100,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            s.t('pending_approval'),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.amber.shade900,
                                            ),
                                          ),
                                        )
                                      else if (order.isRejectedOrder)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade100,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            s.t('rejected_badge'),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.red.shade900,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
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
                                          order.isPromotional
                                              ? s.t('btn_free')
                                              : '₹${item.lineSubtotal.toStringAsFixed(0)}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: order.isPromotional
                                                  ? Colors.purple.shade700
                                                  : null,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                )),
                            if (order.isPromotional)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(s.t('promo_no_payment'),
                                        style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.purple.shade700,
                                            fontWeight: FontWeight.w700)),
                                    Text('₹0',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.purple.shade700,
                                            fontWeight: FontWeight.w800)),
                                  ],
                                ),
                              )
                            else ...[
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
                                          discountPercent:
                                              order.discountPercent,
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
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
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
                            ],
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
                              final defaultStage =
                                  TemplateEngine.resolveOrderStage(
                                orderStatus: order.status,
                                paymentStatus: order.paymentStatus,
                                paymentMode: order.paymentMode,
                                hasItems: order.items.isNotEmpty,
                                isPromotional: order.isPromotional,
                              );

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (order.isPendingApproval &&
                                      RolePermissionMatrix
                                          .canApproveOutletOrders(
                                              widget.currentRole)) ...[
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: primary,
                                              minimumSize: const Size(0, 36),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: () =>
                                                _approveOutletOrder(order),
                                            icon: const Icon(
                                                Icons.check_circle_outline,
                                                size: 16),
                                            label: CompactButtonStyles
                                                .singleLineLabel(
                                              s.t('approve_confirm'),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                Colors.red.shade700,
                                            side: BorderSide(
                                                color: Colors.red.shade300),
                                            minimumSize: const Size(0, 36),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              _rejectOutletOrder(order),
                                          icon: const Icon(
                                              Icons.cancel_outlined,
                                              size: 16),
                                          label: CompactButtonStyles
                                              .singleLineLabel(
                                            s.t('reject_order'),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.chat_rounded,
                                          label: s.t('btn_wa'),
                                          color: const Color(0xFF16A34A),
                                          filled: true,
                                          onTap: () => _openStageWhatsApp(
                                            order,
                                            defaultStage,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.swap_horiz_rounded,
                                          label: s.t('btn_status'),
                                          color: Colors.blueGrey.shade700,
                                          onTap: () => _openStatusDialog(order),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: order.isPromotional
                                              ? Icons.card_giftcard_rounded
                                              : (order.isPaymentPending
                                                  ? Icons.qr_code_2_rounded
                                                  : Icons.payments_outlined),
                                          label: order.isPromotional
                                              ? s.t('btn_promo')
                                              : s.t('btn_pay'),
                                          color: order.isPromotional
                                              ? Colors.purple.shade700
                                              : const Color(0xFF0F766E),
                                          filled: !order.isPromotional &&
                                              order.isPaymentPending,
                                          onTap: () => order.isPromotional
                                              ? _openStageWhatsApp(
                                                  order, 'promotion')
                                              : (order.isPaymentPending
                                                  ? _quickSendPayment(order)
                                                  : _openPaymentDialog(order)),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.send_rounded,
                                          label: s.t('btn_send'),
                                          color: Colors.blue.shade700,
                                          onTap: () =>
                                              _openOrderSendComposer(order),
                                        ),
                                      ),
                                      if (canDispatch) ...[
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: _CompactOrderActionBtn(
                                            icon: Icons.local_shipping_outlined,
                                            label: s.t('btn_dispatch'),
                                            color: Colors.purple.shade700,
                                            filled: true,
                                            onTap: () => _quickDispatch(order),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: order.isPromotional
                                              ? Icons.block_rounded
                                              : Icons.picture_as_pdf_outlined,
                                          label: order.isPromotional
                                              ? s.t('btn_no_bill')
                                              : s.t('btn_invoice'),
                                          color: order.isPromotional
                                              ? Colors.grey.shade600
                                              : Colors.indigo.shade700,
                                          onTap: () {
                                            if (order.isPromotional) {
                                              UiHelpers.showFeedback(
                                                context,
                                                s.t('promo_no_gst_bill_msg'),
                                              );
                                              return;
                                            }
                                            _openOrderPdfChooser(
                                              title:
                                                  '${s.t("gst_invoice_pdf")} (${order.displayInvoiceNumber})',
                                              filename:
                                                  '${order.displayInvoiceNumber}_invoice.pdf',
                                              thermalOrder: order,
                                              buildBytes: () =>
                                                  PdfDocumentService
                                                      .buildGstTaxInvoicesPdf(
                                                orders: [order],
                                                profile: widget.profile,
                                                products: widget.products,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.inventory_2_outlined,
                                          label: s.t('btn_slip'),
                                          color: const Color(0xFFEA580C),
                                          onTap: () => _openOrderPdfChooser(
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
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.history_rounded,
                                          label: s.t('btn_logs'),
                                          color: Colors.deepPurple.shade600,
                                          onTap: () =>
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
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.edit_outlined,
                                          label: s.t('btn_edit'),
                                          color: Colors.teal.shade800,
                                          onTap: () =>
                                              _openEditOrderSheet(order),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: _CompactOrderActionBtn(
                                          icon: Icons.delete_outline,
                                          label: s.t('btn_delete'),
                                          color: Colors.red.shade700,
                                          onTap: () async {
                                            if (_checkPeriodLocked(order)) return;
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
                                              await widget.service
                                                  .syncOrderFinishedStock(
                                                orderId: order.id,
                                                autoDeductEnabled: widget.profile
                                                    .autoDeductStockOnOrderConfirm,
                                              );
                                              await widget.service.logAudit(
                                                action: 'DELETE_ORDER',
                                                entityType: 'order',
                                                entityId: order.id,
                                                summary:
                                                    'Moved ${order.displayInvoiceNumber} (${order.customerName}) to bin',
                                              );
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
                                        ),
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

  Widget _buildCompactFilterTrigger(AppStrings s, Color primary) {
    final activeParts = <String>[
      if (_filterApproval.isNotEmpty) _approvalLabel(s, _filterApproval),
      if (_filterChannel.isNotEmpty) _channelLabel(s, _filterChannel),
      if (_filterStatus.isNotEmpty) _filterStatus,
      if (_filterPayment.isNotEmpty) _filterPayment,
    ];
    final hasActive = activeParts.isNotEmpty;
    final label = hasActive ? activeParts.join(' · ') : s.t('filter_label');

    return PopupMenuButton<String>(
      tooltip: s.t('filter_label'),
      onSelected: (val) {
        setState(() {
          if (val == 'reset') {
            _filterStatus = '';
            _filterPayment = '';
            _filterChannel = '';
            _filterApproval = '';
          } else if (val.startsWith('pay:')) {
            final next = val.substring(4);
            _filterPayment = _filterPayment == next ? '' : next;
          } else if (val.startsWith('st:')) {
            final next = val.substring(3);
            _filterStatus = _filterStatus == next ? '' : next;
          } else if (val.startsWith('ch:')) {
            final next = val.substring(3);
            _filterChannel = _filterChannel == next ? '' : next;
          } else if (val.startsWith('ap:')) {
            final next = val.substring(3);
            _filterApproval = _filterApproval == next ? '' : next;
          }
        });
      },
      itemBuilder: (_) => [
        if (hasActive)
          PopupMenuItem(
            value: 'reset',
            height: 36,
            child: Row(
              children: [
                const Icon(Icons.filter_alt_off_outlined,
                    size: 16, color: Colors.red),
                const SizedBox(width: 8),
                Text(s.t('reset_filters'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: Colors.red)),
              ],
            ),
          ),
        PopupMenuItem(
          enabled: false,
          height: 28,
          child: Text(s.t('filter_approval'),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade600)),
        ),
        for (final ap in const ['pending_approval', 'approved', 'rejected'])
          PopupMenuItem(
            value: 'ap:$ap',
            height: 34,
            child: Row(
              children: [
                Icon(
                  _filterApproval == ap
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 16,
                  color: _filterApproval == ap ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 8),
                Text(_approvalLabel(s, ap),
                    style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          enabled: false,
          height: 28,
          child: Text(s.t('filter_channel'),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade600)),
        ),
        for (final ch in OrderModel.channelTypes)
          PopupMenuItem(
            value: 'ch:$ch',
            height: 34,
            child: Row(
              children: [
                Icon(
                  _filterChannel == ch
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 16,
                  color: _filterChannel == ch ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 8),
                Text(_channelLabel(s, ch),
                    style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          enabled: false,
          height: 28,
          child: Text(s.t('payment_status'),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade600)),
        ),
        for (final ps in [...OrderModel.paymentStatuses, 'Promotion'])
          PopupMenuItem(
            value: 'pay:$ps',
            height: 36,
            child: Row(
              children: [
                Icon(
                  _filterPayment == ps
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 16,
                  color: _filterPayment == ps ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 8),
                Text(ps == 'Promotion' ? s.t('filter_promotion') : ps,
                    style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          enabled: false,
          height: 28,
          child: Text(s.t('order_status_label'),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade600)),
        ),
        for (final st in OrderModel.statuses)
          PopupMenuItem(
            value: 'st:$st',
            height: 36,
            child: Row(
              children: [
                Icon(
                  _filterStatus == st
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 16,
                  color: _filterStatus == st ? primary : Colors.grey.shade500,
                ),
                const SizedBox(width: 8),
                Text(st, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
      ],
      child: Container(
        height: CompactButtonStyles.controlHeight,
        constraints: const BoxConstraints(maxWidth: 112),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: hasActive ? primary.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: hasActive ? primary : Colors.black26),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasActive ? Icons.filter_alt_rounded : Icons.filter_list_rounded,
              size: 15,
              color: hasActive ? primary : Colors.grey.shade700,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: hasActive ? primary : const Color(0xFF0F172A),
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down_rounded,
                size: 16, color: hasActive ? primary : Colors.grey.shade700),
          ],
        ),
      ),
    );
  }
}

class _CompactOrderActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool filled;
  final VoidCallback onTap;

  const _CompactOrderActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    this.filled = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    final bg = filled ? color : color.withValues(alpha: 0.06);
    final borderColor =
        filled ? color : color.withValues(alpha: 0.35);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
