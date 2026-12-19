import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/expansion_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/voucher_models.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/ui_helpers.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/compact_ui.dart';

class OutletPortalScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final AppStrings s;
  final List<ProductModel> products;
  final BusinessUnitModel? assignedUnit;
  final StaffRoleAccess? myRoleDoc;
  final VoidCallback onToggleLanguage;
  final VoidCallback onSignOut;

  const OutletPortalScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.s,
    required this.products,
    required this.assignedUnit,
    required this.myRoleDoc,
    required this.onToggleLanguage,
    required this.onSignOut,
  });

  @override
  State<OutletPortalScreen> createState() => _OutletPortalScreenState();
}

class _OutletPortalScreenState extends State<OutletPortalScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final TextEditingController _catalogSearchCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final Map<String, int> _cartQuantities = {};
  final Map<String, String> _selectedPackByProduct = {};
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _catalogSearchCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _cartKey(String productId, String packLabel) =>
      '$productId||${packLabel.trim()}';

  int _qtyFor(String productId, String packLabel) =>
      _cartQuantities[_cartKey(productId, packLabel)] ?? 0;

  void _setQty(String productId, String packLabel, int nextQty) {
    final k = _cartKey(productId, packLabel);
    setState(() {
      if (nextQty <= 0) {
        _cartQuantities.remove(k);
      } else {
        _cartQuantities[k] = nextQty;
      }
    });
  }

  String _unitTypeLabel(String type) {
    final s = widget.s;
    switch (type) {
      case 'retail':
        return s.t('unit_type_retail');
      case 'wholesale':
        return s.t('unit_type_wholesale');
      case 'distributor':
        return s.t('unit_type_distributor');
      case 'production':
        return s.t('unit_type_production');
      default:
        return s.t('unit_type_main_office');
    }
  }

  String _tierLabel(String tier) {
    final s = widget.s;
    switch (tier) {
      case 'wholesale':
        return s.t('tier_wholesale');
      case 'distributor':
        return s.t('tier_distributor');
      default:
        return s.t('tier_retail');
    }
  }

  List<OrderItem> _buildCartOrderItems(String tier) {
    final out = <OrderItem>[];
    for (final product in widget.products) {
      if (product.isDeleted || !product.active) continue;
      for (final pack in product.packs) {
        final qty = _qtyFor(product.id, pack.label);
        if (qty <= 0) continue;
        final unitPrice = pack.effectivePriceFor(tier, quantity: qty);
        out.add(OrderItem(
          productId: product.id,
          productName: product.name,
          packLabel: pack.label,
          unitPrice: unitPrice,
          packDeliveryCharge: pack.deliveryCharge,
          quantity: qty,
          hsnCode: product.hsnCode,
          gstPercent: product.gstPercent,
          gstInclusive: product.gstInclusive,
        ));
      }
    }
    return out;
  }

  Future<void> _submitOrder({
    required BusinessUnitModel unit,
    required double creditUsed,
  }) async {
    final s = widget.s;
    final items = _buildCartOrderItems(unit.defaultPriceTier);
    if (items.isEmpty || _submitting) return;

    final breakdown = DeliveryCalculator.calculate(
      items: items,
      rules: widget.rules,
    );

    if (unit.creditLimit > 0 &&
        widget.profile.blockCreditLimitExceeded &&
        (creditUsed + breakdown.total) > unit.creditLimit) {
      UiHelpers.showFeedback(
        context,
        s.t('outlet_credit_exceeded'),
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final isInterState = PincodeService.verifyInterStateSupply(
            businessState: widget.profile.businessState,
            businessStateCode: widget.profile.businessStateCode,
            businessPincode: widget.profile.businessPincode,
            customerState: unit.state,
            customerPincode: unit.pincode,
          ) ??
          false;

      final submitterEmail =
          FirebaseAuth.instance.currentUser?.email ?? widget.myRoleDoc?.email ?? '';

      final order = OrderModel(
        id: '',
        customerName: unit.name,
        phone: unit.phone,
        address: unit.address,
        pincode: unit.pincode,
        district: unit.district,
        customerGstin: unit.gstin,
        placeOfSupply: unit.state,
        isInterState: isInterState,
        items: breakdown.resolvedItems,
        subtotal: breakdown.subtotal,
        taxableSubtotal: breakdown.taxableTotal,
        totalTax: breakdown.taxTotal,
        discountPercent: breakdown.discountPercent,
        discountAmount: breakdown.discountAmount,
        deliveryCharge: breakdown.deliveryCharge,
        totalAmount: breakdown.total,
        status: 'New Inquiry',
        paymentStatus: 'Pending',
        pricingTier: unit.defaultPriceTier,
        notes: _notesCtrl.text.trim(),
        unitId: unit.id,
        unitName: unit.name,
        channelType: unit.channelType,
        approvalStatus: 'pending_approval',
        submittedByEmail: submitterEmail,
        createdAt: DateTime.now(),
      );

      await widget.service.createOutletOrder(order);
      if (!mounted) return;
      setState(() {
        _cartQuantities.clear();
        _notesCtrl.clear();
      });
      _tabCtrl.animateTo(1);
      UiHelpers.showFeedback(context, s.t('outlet_order_submitted'));
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openOrderInvoicePdf(OrderModel order) async {
    final s = widget.s;
    final bytes = await PdfDocumentService.buildGstTaxInvoicesPdf(
      orders: [order],
      profile: widget.profile,
      products: widget.products,
    );
    if (!mounted) return;
    await FileExportBridge.presentPdfActions(
      context,
      bytes: bytes,
      filename: '${order.displayInvoiceNumber}_invoice.pdf',
      title: '${s.t('gst_invoice_pdf')} (${order.displayInvoiceNumber})',
      s: s,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final unit = widget.assignedUnit;

    if (unit == null || !unit.active || !unit.canPlaceOrders) {
      return Scaffold(
        backgroundColor: const Color(0xFFF4F7F6),
        appBar: AppBar(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          title: Row(
            children: [
              BusinessLogoAvatar(profile: widget.profile, size: 32, radius: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.t('outlet_portal_title'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: widget.onToggleLanguage,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: Text(
                s.isMl ? 'EN' : 'മ',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: s.t('sign_out'),
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.store_mall_directory_outlined,
                      size: 46, color: primary),
                  const SizedBox(height: 12),
                  Text(
                    s.t('outlet_portal_title'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.t('no_unit_assigned_msg'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13, height: 1.45, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: widget.onSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: Text(s.t('sign_out')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return StreamBuilder<List<OrderModel>>(
      stream: widget.service.watchOrdersForUnit(unit.id),
      builder: (context, orderSnap) {
        final unitOrders = orderSnap.data ?? const <OrderModel>[];
        double totalBilled = 0;
        double totalPaid = 0;
        double creditUsed = 0;
        for (final o in unitOrders) {
          if (o.isDeleted || o.isRejectedOrder || o.isPromotional || o.isRto) {
            continue;
          }
          totalBilled += o.totalAmount;
          totalPaid += o.effectivePaidAmount;
          if (o.isPaymentPending) {
            creditUsed += o.balanceDue;
          }
        }
        final availableCredit =
            unit.creditLimit > 0 ? math.max(0.0, unit.creditLimit - creditUsed) : 0.0;

        return Scaffold(
          backgroundColor: const Color(0xFFF4F7F6),
          appBar: AppBar(
            backgroundColor: primary,
            foregroundColor: Colors.white,
            titleSpacing: 12,
            title: Row(
              children: [
                BusinessLogoAvatar(profile: widget.profile, size: 32, radius: 8),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        unit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${_unitTypeLabel(unit.unitType)}${unit.code.isNotEmpty ? " · ${unit.code}" : ""}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: widget.onToggleLanguage,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text(
                  s.isMl ? 'EN' : 'മ',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: s.t('sign_out'),
                onPressed: widget.onSignOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(42),
              child: Container(
                color: Colors.white,
                height: 42,
                child: TabBar(
                  controller: _tabCtrl,
                  labelColor: primary,
                  unselectedLabelColor: Colors.grey.shade700,
                  indicatorColor: primary,
                  labelStyle: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800),
                  tabs: [
                    Tab(text: s.t('tab_order_catalog')),
                    Tab(
                      text: unitOrders.isEmpty
                          ? s.t('tab_my_orders')
                          : '${s.t('tab_my_orders')} (${unitOrders.length})',
                    ),
                    Tab(text: s.t('tab_stock_requests')),
                    Tab(text: s.t('tab_account_pay')),
                  ],
                ),
              ),
            ),
          ),
          body: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildCatalogTab(
                unit: unit,
                primary: primary,
                creditUsed: creditUsed,
                availableCredit: availableCredit,
              ),
              _buildMyOrdersTab(
                unitOrders: unitOrders,
                primary: primary,
              ),
              _buildStockAndRequestsTab(
                unit: unit,
                primary: primary,
              ),
              _buildAccountTab(
                unit: unit,
                primary: primary,
                totalBilled: totalBilled,
                totalPaid: totalPaid,
                creditUsed: creditUsed,
                availableCredit: availableCredit,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCatalogTab({
    required BusinessUnitModel unit,
    required Color primary,
    required double creditUsed,
    required double availableCredit,
  }) {
    final s = widget.s;
    final query = _catalogSearchCtrl.text.trim().toLowerCase();
    final activeProducts = widget.products.where((p) {
      if (p.isDeleted || !p.active || p.packs.isEmpty) return false;
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.origin.toLowerCase().contains(query);
    }).toList();

    final cartItems = _buildCartOrderItems(unit.defaultPriceTier);
    final breakdown = DeliveryCalculator.calculate(
      items: cartItems,
      rules: widget.rules,
    );
    final totalCartQty =
        cartItems.fold<int>(0, (sum, item) => sum + item.quantity);

    return Column(
      children: [
        CompactHeaderBar(
          line1Left: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${s.t('pricing_tier')}: ${_tierLabel(unit.defaultPriceTier)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: primary,
                  ),
                ),
              ),
              if (unit.creditLimit > 0) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${s.t('credit_available_label')}: ₹${availableCredit.toStringAsFixed(0)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: availableCredit <= 0
                          ? Colors.red.shade700
                          : Colors.grey.shade700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          searchField: CompactSearchField(
            controller: _catalogSearchCtrl,
            hintText: s.t('search'),
            hasText: _catalogSearchCtrl.text.isNotEmpty,
            onChanged: (_) => setState(() {}),
            onClear: () {
              _catalogSearchCtrl.clear();
              setState(() {});
            },
          ),
        ),
        Expanded(
          child: activeProducts.isEmpty
              ? Center(
                  child: Text(
                    s.t('no_products'),
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  itemCount: activeProducts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final product = activeProducts[idx];
                    final selectedLabel =
                        _selectedPackByProduct[product.id] ??
                            product.packs.first.label;
                    final pack = product.packs.firstWhere(
                      (pk) => pk.label == selectedLabel,
                      orElse: () => product.packs.first,
                    );
                    final qty = _qtyFor(product.id, pack.label);
                    final effectivePrice = pack.effectivePriceFor(
                      unit.defaultPriceTier,
                      quantity: math.max(1, qty),
                    );
                    final stock = pack.stockForUnit(unit.id);

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: qty > 0
                              ? primary.withValues(alpha: 0.45)
                              : Colors.black12,
                        ),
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
                                    Text(
                                      product.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                    if (product.origin.trim().isNotEmpty)
                                      Text(
                                        product.origin,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                '₹${effectivePrice.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: product.packs.map((pk) {
                              final isSel = pk.label == pack.label;
                              final pkQty = _qtyFor(product.id, pk.label);
                              return ChoiceChip(
                                label: Text(
                                  pkQty > 0
                                      ? '${pk.label} ($pkQty)'
                                      : pk.label,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                selected: isSel,
                                onSelected: (_) => setState(() {
                                  _selectedPackByProduct[product.id] = pk.label;
                                }),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    if (pack.wholesaleMinQty > 1)
                                      Text(
                                        '${s.t('min_qty_hint')}: ${pack.wholesaleMinQty}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.amber.shade900,
                                        ),
                                      ),
                                    if (stock > 0)
                                      Text(
                                        'Stock: ${stock.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: Colors.black12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove, size: 17),
                                      onPressed: qty <= 0
                                          ? null
                                          : () => _setQty(
                                              product.id, pack.label, qty - 1),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: Text(
                                        '$qty',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(Icons.add,
                                          size: 17, color: primary),
                                      onPressed: () {
                                        final minJump = (qty == 0 &&
                                                unit.defaultPriceTier ==
                                                    'wholesale' &&
                                                pack.wholesaleMinQty > 1)
                                            ? pack.wholesaleMinQty
                                            : qty + 1;
                                        _setQty(product.id, pack.label, minJump);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (cartItems.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.black12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _notesCtrl,
                  decoration: InputDecoration(
                    hintText: s.t('notes'),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$totalCartQty pcs · ${s.t('delivery')}: ₹${breakdown.deliveryCharge.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${s.t('total')}: ₹${breakdown.total.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: _submitting
                          ? null
                          : () => _submitOrder(
                                unit: unit,
                                creditUsed: creditUsed,
                              ),
                      icon: const Icon(Icons.check_circle_outline, size: 17),
                      label: Text(
                        _submitting ? '...' : s.t('submit_outlet_order'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMyOrdersTab({
    required List<OrderModel> unitOrders,
    required Color primary,
  }) {
    final s = widget.s;
    final df = DateFormat('dd MMM yy, hh:mm a');
    if (unitOrders.isEmpty) {
      return Center(
        child: Text(
          s.t('no_orders_yet'),
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: unitOrders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final o = unitOrders[idx];
        final refText = o.isApprovedOrder
            ? o.displayInvoiceNumber
            : 'REQ-${o.id.substring(0, math.min(6, o.id.length)).toUpperCase()}';

        final Color approvalColor;
        final String approvalText;
        if (o.isPendingApproval) {
          approvalColor = Colors.orange.shade800;
          approvalText = s.t('pending_approval');
        } else if (o.isRejectedOrder) {
          approvalColor = Colors.red.shade700;
          approvalText = s.t('rejected_badge');
        } else {
          approvalColor = Colors.green.shade700;
          approvalText = s.t('approved_badge');
        }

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
                      refText,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: approvalColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      approvalText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: approvalColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                df.format(o.createdAt),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 6),
              Text(
                o.itemsSummary,
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '₹${o.totalAmount.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                      color: primary,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${o.status} · ${o.paymentStatus}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (o.balanceDue > 0 && !o.isRejectedOrder)
                    Text(
                      '${s.t('balance_due')}: ₹${o.balanceDue.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.red.shade700,
                      ),
                    ),
                ],
              ),
              if (o.trackingId.trim().isNotEmpty ||
                  (o.isApprovedOrder && o.needsGstBill)) ...[
                const Divider(height: 16),
                Row(
                  children: [
                    if (o.trackingId.trim().isNotEmpty)
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            await Clipboard.setData(
                                ClipboardData(text: o.trackingId.trim()));
                            if (mounted) {
                              UiHelpers.showFeedback(context, s.t('copied'));
                            }
                          },
                          child: Row(
                            children: [
                              Icon(Icons.local_shipping_outlined,
                                  size: 15, color: primary),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  o.trackingId.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    if (o.isApprovedOrder && o.needsGstBill)
                      OutlinedButton.icon(
                        style: CompactButtonStyles.outlined(
                            fg: primary, borderColor: primary),
                        onPressed: () => _openOrderInvoicePdf(o),
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 15),
                        label: Text(s.t('gst_invoice_pdf')),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildAccountTab({
    required BusinessUnitModel unit,
    required Color primary,
    required double totalBilled,
    required double totalPaid,
    required double creditUsed,
    required double availableCredit,
  }) {
    final s = widget.s;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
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
                  CircleAvatar(
                    backgroundColor: primary.withValues(alpha: 0.12),
                    child: Icon(Icons.storefront_outlined, color: primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          unit.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        Text(
                          '${_unitTypeLabel(unit.unitType)} · ${_tierLabel(unit.defaultPriceTier)}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (unit.address.trim().isNotEmpty ||
                  unit.phone.trim().isNotEmpty ||
                  unit.gstin.trim().isNotEmpty) ...[
                const Divider(height: 18),
                if (unit.phone.trim().isNotEmpty)
                  Text('${s.t('whatsapp_number')}: ${unit.phone}',
                      style: const TextStyle(fontSize: 12.5)),
                if (unit.gstin.trim().isNotEmpty)
                  Text('GSTIN: ${unit.gstin}',
                      style: const TextStyle(fontSize: 12.5)),
                if (unit.address.trim().isNotEmpty)
                  Text(
                    '${unit.address}${unit.pincode.isNotEmpty ? " - ${unit.pincode}" : ""}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _metricCard(s.t('gross_sales'),
                '₹${totalBilled.toStringAsFixed(0)}', primary),
            _metricCard(s.t('payment_paid'),
                '₹${totalPaid.toStringAsFixed(0)}', Colors.green.shade700),
            _metricCard(s.t('credit_used_label'),
                '₹${creditUsed.toStringAsFixed(0)}', Colors.red.shade700),
            if (unit.creditLimit > 0)
              _metricCard(s.t('credit_available_label'),
                  '₹${availableCredit.toStringAsFixed(0)}', Colors.teal.shade700),
          ],
        ),
        if (widget.profile.hasAnyPaymentQr) ...[
          const SizedBox(height: 14),
          PaymentQrCard(
            profile: widget.profile,
            amount: creditUsed > 0 ? creditUsed : null,
            note: '${unit.name} Settlement',
            trRef: unit.code.isNotEmpty ? unit.code : unit.id,
            s: s,
          ),
        ],
      ],
    );
  }

  Future<void> _openOutletProductionRequestDialog(
      BusinessUnitModel unit) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final activeProds = widget.products
        .where((p) => !p.isDeleted && p.active && p.packs.isNotEmpty)
        .toList();
    if (activeProds.isEmpty) return;

    ProductModel pickedProd = activeProds.first;
    ProductPack pickedPack = pickedProd.packs.first;
    String urgency = 'normal';
    final qtyCtrl = TextEditingController(text: '20');
    final notesCtrl = TextEditingController();
    final reqItems = <ProductionRequestItem>[];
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
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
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
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        initialValue: '${pickedProd.id}::${pickedPack.label}',
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('product_pack_label'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: [
                          for (final p in activeProds)
                            for (final pk in p.packs)
                              DropdownMenuItem(
                                value: '${p.id}::${pk.label}',
                                child: Text('${p.name} (${pk.label})',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12)),
                              ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          final parts = v.split('::');
                          final p =
                              activeProds.firstWhere((e) => e.id == parts.first);
                          final pk =
                              p.packs.firstWhere((e) => e.label == parts.last);
                          setM(() {
                            pickedProd = p;
                            pickedPack = pk;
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
                        if (q <= 0) return;
                        setM(() {
                          reqItems.add(ProductionRequestItem(
                            productId: pickedProd.id,
                            productName: pickedProd.name,
                            packLabel: pickedPack.label,
                            requestedQty: q,
                          ));
                        });
                      },
                      icon: const Icon(Icons.add, size: 19),
                    ),
                  ],
                ),
                if (reqItems.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ...reqItems.asMap().entries.map((e) => Container(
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
                                '${e.value.productName} (${e.value.packLabel}) × ${e.value.requestedQty.toStringAsFixed(0)}',
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setM(() => reqItems.removeAt(e.key)),
                              icon: const Icon(Icons.delete_outline,
                                  size: 16, color: Colors.red),
                            ),
                          ],
                        ),
                      )),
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
                  onPressed: saving || reqItems.isEmpty
                      ? null
                      : () async {
                          if (saving) return;
                          setM(() => saving = true);
                          try {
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
                              items: reqItems,
                              urgency: urgency,
                              neededByDate: now.add(const Duration(days: 1)),
                              status: 'pending',
                              notes: notesCtrl.text.trim(),
                              requestedByEmail: FirebaseAuth
                                      .instance.currentUser?.email ??
                                  widget.myRoleDoc?.email ??
                                  '',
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
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }

  Widget _buildStockAndRequestsTab({
    required BusinessUnitModel unit,
    required Color primary,
  }) {
    final s = widget.s;
    final df = DateFormat('dd MMM yy');
    return StreamBuilder<List<StockTransferModel>>(
      stream: widget.service.watchStockTransfers(unitId: unit.id),
      builder: (context, trSnap) {
        final transfers = (trSnap.data ?? const <StockTransferModel>[])
            .where((t) => t.toUnitId == unit.id && t.isInTransit)
            .toList();
        return StreamBuilder<List<ProductionRequestModel>>(
          stream: widget.service.watchProductionRequests(unitId: unit.id),
          builder: (context, reqSnap) {
            final reqs = reqSnap.data ?? const <ProductionRequestModel>[];
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (transfers.isNotEmpty) ...[
                  Text(
                    s.t('incoming_stock_dispatches'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  ...transfers.map((tr) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${tr.transferNumber} · ${tr.fromUnitName} → ${tr.toUnitName}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                            ...tr.items.map((it) => Text(
                                  '• ${it.productName} (${it.packLabel}) × ${it.dispatchedQty.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 12),
                                )),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              style: CompactButtonStyles.filled(
                                  Colors.green.shade700),
                              onPressed: () async {
                                final qtyMap = {
                                  for (final it in tr.items)
                                    '${it.productId}__${it.packLabel.trim().toLowerCase()}':
                                        it.dispatchedQty,
                                };
                                await widget.service.receiveStockTransfer(
                                  transfer: tr,
                                  receivedQuantitiesByKey: qtyMap,
                                  receiverEmail: FirebaseAuth
                                          .instance.currentUser?.email ??
                                      '',
                                  actorRole: 'outlet_partner',
                                );
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('transfer_received_ok'));
                                }
                              },
                              icon: const Icon(Icons.inventory_rounded,
                                  size: 16),
                              label: Text(s.t('confirm_receipt_btn')),
                            ),
                          ],
                        ),
                      )),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('tab_production_queue'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: () => _openOutletProductionRequestDialog(unit),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(s.t('new_production_request')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (reqs.isEmpty)
                  Text(
                    s.t('no_production_requests'),
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                  )
                else
                  ...reqs.map((r) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    r.requestNumber,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13),
                                  ),
                                ),
                                Text(
                                  '${r.status.toUpperCase()} · ${df.format(r.createdAt)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ...r.items.map((it) => Text(
                                  '• ${it.productName} (${it.packLabel}) × ${it.effectiveQty.toStringAsFixed(0)}',
                                  style: const TextStyle(fontSize: 12),
                                )),
                          ],
                        ),
                      )),
                const SizedBox(height: 12),
                Text(
                  s.t('my_unit_stock_levels'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                const SizedBox(height: 6),
                ...widget.products
                    .where((p) => !p.isDeleted && p.active)
                    .map((p) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5)),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: p.packs
                                    .map((pk) => Text(
                                          '${pk.label}: ${pk.exactBranchStock(unit.id).toStringAsFixed(0)} pcs',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.grey.shade800,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ))
                                    .toList(),
                              ),
                            ],
                          ),
                        )),
              ],
            );
          },
        );
      },
    );
  }

  Widget _metricCard(String label, String value, Color color) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
