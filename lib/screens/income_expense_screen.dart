import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../services/accounting_service.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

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
  DateFilterSelection _dateFilter = DateFilterSelection.today;
  String _typeFilter = 'all'; // all, expense, income, orders
  String _categoryFilter = '';
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _showRecurring = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
                                  if (saving) return;
                                  final amt =
                                      double.tryParse(amountCtrl.text.trim()) ??
                                          0;
                                  if (amt <= 0) {
                                    UiHelpers.showFeedback(
                                        ctx, s.t('voucher_amount'),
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

  Future<void> _openRecurringSheet({
    required List<CashAccount> accounts,
    RecurringExpenseModel? existing,
  }) async {
    final s = widget.s;
    String category = existing?.category ?? LedgerEntry.expenseCategories.first;
    if (!LedgerEntry.expenseCategories.contains(category)) {
      category = LedgerEntry.expenseCategories.first;
    }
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
    final dueDayCtrl =
        TextEditingController(text: '${existing?.dueDay ?? 5}');
    final remindCtrl =
        TextEditingController(text: '${existing?.remindDaysBefore ?? 3}');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    String frequency = existing?.frequency ?? 'monthly';
    DateTime nextDueDate = existing?.nextDueDate ?? DateTime.now();
    String selectedAccountId = existing?.accountId ??
        (accounts.isNotEmpty ? accounts.first.id : 'acc_bank');
    if (!accounts.any((a) => a.id == selectedAccountId) &&
        accounts.isNotEmpty) {
      selectedAccountId = accounts.first.id;
    }
    String payMode = existing?.paymentMode ?? 'Bank Transfer';
    if (!OrderModel.paymentModes.contains(payMode)) {
      payMode = 'Bank Transfer';
    }
    bool active = existing?.active ?? true;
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
                  existing != null
                      ? s.t('edit_recurring_expense')
                      : s.t('add_recurring_expense'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('voucher_category'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: LedgerEntry.expenseCategories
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
                    hintText: 'Shop Rent / Packaging EMI',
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
                        initialValue: frequency,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('frequency_label'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: RecurringExpenseModel.frequencies
                            .map((f) => DropdownMenuItem(
                                  value: f,
                                  child: Text(f.toUpperCase()),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => frequency = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: dueDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.t('due_day_label'),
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
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: nextDueDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setModal(() => nextDueDate = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: s.t('next_due_date'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('dd MMM yy').format(nextDueDate)),
                              const Icon(Icons.calendar_today_outlined,
                                  size: 15),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: remindCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.t('remind_days_before'),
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
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('active_staff')),
                  value: active,
                  onChanged: (v) => setModal(() => active = v),
                ),
                const SizedBox(height: 10),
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
                                final dueDay =
                                    (int.tryParse(dueDayCtrl.text.trim()) ?? 5)
                                        .clamp(1, 28);
                                final remind =
                                    (int.tryParse(remindCtrl.text.trim()) ?? 3)
                                        .clamp(0, 30);
                                final model = RecurringExpenseModel(
                                  id: existing?.id ?? '',
                                  title: titleCtrl.text.trim().isEmpty
                                      ? category
                                      : titleCtrl.text.trim(),
                                  category: category,
                                  amount: amt,
                                  gstAmount: gst.clamp(0.0, amt),
                                  partyName: partyCtrl.text.trim(),
                                  frequency: frequency,
                                  dueDay: dueDay,
                                  nextDueDate: nextDueDate,
                                  remindDaysBefore: remind,
                                  accountId: selectedAccountId,
                                  paymentMode: payMode,
                                  active: active,
                                  lastPaidAt: existing?.lastPaidAt,
                                  notes: notesCtrl.text.trim(),
                                  createdAt:
                                      existing?.createdAt ?? DateTime.now(),
                                );
                                try {
                                  await widget.service
                                      .saveRecurringExpense(model);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('voucher_saved'));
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

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final (start, end) = _dateFilter.resolveBounds();
    final df = DateFormat('dd MMM yy');

    return StreamBuilder<List<CashAccount>>(
      stream: widget.service.watchCashAccounts(),
      builder: (context, accSnap) {
        final accounts = accSnap.data ?? CashAccount.defaultAccounts();
        final accNames = {for (final a in accounts) a.id: a.name};

        return StreamBuilder<List<RecurringExpenseModel>>(
          stream: widget.service.watchRecurringExpenses(),
          builder: (context, recSnap) {
            final recurringList = recSnap.data ?? [];
            final nowDt = DateTime.now();
            final dueCount =
                recurringList.where((r) => r.isDueOrUpcoming(nowDt)).length;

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

            final hasActiveFilter =
                _typeFilter != 'all' || _categoryFilter.isNotEmpty;

            final bodyContent = Column(
              children: [
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Row(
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
                          value: TemplateEngine.formatMoney(pnl.totalExpenses),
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
                ),
                CompactHeaderBar(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  line1Left: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(
                          s.t('all_entries'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(
                          dueCount > 0
                              ? '${s.t("tab_recurring_expenses")} ($dueCount)'
                              : s.t('tab_recurring_expenses'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {_showRecurring},
                    onSelectionChanged: (set) =>
                        setState(() => _showRecurring = set.first),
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
                          value: 'csv',
                          icon: Icons.table_chart_outlined,
                          label: s.t('download_csv'),
                        ),
                      ],
                      onSelected: (choice) async {
                        final rangeEntries = allEntries
                            .where((e) =>
                                AccountingService.isWithinRange(e.date, start, end))
                            .toList();
                        if (choice == 'xlsx') {
                          final bytes =
                              ExcelExportService.buildIncomeExpenseXlsx(
                            entries: rangeEntries,
                            accounts: accounts,
                            recurring: recurringList,
                          );
                          if (!context.mounted) return;
                          await FileExportBridge.saveOrShareExport(
                            context,
                            bytes: bytes,
                            filename: 'orderdesk_income_expense.xlsx',
                            mimeType: FileExportBridge.xlsxMime,
                            title: s.t('income_expense_title'),
                            s: s,
                          );
                        } else if (choice == 'pdf') {
                          final bytes = await PdfDocumentService
                              .buildIncomeExpenseStatementPdf(
                            entries: rangeEntries,
                            accounts: accounts,
                            recurring: recurringList,
                            profile: widget.profile,
                          );
                          if (!context.mounted) return;
                          await FileExportBridge.presentPdfActions(
                            context,
                            bytes: bytes,
                            filename: 'orderdesk_income_expense.pdf',
                            title: s.t('income_expense_title'),
                            s: s,
                          );
                        } else if (choice == 'csv') {
                          final csv = AccountingService.buildLedgerCsv(
                              rangeEntries, accNames);
                          if (!context.mounted) return;
                          await FileExportBridge.saveOrShareTextFile(
                            context,
                            content: csv,
                            filename: 'orderdesk_ledger.csv',
                            mimeType: FileExportBridge.csvMime,
                            title: s.t('download_csv'),
                            s: s,
                          );
                        }
                      },
                    ),
                    if (_showRecurring)
                      FilledButton.icon(
                        style: CompactButtonStyles.filled(primary),
                        onPressed: () =>
                            _openRecurringSheet(accounts: accounts),
                        icon: const Icon(Icons.add_alert_outlined, size: 15),
                        label: Text(
                          s.t('add'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else
                      PopupMenuButton<String>(
                        tooltip: '${s.t("add_expense")} / ${s.t("add_income")}',
                        onSelected: (v) {
                          if (v == 'expense' || v == 'income') {
                            _openVoucherSheet(
                              accounts: accounts,
                              initialType: v,
                            );
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'expense',
                            height: 40,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.remove_circle_outline,
                                    size: 17, color: Colors.red.shade700),
                                const SizedBox(width: 8),
                                Text(s.t('add_expense'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'income',
                            height: 40,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add_circle_outline,
                                    size: 17, color: Color(0xFF16A34A)),
                                const SizedBox(width: 8),
                                Text(s.t('add_income'),
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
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
                              const Icon(Icons.add,
                                  size: 16, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                s.t('add'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 1),
                              const Icon(Icons.arrow_drop_down_rounded,
                                  size: 17, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                  ],
                  searchField: _showRecurring
                      ? null
                      : CompactSearchField(
                          controller: _searchCtrl,
                          hintText: s.t('search_orders'),
                          hasText: _searchQuery.isNotEmpty,
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim()),
                          onClear: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                  line2Trailing: _showRecurring
                      ? null
                      : Row(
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
                            PopupMenuButton<String>(
                              tooltip: s.t('filter_label'),
                              onSelected: (v) {
                                if (v.startsWith('t:')) {
                                  setState(() => _typeFilter = v.substring(2));
                                } else if (v == 'clear_cat') {
                                  setState(() => _categoryFilter = '');
                                } else if (v == 'reset_all') {
                                  setState(() {
                                    _typeFilter = 'all';
                                    _categoryFilter = '';
                                  });
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  enabled: false,
                                  height: 28,
                                  child: Text(
                                    s.isMl ? 'എൻട്രി തരം' : 'Entry Type',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                                for (final t in [
                                  ('all', s.t('all_entries')),
                                  ('expense', s.t('expenses_only')),
                                  ('income', s.t('income_only')),
                                  ('orders', s.t('order_sales_sync')),
                                ])
                                  PopupMenuItem(
                                    value: 't:${t.$1}',
                                    height: 36,
                                    child: Row(
                                      children: [
                                        Icon(
                                          _typeFilter == t.$1
                                              ? Icons.radio_button_checked
                                              : Icons.radio_button_off,
                                          size: 16,
                                          color: _typeFilter == t.$1
                                              ? primary
                                              : Colors.grey,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(t.$2,
                                            style: const TextStyle(
                                                fontSize: 12.5)),
                                      ],
                                    ),
                                  ),
                                if (_categoryFilter.isNotEmpty) ...[
                                  const PopupMenuDivider(height: 8),
                                  PopupMenuItem(
                                    value: 'clear_cat',
                                    height: 36,
                                    child: Row(
                                      children: [
                                        const Icon(Icons.close,
                                            size: 16, color: Colors.red),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${s.t("clear_filters")}: $_categoryFilter',
                                          style: const TextStyle(
                                              fontSize: 12, color: Colors.red),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                              child: Container(
                                height: CompactButtonStyles.controlHeight,
                                constraints:
                                    const BoxConstraints(maxWidth: 108),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 9),
                                decoration: BoxDecoration(
                                  color: hasActiveFilter
                                      ? primary.withValues(alpha: 0.1)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: hasActiveFilter
                                        ? primary
                                        : Colors.black26,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.tune_rounded,
                                      size: 15,
                                      color: hasActiveFilter
                                          ? primary
                                          : Colors.grey.shade800,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _categoryFilter.isNotEmpty
                                            ? _categoryFilter
                                            : s.t('filter_label'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: hasActiveFilter
                                              ? primary
                                              : const Color(0xFF1E293B),
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_drop_down_rounded,
                                      size: 16,
                                      color: hasActiveFilter
                                          ? primary
                                          : Colors.grey.shade700,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                Expanded(
                  child: _showRecurring
                      ? (recurringList.isEmpty
                          ? Center(
                              child: Text(
                                s.t('no_vouchers_yet'),
                                style: TextStyle(
                                    color: Colors.grey.shade600, fontSize: 13),
                              ),
                            )
                          : Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 960),
                                child: ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                      12, 10, 12, 24),
                                  itemCount: recurringList.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (ctx, i) {
                                    final item = recurringList[i];
                                    final overdue = item.isOverdue(nowDt);
                                    final dueSoon = !overdue &&
                                        item.isDueOrUpcoming(nowDt);
                                    final statusColor = overdue
                                        ? Colors.red.shade700
                                        : (dueSoon
                                            ? Colors.orange.shade800
                                            : primary);
                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                        border: Border.all(
                                          color: (overdue || dueSoon)
                                              ? statusColor.withValues(
                                                  alpha: 0.45)
                                              : Colors.black12,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.title,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 13.5),
                                                ),
                                              ),
                                              if (overdue)
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.red.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    s.t('overdue_badge'),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color:
                                                          Colors.red.shade700,
                                                    ),
                                                  ),
                                                )
                                              else if (dueSoon)
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        Colors.orange.shade50,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    s.t('due_soon_badge'),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: Colors
                                                          .orange.shade800,
                                                    ),
                                                  ),
                                                ),
                                              const SizedBox(width: 8),
                                              Text(
                                                TemplateEngine.formatMoney(
                                                    item.amount),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14,
                                                  color: statusColor,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${item.category} · ${item.frequency.toUpperCase()} · ${s.t("next_due_date")}: ${df.format(item.nextDueDate)} · ${accNames[item.accountId] ?? item.paymentMode}',
                                            style: TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.grey.shade700),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              FilledButton.icon(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      const Color(0xFF16A34A),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                ),
                                                onPressed: () async {
                                                  await widget.service
                                                      .payAndAdvanceRecurringExpense(
                                                    expense: item,
                                                  );
                                                  if (context.mounted) {
                                                    UiHelpers.showFeedback(
                                                        context,
                                                        s.t('voucher_saved'));
                                                  }
                                                },
                                                icon: const Icon(
                                                    Icons.check_circle_outline,
                                                    size: 16),
                                                label: Text(
                                                  s.t('pay_now_voucher'),
                                                  style: const TextStyle(
                                                      fontSize: 11.5),
                                                ),
                                              ),
                                              const Spacer(),
                                              IconButton(
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 18),
                                                onPressed: () =>
                                                    _openRecurringSheet(
                                                  accounts: accounts,
                                                  existing: item,
                                                ),
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                  Icons.delete_outline,
                                                  size: 18,
                                                  color: Colors.red.shade600,
                                                ),
                                                onPressed: () async {
                                                  final ok = await UiHelpers
                                                      .confirmDialog(
                                                    context,
                                                    title: s.t('delete'),
                                                    message: item.title,
                                                    confirmLabel: s.t('delete'),
                                                    cancelLabel: s.t('cancel'),
                                                    isDestructive: true,
                                                  );
                                                  if (!ok) return;
                                                  await widget.service
                                                      .softDeleteRecurringExpense(
                                                          item.id);
                                                },
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ))
                      : (unified.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    s.t('no_vouchers_yet'),
                                    style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13),
                                  ),
                                  CompactDateEmptyHint(
                                    s: s,
                                    selection: _dateFilter,
                                    primaryColor: primary,
                                    onShowAllDates: () => setState(
                                      () => _dateFilter =
                                          DateFilterSelection.all,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 960),
                                child: ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                      12, 10, 12, 24),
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
                                    final prefix = isExp
                                        ? '-'
                                        : (isContra ? '↔ ' : '+');

                                    return Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                        border:
                                            Border.all(color: Colors.black12),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color:
                                                  color.withValues(alpha: 0.1),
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${df.format(row.date)} · ${row.category}${row.meta.isNotEmpty ? " · ${row.meta}" : ""}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey.shade700,
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    InkWell(
                                                      onTap: () =>
                                                          _openVoucherSheet(
                                                        accounts: accounts,
                                                        existing: row.entry,
                                                      ),
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .all(4),
                                                        child: Icon(
                                                            Icons.edit_outlined,
                                                            size: 15,
                                                            color: Colors
                                                                .grey.shade700),
                                                      ),
                                                    ),
                                                    InkWell(
                                                      onTap: () async {
                                                        final ok =
                                                            await UiHelpers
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
                                                          UiHelpers
                                                              .showFeedback(
                                                            context,
                                                            s.t('voucher_deleted'),
                                                          );
                                                        }
                                                      },
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .all(4),
                                                        child: Icon(
                                                            Icons
                                                                .delete_outline,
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
                            )),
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
      },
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
