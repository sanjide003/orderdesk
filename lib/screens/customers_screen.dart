import 'package:flutter/material.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/excel_import_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/pdf_document_service.dart';
import '../services/pincode_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';
import '../widgets/message_history_view.dart';

class CustomersScreen extends StatefulWidget {
  final FirestoreService service;
  final void Function(CustomerModel customer)? onTakeOrder;
  final bool embedded;

  const CustomersScreen({
    super.key,
    required this.service,
    this.onTakeOrder,
    this.embedded = false,
  });

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  bool _importing = false;
  bool _showAging = false;
  int _agingTab = 0; // 0 = Customer Receivables, 1 = Supplier Payables

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadTemplate(BuildContext context, AppStrings s) async {
    try {
      final bytes = ExcelImportService.generateSampleWorkbookBytes();
      await FileExportBridge.saveOrShareExport(
        context,
        bytes: bytes,
        filename: 'orderdesk_customers_template.xlsx',
        mimeType: FileExportBridge.xlsxMime,
        title: s.t('download_sample_excel'),
        s: s,
      );
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _exportCustomersAndAging(
    BuildContext context, {
    required String format,
    required List<CustomerModel> customers,
    required BusinessProfile profile,
    required AppStrings s,
  }) async {
    try {
      final orders = await widget.service.watchOrders().first;
      final notes = await widget.service.watchCreditDebitNotes().first;
      final suppliers = await widget.service.watchSuppliers().first;
      final purchases = await widget.service.watchPurchases().first;
      final receivables = AccountingService.buildCustomerReceivablesAging(
        customers: customers,
        orders: orders,
        creditNotes: notes,
      );
      final payables = AccountingService.buildSupplierPayablesAging(
        suppliers: suppliers,
        purchases: purchases,
        debitNotes: notes,
      );
      if (!context.mounted) return;
      if (format == 'xlsx') {
        final bytes =
            ExcelExportService.buildCustomersAndSuppliersAgingXlsx(
          customers: customers,
          customerAging: receivables,
          suppliers: suppliers,
          supplierAging: payables,
        );
        await FileExportBridge.saveOrShareExport(
          context,
          bytes: bytes,
          filename:
              'customers_aging_${DateTime.now().millisecondsSinceEpoch}.xlsx',
          mimeType: FileExportBridge.xlsxMime,
          title: '${s.t("customers_title")} · ${s.t("export_excel")}',
          s: s,
        );
      } else {
        final bytes = await PdfDocumentService.buildAgingSummaryPdf(
          customerAging: receivables,
          supplierAging: payables,
          profile: profile,
        );
        if (!context.mounted) return;
        await FileExportBridge.presentPdfActions(
          context,
          bytes: bytes,
          filename:
              'receivables_payables_aging_${DateTime.now().millisecondsSinceEpoch}.pdf',
          title: '${s.t("tab_receivables_aging")} · ${s.t("export_pdf")}',
          s: s,
        );
      }
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _openCustomerEditor(
    BuildContext context,
    AppStrings s, [
    CustomerModel? existing,
    List<CustomerModel> existingCustomers = const [],
  ]) async {
    CustomerModel? editingTarget = existing;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final pinCtrl = TextEditingController(text: existing?.pincode ?? '');
    final distCtrl = TextEditingController(text: existing?.district ?? '');
    final stateCtrl = TextEditingController(text: existing?.state ?? '');
    final gstinCtrl =
        TextEditingController(text: existing?.customerGstin ?? '');
    String priceTier = CustomerModel.priceTiers.contains(existing?.priceTier)
        ? existing!.priceTier
        : 'retail';
    final creditLimitCtrl = TextEditingController(
      text: existing != null && existing.creditLimit > 0
          ? existing.creditLimit.toStringAsFixed(0)
          : '',
    );
    final termsCtrl = TextEditingController(
      text: existing != null && existing.paymentTermsDays > 0
          ? '${existing.paymentTermsDays}'
          : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    bool lookingUpPin = false;
    bool saving = false;

    List<CustomerModel> findPhoneMatches(String raw) {
      final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length < 2) return const [];
      return existingCustomers
          .where((c) {
            if (editingTarget != null && c.id == editingTarget!.id) {
              return false;
            }
            final cDigits = c.phone.replaceAll(RegExp(r'[^0-9]'), '');
            final norm = FirestoreService.normalizePhoneKey(c.phone);
            return cDigits.contains(digits) || norm.contains(digits);
          })
          .take(4)
          .toList();
    }

    Future<void> lookupPin(
        String raw, StateSetter setModalState) async {
      final pin = raw.replaceAll(RegExp(r'[^0-9]'), '');
      if (pin.length != 6) return;
      setModalState(() => lookingUpPin = true);
      final res = await PincodeService.lookup(pin);
      if (!ctxMountedCheck(context)) return;
      setModalState(() {
        lookingUpPin = false;
        if (res != null) {
          if (res.district.isNotEmpty) distCtrl.text = res.district;
          stateCtrl.text = res.state;
        }
      });
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final phoneMatches =
              editingTarget == null ? findPhoneMatches(phoneCtrl.text) : const <CustomerModel>[];
          return Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Padding(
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
                        editingTarget == null
                            ? s.t('add_customer')
                            : s.t('edit_customer'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => setModalState(() {}),
                        decoration: InputDecoration(
                          labelText: s.t('whatsapp_number'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      if (phoneMatches.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.teal.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Already Saved Customers (Tap to Edit)',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.teal.shade900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              for (final m in phoneMatches)
                                InkWell(
                                  onTap: () => setModalState(() {
                                    editingTarget = m;
                                    nameCtrl.text = m.name;
                                    phoneCtrl.text = m.phone;
                                    addrCtrl.text = m.address;
                                    pinCtrl.text = m.pincode;
                                    distCtrl.text = m.district;
                                    stateCtrl.text = m.state;
                                    gstinCtrl.text = m.customerGstin;
                                    priceTier = CustomerModel.priceTiers
                                            .contains(m.priceTier)
                                        ? m.priceTier
                                        : 'retail';
                                    creditLimitCtrl.text = m.creditLimit > 0
                                        ? m.creditLimit.toStringAsFixed(0)
                                        : '';
                                    termsCtrl.text = m.paymentTermsDays > 0
                                        ? '${m.paymentTermsDays}'
                                        : '';
                                    notesCtrl.text = m.notes;
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 4, horizontal: 4),
                                    child: Row(
                                      children: [
                                        Icon(Icons.person_search_rounded,
                                            size: 15,
                                            color: Colors.teal.shade800),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '${m.name.isEmpty ? m.phone : m.name} · ${m.phone}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          s.t('edit'),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.teal.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: '${s.t('customer_name')} (Optional)',
                          hintText: 'Uses phone number if left blank',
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
                              final clean =
                                  v.replaceAll(RegExp(r'[^0-9]'), '');
                              if (clean.length == 6) {
                                await lookupPin(clean, setModalState);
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
                                  : IconButton(
                                      icon: const Icon(Icons.search_rounded,
                                          size: 17),
                                      onPressed: () =>
                                          lookupPin(pinCtrl.text, setModalState),
                                    ),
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
                    TextField(
                      controller: stateCtrl,
                      decoration: InputDecoration(
                        labelText: s.t('state_label'),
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
                              labelText: s.t('customer_gstin'),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: priceTier,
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
                              if (v != null) setModalState(() => priceTier = v);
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
                            controller: creditLimitCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.t('credit_limit'),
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
                            controller: termsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.t('payment_terms_days'),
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
                                    final phoneVal = phoneCtrl.text.trim();
                                    final nameVal = nameCtrl.text.trim();
                                    if (phoneVal.isEmpty && nameVal.isEmpty) {
                                      UiHelpers.showFeedback(
                                          ctx, s.t('enter_phone_first'),
                                          isError: true);
                                      return;
                                    }
                                    if (editingTarget != null) {
                                      final ok = await UiHelpers.confirmDialog(
                                        ctx,
                                        title: s.t('confirm_save'),
                                        message: s.t('save_changes_q'),
                                        confirmLabel: s.t('save'),
                                        cancelLabel: s.t('cancel'),
                                      );
                                      if (!ok || saving) return;
                                    }
                                    setModalState(() => saving = true);
                                    final now = DateTime.now();
                                    final resolvedName = nameVal.isNotEmpty
                                        ? nameVal
                                        : (phoneVal.isNotEmpty
                                            ? phoneVal
                                            : 'Customer');
                                    final model = CustomerModel(
                                      id: editingTarget?.id ?? '',
                                      name: resolvedName,
                                      phone: phoneVal,
                                      address: addrCtrl.text.trim(),
                                      pincode: pinCtrl.text.trim(),
                                      district: distCtrl.text.trim(),
                                      state: stateCtrl.text.trim(),
                                      customerGstin:
                                          gstinCtrl.text.trim().toUpperCase(),
                                      priceTier: priceTier,
                                      creditLimit: double.tryParse(
                                              creditLimitCtrl.text.trim()) ??
                                          0,
                                      paymentTermsDays:
                                          int.tryParse(termsCtrl.text.trim()) ??
                                              0,
                                      notes: notesCtrl.text.trim(),
                                      source: editingTarget?.source ?? 'manual',
                                      createdAt:
                                          editingTarget?.createdAt ?? now,
                                      updatedAt: now,
                                    );
                                    try {
                                      await widget.service.saveCustomer(model);
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (context.mounted) {
                                        UiHelpers.showFeedback(
                                            context, s.t('customer_saved'));
                                      }
                                    } catch (_) {
                                      if (ctx.mounted) {
                                        setModalState(() => saving = false);
                                      }
                                      if (context.mounted) {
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
        },
      ),
    );
  }

  bool ctxMountedCheck(BuildContext ctx) => ctx.mounted;

  Future<void> _handleExcelUpload(BuildContext context, AppStrings s) async {
    try {
      final parsed = await ExcelImportService.pickAndParseFile();
      if (parsed == null) return;
      if (parsed.rows.isEmpty) {
        if (context.mounted) {
          UiHelpers.showFeedback(context, s.t('excel_no_rows'), isError: true);
        }
        return;
      }
      if (!context.mounted) return;

      String mode = 'both';
      String defaultStatus = OrderModel.statuses.first;
      int processed = 0;
      final total = parsed.rows.length;

      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final pct = total > 0 ? (processed / total).clamp(0.0, 1.0) : 0.0;
            return Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.t('excel_import_title'),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _importing
                                  ? null
                                  : () => _downloadTemplate(ctx, s),
                              icon: const Icon(Icons.download_rounded, size: 16),
                              label: Text(
                                s.t('download_sample_excel'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${parsed.fileName} • $total ${s.t('rows_detected')}',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.teal.shade800,
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.t('import_target'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment(
                                value: 'customers',
                                label: Text(s.t('import_customers_only'),
                                    style: const TextStyle(fontSize: 11))),
                            ButtonSegment(
                                value: 'orders',
                                label: Text(s.t('import_orders_only'),
                                    style: const TextStyle(fontSize: 11))),
                            ButtonSegment(
                                value: 'both',
                                label: Text(s.t('import_both'),
                                    style: const TextStyle(fontSize: 11))),
                          ],
                          selected: {mode},
                          onSelectionChanged: _importing
                              ? null
                              : (set) => setModalState(() => mode = set.first),
                        ),
                        if (mode == 'orders' || mode == 'both') ...[
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: defaultStatus,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('default_order_status'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: OrderModel.statuses
                                .map((st) => DropdownMenuItem(
                                      value: st,
                                      child: Text(st),
                                    ))
                                .toList(),
                            onChanged: _importing
                                ? null
                                : (v) {
                                    if (v != null) {
                                      setModalState(() => defaultStatus = v);
                                    }
                                  },
                          ),
                        ],
                        const SizedBox(height: 12),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 200),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF4F7F6),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(8),
                            itemCount: parsed.rows.length > 8
                                ? 8
                                : parsed.rows.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 8),
                            itemBuilder: (_, i) {
                              final r = parsed.rows[i];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${r.name} • ${r.phone}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12)),
                                  if (r.address.isNotEmpty)
                                    Text(r.address,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade700)),
                                  if (r.productName.isNotEmpty || r.amount > 0)
                                    Text(
                                        '${r.productName} ${r.packLabel} x${r.quantity} • ₹${r.amount.toStringAsFixed(0)}',
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.teal.shade800)),
                                ],
                              );
                            },
                          ),
                        ),
                        if (_importing) ...[
                          const SizedBox(height: 14),
                          LinearProgressIndicator(
                            value: pct,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${s.t("importing_progress")} ($processed / $total)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.teal.shade800,
                                ),
                              ),
                              Text(
                                '${(pct * 100).toInt()}%',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.teal.shade800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    _importing ? null : () => Navigator.pop(ctx),
                                child: Text(s.t('cancel')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _importing
                                    ? null
                                    : () async {
                                        final ok = await UiHelpers.confirmDialog(
                                          ctx,
                                          title: s.t('excel_import_title'),
                                          message:
                                              '$total ${s.t('rows_detected')}. ${s.t('save_changes_q')}',
                                          confirmLabel: s.t('import_now'),
                                          cancelLabel: s.t('cancel'),
                                        );
                                        if (!ok) return;
                                        setModalState(() {
                                          _importing = true;
                                          processed = 0;
                                        });
                                        try {
                                          await widget.service.importExcelRows(
                                            rows: parsed.rows,
                                            saveCustomers:
                                                mode == 'customers' ||
                                                    mode == 'both',
                                            saveOrders: mode == 'orders' ||
                                                mode == 'both',
                                            defaultOrderStatus: defaultStatus,
                                            onProgress: (done, _) {
                                              if (ctx.mounted) {
                                                setModalState(
                                                    () => processed = done);
                                              }
                                            },
                                          );
                                          if (ctx.mounted) Navigator.pop(ctx);
                                          if (context.mounted) {
                                            UiHelpers.showFeedback(
                                              context,
                                              '${s.t('import_success')} ($total)',
                                            );
                                          }
                                        } catch (_) {
                                          if (context.mounted) {
                                            UiHelpers.showFeedback(
                                                context, s.t('action_failed'),
                                                isError: true);
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => _importing = false);
                                          }
                                        }
                                      },
                                icon: _importing
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.upload_file_rounded,
                                        size: 17),
                                label: Text(s.t('import_now')),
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
          },
        ),
      );
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _downloadCustomerStatementPdf(
    BuildContext context,
    CustomerModel customer,
    BusinessProfile profile,
    AppStrings s,
  ) async {
    try {
      final orders = await widget.service.watchOrders().first;
      final notes = await widget.service.watchCreditDebitNotes().first;
      final vouchers = await widget.service.watchPaymentVouchers().first;
      final rows = AccountingService.buildCustomerStatementMovements(
        customer: customer,
        orders: orders,
        creditNotes: notes,
        paymentVouchers: vouchers,
      );
      final bytes = await PdfDocumentService.buildPartyStatementPdf(
        partyName: customer.name,
        partyPhone: customer.phone,
        partyGstin: customer.customerGstin,
        partyType: 'Customer',
        rows: rows,
        profile: profile,
      );
      await PdfDocumentService.downloadOrSharePdf(
        bytes,
        'statement_${customer.name.replaceAll(' ', '_')}.pdf',
      );
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  Future<void> _downloadSupplierStatementPdf(
    BuildContext context,
    SupplierModel supplier,
    BusinessProfile profile,
    AppStrings s,
  ) async {
    try {
      final purchases = await widget.service.watchPurchases().first;
      final notes = await widget.service.watchCreditDebitNotes().first;
      final vouchers = await widget.service.watchPaymentVouchers().first;
      final rows = AccountingService.buildSupplierStatementMovements(
        supplier: supplier,
        purchases: purchases,
        debitNotes: notes,
        paymentVouchers: vouchers,
      );
      final bytes = await PdfDocumentService.buildPartyStatementPdf(
        partyName: supplier.name,
        partyPhone: supplier.phone,
        partyGstin: supplier.gstin,
        partyType: 'Supplier',
        rows: rows,
        profile: profile,
      );
      await PdfDocumentService.downloadOrSharePdf(
        bytes,
        'supplier_statement_${supplier.name.replaceAll(' ', '_')}.pdf',
      );
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  String _tierLabel(AppStrings s, String tier) {
    switch (tier) {
      case 'wholesale':
        return s.t('tier_wholesale');
      case 'distributor':
        return s.t('tier_distributor');
      default:
        return s.t('tier_retail');
    }
  }

  Widget _customerCard(BuildContext context, CustomerModel c,
      BusinessProfile profile, AppStrings s, Color primary) {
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
              CircleAvatar(
                radius: 18,
                backgroundColor: primary.withValues(alpha: 0.12),
                child: Text(
                  c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                  style: TextStyle(color: primary, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    Text(
                      c.phone,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (c.source == 'excel')
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    'Excel',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.green.shade800,
                    ),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () => _openCustomerEditor(context, s, c),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline,
                    size: 18, color: Colors.red),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final ok = await UiHelpers.confirmDialog(
                    context,
                    title: s.t('confirm_delete'),
                    message: s.t('delete_customer_q'),
                    confirmLabel: s.t('delete'),
                    cancelLabel: s.t('cancel'),
                    isDestructive: true,
                  );
                  if (!ok) return;
                  try {
                    await widget.service.softDeleteCustomer(c.id);
                    if (context.mounted) {
                      UiHelpers.showFeedback(
                          context, s.t('customer_moved_bin'));
                    }
                  } catch (_) {
                    if (context.mounted) {
                      UiHelpers.showFeedback(context, s.t('action_failed'),
                          isError: true);
                    }
                  }
                },
              ),
            ],
          ),
          if (c.address.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              c.address,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
          if (c.priceTier != 'retail' ||
              c.creditLimit > 0 ||
              c.customerGstin.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (c.priceTier != 'retail') _tierLabel(s, c.priceTier),
                if (c.creditLimit > 0)
                  '${s.t("credit_limit")}: ${TemplateEngine.formatMoney(c.creditLimit)}',
                if (c.customerGstin.isNotEmpty) 'GSTIN: ${c.customerGstin}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Colors.indigo.shade700,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton.outlined(
                tooltip: s.t('view_msg_logs'),
                visualDensity: VisualDensity.compact,
                onPressed: () => showCustomerMessageHistorySheet(
                  context: context,
                  service: widget.service,
                  s: s,
                  primaryColor: primary,
                  customerName: c.name,
                  phone: c.phone,
                ),
                icon: const Icon(Icons.history_rounded, size: 16),
              ),
              const SizedBox(width: 4),
              IconButton.outlined(
                tooltip: s.t('party_statement_pdf'),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _downloadCustomerStatementPdf(context, c, profile, s),
                icon: const Icon(Icons.receipt_long_outlined, size: 16),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => WhatsAppService.openDirectChat(
                    phone: c.phone,
                    message: '',
                    logMeta: WhatsAppLogMeta(
                      recipientName: c.name,
                      customerId: c.id,
                      mode: 'direct',
                    ),
                  ),
                  icon: const Icon(Icons.chat_outlined, size: 14),
                  label: Text(s.t('send_whatsapp'),
                      style: const TextStyle(fontSize: 11.5)),
                ),
              ),
              if (widget.onTakeOrder != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      if (!widget.embedded && Navigator.canPop(context)) {
                        Navigator.pop(context);
                      }
                      widget.onTakeOrder!(c);
                    },
                    icon: const Icon(Icons.add_shopping_cart, size: 14),
                    label: Text(s.t('take_order_for'),
                        style: const TextStyle(fontSize: 11.5)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: widget.service.languageNotifier,
      builder: (context, langOverride, _) {
        return StreamBuilder<BusinessProfile>(
          stream: widget.service.watchBusinessProfile(),
          builder: (context, profSnap) {
            final profile = profSnap.data ?? LakfaSeedData.profile;
            final s = AppStrings(langOverride ?? profile.appLanguage);
            final primary = Color(
                widget.service.colorNotifier.value ?? profile.primaryColorHex);

            return StreamBuilder<List<CustomerModel>>(
              stream: widget.service.watchCustomers(),
              builder: (context, custSnap) {
                final customers = custSnap.data ?? [];
                final filtered = customers.where((c) {
                  if (_query.isEmpty) return true;
                  final q = _query.toLowerCase();
                  return c.name.toLowerCase().contains(q) ||
                      c.phone.contains(q) ||
                      c.pincode.contains(q) ||
                      c.state.toLowerCase().contains(q) ||
                      c.district.toLowerCase().contains(q) ||
                      c.address.toLowerCase().contains(q);
                }).toList();

                final body = Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 760;
                        return Column(
                          children: [
                            CompactHeaderBar(
                              line1Left: SegmentedButton<bool>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: false,
                                    icon: const Icon(Icons.people_alt_outlined,
                                        size: 15),
                                    label: Text(
                                      s.t('tile_customers'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    icon: const Icon(
                                        Icons.hourglass_bottom_rounded,
                                        size: 15),
                                    label: Text(
                                      s.t('tab_receivables_aging'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                                selected: {_showAging},
                                onSelectionChanged: (set) =>
                                    setState(() => _showAging = set.first),
                              ),
                              line1Trailing: [
                                CompactExportMenu<String>(
                                  label: s.t('export_menu'),
                                  tooltip: s.t('export_menu'),
                                  primaryColor: primary,
                                  showLabelOnCompact: false,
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
                                      value: 'sample',
                                      icon: Icons.file_download_outlined,
                                      label: s.t('download_sample_excel'),
                                    ),
                                    CompactExportEntry(
                                      value: 'upload',
                                      icon: Icons.upload_file_rounded,
                                      label: s.t('upload_excel'),
                                    ),
                                  ],
                                  onSelected: (choice) {
                                    if (choice == 'xlsx' || choice == 'pdf') {
                                      _exportCustomersAndAging(
                                        context,
                                        format: choice,
                                        customers: customers,
                                        profile: profile,
                                        s: s,
                                      );
                                    } else if (choice == 'sample') {
                                      _downloadTemplate(context, s);
                                    } else if (choice == 'upload') {
                                      _handleExcelUpload(context, s);
                                    }
                                  },
                                ),
                                FilledButton.icon(
                                  style: CompactButtonStyles.filled(primary),
                                  onPressed: () => _openCustomerEditor(
                                      context, s, null, customers),
                                  icon: const Icon(Icons.person_add_alt_1_rounded,
                                      size: 15),
                                  label: Text(
                                    s.t('add_customer'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                              searchField: _showAging
                                  ? null
                                  : CompactSearchField(
                                      controller: _searchCtrl,
                                      hintText: s.t('search_customers'),
                                      hasText: _query.isNotEmpty,
                                      onChanged: (v) =>
                                          setState(() => _query = v.trim()),
                                      onClear: () {
                                        _searchCtrl.clear();
                                        setState(() => _query = '');
                                      },
                                    ),
                              line2Trailing: _showAging
                                  ? null
                                  : Tooltip(
                                      message:
                                          '${s.t("upload_excel")} · ${s.t("excel_columns_hint")}',
                                      child: IconButton(
                                        style: CompactButtonStyles.iconBox(
                                            fg: primary),
                                        onPressed: () =>
                                            _handleExcelUpload(context, s),
                                        icon: const Icon(
                                            Icons.upload_file_rounded,
                                            size: 17),
                                      ),
                                    ),
                            ),
                            Expanded(
                              child: _showAging
                                  ? _buildAgingView(
                                      context, customers, profile, s, primary)
                                  : filtered.isEmpty
                                      ? Center(
                                          child: Padding(
                                            padding: const EdgeInsets.all(24),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                    Icons
                                                        .people_outline_rounded,
                                                    size: 48,
                                                    color:
                                                        Colors.grey.shade400),
                                                const SizedBox(height: 10),
                                                Text(s.t('no_customers'),
                                                    style: TextStyle(
                                                        color: Colors
                                                            .grey.shade600,
                                                        fontWeight:
                                                            FontWeight.w600)),
                                                const SizedBox(height: 14),
                                                Wrap(
                                                  spacing: 10,
                                                  runSpacing: 10,
                                                  alignment:
                                                      WrapAlignment.center,
                                                  children: [
                                                    OutlinedButton.icon(
                                                      onPressed: () =>
                                                          _downloadTemplate(
                                                              context, s),
                                                      icon: const Icon(
                                                          Icons
                                                              .download_rounded,
                                                          size: 18),
                                                      label: Text(s.t(
                                                          'download_sample_excel')),
                                                    ),
                                                    FilledButton.icon(
                                                      onPressed: () =>
                                                          _handleExcelUpload(
                                                              context, s),
                                                      icon: const Icon(
                                                          Icons
                                                              .upload_file_rounded,
                                                          size: 18),
                                                      label: Text(
                                                          s.t('upload_excel')),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : isWide
                                          ? GridView.builder(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      16, 16, 16, 80),
                                              gridDelegate:
                                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                                maxCrossAxisExtent: 420,
                                                mainAxisSpacing: 10,
                                                crossAxisSpacing: 10,
                                                mainAxisExtent: 184,
                                              ),
                                              itemCount: filtered.length,
                                              itemBuilder: (ctx, i) =>
                                                  _customerCard(ctx,
                                                      filtered[i], profile, s, primary),
                                            )
                                          : ListView.separated(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      12, 10, 12, 80),
                                              itemCount: filtered.length,
                                              separatorBuilder: (_, __) =>
                                                  const SizedBox(height: 8),
                                              itemBuilder: (ctx, i) =>
                                                  _customerCard(ctx,
                                                      filtered[i], profile, s, primary),
                                            ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );

                return Scaffold(
                  backgroundColor: widget.embedded
                      ? Colors.transparent
                      : const Color(0xFFF4F7F6),
                  appBar: widget.embedded
                      ? null
                      : AppBar(
                          title: Text(s.t('customers_title')),
                          backgroundColor: primary,
                          foregroundColor: Colors.white,
                          actions: [
                            IconButton(
                              tooltip: s.t('download_sample_excel'),
                              onPressed: () => _downloadTemplate(context, s),
                              icon: const Icon(Icons.download_rounded, size: 20),
                            ),
                            TextButton.icon(
                              onPressed: () => _handleExcelUpload(context, s),
                              icon: const Icon(Icons.upload_file_rounded,
                                  color: Colors.white, size: 18),
                              label: Text(
                                s.t('upload_excel'),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                  body: body,
                  floatingActionButton: widget.embedded
                      ? null
                      : FloatingActionButton.extended(
                          onPressed: () => _openCustomerEditor(context, s),
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: Text(s.t('add_customer')),
                        ),
                );
              },
            );
          },
        );
      },
    );
  }
  Widget _buildAgingView(
    BuildContext context,
    List<CustomerModel> customers,
    BusinessProfile profile,
    AppStrings s,
    Color primary,
  ) {
    return StreamBuilder<List<OrderModel>>(
      stream: widget.service.watchOrders(),
      builder: (context, ordSnap) {
        final orders = ordSnap.data ?? [];
        return StreamBuilder<List<CreditDebitNoteModel>>(
          stream: widget.service.watchCreditDebitNotes(),
          builder: (context, noteSnap) {
            final notes = noteSnap.data ?? [];
            return StreamBuilder<List<SupplierModel>>(
              stream: widget.service.watchSuppliers(),
              builder: (context, supSnap) {
                final suppliers = supSnap.data ?? [];
                return StreamBuilder<List<PurchaseModel>>(
                  stream: widget.service.watchPurchases(),
                  builder: (context, purSnap) {
                    final purchases = purSnap.data ?? [];
                    final receivables =
                        AccountingService.buildCustomerReceivablesAging(
                      customers: customers,
                      orders: orders,
                      creditNotes: notes,
                    ).where((r) => r.totalDue > 0 || r.customer.creditLimit > 0).toList();

                    final payables =
                        AccountingService.buildSupplierPayablesAging(
                      suppliers: suppliers,
                      purchases: purchases,
                      debitNotes: notes,
                    ).where((r) => r.totalDue > 0).toList();

                    final totalRec = receivables.fold<double>(
                        0, (sum, r) => sum + r.totalDue);
                    final totalPay =
                        payables.fold<double>(0, (sum, r) => sum + r.totalDue);

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 48),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ChoiceChip(
                                selected: _agingTab == 0,
                                selectedColor: primary,
                                label: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    '${s.t("receivables_aging")} (${TemplateEngine.formatMoney(totalRec)})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _agingTab == 0
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                ),
                                onSelected: (_) =>
                                    setState(() => _agingTab = 0),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ChoiceChip(
                                selected: _agingTab == 1,
                                selectedColor: primary,
                                label: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    '${s.t("payables_aging")} (${TemplateEngine.formatMoney(totalPay)})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _agingTab == 1
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                ),
                                onSelected: (_) =>
                                    setState(() => _agingTab = 1),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_agingTab == 0) ...[
                          if (receivables.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Center(
                                child: Text(
                                  s.t('no_customers'),
                                  style: TextStyle(color: Colors.grey.shade600),
                                ),
                              ),
                            )
                          else
                            for (final r in receivables)
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: r.overLimit
                                      ? Colors.red.shade50
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: r.overLimit
                                        ? Colors.red.shade300
                                        : Colors.black12,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${r.customer.name} (${r.unpaidCount} bills)',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          TemplateEngine.formatMoney(
                                              r.totalDue),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                            color: r.overLimit
                                                ? Colors.red.shade800
                                                : primary,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _agingBucketBadge(
                                          s.t('bucket_0_30'),
                                          r.bucket0To30,
                                          Colors.teal.shade700,
                                        ),
                                        _agingBucketBadge(
                                          s.t('bucket_31_60'),
                                          r.bucket31To60,
                                          Colors.amber.shade800,
                                        ),
                                        _agingBucketBadge(
                                          s.t('bucket_61_plus'),
                                          r.bucket61Plus,
                                          Colors.red.shade700,
                                        ),
                                        if (r.customer.creditLimit > 0)
                                          _agingBucketBadge(
                                            s.t('credit_limit'),
                                            r.customer.creditLimit,
                                            r.overLimit
                                                ? Colors.red.shade800
                                                : Colors.indigo.shade700,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact),
                                          onPressed: () =>
                                              _downloadCustomerStatementPdf(
                                                  context,
                                                  r.customer,
                                                  profile,
                                                  s),
                                          icon: const Icon(
                                              Icons.picture_as_pdf_outlined,
                                              size: 14),
                                          label: Text(
                                            s.t('party_statement_pdf'),
                                            style:
                                                const TextStyle(fontSize: 11),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (r.customer.phone
                                                .trim()
                                                .isNotEmpty &&
                                            r.totalDue > 0)
                                          FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF16A34A),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: () {
                                              final built = TemplateEngine
                                                  .buildModuleMessage(
                                                templates: widget
                                                    .service.currentTemplates,
                                                stage: 'due_reminder',
                                                fallbackBody:
                                                    'Hello ${r.customer.name}, gentle payment reminder from ${profile.brandName}. Your outstanding balance is ${TemplateEngine.formatMoney(r.totalDue)}. Please remit at your earliest convenience.',
                                                profile: profile,
                                                totalAmount: r.totalDue,
                                                balanceDue: r.totalDue,
                                                customerName: r.customer.name,
                                                customerPhone: r.customer.phone,
                                                extraTokens: {
                                                  '{{party_name}}':
                                                      r.customer.name,
                                                },
                                              );
                                              WhatsAppService.sendOrderMessage(
                                                phone: r.customer.phone,
                                                message: built.message,
                                                profile: profile,
                                                attachPaymentQr:
                                                    built.includePaymentQr,
                                                attachBrandLogo:
                                                    built.includeBrandLogo,
                                                qrAmount: r.totalDue,
                                                qrNote:
                                                    'Due Reminder ${r.customer.name}',
                                                qrTrRef: r.customer.name,
                                                logMeta: WhatsAppLogMeta(
                                                  recipientName:
                                                      r.customer.name,
                                                  customerId: r.customer.id,
                                                  templateId:
                                                      built.template?.id ?? '',
                                                  templateTitle:
                                                      built.template?.title ??
                                                          'Due Reminder',
                                                  stage: 'due_reminder',
                                                  lang: profile.appLanguage,
                                                  mode: 'due_reminder',
                                                ),
                                              );
                                            },
                                            icon: const Icon(
                                                Icons.send_rounded,
                                                size: 14),
                                            label: Text(
                                              s.t('send_due_reminder'),
                                              style:
                                                  const TextStyle(fontSize: 11),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                        ] else ...[
                          if (payables.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Center(
                                child: Text(
                                  s.t('no_suppliers_yet'),
                                  style: TextStyle(color: Colors.grey.shade600),
                                ),
                              ),
                            )
                          else
                            for (final p in payables)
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
                                            '${p.supplier.name} (${p.unpaidCount} bills)',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          TemplateEngine.formatMoney(
                                              p.totalDue),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                            color: Colors.red.shade700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _agingBucketBadge(
                                          s.t('bucket_0_30'),
                                          p.bucket0To30,
                                          Colors.teal.shade700,
                                        ),
                                        _agingBucketBadge(
                                          s.t('bucket_31_60'),
                                          p.bucket31To60,
                                          Colors.amber.shade800,
                                        ),
                                        _agingBucketBadge(
                                          s.t('bucket_61_plus'),
                                          p.bucket61Plus,
                                          Colors.red.shade700,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                          visualDensity: VisualDensity.compact),
                                      onPressed: () =>
                                          _downloadSupplierStatementPdf(
                                              context,
                                              p.supplier,
                                              profile,
                                              s),
                                      icon: const Icon(
                                          Icons.picture_as_pdf_outlined,
                                          size: 14),
                                      label: Text(
                                        s.t('party_statement_pdf'),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ],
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

  Widget _agingBucketBadge(String label, double amount, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        '$label: ${TemplateEngine.formatMoney(amount)}',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
