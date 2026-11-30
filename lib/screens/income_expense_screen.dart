import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';

class IncomeExpenseScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const IncomeExpenseScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<IncomeExpenseScreen> createState() => _IncomeExpenseScreenState();
}

class _IncomeExpenseScreenState extends State<IncomeExpenseScreen> {
  String _period = 'month'; // month, last_month, quarter, all
  String _typeFilter = 'all'; // all, expense, income, orders
  String _categoryFilter = '';
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  (DateTime?, DateTime?) _dateRange() {
    final now = DateTime.now();
    switch (_period) {
      case 'last_month':
        final prev = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0);
        return (prev, end);
      case 'quarter':
        final qStartMonth = ((now.month - 1) ~/ 3) * 3 + 1;
        return (DateTime(now.year, qStartMonth, 1), now);
      case 'all':
        return (null, null);
      default:
        return (DateTime(now.year, now.month, 1), now);
    }
  }

  Future<void> _openVoucherSheet({
    required List<CashAccount> accounts,
    String initialType = 'expense',
    LedgerEntry? existing,
  }) async {
    final s = widget.s;
    String type = existing?.type ?? initialType;
    if (type == 'contra') type = 'expense';

    String category = existing?.category ??
        (type == 'income'
            ? LedgerEntry.incomeCategories.first
            : LedgerEntry.expenseCategories.first);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null && existing.amount > 0
          ? existing.amount.toStringAsFixed(
              existing.amount == existing.amount.roundToDouble() ? 0 : 2)
          : '',
    );
    final gstCtrl = TextEditingController(
      text: existing != null && existing.gstAmount > 0
          ? existing.gstAmount.toStringAsFixed(
              existing.gstAmount == existing.gstAmount.roundToDouble() ? 0 : 2)
          : '',
    );
    final partyCtrl = TextEditingController(text: existing?.partyName ?? '');
    final billCtrl =
        TextEditingController(text: existing?.invoiceOrBillNo ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    String selectedAccountId = existing?.accountId ??
        (accounts.isNotEmpty ? accounts.first.id : 'acc_cash');
    if (!accounts.any((a) => a.id == selectedAccountId) &&
        accounts.isNotEmpty) {
      selectedAccountId = accounts.first.id;
    }
    String payMode = existing?.paymentMode ?? 'Cash';
    if (!OrderModel.paymentModes.contains(payMode)) {
      payMode = 'Cash';
    }
    DateTime entryDate = existing?.date ?? DateTime.now();
    bool saving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final cats = type == 'income'
              ? LedgerEntry.incomeCategories
              : LedgerEntry.expenseCategories;
          if (!cats.contains(category)) {
            category = cats.first;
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
                    existing != null
                        ? s.t('edit_voucher')
                        : (type == 'income'
                            ? s.t('add_income')
                            : s.t('add_expense')),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'expense',
                        icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                        label: Text(s.t('expenses_only')),
                      ),
                      ButtonSegment(
                        value: 'income',
                        icon:
                            const Icon(Icons.arrow_downward_rounded, size: 16),
                        label: Text(s.t('income_only')),
                      ),
                    ],
                    selected: {type},
                    onSelectionChanged: (set) {
                      setModal(() {
                        type = set.first;
                        category = type == 'income'
                            ? LedgerEntry.incomeCategories.first
                            : LedgerEntry.expenseCategories.first;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('voucher_category'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: cats
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModal(() => category = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('voucher_title'),
                      hintText: category,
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
                          controller: amountCtrl,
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
                      Expanded(
                        child: TextField(
                          controller: gstCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('voucher_gst_amt'),
                            prefixText: '₹',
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
                          initialValue: selectedAccountId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('voucher_account'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: accounts
                              .map((a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(a.name,
                                        overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setModal(() => selectedAccountId = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: payMode,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('payment_mode'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: OrderModel.paymentModes
                              .map((m) =>
                                  DropdownMenuItem(value: m, child: Text(m)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModal(() => payMode = v);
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
                          controller: partyCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('voucher_party'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: billCtrl,
                          decoration: InputDecoration(
                            labelText: s.t('voucher_bill_no'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: entryDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setModal(() => entryDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: s.t('date'),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(DateFormat('dd MMM yyyy').format(entryDate)),
                          const Icon(Icons.calendar_today_outlined, size: 16),
                        ],
                      ),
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
                                  final amt =
                                      double.tryParse(amountCtrl.text.trim()) ??
                                          0;
                                  if (amt <= 0) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('voucher_amount'),
                                        isError: true);
                                    return;
                                  }
                                  setModal(() => saving = true);
                                  final gst =
                                      double.tryParse(gstCtrl.text.trim()) ?? 0;
                                  final entry = LedgerEntry(
                                    id: existing?.id ?? '',
                                    type: type,
                                    category: category,
                                    title: titleCtrl.text.trim().isEmpty
                                        ? category
                                        : titleCtrl.text.trim(),
                                    amount: amt,
                                    gstAmount: gst.clamp(0.0, amt),
                                    invoiceOrBillNo: billCtrl.text.trim(),
                                    partyName: partyCtrl.text.trim(),
                                    accountId: selectedAccountId,
                                    paymentMode: payMode,
                                    date: entryDate,
                                    notes: notesCtrl.text.trim(),
                                    createdAt:
                                        existing?.createdAt ?? DateTime.now(),
                                  );
                                  try {
                                    await widget.service.saveLedgerEntry(entry);
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('voucher_saved'));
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
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final (start, end) = _dateRange();
    final df = DateFormat('dd MMM yy');

    return StreamBuilder<List<CashAccount>>(
      stream: widget.service.watchCashAccounts(),
      builder: (context, accSnap) {
        final accounts = accSnap.data ?? CashAccount.defaultAccounts();
        final accNames = {for (final a in accounts) a.id: a.name};

        return StreamBuilder<List<LedgerEntry>>(
          stream: widget.service.watchLedgerEntries(),
          builder: (context, ledSnap) {
            final allEntries = ledSnap.data ?? [];
            final pnl = AccountingService.buildPnlSummary(
              orders: widget.orders,
              entries: allEntries,
              start: start,
              end: end,
            );

            // Unified rows list (manual vouchers + paid CRM orders)
            final unified = <({
              DateTime date,
              String kind, // 'expense', 'income', 'order', 'contra'
              String category,
              String title,
              String meta,
              double amount,
              LedgerEntry? entry,
            })>[];

            for (final e in allEntries) {
              if (!AccountingService.isWithinRange(e.date, start, end)) {
                continue;
              }
              if (_typeFilter == 'orders') continue;
              if (_typeFilter == 'income' && !e.isIncome) continue;
              if (_typeFilter == 'expense' && !e.isExpense) continue;
              if (_categoryFilter.isNotEmpty && e.category != _categoryFilter) {
                continue;
              }
              if (_searchQuery.isNotEmpty) {
                final q = _searchQuery.toLowerCase();
                final match = e.title.toLowerCase().contains(q) ||
                    e.category.toLowerCase().contains(q) ||
                    e.partyName.toLowerCase().contains(q) ||
                    e.invoiceOrBillNo.toLowerCase().contains(q);
                if (!match) continue;
              }
              unified.add((
                date: e.date,
                kind: e.type,
                category: e.category,
                title: e.title.isEmpty ? e.category : e.title,
                meta: [
                  accNames[e.accountId] ?? e.paymentMode,
                  if (e.partyName.isNotEmpty) e.partyName,
                  if (e.invoiceOrBillNo.isNotEmpty) '#${e.invoiceOrBillNo}',
                  if (e.gstAmount > 0)
                    'GST ${TemplateEngine.formatMoney(e.gstAmount)}',
                ].join(' · '),
                amount: e.amount,
                entry: e,
              ));
            }

            if (_typeFilter == 'all' ||
                _typeFilter == 'income' ||
                _typeFilter == 'orders') {
              if (_categoryFilter.isEmpty) {
                for (final o in widget.orders) {
                  if (o.isDeleted ||
                      o.isPromotional ||
                      o.effectivePaidAmount <= 0) {
                    continue;
                  }
                  final dt = o.paidAt ?? o.createdAt;
                  if (!AccountingService.isWithinRange(dt, start, end)) {
                    continue;
                  }
                  if (_searchQuery.isNotEmpty) {
                    final q = _searchQuery.toLowerCase();
                    final match = o.customerName.toLowerCase().contains(q) ||
                        o.displayInvoiceNumber.toLowerCase().contains(q) ||
                        o.phone.contains(q);
                    if (!match) continue;
                  }
                  unified.add((
                    date: dt,
                    kind: 'order',
                    category: s.t('order_sales_sync'),
                    title: '${o.customerName} (${o.displayInvoiceNumber})',
                    meta:
                        '${o.paymentMode.isEmpty ? o.paymentStatus : o.paymentMode} · ${o.itemsSummary}',
                    amount: o.effectivePaidAmount,
                    entry: null,
                  ));
                }
              }
            }

            unified.sort((a, b) => b.date.compareTo(a.date));

            final bodyContent = Column(
              children: [
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Summary KPI Strip
                      Row(
                        children: [
                          Expanded(
                            child: _MiniStat(
                              label: s.t('total_income'),
                              value: TemplateEngine.formatMoney(
                                  pnl.salesCollected + pnl.otherIncome),
                              color: const Color(0xFF16A34A),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MiniStat(
                              label: s.t('total_expenses'),
                              value: TemplateEngine.formatMoney(
                                  pnl.totalExpenses),
                              color: Colors.red.shade700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MiniStat(
                              label: s.t('net_surplus'),
                              value: TemplateEngine.formatMoney(
                                  pnl.cashSurplusCollected),
                              color: pnl.cashSurplusCollected >= 0
                                  ? primary
                                  : Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _openVoucherSheet(
                                accounts: accounts,
                                initialType: 'expense',
                              ),
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 16),
                              label: Text(s.t('add_expense'),
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF16A34A),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _openVoucherSheet(
                                accounts: accounts,
                                initialType: 'income',
                              ),
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 16),
                              label: Text(s.t('add_income'),
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.outlined(
                            tooltip: s.t('export_csv'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final csv = AccountingService.buildLedgerCsv(
                                  allEntries, accNames);
                              await Clipboard.setData(ClipboardData(text: csv));
                              if (context.mounted) {
                                UiHelpers.showFeedback(
                                    context, '${s.t("export_csv")} copied');
                              }
                              await SharePlus.instance.share(
                                ShareParams(
                                  text: csv,
                                  title: 'orderdesk_ledger.csv',
                                ),
                              );
                            },
                            icon: const Icon(Icons.download_rounded, size: 18),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                        decoration: InputDecoration(
                          hintText: s.t('search_orders'),
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _periodChip('month', s.t('period_this_month'),
                                primary),
                            const SizedBox(width: 6),
                            _periodChip('last_month', s.t('period_last_month'),
                                primary),
                            const SizedBox(width: 6),
                            _periodChip('quarter', s.t('period_this_quarter'),
                                primary),
                            const SizedBox(width: 6),
                            _periodChip(
                                'all', s.t('period_all_time'), primary),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _typeChip('all', s.t('all_entries'), primary),
                            const SizedBox(width: 6),
                            _typeChip('expense', s.t('expenses_only'),
                                Colors.red.shade700),
                            const SizedBox(width: 6),
                            _typeChip('income', s.t('income_only'),
                                const Color(0xFF16A34A)),
                            const SizedBox(width: 6),
                            _typeChip('orders', s.t('order_sales_sync'),
                                Colors.blue.shade700),
                            if (_categoryFilter.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              InputChip(
                                label: Text(_categoryFilter,
                                    style: const TextStyle(fontSize: 11)),
                                onDeleted: () =>
                                    setState(() => _categoryFilter = ''),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: unified.isEmpty
                      ? Center(
                          child: Text(
                            s.t('no_vouchers_yet'),
                            style: TextStyle(
                                color: Colors.grey.shade600, fontSize: 13),
                          ),
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 960),
                            child: ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 10, 12, 24),
                              itemCount: unified.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (ctx, i) {
                                final row = unified[i];
                                final isExp = row.kind == 'expense';
                                final isContra = row.kind == 'contra';
                                final color = isExp
                                    ? Colors.red.shade700
                                    : (isContra
                                        ? Colors.blue.shade700
                                        : const Color(0xFF16A34A));
                                final prefix =
                                    isExp ? '-' : (isContra ? '↔ ' : '+');

                                return Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.black12),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          isExp
                                              ? Icons.arrow_upward_rounded
                                              : (isContra
                                                  ? Icons.swap_horiz_rounded
                                                  : Icons
                                                      .arrow_downward_rounded),
                                          color: color,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              row.title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${df.format(row.date)} · ${row.category}${row.meta.isNotEmpty ? " · ${row.meta}" : ""}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade700,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '$prefix${TemplateEngine.formatMoney(row.amount)}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                              color: color,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ],
                                            ),
                                          ),
                                          if (row.entry != null)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                InkWell(
                                                  onTap: () =>
                                                      _openVoucherSheet(
                                                    accounts: accounts,
                                                    existing: row.entry,
                                                  ),
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    child: Icon(
                                                        Icons.edit_outlined,
                                                        size: 15,
                                                        color: Colors
                                                            .grey.shade700),
                                                  ),
                                                ),
                                                InkWell(
                                                  onTap: () async {
                                                    final ok = await UiHelpers
                                                        .confirmDialog(
                                                      context,
                                                      title: s.t('delete'),
                                                      message:
                                                          'Remove "${row.title}" from ledger?',
                                                      confirmLabel:
                                                          s.t('delete'),
                                                      cancelLabel:
                                                          s.t('cancel'),
                                                      isDestructive: true,
                                                    );
                                                    if (!ok) return;
                                                    await widget.service
                                                        .softDeleteLedgerEntry(
                                                            row.entry!.id);
                                                    if (context.mounted) {
                                                      UiHelpers.showFeedback(
                                                        context,
                                                        s.t('voucher_deleted'),
                                                      );
                                                    }
                                                  },
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    child: Icon(
                                                        Icons.delete_outline,
                                                        size: 15,
                                                        color: Colors
                                                            .red.shade600),
                                                  ),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                ),
              ],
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
                title: Text(s.t('income_expense_title')),
                backgroundColor: primary,
                foregroundColor: Colors.white,
              ),
              body: bodyContent,
            );
          },
        );
      },
    );
  }

  Widget _periodChip(String key, String label, Color primary) {
    final selected = _period == key;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              fontSize: 11, color: selected ? Colors.white : Colors.black87)),
      selected: selected,
      selectedColor: primary,
      backgroundColor: Colors.grey.shade200,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _period = key),
    );
  }

  Widget _typeChip(String key, String label, Color color) {
    final selected = _typeFilter == key;
    return ChoiceChip(
      label: Text(label,
          style: TextStyle(
              fontSize: 11, color: selected ? Colors.white : Colors.black87)),
      selected: selected,
      selectedColor: color,
      backgroundColor: Colors.grey.shade100,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _typeFilter = key),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
