import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import '../models/voucher_models.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class CashBankScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const CashBankScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<CashBankScreen> createState() => _CashBankScreenState();
}

class _CashBankScreenState extends State<CashBankScreen> {
  String _selectedAccountId = '';
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAccountSheet({CashAccount? existing}) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final openCtrl = TextEditingController(
      text: existing != null && existing.openingBalance != 0
          ? existing.openingBalance.toStringAsFixed(
              existing.openingBalance == existing.openingBalance.roundToDouble()
                  ? 0
                  : 2)
          : '',
    );
    String accType = existing?.accountType ?? 'bank';
    final selectedModes = <String>{
      ...(existing?.linkedPaymentModes ?? const <String>[])
    };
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
                  existing != null ? s.t('edit_account') : s.t('add_account'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('account_name'),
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
                        initialValue: accType,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('account_type'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'cash', child: Text('Cash')),
                          DropdownMenuItem(value: 'bank', child: Text('Bank')),
                          DropdownMenuItem(value: 'upi', child: Text('UPI')),
                        ],
                        onChanged: (v) {
                          if (v != null) setModal(() => accType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: openCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        decoration: InputDecoration(
                          labelText: s.t('opening_balance'),
                          prefixText: '₹',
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
                  s.t('payment_mode'),
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: OrderModel.paymentModes.map((m) {
                    final active = selectedModes.contains(m);
                    return FilterChip(
                      label: Text(m, style: const TextStyle(fontSize: 11.5)),
                      selected: active,
                      visualDensity: VisualDensity.compact,
                      onSelected: (v) => setModal(() {
                        if (v) {
                          selectedModes.add(m);
                        } else {
                          selectedModes.remove(m);
                        }
                      }),
                    );
                  }).toList(),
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
                                if (nameCtrl.text.trim().isEmpty) return;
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
                                final openBal =
                                    double.tryParse(openCtrl.text.trim()) ?? 0;
                                try {
                                  await widget.service.ensureDefaultCashAccountsSeeded();
                                  await widget.service.saveCashAccount(
                                    CashAccount(
                                      id: existing?.id ?? '',
                                      name: nameCtrl.text.trim(),
                                      accountType: accType,
                                      openingBalance: openBal,
                                      linkedPaymentModes:
                                          selectedModes.toList(),
                                      isDefault: existing?.isDefault ?? false,
                                      createdAt: existing?.createdAt ??
                                          DateTime.now(),
                                    ),
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('account_saved'));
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
  }

  Future<void> _openContraSheet(List<CashAccount> accounts) async {
    if (accounts.length < 2) return;
    final s = widget.s;
    String fromId = accounts.first.id;
    String toId = accounts[1].id;
    final amtCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime transferDate = DateTime.now();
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
                  s.t('contra_transfer'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: fromId,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('from_account'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: accounts
                      .map((a) =>
                          DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => fromId = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: toId,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('to_account'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: accounts
                      .map((a) =>
                          DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => toId = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('transfer_amount'),
                    prefixText: '₹',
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
                                final amt =
                                    double.tryParse(amtCtrl.text.trim()) ?? 0;
                                if (amt <= 0 || fromId == toId) {
                                  UiHelpers.showFeedback(
                                      ctx, s.t('transfer_amount'),
                                      isError: true);
                                  return;
                                }
                                setModal(() => saving = true);
                                final fromName = accounts
                                    .firstWhere((a) => a.id == fromId)
                                    .name;
                                final toName = accounts
                                    .firstWhere((a) => a.id == toId)
                                    .name;
                                try {
                                  await widget.service.saveLedgerEntry(
                                    LedgerEntry(
                                      id: '',
                                      type: 'contra',
                                      category: 'Account Transfer',
                                      title: '$fromName → $toName',
                                      amount: amt,
                                      accountId: fromId,
                                      toAccountId: toId,
                                      paymentMode: 'Contra',
                                      date: transferDate,
                                      notes: notesCtrl.text.trim(),
                                      createdAt: DateTime.now(),
                                    ),
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('transfer_saved'));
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

  IconData _accountIcon(String type) {
    switch (type) {
      case 'cash':
        return Icons.payments_outlined;
      case 'upi':
        return Icons.qr_code_2_rounded;
      default:
        return Icons.account_balance_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yy');

    return StreamBuilder<List<CashAccount>>(
      stream: widget.service.watchCashAccounts(),
      builder: (context, accSnap) {
        final accounts = accSnap.data ?? CashAccount.defaultAccounts();
        if (_selectedAccountId.isEmpty && accounts.isNotEmpty) {
          _selectedAccountId = accounts.first.id;
        }
        final activeAcc = accounts.firstWhere(
          (a) => a.id == _selectedAccountId,
          orElse: () => accounts.first,
        );

        return StreamBuilder<List<LedgerEntry>>(
          stream: widget.service.watchLedgerEntries(),
          builder: (context, ledSnap) {
            final entries = ledSnap.data ?? [];
            return StreamBuilder<List<PurchaseModel>>(
              stream: widget.service.watchPurchases(),
              builder: (context, purSnap) {
                final purchases = purSnap.data ?? [];
                return StreamBuilder<List<StaffAdvanceModel>>(
                  stream: widget.service.watchStaffAdvances(),
                  builder: (context, advSnap) {
                    final staffAdvances = advSnap.data ?? [];
                    return StreamBuilder<List<PayrollRunModel>>(
                      stream: widget.service.watchPayrollRuns(),
                      builder: (context, runSnap) {
                        final payrollRuns = runSnap.data ?? [];
                        return StreamBuilder<List<PaymentVoucherModel>>(
                          stream: widget.service.watchPaymentVouchers(),
                          builder: (context, pvSnap) {
                            final paymentVouchers = pvSnap.data ?? [];
                            final linkPurchases =
                                widget.profile.autoLinkPurchaseToCashBank;
                            final summaries =
                                AccountingService.buildAccountSummaries(
                              accounts: accounts,
                              orders: widget.orders,
                              entries: entries,
                              purchases: purchases,
                              linkPurchasePayments: linkPurchases,
                              staffAdvances: staffAdvances,
                              payrollRuns: payrollRuns,
                              paymentVouchers: paymentVouchers,
                            );
                            final totalBalance = summaries.fold<double>(
                                0, (sum, a) => sum + a.currentBalance);
                            final passbook =
                                AccountingService.buildPassbookMovements(
                              account: activeAcc,
                              allAccounts: accounts,
                              orders: widget.orders,
                              entries: entries,
                              purchases: purchases,
                              linkPurchasePayments: linkPurchases,
                              staffAdvances: staffAdvances,
                              payrollRuns: payrollRuns,
                              paymentVouchers: paymentVouchers,
                            );
                            final qLower = _search.toLowerCase();
                            final filteredPassbook = passbook.where((row) {
                              if (!_dateFilter.matches(row.date)) return false;
                              if (qLower.isNotEmpty) {
                                return row.title
                                        .toLowerCase()
                                        .contains(qLower) ||
                                    row.subtitle
                                        .toLowerCase()
                                        .contains(qLower);
                              }
                              return true;
                            }).toList();

            final bodyContent = Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [primary, primary.withValues(alpha: 0.85)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('total_liquid_balance'),
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 11.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  TemplateEngine.formatMoney(totalBalance),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.icon(
                            style: CompactButtonStyles.filled(Colors.white,
                                fg: primary),
                            onPressed: () => _openContraSheet(accounts),
                            icon:
                                const Icon(Icons.swap_horiz_rounded, size: 15),
                            label: Text(
                              s.t('contra_transfer'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.t('cash_bank_title'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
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
                            ],
                            onSelected: (choice) async {
                              if (choice == 'xlsx') {
                                final bytes = ExcelExportService
                                    .buildCashBankPassbookXlsx(
                                  summaries: summaries,
                                  selectedAccountName: activeAcc.name,
                                  passbookRows: filteredPassbook,
                                );
                                if (!context.mounted) return;
                                await FileExportBridge.saveOrShareExport(
                                  context,
                                  bytes: bytes,
                                  filename: 'orderdesk_cash_bank_passbook.xlsx',
                                  mimeType: FileExportBridge.xlsxMime,
                                  title:
                                      '${s.t("cash_bank_title")} — ${activeAcc.name}',
                                  s: s,
                                );
                              } else if (choice == 'pdf') {
                                final bytes = await PdfDocumentService
                                    .buildCashBankPassbookPdf(
                                  summaries: summaries,
                                  accountName: activeAcc.name,
                                  passbookRows: filteredPassbook,
                                  profile: widget.profile,
                                );
                                if (!context.mounted) return;
                                await FileExportBridge.presentPdfActions(
                                  context,
                                  bytes: bytes,
                                  filename: 'orderdesk_cash_bank_passbook.pdf',
                                  title:
                                      '${s.t("cash_bank_title")} — ${activeAcc.name}',
                                  s: s,
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton.icon(
                            style: CompactButtonStyles.outlined(
                                fg: primary, borderColor: primary),
                            onPressed: () => _openAccountSheet(),
                            icon: const Icon(Icons.add, size: 15),
                            label: Text(
                              s.t('add_account'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final sum in summaries)
                      GestureDetector(
                        onTap: () => setState(
                            () => _selectedAccountId = sum.account.id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: sum.account.id == activeAcc.id
                                  ? primary
                                  : Colors.black12,
                              width: sum.account.id == activeAcc.id ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(_accountIcon(sum.account.accountType),
                                    color: primary, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sum.account.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5),
                                    ),
                                    Text(
                                      'Open: ${TemplateEngine.formatMoney(sum.account.openingBalance)} · Orders: +${TemplateEngine.formatMoney(sum.orderReceipts)} · Out: -${TemplateEngine.formatMoney(sum.expenses + sum.purchasePayments + sum.payrollOutflows)}',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    TemplateEngine.formatMoney(
                                        sum.currentBalance),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: sum.currentBalance >= 0
                                          ? primary
                                          : Colors.red.shade700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () =>
                                        _openAccountSheet(existing: sum.account),
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(Icons.edit_outlined,
                                          size: 15,
                                          color: Colors.grey.shade600),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      '${s.t("passbook_statement")} — ${activeAcc.name} (${filteredPassbook.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Expanded(
                            child: CompactSearchField(
                              controller: _searchCtrl,
                              hintText: s.t('search'),
                              hasText: _search.isNotEmpty,
                              onChanged: (v) =>
                                  setState(() => _search = v.trim()),
                              onClear: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          CompactDateFilterButton(
                            selection: _dateFilter,
                            onChanged: (sel) =>
                                setState(() => _dateFilter = sel),
                            s: s,
                            primaryColor: primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (filteredPassbook.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              s.t('no_records_for_date'),
                              style: TextStyle(
                                  color: Colors.grey.shade600, fontSize: 12.5),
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
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filteredPassbook.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (ctx, i) {
                            final row = filteredPassbook[i];
                            final positive = row.delta >= 0;
                            final c = positive
                                ? const Color(0xFF16A34A)
                                : Colors.red.shade700;
                            return ListTile(
                              dense: true,
                              title: Text(
                                row.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 12.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${df.format(row.date)} · ${row.subtitle}',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade700),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${positive ? "+" : "-"}${TemplateEngine.formatMoney(row.delta.abs())}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: c,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                  Text(
                                    'Bal: ${TemplateEngine.formatMoney(row.runningBalance)}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.grey.shade600,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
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
                title: Text(s.t('cash_bank_title')),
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
        },
      );
    },
  );
  }
}
