import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';

class PaymentVouchersScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final String voucherType; // 'payment_in' | 'payment_out'
  final bool embedded;

  const PaymentVouchersScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.orders,
    required this.s,
    required this.voucherType,
    this.embedded = false,
  });

  @override
  State<PaymentVouchersScreen> createState() => _PaymentVouchersScreenState();
}

class _PaymentVouchersScreenState extends State<PaymentVouchersScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  String _modeFilter = 'all';
  DateFilterSelection _dateFilter = DateFilterSelection.today;

  bool get isIn => widget.voucherType == PaymentVoucherModel.typeIn;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreateSheet({
    required List<CustomerModel> customers,
    required List<SupplierModel> suppliers,
    required List<PurchaseModel> purchases,
    required List<CashAccount> accounts,
  }) async {
    final s = widget.s;
    final prof = widget.profile;

    String partyId = '';
    String partyName = '';
    String partyPhone = '';
    String partyGstin = '';

    final amountCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime date = DateTime.now();
    String mode = 'UPI';
    String accountId = accounts.any((a) => a.id == 'acc_bank')
        ? 'acc_bank'
        : (accounts.isNotEmpty ? accounts.first.id : 'acc_cash');

    final allocCtrls = <String, TextEditingController>{};
    bool saving = false;

    // Build unified party choices
    final partyOptions = <({
      String key,
      String id,
      String name,
      String phone,
      String gstin,
      double pendingTotal,
    })>[];

    if (isIn) {
      final seenPhones = <String>{};
      for (final c in customers) {
        final cOrders = widget.orders.where((o) =>
            !o.isDeleted &&
            !o.isPromotional &&
            !o.isRto &&
            o.balanceDue > 0.01 &&
            (o.phone.trim() == c.phone.trim() ||
                o.customerName.trim().toLowerCase() ==
                    c.name.trim().toLowerCase()));
        final due = cOrders.fold<double>(0, (sum, o) => sum + o.balanceDue);
        partyOptions.add((
          key: 'c_${c.id}',
          id: c.id,
          name: c.name,
          phone: c.phone,
          gstin: c.customerGstin,
          pendingTotal: due,
        ));
        if (c.phone.trim().isNotEmpty) seenPhones.add(c.phone.trim());
      }
      for (final o in widget.orders) {
        if (o.isDeleted || o.isPromotional || o.isRto || o.balanceDue <= 0.01) {
          continue;
        }
        final p = o.phone.trim();
        if (p.isNotEmpty && seenPhones.contains(p)) continue;
        if (partyOptions.any((x) =>
            x.name.toLowerCase() == o.customerName.trim().toLowerCase())) {
          continue;
        }
        final due = widget.orders
            .where((x) =>
                !x.isDeleted &&
                !x.isPromotional &&
                !x.isRto &&
                x.balanceDue > 0.01 &&
                x.customerName.trim().toLowerCase() ==
                    o.customerName.trim().toLowerCase())
            .fold<double>(0, (sum, x) => sum + x.balanceDue);
        partyOptions.add((
          key: 'o_${o.customerName.trim().toLowerCase()}',
          id: '',
          name: o.customerName,
          phone: o.phone,
          gstin: o.customerGstin,
          pendingTotal: due,
        ));
      }
    } else {
      for (final sup in suppliers) {
        final sBills = purchases.where((b) =>
            !b.isDeleted &&
            b.balanceDue > 0.01 &&
            (b.supplierId == sup.id ||
                b.supplierName.trim().toLowerCase() ==
                    sup.name.trim().toLowerCase()));
        final due = sBills.fold<double>(0, (sum, b) => sum + b.balanceDue);
        partyOptions.add((
          key: 's_${sup.id}',
          id: sup.id,
          name: sup.name,
          phone: sup.phone,
          gstin: sup.gstin,
          pendingTotal: due,
        ));
      }
    }

    partyOptions.sort((a, b) => b.pendingTotal.compareTo(a.pendingTotal));
    String selectedPartyKey =
        partyOptions.isNotEmpty ? partyOptions.first.key : '';
    if (partyOptions.isNotEmpty) {
      final first = partyOptions.first;
      partyId = first.id;
      partyName = first.name;
      partyPhone = first.phone;
      partyGstin = first.gstin;
    }

    List<({String id, String number, DateTime date, double total, double balanceDue})>
        unpaidBillsForSelection() {
      if (isIn) {
        return widget.orders
            .where((o) {
              if (o.isDeleted ||
                  o.isPromotional ||
                  o.isRto ||
                  o.balanceDue <= 0.01) {
                return false;
              }
              if (partyPhone.trim().isNotEmpty &&
                  o.phone.trim() == partyPhone.trim()) {
                return true;
              }
              return partyName.trim().isNotEmpty &&
                  o.customerName.trim().toLowerCase() ==
                      partyName.trim().toLowerCase();
            })
            .map((o) => (
                  id: o.id,
                  number: o.displayInvoiceNumber,
                  date: o.createdAt,
                  total: o.totalAmount,
                  balanceDue: o.balanceDue,
                ))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
      } else {
        return purchases
            .where((b) {
              if (b.isDeleted || b.balanceDue <= 0.01) return false;
              if (partyId.isNotEmpty && b.supplierId == partyId) return true;
              return partyName.trim().isNotEmpty &&
                  b.supplierName.trim().toLowerCase() ==
                      partyName.trim().toLowerCase();
            })
            .map((b) => (
                  id: b.id,
                  number: b.billNumber.isEmpty ? b.id : b.billNumber,
                  date: b.billDate,
                  total: b.grandTotal,
                  balanceDue: b.balanceDue,
                ))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final unpaid = unpaidBillsForSelection();
          for (final b in unpaid) {
            allocCtrls.putIfAbsent(b.id, () => TextEditingController());
          }

          final enteredTotal =
              double.tryParse(amountCtrl.text.trim()) ?? 0.0;
          double allocatedSum = 0;
          for (final b in unpaid) {
            final v = double.tryParse(allocCtrls[b.id]?.text.trim() ?? '') ?? 0;
            allocatedSum += v.clamp(0.0, b.balanceDue);
          }
          allocatedSum = (allocatedSum * 100).roundToDouble() / 100.0;
          final advanceAmt =
              ((enteredTotal - allocatedSum) * 100).roundToDouble() / 100.0;

          void runFifo() {
            double totalPay = enteredTotal;
            if (totalPay <= 0) {
              totalPay =
                  unpaid.fold<double>(0, (sum, b) => sum + b.balanceDue);
              amountCtrl.text = totalPay.toStringAsFixed(0);
            }
            final fifo = PaymentVoucherModel.allocateFifo(
              totalPayment: totalPay,
              unpaidBills: unpaid,
            );
            for (final c in allocCtrls.values) {
              c.text = '';
            }
            for (final a in fifo) {
              allocCtrls[a.billId]?.text =
                  a.allocatedAmount.toStringAsFixed(a.allocatedAmount ==
                          a.allocatedAmount.roundToDouble()
                      ? 0
                      : 2);
            }
            setModal(() {});
          }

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
                          isIn ? s.t('new_payment_in') : s.t('new_payment_out'),
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: date,
                            firstDate: DateTime(2022),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setModal(() => date = picked);
                        },
                        icon: const Icon(Icons.calendar_today, size: 15),
                        label: Text(DateFormat('dd MMM yy').format(date)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (partyOptions.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: partyOptions
                              .any((x) => x.key == selectedPartyKey)
                          ? selectedPartyKey
                          : null,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText:
                            isIn ? s.t('customer_name') : s.t('supplier_name'),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      items: partyOptions
                          .map((p) => DropdownMenuItem(
                                value: p.key,
                                child: Text(
                                  '${p.name}${p.pendingTotal > 0 ? " (Due ${TemplateEngine.formatMoney(p.pendingTotal)})" : ""}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (k) {
                        final match = partyOptions
                            .where((x) => x.key == k)
                            .firstOrNull;
                        if (match == null) return;
                        setModal(() {
                          selectedPartyKey = match.key;
                          partyId = match.id;
                          partyName = match.name;
                          partyPhone = match.phone;
                          partyGstin = match.gstin;
                          for (final c in allocCtrls.values) {
                            c.text = '';
                          }
                        });
                      },
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amountCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('voucher_amount'),
                            prefixText: '₹',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: unpaid.isEmpty ? null : runFifo,
                        child: Text(s.t('auto_allocate_fifo')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                          initialValue: mode,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('payment_mode'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: PaymentVoucherModel.paymentModes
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
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: refCtrl,
                          decoration: InputDecoration(
                            labelText: 'Ref / UTR / Cheque No',
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: notesCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('notes'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${s.t("bill_by_bill_allocation")} (${unpaid.length} open)',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  if (unpaid.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'No pending bills — full payment will be recorded as On-Account Advance.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade700),
                      ),
                    )
                  else
                    ...unpaid.map((b) {
                      final ctrl = allocCtrls[b.id]!;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(b.number,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13)),
                                    Text(
                                      '${DateFormat("dd MMM yy").format(b.date)} · Due: ${TemplateEngine.formatMoney(b.balanceDue)}',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.red.shade700),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 92,
                                child: TextField(
                                  controller: ctrl,
                                  onChanged: (_) => setModal(() {}),
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                    labelText: 'Settle',
                                    prefixText: '₹',
                                    isDense: true,
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              TextButton(
                                onPressed: () {
                                  ctrl.text = b.balanceDue.toStringAsFixed(
                                      b.balanceDue == b.balanceDue.roundToDouble()
                                          ? 0
                                          : 2);
                                  if ((double.tryParse(amountCtrl.text.trim()) ??
                                          0) <=
                                      0) {
                                    amountCtrl.text = ctrl.text;
                                  }
                                  setModal(() {});
                                },
                                child: const Text('Full'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Allocated to Bills:',
                                style: TextStyle(fontSize: 12)),
                            Text(TemplateEngine.formatMoney(allocatedSum),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${s.t("unallocated_advance")}:',
                                style: const TextStyle(fontSize: 12)),
                            Text(
                              TemplateEngine.formatMoney(
                                  advanceAmt > 0 ? advanceAmt : 0),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: advanceAmt < -0.01
                                    ? Colors.red
                                    : Colors.teal.shade900,
                              ),
                            ),
                          ],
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
                                  if (partyName.trim().isEmpty ||
                                      enteredTotal <= 0) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      'Select party and enter amount > ₹0',
                                      isError: true,
                                    );
                                    return;
                                  }
                                  if (allocatedSum > enteredTotal + 0.01) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      'Allocated bills exceed payment amount!',
                                      isError: true,
                                    );
                                    return;
                                  }
                                  if (AccountingService.isDateLocked(
                                      date, prof.lockedPeriodMonth)) {
                                    UiHelpers.showFeedback(
                                      ctx,
                                      s.t('period_locked_error'),
                                      isError: true,
                                    );
                                    return;
                                  }
                                  final allocs = <PaymentAllocation>[];
                                  for (final b in unpaid) {
                                    final val = double.tryParse(
                                            allocCtrls[b.id]?.text.trim() ??
                                                '') ??
                                        0;
                                    if (val > 0) {
                                      allocs.add(PaymentAllocation(
                                        billId: b.id,
                                        billNumber: b.number,
                                        billDate: b.date,
                                        billTotal: b.total,
                                        allocatedAmount: val.clamp(0.0, b.balanceDue),
                                      ));
                                    }
                                  }
                                  setModal(() => saving = true);
                                  try {
                                    final v = PaymentVoucherModel(
                                      id: '',
                                      voucherNumber: '',
                                      voucherType: widget.voucherType,
                                      date: date,
                                      partyId: partyId,
                                      partyName: partyName,
                                      partyPhone: partyPhone,
                                      partyGstin: partyGstin,
                                      accountId: accountId,
                                      paymentMode: mode,
                                      referenceNo: refCtrl.text.trim(),
                                      totalAmount: enteredTotal,
                                      allocatedAmount: allocatedSum,
                                      advanceAmount:
                                          advanceAmt > 0 ? advanceAmt : 0,
                                      allocations: allocs,
                                      notes: notesCtrl.text.trim(),
                                      createdAt: DateTime.now(),
                                    );
                                    await widget.service
                                        .savePaymentVoucherAndAllocate(
                                      voucher: v,
                                      profile: prof,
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

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yyyy');
    final title = isIn ? s.t('tile_payment_in') : s.t('tile_payment_out');

    return StreamBuilder<List<PaymentVoucherModel>>(
      stream: widget.service
          .watchPaymentVouchers(voucherType: widget.voucherType),
      builder: (context, vSnap) {
        final vouchers = vSnap.data ?? [];
        return StreamBuilder<List<CustomerModel>>(
          stream: widget.service.watchCustomers(),
          builder: (context, custSnap) {
            final customers = custSnap.data ?? [];
            return StreamBuilder<List<SupplierModel>>(
              stream: widget.service.watchSuppliers(),
              builder: (context, supSnap) {
                final suppliers = supSnap.data ?? [];
                return StreamBuilder<List<PurchaseModel>>(
                  stream: widget.service.watchPurchases(),
                  builder: (context, purSnap) {
                    final purchases = purSnap.data ?? [];
                    return StreamBuilder<List<CashAccount>>(
                      stream: widget.service.watchCashAccounts(),
                      builder: (context, accSnap) {
                        final accounts = accSnap.data ?? [];

                        final filtered = vouchers.where((v) {
                          if (!_dateFilter.matches(v.date)) {
                            return false;
                          }
                          if (_modeFilter != 'all' &&
                              v.paymentMode != _modeFilter) {
                            return false;
                          }
                          if (_search.isNotEmpty) {
                            final q = _search.toLowerCase();
                            return v.displayVoucherNumber
                                    .toLowerCase()
                                    .contains(q) ||
                                v.partyName.toLowerCase().contains(q) ||
                                v.referenceNo.toLowerCase().contains(q);
                          }
                          return true;
                        }).toList();

                        final tot = filtered.fold<double>(
                            0, (sum, v) => sum + v.totalAmount);

                        final body = Column(
                          children: [
                            CompactHeaderBar(
                              line1Left: Text(
                                '$title (${filtered.length}) · ${TemplateEngine.formatMoney(tot)}',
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
                                          .buildPaymentVouchersRegisterPdf(
                                        voucherType: widget.voucherType,
                                        vouchers: filtered,
                                        profile: widget.profile,
                                      );
                                      if (!context.mounted) return;
                                      await FileExportBridge.presentPdfActions(
                                        context,
                                        bytes: bytes,
                                        filename:
                                            '${widget.voucherType}_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                        title: title,
                                        s: s,
                                      );
                                    } else if (choice == 'xlsx') {
                                      final bytes = ExcelExportService
                                          .buildPaymentVouchersXlsx(
                                        voucherType: widget.voucherType,
                                        vouchers: filtered,
                                      );
                                      await FileExportBridge.saveOrShareExport(
                                        context,
                                        bytes: bytes,
                                        filename:
                                            '${widget.voucherType}_${DateTime.now().millisecondsSinceEpoch}.xlsx',
                                        mimeType: FileExportBridge.xlsxMime,
                                        title: title,
                                        s: s,
                                      );
                                    }
                                  },
                                ),
                                FilledButton.icon(
                                  style: CompactButtonStyles.filled(primary),
                                  onPressed: () => _openCreateSheet(
                                    customers: customers,
                                    suppliers: suppliers,
                                    purchases: purchases,
                                    accounts: accounts,
                                  ),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: CompactButtonStyles.singleLineLabel(
                                    isIn
                                        ? s.t('new_payment_in')
                                        : s.t('new_payment_out'),
                                  ),
                                ),
                              ],
                              searchField: CompactSearchField(
                                controller: _searchCtrl,
                                hintText: s.isMl
                                    ? 'വൗച്ചർ നമ്പർ, പാർട്ടി, UTR...'
                                    : 'Search voucher no, party, UTR...',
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
                                    value: _modeFilter,
                                    accentColor: primary,
                                    maxWidth: 112,
                                    items: [
                                      const DropdownMenuItem(
                                          value: 'all', child: Text('All')),
                                      ...PaymentVoucherModel.paymentModes.map(
                                        (m) => DropdownMenuItem(
                                            value: m, child: Text(m)),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _modeFilter = v);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 960),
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
                                                    'No $title vouchers yet',
                                                    style: TextStyle(
                                                        color: Colors
                                                            .grey.shade600,
                                                        fontSize: 13),
                                                  ),
                                                  CompactDateEmptyHint(
                                                    s: s,
                                                    selection: _dateFilter,
                                                    primaryColor: primary,
                                                    onShowAllDates: () =>
                                                        setState(
                                                      () => _dateFilter =
                                                          DateFilterSelection
                                                              .all,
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
                                            final v = filtered[i];
                                            return Card(
                                              margin: const EdgeInsets.only(
                                                  bottom: 10),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                side: const BorderSide(
                                                    color: Colors.black12),
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(12),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            '${v.displayVoucherNumber} · ${v.partyName}',
                                                            style: const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                fontSize: 14),
                                                          ),
                                                        ),
                                                        Text(
                                                          TemplateEngine
                                                              .formatMoney(
                                                                  v.totalAmount),
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 14.5,
                                                            color: isIn
                                                                ? const Color(
                                                                    0xFF15803D)
                                                                : Colors.red
                                                                    .shade700,
                                                            fontFeatures: const [
                                                              FontFeature
                                                                  .tabularFigures()
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      '${df.format(v.date)} · ${v.paymentMode}${v.referenceNo.isNotEmpty ? " · Ref: ${v.referenceNo}" : ""}',
                                                      style: TextStyle(
                                                          fontSize: 11.5,
                                                          color: Colors
                                                              .grey.shade700),
                                                    ),
                                                    if (v.allocations
                                                            .isNotEmpty ||
                                                        v.advanceAmount >
                                                            0) ...[
                                                      const SizedBox(height: 5),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        children: [
                                                          ...v.allocations.map(
                                                            (a) => _pill(
                                                              '${a.billNumber}: ${TemplateEngine.formatMoney(a.allocatedAmount)}',
                                                              Colors
                                                                  .teal.shade700,
                                                            ),
                                                          ),
                                                          if (v.advanceAmount >
                                                              0)
                                                            _pill(
                                                              'Advance: ${TemplateEngine.formatMoney(v.advanceAmount)}',
                                                              Colors.orange
                                                                  .shade800,
                                                            ),
                                                        ],
                                                      ),
                                                    ],
                                                    const SizedBox(height: 8),
                                                    Wrap(
                                                      spacing: 6,
                                                      runSpacing: 6,
                                                      children: [
                                                        PopupMenuButton<String>(
                                                          onSelected:
                                                              (fmt) async {
                                                            Uint8List bytes;
                                                            if (fmt == 'a4') {
                                                              bytes =
                                                                  await PdfDocumentService
                                                                      .buildPaymentVoucherPdf(
                                                                voucher: v,
                                                                profile: widget
                                                                    .profile,
                                                              );
                                                            } else {
                                                              bytes =
                                                                  await PdfDocumentService
                                                                      .buildThermalPaymentVoucherPdf(
                                                                voucher: v,
                                                                profile: widget
                                                                    .profile,
                                                                paperWidthMm:
                                                                    fmt == '58'
                                                                        ? 58
                                                                        : 80,
                                                              );
                                                            }
                                                            if (!context
                                                                .mounted) {
                                                              return;
                                                            }
                                                            await FileExportBridge
                                                                .presentPdfActions(
                                                              context,
                                                              bytes: bytes,
                                                              filename:
                                                                  '${v.displayVoucherNumber}_$fmt.pdf',
                                                              title: v
                                                                  .displayVoucherNumber,
                                                              s: s,
                                                            );
                                                          },
                                                          itemBuilder: (_) => [
                                                            PopupMenuItem(
                                                              value: 'a4',
                                                              child: Text(s.t(
                                                                  'a4_invoice')),
                                                            ),
                                                            PopupMenuItem(
                                                              value: '80',
                                                              child: Text(s.t(
                                                                  'thermal_80mm')),
                                                            ),
                                                            PopupMenuItem(
                                                              value: '58',
                                                              child: Text(s.t(
                                                                  'thermal_58mm')),
                                                            ),
                                                          ],
                                                          child: Container(
                                                            height:
                                                                CompactButtonStyles
                                                                    .controlHeight,
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                                    horizontal:
                                                                        10),
                                                            decoration:
                                                                BoxDecoration(
                                                              color:
                                                                  Colors.white,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          9),
                                                              border: Border.all(
                                                                  color: Colors
                                                                      .black26),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                    Icons
                                                                        .picture_as_pdf_outlined,
                                                                    size: 15,
                                                                    color:
                                                                        primary),
                                                                const SizedBox(
                                                                    width: 4),
                                                                Text(
                                                                  'Receipt PDF',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        11.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color:
                                                                        primary,
                                                                  ),
                                                                ),
                                                                Icon(
                                                                    Icons
                                                                        .arrow_drop_down,
                                                                    size: 16,
                                                                    color:
                                                                        primary),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        OutlinedButton.icon(
                                                          style:
                                                              CompactButtonStyles
                                                                  .outlined(
                                                            fg: const Color(
                                                                0xFF15803D),
                                                          ),
                                                          onPressed: () {
                                                            final vType = isIn
                                                                ? 'PAYMENT RECEIPT'
                                                                : 'PAYMENT ADVICE';
                                                            final billsLine = v
                                                                    .allocations
                                                                    .isNotEmpty
                                                                ? 'Bills: ${v.allocations.map((a) => a.billNumber).join(", ")}'
                                                                : '';
                                                            final fallbackMsg =
                                                                '*$vType (${v.displayVoucherNumber})*\n'
                                                                'Party: ${v.partyName}\n'
                                                                'Date: ${df.format(v.date)}\n'
                                                                'Mode: ${v.paymentMode}${v.referenceNo.isNotEmpty ? " (${v.referenceNo})" : ""}\n'
                                                                '*Amount: ${TemplateEngine.formatMoney(v.totalAmount)}*\n'
                                                                '${billsLine.isNotEmpty ? "$billsLine\n" : ""}'
                                                                '— ${widget.profile.brandName}';
                                                            final built = TemplateEngine
                                                                .buildModuleMessage(
                                                              templates: widget
                                                                  .service
                                                                  .currentTemplates,
                                                              stage:
                                                                  'payment_voucher',
                                                              fallbackBody:
                                                                  fallbackMsg,
                                                              profile: widget
                                                                  .profile,
                                                              totalAmount:
                                                                  v.totalAmount,
                                                              paidAmount:
                                                                  v.totalAmount,
                                                              paymentMode:
                                                                  v.paymentMode,
                                                              customerName:
                                                                  v.partyName,
                                                              customerPhone:
                                                                  v.partyPhone,
                                                              invoiceNumber: v
                                                                  .displayVoucherNumber,
                                                              extraTokens: {
                                                                '{{voucher_type}}':
                                                                    vType,
                                                                '{{doc_number}}':
                                                                    v.displayVoucherNumber,
                                                                '{{party_name}}':
                                                                    v.partyName,
                                                                '{{doc_date}}':
                                                                    df.format(v
                                                                        .date),
                                                                '{{reference_no}}': v
                                                                        .referenceNo
                                                                        .isNotEmpty
                                                                    ? '(${v.referenceNo})'
                                                                    : '',
                                                                '{{voucher_bills}}':
                                                                    billsLine,
                                                              },
                                                            );
                                                            WhatsAppService
                                                                .sendOrderMessage(
                                                              phone:
                                                                  v.partyPhone,
                                                              message:
                                                                  built.message,
                                                              profile: widget
                                                                  .profile,
                                                              attachPaymentQr: built
                                                                  .includePaymentQr,
                                                              attachBrandLogo: built
                                                                  .includeBrandLogo,
                                                              logMeta:
                                                                  WhatsAppLogMeta(
                                                                recipientName:
                                                                    v.partyName,
                                                                templateId: built
                                                                        .template
                                                                        ?.id ??
                                                                    '',
                                                                templateTitle: built
                                                                        .template
                                                                        ?.title ??
                                                                    vType,
                                                                stage:
                                                                    'payment_voucher',
                                                                lang: widget
                                                                    .profile
                                                                    .appLanguage,
                                                                mode:
                                                                    'payment_voucher',
                                                              ),
                                                            );
                                                          },
                                                          icon: const Icon(
                                                              Icons
                                                                  .chat_outlined,
                                                              size: 15),
                                                          label: CompactButtonStyles
                                                              .singleLineLabel(
                                                                  s.t('send_whatsapp')),
                                                        ),
                                                        IconButton(
                                                          tooltip:
                                                              s.t('delete'),
                                                          onPressed: () async {
                                                            if (AccountingService
                                                                .isDateLocked(
                                                                    v.date,
                                                                    widget
                                                                        .profile
                                                                        .lockedPeriodMonth)) {
                                                              UiHelpers.showFeedback(
                                                                  context,
                                                                  s.t('period_locked_error'),
                                                                  isError:
                                                                      true);
                                                              return;
                                                            }
                                                            final ok = await UiHelpers
                                                                .confirmDialog(
                                                              context,
                                                              title: s.t(
                                                                  'confirm_delete'),
                                                              message:
                                                                  'Delete voucher ${v.voucherNumber}?',
                                                              confirmLabel:
                                                                  s.t('delete'),
                                                              cancelLabel:
                                                                  s.t('cancel'),
                                                              isDestructive:
                                                                  true,
                                                            );
                                                            if (!ok) return;
                                                            await widget.service
                                                                .softDeletePaymentVoucher(
                                                                    v);
                                                          },
                                                          icon: const Icon(
                                                            Icons
                                                                .delete_outline,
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
                            title: Text(title),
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
      },
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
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
