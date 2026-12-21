import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/delivery_calculator.dart';
import '../services/firestore_service.dart';
import '../services/inventory_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/upi_verification_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/compact_ui.dart';

class NewOrderScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final DeliveryRules rules;
  final List<ProductModel> products;
  final List<TemplateModel> templates;
  final AppStrings s;
  final CustomerModel? prefilledCustomer;
  final List<BusinessUnitModel> businessUnits;

  const NewOrderScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.rules,
    required this.products,
    required this.templates,
    required this.s,
    this.prefilledCustomer,
    this.businessUnits = const [],
  });

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  final _phoneCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _customerGstinCtrl = TextEditingController();
  final _placeOfSupplyCtrl = TextEditingController();
  final _manualDeliveryCtrl = TextEditingController();
  final _discountPercentCtrl = TextEditingController();
  final _discountFlatCtrl = TextEditingController();
  final _paidAmountCtrl = TextEditingController();
  final Map<String, int> _cartQty = {};
  final Map<String, TextEditingController> _qtyCtrls = {};
  String _payLang = 'ml';
  String _paymentStatus = 'Pending';
  String _paymentMode = 'UPI';
  String _orderStatus = 'New Inquiry';
  bool _isInterState = false;
  bool _supplyVerified = false;
  bool _lookingUpPin = false;
  bool _isPromotional = false;
  String _pricingTier = 'retail';
  String _selectedUnitId = '';
  String? _activeSuggestField;
  DateTime? _customDueDate;
  bool _savingOrder = false;
  bool _savingCustomerOnly = false;

  TextEditingController _qtyControllerFor(String key) {
    return _qtyCtrls.putIfAbsent(key, () {
      final qty = _cartQty[key] ?? 0;
      return TextEditingController(text: qty > 0 ? '$qty' : '');
    });
  }

  @override
  void initState() {
    super.initState();
    _applyPrefill(widget.prefilledCustomer);
  }

  @override
  void didUpdateWidget(covariant NewOrderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.prefilledCustomer != null &&
        widget.prefilledCustomer != oldWidget.prefilledCustomer) {
      _applyPrefill(widget.prefilledCustomer);
    }
  }

  void _applyPrefill(CustomerModel? c) {
    if (c == null) return;
    _phoneCtrl.text = c.phone;
    _nameCtrl.text = c.name;
    _addressCtrl.text = c.address;
    _pincodeCtrl.text = c.pincode;
    _districtCtrl.text = c.district;
    _placeOfSupplyCtrl.text = c.state;
    _customerGstinCtrl.text = c.customerGstin;
    _pricingTier = CustomerModel.priceTiers.contains(c.priceTier)
        ? c.priceTier
        : 'retail';
    _activeSuggestField = null;
    _syncSupplyType();
  }

  void _selectSuggestedCustomer(CustomerModel c) {
    setState(() => _applyPrefill(c));
    FocusScope.of(context).unfocus();
  }

  void _clearCustomerFields() {
    _phoneCtrl.clear();
    _nameCtrl.clear();
    _addressCtrl.clear();
    _pincodeCtrl.clear();
    _districtCtrl.clear();
    _placeOfSupplyCtrl.clear();
    _customerGstinCtrl.clear();
    _pricingTier = 'retail';
    _activeSuggestField = null;
    _supplyVerified = false;
    _isInterState = false;
  }

  void _clearOrderForm() {
    _clearCustomerFields();
    _manualDeliveryCtrl.clear();
    _discountPercentCtrl.clear();
    _discountFlatCtrl.clear();
    _paidAmountCtrl.clear();
    _cartQty.clear();
    for (final c in _qtyCtrls.values) {
      c.clear();
    }
    _paymentStatus = 'Pending';
    _paymentMode = 'UPI';
    _orderStatus = 'New Inquiry';
    _isPromotional = false;
    _selectedUnitId = '';
    _customDueDate = null;
  }

  List<CustomerModel> _matchCustomersForPhone(List<CustomerModel> customers) {
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 2) return const [];
    final matches = customers.where((c) {
      final cDigits = c.phone.replaceAll(RegExp(r'[^0-9]'), '');
      final norm = FirestoreService.normalizePhoneKey(c.phone);
      return cDigits.contains(digits) || norm.contains(digits);
    }).toList();
    matches.sort((a, b) {
      final aNorm = FirestoreService.normalizePhoneKey(a.phone);
      final bNorm = FirestoreService.normalizePhoneKey(b.phone);
      final aStarts = aNorm.startsWith(digits) ? 0 : 1;
      final bStarts = bNorm.startsWith(digits) ? 0 : 1;
      if (aStarts != bStarts) return aStarts.compareTo(bStarts);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return matches.take(6).toList();
  }

  List<CustomerModel> _matchCustomersForName(List<CustomerModel> customers) {
    final q = _nameCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final matches = customers.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.district.toLowerCase().contains(q) ||
          c.address.toLowerCase().contains(q);
    }).toList();
    matches.sort((a, b) {
      final aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      if (aStarts != bStarts) return aStarts.compareTo(bStarts);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return matches.take(6).toList();
  }

  Widget _buildSuggestionDropdown(
      List<CustomerModel> matches, AppStrings s) {
    if (matches.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.teal.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: Row(
              children: [
                Icon(Icons.auto_awesome_rounded,
                    size: 13, color: Colors.teal.shade800),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    s.t('matching_customers'),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.teal.shade900,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _activeSuggestField = null),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded,
                        size: 14, color: Colors.teal.shade800),
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 190),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: matches.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, idx) {
                final c = matches[idx];
                final locParts = [
                  if (c.district.isNotEmpty) c.district,
                  if (c.state.isNotEmpty) c.state,
                  if (c.pincode.isNotEmpty) c.pincode,
                ].join(', ');
                final subText = [
                  if (c.phone.isNotEmpty) c.phone,
                  if (locParts.isNotEmpty)
                    locParts
                  else if (c.address.isNotEmpty)
                    c.address,
                ].join(' · ');
                return InkWell(
                  onTap: () => _selectSuggestedCustomer(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 7),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: Colors.teal.shade100,
                          child: Text(
                            c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.teal.shade900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name.isEmpty ? c.phone : c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (subText.isNotEmpty)
                                Text(
                                  subText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(Icons.north_west_rounded,
                            size: 14, color: Colors.teal.shade700),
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
  }

  void _syncSupplyType() {
    final verified = PincodeService.verifyInterStateSupply(
      businessState: widget.profile.businessState,
      businessStateCode: widget.profile.businessStateCode,
      businessPincode: widget.profile.businessPincode,
      customerState: _placeOfSupplyCtrl.text,
      customerPincode: _pincodeCtrl.text,
    );
    if (verified != null) {
      _isInterState = verified;
      _supplyVerified = true;
    } else {
      _isInterState = false;
      _supplyVerified = false;
    }
  }

  Future<void> _lookupPincode(String raw) async {
    final pin = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (pin.length != 6) return;
    setState(() => _lookingUpPin = true);
    final res = await PincodeService.lookup(pin);
    if (!mounted) return;
    setState(() {
      _lookingUpPin = false;
      if (res != null) {
        if (res.district.isNotEmpty) _districtCtrl.text = res.district;
        _placeOfSupplyCtrl.text = res.state;
        _syncSupplyType();
      }
    });
    if (res == null && mounted) {
      UiHelpers.showFeedback(context, widget.s.t('pincode_not_found'),
          isError: true);
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _pincodeCtrl.dispose();
    _districtCtrl.dispose();
    _customerGstinCtrl.dispose();
    _placeOfSupplyCtrl.dispose();
    _manualDeliveryCtrl.dispose();
    _discountPercentCtrl.dispose();
    _discountFlatCtrl.dispose();
    _paidAmountCtrl.dispose();
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<OrderItem> _buildCartItems() {
    final items = <OrderItem>[];
    for (final product in widget.products.where((p) => p.active)) {
      for (final pack in product.packs) {
        final key = '${product.id}__${pack.label}';
        final qty = _cartQty[key] ?? 0;
        if (qty > 0) {
          items.add(OrderItem(
            productId: product.id,
            productName: product.name,
            packLabel: pack.label,
            unitPrice: pack.effectivePriceFor(_pricingTier, quantity: qty),
            packDeliveryCharge: pack.deliveryCharge,
            quantity: qty,
            hsnCode: product.hsnCode,
            gstPercent: product.gstPercent,
            gstInclusive: product.gstInclusive,
          ));
        }
      }
    }
    return items;
  }

  Future<void> _scanBarcodeAddItem() async {
    final code = await BarcodeScannerSheet.scanCode(
      context,
      s: widget.s,
      primaryColor: Color(widget.profile.primaryColorHex),
    );
    if (code == null || !mounted) return;
    final matched = findPackByBarcode(widget.products, code);
    if (matched == null) {
      UiHelpers.showFeedback(
        context,
        '${widget.s.t("barcode_not_matched")}: $code',
        isError: true,
      );
      return;
    }
    final key = '${matched.product.id}__${matched.pack.label}';
    final nextQty = (_cartQty[key] ?? 0) + 1;
    setState(() {
      _cartQty[key] = nextQty;
      _qtyControllerFor(key).text = '$nextQty';
    });
    UiHelpers.showFeedback(
      context,
      '+1 ${matched.product.name} (${matched.pack.label})',
    );
  }

  void _clear() {
    setState(() {
      _phoneCtrl.clear();
      _nameCtrl.clear();
      _addressCtrl.clear();
      _pincodeCtrl.clear();
      _districtCtrl.clear();
      _customerGstinCtrl.clear();
      _placeOfSupplyCtrl.clear();
      _manualDeliveryCtrl.clear();
      _discountPercentCtrl.clear();
      _discountFlatCtrl.clear();
      _paidAmountCtrl.clear();
      _cartQty.clear();
      for (final c in _qtyCtrls.values) {
        c.clear();
      }
      _paymentStatus = 'Pending';
      _paymentMode = 'UPI';
      _orderStatus = 'New Inquiry';
      _isInterState = false;
      _supplyVerified = false;
      _isPromotional = false;
      _pricingTier = 'retail';
      _selectedUnitId = '';
      _activeSuggestField = null;
    });
  }

  void _selectBusinessUnit(String unitId) {
    setState(() {
      _selectedUnitId = unitId;
      if (unitId.isEmpty) return;
      final match = widget.businessUnits.cast<BusinessUnitModel?>().firstWhere(
            (u) => u != null && u.id == unitId,
            orElse: () => null,
          );
      if (match == null) return;
      _nameCtrl.text = match.name;
      if (match.phone.isNotEmpty) _phoneCtrl.text = match.phone;
      if (match.address.isNotEmpty) _addressCtrl.text = match.address;
      if (match.pincode.isNotEmpty) _pincodeCtrl.text = match.pincode;
      if (match.district.isNotEmpty) _districtCtrl.text = match.district;
      if (match.state.isNotEmpty) _placeOfSupplyCtrl.text = match.state;
      if (match.gstin.isNotEmpty) _customerGstinCtrl.text = match.gstin;
      _pricingTier = CustomerModel.priceTiers.contains(match.defaultPriceTier)
          ? match.defaultPriceTier
          : 'retail';
      _activeSuggestField = null;
      _syncSupplyType();
    });
  }

  Future<void> _pickSavedCustomer(List<CustomerModel> customers) async {
    final s = widget.s;
    final searchCtrl = TextEditingController();
    String q = '';
    final picked = await showModalBottomSheet<CustomerModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = customers.where((c) {
            if (q.isEmpty) return true;
            final lower = q.toLowerCase();
            return c.name.toLowerCase().contains(lower) ||
                c.phone.contains(q) ||
                c.address.toLowerCase().contains(lower);
          }).toList();

          return Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: 14,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.t('pick_customer'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                TextField(
                  controller: searchCtrl,
                  onChanged: (v) => setModalState(() => q = v.trim()),
                  decoration: InputDecoration(
                    labelText: s.t('search_customers_label'),
                    hintText: s.t('search_customers'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 300,
                  child: filtered.isEmpty
                      ? Center(child: Text(s.t('no_customers')))
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final c = filtered[i];
                            return ListTile(
                              dense: true,
                              title: Text(c.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${c.phone}${c.address.isNotEmpty ? " • ${c.address}" : ""}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => Navigator.pop(ctx, c),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked != null) {
      setState(() => _applyPrefill(picked));
    }
  }

  Future<void> _saveCustomerOnly(List<CustomerModel> customers) async {
    if (_savingCustomerOnly || _savingOrder) return;
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      UiHelpers.showFeedback(context, widget.s.t('enter_phone_first'),
          isError: true);
      return;
    }
    final norm = FirestoreService.normalizePhoneKey(phone);
    final existing = norm.isNotEmpty
        ? customers.cast<CustomerModel?>().firstWhere(
              (c) =>
                  c != null &&
                  FirestoreService.normalizePhoneKey(c.phone) == norm,
              orElse: () => null,
            )
        : null;
    if (existing != null) {
      final ok = await UiHelpers.confirmDialog(
        context,
        title: widget.s.t('confirm_save'),
        message: widget.s.t('save_changes_q'),
        confirmLabel: widget.s.t('save'),
        cancelLabel: widget.s.t('cancel'),
      );
      if (!ok || !mounted) return;
    }
    setState(() => _savingCustomerOnly = true);
    try {
      final now = DateTime.now();
      final rawName = _nameCtrl.text.trim();
      final resolvedName = rawName.isEmpty ? phone : rawName;
      final customer = CustomerModel(
        id: existing?.id ?? '',
        name: resolvedName,
        phone: phone,
        address: _addressCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
        district: _districtCtrl.text.trim(),
        state: _placeOfSupplyCtrl.text.trim(),
        customerGstin: _customerGstinCtrl.text.trim().toUpperCase(),
        priceTier: _pricingTier,
        creditLimit: existing?.creditLimit ?? 0,
        paymentTermsDays: existing?.paymentTermsDays ?? 0,
        notes: existing?.notes ?? '',
        source: existing?.source ?? 'manual',
        isDeleted: false,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      );
      await widget.service.saveCustomer(customer);
      if (mounted) {
        setState(_clearCustomerFields);
        FocusScope.of(context).unfocus();
        UiHelpers.showFeedback(context, widget.s.t('customer_saved'));
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, widget.s.t('action_failed'),
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _savingCustomerOnly = false);
    }
  }

  Future<void> _saveOrder(
    PriceBreakdown calc,
    List<OrderItem> items, {
    bool sendPayment = false,
    bool creditExceeded = false,
  }) async {
    if (_savingOrder || _savingCustomerOnly) return;
    if (_phoneCtrl.text.trim().isEmpty) {
      UiHelpers.showFeedback(context, widget.s.t('enter_phone_first'),
          isError: true);
      return;
    }
    if (AccountingService.isDateLocked(
        DateTime.now(), widget.profile.lockedPeriodMonth)) {
      UiHelpers.showFeedback(context, widget.s.t('period_locked_error'),
          isError: true);
      return;
    }
    if (creditExceeded &&
        widget.profile.blockCreditLimitExceeded &&
        !_isPromotional &&
        _paymentStatus != 'Paid') {
      UiHelpers.showFeedback(context, widget.s.t('credit_limit_blocked'),
          isError: true);
      return;
    }
    setState(() => _savingOrder = true);
    try {
      _syncSupplyType();
      final effectiveSubtotal = _isPromotional ? 0.0 : calc.subtotal;
      final effectiveTaxable = _isPromotional ? 0.0 : calc.taxableTotal;
      final effectiveTax = _isPromotional ? 0.0 : calc.taxTotal;
      final effectiveExclusiveTax =
          _isPromotional ? 0.0 : calc.exclusiveTaxAdded;
      final effectiveDiscountPct = _isPromotional ? 0.0 : calc.discountPercent;
      final effectiveDiscountAmt = _isPromotional ? 0.0 : calc.discountAmount;
      final effectiveDelivery = _isPromotional ? 0.0 : calc.deliveryCharge;
      final effectiveTotal = _isPromotional ? 0.0 : calc.total;
      final effectivePayStatus = _isPromotional ? 'Paid' : _paymentStatus;
      final effectivePayMode = _isPromotional ? 'Promotion' : _paymentMode;
      final resolvedPaidAmt = _isPromotional
          ? 0.0
          : (effectivePayStatus == 'Paid'
              ? effectiveTotal
              : (effectivePayStatus == 'Partial'
                  ? (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0)
                      .clamp(0.0, effectiveTotal)
                  : 0.0));
      final resolvedOrderStatus = (_orderStatus == 'New Inquiry' && items.isNotEmpty)
          ? 'Address Received'
          : _orderStatus;
      final now = DateTime.now();
      final invNo = await widget.service.allocateNextDocumentNumber(
        VoucherTypeKey.saleInvoice,
        widget.profile,
        date: now,
      );
      final phoneTrimmed = _phoneCtrl.text.trim();
      final resolvedCustomerName = _nameCtrl.text.trim().isEmpty
          ? phoneTrimmed
          : _nameCtrl.text.trim();
      final resolvedItems = calc.resolvedItems.isNotEmpty ? calc.resolvedItems : items;
      final shortages = InventoryService.checkOrderStockShortages(
        targetStatus: resolvedOrderStatus,
        isDeleted: false,
        targetItems: resolvedItems,
        products: widget.products,
        autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
      );
      if (shortages.isNotEmpty && widget.profile.blockInsufficientStock) {
        final detail = shortages
            .map((e) =>
                '${e.productName} (${e.packLabel}): ${e.availableStock.toInt()}/${e.requiredDelta.toInt()}')
            .join(', ');
        if (mounted) {
          UiHelpers.showFeedback(
            context,
            '${widget.s.t('shortage_blocked')} [$detail]',
            isError: true,
          );
        }
        return;
      }

      final selectedUnit = _selectedUnitId.isEmpty
          ? null
          : widget.businessUnits.cast<BusinessUnitModel?>().firstWhere(
                (u) => u != null && u.id == _selectedUnitId,
                orElse: () => null,
              );
      final order = OrderModel(
        id: '',
        customerName: resolvedCustomerName,
        phone: phoneTrimmed,
        address: _addressCtrl.text.trim(),
        pincode: _pincodeCtrl.text.trim(),
        district: _districtCtrl.text.trim(),
        customerGstin: _customerGstinCtrl.text.trim().toUpperCase(),
        placeOfSupply: _placeOfSupplyCtrl.text.trim(),
        isInterState: _isInterState,
        invoiceNumber: invNo,
        items: resolvedItems,
        subtotal: effectiveSubtotal,
        taxableSubtotal: effectiveTaxable,
        totalTax: effectiveTax,
        discountPercent: effectiveDiscountPct,
        discountAmount: effectiveDiscountAmt,
        deliveryCharge: effectiveDelivery,
        totalAmount: effectiveTotal,
        status: resolvedOrderStatus,
        paymentStatus: effectivePayStatus,
        paymentMode: effectivePayMode,
        paidAmount: resolvedPaidAmt,
        paidAt: _isPromotional
            ? null
            : (_paymentStatus == 'Pending' ? null : now),
        isPromotional: _isPromotional,
        pricingTier: _pricingTier,
        unitId: selectedUnit?.id ?? '',
        unitName: selectedUnit?.name ?? '',
        channelType: selectedUnit?.channelType ?? 'direct',
        approvalStatus: 'approved',
        upiRefId: (!_isPromotional && effectivePayMode == 'UPI')
            ? UpiVerificationService.generateUpiRef(invNo, now)
            : '',
        createdAt: now,
        dueDate: _customDueDate ?? widget.profile.effectiveDueDateFor(now),
      );
      final orderId = await widget.service.createOrder(order);
      await widget.service.syncOrderFinishedStock(
        orderId: orderId,
        autoDeductEnabled: widget.profile.autoDeductStockOnOrderConfirm,
      );
      await widget.service.logAudit(
        action: 'CREATE_ORDER',
        entityType: 'order',
        entityId: orderId,
        summary:
            '$invNo · ${order.customerName} · ₹${effectiveTotal.toStringAsFixed(0)} ($_pricingTier)',
      );
      if (mounted) {
        final msg = shortages.isNotEmpty
            ? '${widget.s.t('order_saved')} — ${widget.s.t('shortage_warning')}'
            : widget.s.t('order_saved');
        UiHelpers.showFeedback(context, msg);
      }
      if (sendPayment) {
        final built = TemplateEngine.buildOrderStatusMessage(
          profile: widget.profile,
          products: widget.products,
          templates: widget.templates,
          lang: _payLang,
          orderStatus: resolvedOrderStatus,
          paymentStatus: effectivePayStatus,
          paymentMode: effectivePayMode,
          orderItems: order.items,
          subtotal: effectiveSubtotal,
          discountAmount: effectiveDiscountAmt,
          discountPercent: effectiveDiscountPct,
          taxAmount: effectiveTax,
          exclusiveTaxAdded: effectiveExclusiveTax,
          deliveryCharge: effectiveDelivery,
          totalAmount: effectiveTotal,
          paidAmount: resolvedPaidAmt,
          balanceDue:
              (effectiveTotal - resolvedPaidAmt).clamp(0.0, effectiveTotal),
          customerName: order.customerName,
          customerPhone: order.phone,
          customerAddress: order.address,
          invoiceNumber: invNo,
          packSummary: order.itemsSummary,
          dueDate: order.dueDate,
          isPromotional: _isPromotional,
        );
        if (mounted && _customDueDate != null) {
          setState(() => _customDueDate = null);
        }
        final dueAmt =
            (effectiveTotal - resolvedPaidAmt).clamp(0.0, effectiveTotal);
        final fallbackMeta = TemplateEngine.defaultStageMetadata(built.stage);
        await WhatsAppService.sendOrderMessage(
          phone: order.phone,
          message: built.message,
          profile: widget.profile,
          attachPaymentQr: (built.includePaymentQr || built.stage == 'payment') &&
              widget.profile.hasAnyPaymentQr,
          attachBrandLogo: built.includeBrandLogo,
          qrAmount: dueAmt > 0.01 ? dueAmt : effectiveTotal,
          qrNote: 'Bill $invNo',
          qrTrRef: order.upiRefId.isNotEmpty ? order.upiRefId : invNo,
          logMeta: WhatsAppLogMeta(
            recipientName: order.customerName,
            orderId: orderId,
            templateId: built.template?.id ?? fallbackMeta.id,
            templateTitle: built.template?.title ?? fallbackMeta.title,
            stage: built.stage,
            lang: _payLang,
            mode: 'order_stage',
          ),
        );
      }
      if (mounted) {
        setState(_clearOrderForm);
        FocusScope.of(context).unfocus();
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, widget.s.t('action_failed'),
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  String _sendButtonLabel(AppStrings s, String resolvedStage) {
    switch (resolvedStage) {
      case 'inquiry':
        return s.t('save_and_send_inquiry');
      case 'promotion':
        return s.t('save_and_send_promo');
      case 'paid':
        return s.t('save_and_send_paid');
      case 'cod':
        return s.t('save_and_send_cod');
      case 'confirmed':
        return s.t('save_and_send_confirmed');
      case 'dispatched':
        return s.t('save_and_send_dispatch');
      case 'delivered':
        return s.t('save_and_send_delivered');
      case 'review':
        return s.t('save_and_send_review');
      case 'rto':
        return s.t('save_and_send_rto');
      case 'address':
        return s.t('save_and_send_address');
      default:
        return s.t('save_and_pay_msg');
    }
  }

  String _resolvedStageSummary(AppStrings s, String resolvedStage) {
    switch (resolvedStage) {
      case 'inquiry':
        return 'New Inquiry / Order Details Request';
      case 'promotion':
        return 'Promotion / Free Sample (No Payment)';
      case 'paid':
        return 'Payment Received ($_paymentMode)';
      case 'cod':
        return 'COD Order Confirmation';
      case 'confirmed':
        return 'Order Confirmed';
      case 'dispatched':
        return 'Order Dispatched & Tracking';
      case 'delivered':
        return 'Order Delivered Thank-You';
      case 'review':
        return 'Delivery Review Follow-up';
      case 'rto':
        return 'RTO Return Notice';
      case 'address':
        return 'Address / Order Info';
      default:
        if (_paymentStatus == 'Partial') {
          return 'Partial Payment & Balance Due ($_paymentMode)';
        }
        return 'Payment Request ($_paymentMode)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final items = _buildCartItems();
    final manualDelivery = double.tryParse(_manualDeliveryCtrl.text.trim());
    final discountPercent = double.tryParse(_discountPercentCtrl.text.trim());
    final discountFlat = double.tryParse(_discountFlatCtrl.text.trim());
    final calc = DeliveryCalculator.calculate(
      items: items,
      rules: widget.rules,
      manualDeliveryOverride: manualDelivery,
      discountPercent: discountPercent,
      discountFlatAmount: discountFlat,
    );

    return StreamBuilder<List<CustomerModel>>(
      stream: widget.service.watchCustomers(),
      builder: (context, custSnap) {
        final customers = custSnap.data ?? [];
        return StreamBuilder<List<OrderModel>>(
          stream: widget.service.watchOrders(),
          builder: (context, ordSnap) {
            final allOrders = ordSnap.data ?? [];
            final normPhone =
                FirestoreService.normalizePhoneKey(_phoneCtrl.text);
            final normName = _nameCtrl.text.trim().toLowerCase();
            CustomerModel? matchedCustomer;
            if (normPhone.length == 10) {
              matchedCustomer = customers.cast<CustomerModel?>().firstWhere(
                    (c) =>
                        c != null &&
                        FirestoreService.normalizePhoneKey(c.phone) ==
                            normPhone,
                    orElse: () => null,
                  );
            }
            if (matchedCustomer == null && normName.isNotEmpty) {
              matchedCustomer = customers.cast<CustomerModel?>().firstWhere(
                    (c) =>
                        c != null && c.name.trim().toLowerCase() == normName,
                    orElse: () => null,
                  );
            }
            double currentCustomerDue = 0;
            if (matchedCustomer != null) {
              final cPhone =
                  FirestoreService.normalizePhoneKey(matchedCustomer.phone);
              final cName = matchedCustomer.name.trim().toLowerCase();
              for (final o in allOrders) {
                if (o.isDeleted ||
                    o.isPromotional ||
                    o.isRto ||
                    o.balanceDue <= 0) {
                  continue;
                }
                final oPhone = FirestoreService.normalizePhoneKey(o.phone);
                final matchPhone = cPhone.length == 10 && oPhone == cPhone;
                final matchName =
                    cName.isNotEmpty && o.customerName.trim().toLowerCase() == cName;
                if (matchPhone || matchName) {
                  currentCustomerDue += o.balanceDue;
                }
              }
            }
            final creditExceeded = matchedCustomer != null &&
                matchedCustomer.creditLimit > 0 &&
                !_isPromotional &&
                _paymentStatus != 'Paid' &&
                (currentCustomerDue + calc.total) >
                    matchedCustomer.creditLimit;

        final customerCard = Container(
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
                    child: Text(s.t('customer_details'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                  if (customers.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _pickSavedCustomer(customers),
                      style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.people_outline, size: 15),
                      label: Text(s.t('pick_customer'),
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  TextButton(
                    onPressed: _clear,
                    style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact),
                    child:
                        Text(s.t('clear'), style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              if (widget.businessUnits
                  .any((u) => u.active && !u.isDeleted && u.isChannelUnit)) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: widget.businessUnits.any(
                    (u) => u.id == _selectedUnitId && u.active && !u.isDeleted,
                  )
                      ? _selectedUnitId
                      : '',
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('business_unit_optional'),
                    prefixIcon: const Icon(Icons.storefront_outlined, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(s.t('channel_direct')),
                    ),
                    ...widget.businessUnits
                        .where((u) => u.active && !u.isDeleted && u.isChannelUnit)
                        .map(
                          (u) => DropdownMenuItem(
                            value: u.id,
                            child: Text(
                              '${u.name}${u.code.isNotEmpty ? " (${u.code})" : ""}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                  ],
                  onChanged: (v) => _selectBusinessUnit(v ?? ''),
                ),
                const SizedBox(height: 4),
              ],
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (val) {
                  final digits = val.replaceAll(RegExp(r'[^0-9]'), '');
                  final norm = FirestoreService.normalizePhoneKey(val);
                  if (norm.length == 10 && customers.isNotEmpty) {
                    final match = customers.cast<CustomerModel?>().firstWhere(
                          (c) =>
                              c != null &&
                              FirestoreService.normalizePhoneKey(c.phone) ==
                                  norm,
                          orElse: () => null,
                        );
                    if (match != null) {
                      if (_nameCtrl.text.trim().isEmpty) {
                        _nameCtrl.text = match.name;
                      }
                      if (_addressCtrl.text.trim().isEmpty) {
                        _addressCtrl.text = match.address;
                      }
                      if (_pincodeCtrl.text.trim().isEmpty &&
                          match.pincode.isNotEmpty) {
                        _pincodeCtrl.text = match.pincode;
                      }
                      if (_districtCtrl.text.trim().isEmpty &&
                          match.district.isNotEmpty) {
                        _districtCtrl.text = match.district;
                      }
                      if (_placeOfSupplyCtrl.text.trim().isEmpty &&
                          match.state.isNotEmpty) {
                        _placeOfSupplyCtrl.text = match.state;
                      }
                      if (_customerGstinCtrl.text.trim().isEmpty &&
                          match.customerGstin.isNotEmpty) {
                        _customerGstinCtrl.text = match.customerGstin;
                      }
                      setState(() {
                        _pricingTier =
                            CustomerModel.priceTiers.contains(match.priceTier)
                                ? match.priceTier
                                : 'retail';
                        _syncSupplyType();
                        _activeSuggestField = 'phone';
                      });
                      return;
                    }
                  }
                  setState(() {
                    _activeSuggestField = digits.length >= 2 ? 'phone' : null;
                  });
                },
                decoration: InputDecoration(
                  labelText: s.t('whatsapp_number'),
                  prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (_activeSuggestField == 'phone')
                _buildSuggestionDropdown(
                    _matchCustomersForPhone(customers), s),
              const SizedBox(height: 8),
              TextField(
                controller: _nameCtrl,
                onChanged: (val) {
                  setState(() {
                    _activeSuggestField =
                        val.trim().isNotEmpty ? 'name' : null;
                  });
                },
                decoration: InputDecoration(
                  labelText: s.t('customer_name'),
                  prefixIcon: const Icon(Icons.person_outline, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (_activeSuggestField == 'name')
                _buildSuggestionDropdown(
                    _matchCustomersForName(customers), s),
              const SizedBox(height: 8),
              TextField(
                controller: _addressCtrl,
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
                      controller: _pincodeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      onChanged: (v) {
                        final clean = v.replaceAll(RegExp(r'[^0-9]'), '');
                        if (clean.length == 6) {
                          _lookupPincode(clean);
                        } else {
                          setState(_syncSupplyType);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: s.t('pincode'),
                        counterText: '',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        suffixIcon: _lookingUpPin
                            ? const Padding(
                                padding: EdgeInsets.all(10),
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : IconButton(
                                tooltip: s.t('lookup_pincode'),
                                icon:
                                    const Icon(Icons.search_rounded, size: 17),
                                onPressed: () =>
                                    _lookupPincode(_pincodeCtrl.text),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _districtCtrl,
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
                      controller: _placeOfSupplyCtrl,
                      onChanged: (_) => setState(_syncSupplyType),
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
                      controller: _customerGstinCtrl,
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
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(
                      _supplyVerified
                          ? Icons.verified_outlined
                          : Icons.location_on_outlined,
                      size: 15,
                      color: _supplyVerified && _isInterState
                          ? Colors.indigo.shade700
                          : Colors.teal.shade700,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _supplyVerified
                            ? (_isInterState
                                ? s.t('supply_verified_inter')
                                : s.t('supply_verified_intra'))
                            : s.t('supply_default_intra'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _supplyVerified && _isInterState
                              ? Colors.indigo.shade700
                              : Colors.teal.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                  ),
                  onPressed: (_savingCustomerOnly || _savingOrder)
                      ? null
                      : () => _saveCustomerOnly(customers),
                  icon: _savingCustomerOnly
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.person_add_alt_1_outlined, size: 16),
                  label: Text(
                    s.t('save_customer_only'),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        );

        final productsCard = Container(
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
                    child: Text(s.t('select_items'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                    ),
                    onPressed: _scanBarcodeAddItem,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 15),
                    label: Text(
                      s.t('scan_barcode_btn'),
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    ButtonSegment(
                      value: 'retail',
                      label: Text(s.t('tier_retail'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'wholesale',
                      label: Text(s.t('tier_wholesale'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                    ButtonSegment(
                      value: 'distributor',
                      label: Text(s.t('tier_distributor'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                  selected: {_pricingTier},
                  onSelectionChanged: (set) =>
                      setState(() => _pricingTier = set.first),
                ),
              ),
              const SizedBox(height: 8),
              ...widget.products.where((p) => p.active).expand((product) {
                return product.packs.map((pack) {
                  final key = '${product.id}__${pack.label}';
                  final qtyCtrl = _qtyControllerFor(key);
                  final currentQty = _cartQty[key] ?? 0;
                  final effectivePrice = pack.effectivePriceFor(
                    _pricingTier,
                    quantity: currentQty > 0 ? currentQty : 1,
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${product.name} (${pack.label})',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                              Text(
                                '${TemplateEngine.formatMoney(effectivePrice)}${effectivePrice != pack.price ? " (MRP ${TemplateEngine.formatMoney(pack.price)})" : ""} · ${pack.deliveryCharge <= 0 ? s.t("free_delivery") : "+${TemplateEngine.formatMoney(pack.deliveryCharge)}"}',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 72,
                          child: TextField(
                            controller: qtyCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                            onChanged: (v) {
                              setState(() {
                                _cartQty[key] = int.tryParse(v.trim()) ?? 0;
                              });
                            },
                            decoration: InputDecoration(
                              hintText: '0',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 8),
                              filled: true,
                              fillColor: (_cartQty[key] ?? 0) > 0
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                });
              }),
            ],
          ),
        );

        final summaryCard = Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: _isPromotional
                      ? Colors.purple.shade50
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isPromotional
                        ? Colors.purple.shade300
                        : Colors.black12,
                  ),
                ),
                child: SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  secondary: Icon(
                    Icons.card_giftcard_rounded,
                    size: 20,
                    color: _isPromotional
                        ? Colors.purple.shade700
                        : Colors.grey.shade700,
                  ),
                  title: Text(
                    s.t('promo_toggle_title'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _isPromotional
                          ? Colors.purple.shade900
                          : Colors.black87,
                    ),
                  ),
                  subtitle: Text(
                    s.t('promo_toggle_sub'),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: _isPromotional
                          ? Colors.purple.shade700
                          : Colors.grey.shade600,
                    ),
                  ),
                  value: _isPromotional,
                  activeThumbColor: Colors.purple.shade700,
                  onChanged: (v) => setState(() => _isPromotional = v),
                ),
              ),
              const SizedBox(height: 10),
              if (!_isPromotional) ...[
                LayoutBuilder(
                  builder: (context, calcBox) {
                    final discountPctField = TextField(
                      controller: _discountPercentCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) {
                        if (v.trim().isNotEmpty &&
                            _discountFlatCtrl.text.isNotEmpty) {
                          _discountFlatCtrl.clear();
                        }
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        labelText: s.t('discount_percent'),
                        hintText: '0',
                        suffixText: '%',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        floatingLabelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                    final discountFlatField = TextField(
                      controller: _discountFlatCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) {
                        if (v.trim().isNotEmpty &&
                            _discountPercentCtrl.text.isNotEmpty) {
                          _discountPercentCtrl.clear();
                        }
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        labelText: s.t('discount_amount'),
                        hintText: '0',
                        prefixText: '₹',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        floatingLabelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                    final deliveryField = TextField(
                      controller: _manualDeliveryCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: s.t('override_delivery'),
                        hintText: '0',
                        prefixText: '₹',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        floatingLabelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    );

                    if (calcBox.maxWidth >= 380) {
                      return Row(
                        children: [
                          Expanded(child: discountPctField),
                          const SizedBox(width: 8),
                          Expanded(child: discountFlatField),
                          const SizedBox(width: 8),
                          Expanded(child: deliveryField),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: discountPctField),
                            const SizedBox(width: 8),
                            Expanded(child: discountFlatField),
                          ],
                        ),
                        const SizedBox(height: 10),
                        deliveryField,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.t("items_total")}: ${TemplateEngine.formatMoney(calc.subtotal)}  ·  ${s.t("delivery")}: ${calc.deliveryCharge <= 0 ? "FREE" : TemplateEngine.formatMoney(calc.deliveryCharge)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (calc.discountAmount > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${s.t("discount")}: ${TemplateEngine.formatDiscount(calc.discountAmount, discountPercent: calc.discountPercent)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F766E),
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (calc.taxTotal > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${s.t("taxable_value")}: ${TemplateEngine.formatMoney(calc.taxableTotal)}  ·  ${s.t("gst_amount_label")} (${calc.exclusiveTaxAdded > 0 ? "+" : "Incl."}): ${TemplateEngine.formatMoney(calc.taxTotal)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      '${s.t("total")}: ${TemplateEngine.formatMoney(calc.total)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _paymentStatus,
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
                          if (v != null) setState(() => _paymentStatus = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _orderStatus,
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
                          if (v != null) setState(() => _orderStatus = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _paymentMode,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('payment_mode'),
                    prefixIcon: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: OrderModel.paymentModes
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _paymentMode = v);
                  },
                ),
                if (_paymentStatus == 'Partial') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _paidAmountCtrl,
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
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final now = DateTime.now();
                    final current = _customDueDate ??
                        widget.profile.effectiveDueDateFor(now);
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: current,
                      firstDate: now.subtract(const Duration(days: 30)),
                      lastDate: now.add(const Duration(days: 365)),
                    );
                    if (picked != null && mounted) {
                      setState(() => _customDueDate = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.event_outlined,
                            size: 16, color: Colors.grey.shade700),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${s.t("invoice_due_date_label")}: ${DateFormat('dd/MM/yyyy').format(_customDueDate ?? widget.profile.effectiveDueDateFor(DateTime.now()))}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_customDueDate != null)
                          InkWell(
                            onTap: () =>
                                setState(() => _customDueDate = null),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(Icons.close,
                                  size: 15, color: Colors.grey.shade600),
                            ),
                          )
                        else
                          Text(
                            '+${widget.profile.defaultDueDays}d',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        s.t('promo_badge'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.purple.shade900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${s.t("total")}: ₹0',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        color: Colors.purple.shade900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _orderStatus,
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
                    if (v != null) setState(() => _orderStatus = v);
                  },
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [
                    ButtonSegment(
                        value: 'ml',
                        label: Text(s.t('lang_ml'),
                            style: const TextStyle(fontSize: 11))),
                    ButtonSegment(
                        value: 'en',
                        label: Text(s.t('lang_en'),
                            style: const TextStyle(fontSize: 11))),
                    ButtonSegment(
                        value: 'manglish',
                        label: Text(s.t('lang_manglish'),
                            style: const TextStyle(fontSize: 11))),
                  ],
                  selected: {_payLang},
                  onSelectionChanged: (set) =>
                      setState(() => _payLang = set.first),
                ),
              ),
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final resolvedStage = TemplateEngine.resolveOrderStage(
                  orderStatus: (_orderStatus == 'New Inquiry' && items.isNotEmpty)
                      ? 'Address Received'
                      : _orderStatus,
                  paymentStatus: _isPromotional ? 'Paid' : _paymentStatus,
                  paymentMode: _isPromotional ? 'Promotion' : _paymentMode,
                  hasItems: items.isNotEmpty,
                  isPromotional: _isPromotional,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: const Color(0xFF16A34A)
                                .withValues(alpha: 0.28)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.chat_outlined,
                              size: 14, color: Color(0xFF15803D)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${s.t("msg_will_send_prefix")}: ${_resolvedStageSummary(s, resolvedStage)}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (creditExceeded && matchedCustomer != null) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded,
                                size: 16, color: Colors.red.shade700),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${s.t("credit_limit_warning")} (Due ${TemplateEngine.formatMoney(currentCustomerDue)} / Limit ${TemplateEngine.formatMoney(matchedCustomer.creditLimit)})',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: CompactButtonStyles.outlined(),
                            onPressed: (_savingOrder || _savingCustomerOnly)
                                ? null
                                : () => _saveOrder(
                                      calc,
                                      items,
                                      creditExceeded: creditExceeded,
                                    ),
                            icon: _savingOrder
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.save_outlined, size: 16),
                            label: CompactButtonStyles.singleLineLabel(
                              s.t('save_order'),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: CompactButtonStyles.filled(
                              const Color(0xFF16A34A),
                            ),
                            onPressed: (_savingOrder || _savingCustomerOnly)
                                ? null
                                : () => _saveOrder(
                                      calc,
                                      items,
                                      sendPayment: true,
                                      creditExceeded: creditExceeded,
                                    ),
                            icon: _savingOrder
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 15),
                            label: Text(
                              _sendButtonLabel(s, resolvedStage),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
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

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 820;
            if (isWide) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: Column(
                          children: [
                            customerCard,
                            const SizedBox(height: 12),
                            productsCard,
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 4,
                        child: summaryCard,
                      ),
                    ],
                  ),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                customerCard,
                const SizedBox(height: 10),
                productsCard,
                const SizedBox(height: 10),
                summaryCard,
              ],
            );
          },
        );
          },
        );
      },
    );
  }
}
