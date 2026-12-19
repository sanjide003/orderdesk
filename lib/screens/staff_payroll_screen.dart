import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../models/staff_models.dart';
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

class StaffPayrollScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const StaffPayrollScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<StaffPayrollScreen> createState() => _StaffPayrollScreenState();
}

class _StaffPayrollScreenState extends State<StaffPayrollScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  late DateTime _selectedMonth;
  DateFilterSelection _advDateFilter = DateFilterSelection.today;
  final TextEditingController _advSearchCtrl = TextEditingController();
  String _advSearch = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _advSearchCtrl.dispose();
    super.dispose();
  }

  String get _monthKey =>
      '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}';

  void _shiftMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
    });
  }

  List<String> get _payrollModes => OrderModel.paymentModes
      .where((m) => m != 'COD' && m != 'Promotion')
      .toList();

  Future<void> _openStaffSheet({StaffModel? existing}) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final salaryCtrl = TextEditingController(
      text: existing != null && existing.baseSalary > 0
          ? existing.baseSalary.toStringAsFixed(0)
          : '',
    );
    final upiBankCtrl = TextEditingController(text: existing?.upiOrBank ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String role = StaffModel.commonRoles.contains(existing?.role)
        ? existing!.role
        : StaffModel.commonRoles.first;
    DateTime joiningDate = existing?.joiningDate ?? DateTime.now();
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
                  existing != null ? s.t('edit_staff') : s.t('add_staff'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('staff_name'),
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
                        initialValue: role,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('staff_role'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: StaffModel.commonRoles
                            .map((r) =>
                                DropdownMenuItem(value: r, child: Text(r)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => role = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: salaryCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('monthly_base_salary'),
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
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: s.t('customer_phone'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: joiningDate,
                            firstDate: DateTime(2010),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setModal(() => joiningDate = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: s.t('joining_date'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            DateFormat('dd MMM yy').format(joiningDate),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: upiBankCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('upi_or_bank'),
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
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    s.t('active_staff'),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  value: active,
                  onChanged: (v) => setModal(() => active = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (existing != null)
                      IconButton(
                        tooltip: s.t('delete'),
                        onPressed: saving
                            ? null
                            : () async {
                                final ok = await UiHelpers.confirmDialog(
                                  ctx,
                                  title: s.t('delete'),
                                  message: '${existing.name}?',
                                  confirmLabel: s.t('delete'),
                                  cancelLabel: s.t('cancel'),
                                  isDestructive: true,
                                );
                                if (!ok) return;
                                await widget.service.softDeleteStaff(existing.id);
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('staff_deleted'));
                                }
                              },
                        icon: Icon(Icons.delete_outline,
                            color: Colors.red.shade700),
                      ),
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
                                try {
                                  await widget.service.saveStaff(
                                    StaffModel(
                                      id: existing?.id ?? '',
                                      name: nameCtrl.text.trim(),
                                      phone: phoneCtrl.text.trim(),
                                      role: role,
                                      baseSalary: double.tryParse(
                                              salaryCtrl.text.trim()) ??
                                          0,
                                      joiningDate: joiningDate,
                                      upiOrBank: upiBankCtrl.text.trim(),
                                      active: active,
                                      notes: notesCtrl.text.trim(),
                                      createdAt:
                                          existing?.createdAt ?? DateTime.now(),
                                    ),
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('staff_saved'));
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

  Future<void> _openAdvanceSheet({
    required List<StaffModel> staffList,
    required List<CashAccount> accounts,
    StaffAdvanceModel? existing,
    StaffModel? preselectedStaff,
  }) async {
    final s = widget.s;
    final activeStaff = staffList.where((st) => !st.isDeleted).toList();
    if (activeStaff.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_staff_yet'), isError: true);
      return;
    }

    String staffId = existing?.staffId ??
        preselectedStaff?.id ??
        activeStaff.first.id;
    if (!activeStaff.any((st) => st.id == staffId)) {
      staffId = activeStaff.first.id;
    }
    String advType = existing?.type ?? 'given';
    final amtCtrl = TextEditingController(
      text: existing != null && existing.amount > 0
          ? existing.amount.toStringAsFixed(0)
          : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    DateTime advDate = existing?.date ?? DateTime.now();
    bool linkToAccounts =
        existing?.linkToAccounts ?? widget.profile.autoLinkPayrollToCashBank;
    String accountId = existing?.accountId ??
        (accounts.any((a) => a.id == widget.profile.defaultPayrollAccountId)
            ? widget.profile.defaultPayrollAccountId
            : accounts.first.id);
    if (!accounts.any((a) => a.id == accountId)) {
      accountId = accounts.first.id;
    }
    final modes = _payrollModes;
    String payMode = existing?.paymentMode ??
        (modes.contains(widget.profile.defaultPayrollPaymentMode)
            ? widget.profile.defaultPayrollPaymentMode
            : modes.first);
    if (!modes.contains(payMode)) payMode = modes.first;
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
                  existing != null ? s.t('edit_advance') : s.t('record_advance'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'given',
                      label: Text(s.t('advance_given'),
                          style: const TextStyle(fontSize: 12)),
                    ),
                    ButtonSegment(
                      value: 'recovered',
                      label: Text(s.t('advance_recovered'),
                          style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                  selected: {advType},
                  onSelectionChanged: (v) =>
                      setModal(() => advType = v.first),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: staffId,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('staff_name'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: activeStaff
                      .map((st) => DropdownMenuItem(
                            value: st.id,
                            child: Text('${st.name} (${st.role})'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModal(() => staffId = v);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amtCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('amount'),
                          prefixText: '₹',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: advDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) setModal(() => advDate = picked);
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: s.t('entry_date'),
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            DateFormat('dd MMM yy').format(advDate),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    s.t('link_to_accounts'),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    s.t('link_to_accounts_sub'),
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: linkToAccounts,
                  onChanged: (v) => setModal(() => linkToAccounts = v),
                ),
                if (linkToAccounts) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: accountId,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('account_label'),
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
                          initialValue: payMode,
                          isDense: true,
                          decoration: InputDecoration(
                            labelText: s.t('payment_mode'),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          items: modes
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
                Row(
                  children: [
                    if (existing != null)
                      IconButton(
                        tooltip: s.t('delete'),
                        onPressed: saving
                            ? null
                            : () async {
                                final ok = await UiHelpers.confirmDialog(
                                  ctx,
                                  title: s.t('delete'),
                                  message:
                                      '${existing.staffName} · ₹${existing.amount.toStringAsFixed(0)}?',
                                  confirmLabel: s.t('delete'),
                                  cancelLabel: s.t('cancel'),
                                  isDestructive: true,
                                );
                                if (!ok) return;
                                await widget.service
                                    .softDeleteStaffAdvance(existing.id);
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  UiHelpers.showFeedback(
                                      context, s.t('advance_deleted'));
                                }
                              },
                        icon: Icon(Icons.delete_outline,
                            color: Colors.red.shade700),
                      ),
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
                                if (amt <= 0) return;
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
                                final st = activeStaff
                                    .firstWhere((e) => e.id == staffId);
                                try {
                                  await widget.service.saveStaffAdvance(
                                    StaffAdvanceModel(
                                      id: existing?.id ?? '',
                                      staffId: st.id,
                                      staffName: st.name,
                                      date: advDate,
                                      amount: amt,
                                      type: advType,
                                      linkToAccounts: linkToAccounts,
                                      accountId: accountId,
                                      paymentMode: payMode,
                                      notes: notesCtrl.text.trim(),
                                      createdAt:
                                          existing?.createdAt ?? DateTime.now(),
                                    ),
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('advance_saved'));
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

  Future<void> _generateMonthPayroll({
    required List<StaffModel> staffList,
    required List<StaffSummary> staffSummaries,
    required List<PayrollRunModel> existingRuns,
  }) async {
    final s = widget.s;
    final activeStaff =
        staffList.where((st) => !st.isDeleted && st.active).toList();
    if (activeStaff.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_staff_yet'), isError: true);
      return;
    }

    final existingIds = {
      for (final r in existingRuns.where((x) => !x.isDeleted)) r.id
    };
    final summaryById = {
      for (final sum in staffSummaries) sum.staff.id: sum
    };

    if (_busy) return;
    int created = 0;
    setState(() => _busy = true);
    try {
      for (final st in activeStaff) {
        final docId = PayrollRunModel.buildDocId(_monthKey, st.id);
        if (existingIds.contains(docId)) continue;
        final pendingAdv = summaryById[st.id]?.pendingAdvanceBalance ?? 0.0;
        final autoDeductAdv =
            pendingAdv > st.baseSalary ? st.baseSalary : pendingAdv;
        final net = PayrollRunModel.computeNetPayable(
          baseSalary: st.baseSalary,
          advanceDeducted: autoDeductAdv,
        );
        await widget.service.savePayrollRun(
          PayrollRunModel(
            id: docId,
            monthKey: _monthKey,
            staffId: st.id,
            staffName: st.name,
            staffRole: st.role,
            baseSalary: st.baseSalary,
            overtimeBonus: 0,
            deductions: 0,
            advanceDeducted: autoDeductAdv,
            netPayable: net,
            status: 'draft',
            linkToAccounts: widget.profile.autoLinkPayrollToCashBank,
            accountId: widget.profile.defaultPayrollAccountId,
            paymentMode: widget.profile.defaultPayrollPaymentMode,
            createdAt: DateTime.now(),
          ),
        );
        created++;
      }
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${s.t("payroll_generated")} ($created)',
        );
      }
    } catch (_) {
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPayrollSheet({
    required List<StaffModel> staffList,
    required List<StaffSummary> staffSummaries,
    required List<CashAccount> accounts,
    PayrollRunModel? existing,
  }) async {
    final s = widget.s;
    final activeStaff = staffList.where((st) => !st.isDeleted).toList();
    if (activeStaff.isEmpty) {
      UiHelpers.showFeedback(context, s.t('no_staff_yet'), isError: true);
      return;
    }

    String staffId = existing?.staffId ?? activeStaff.first.id;
    if (!activeStaff.any((st) => st.id == staffId)) {
      staffId = activeStaff.first.id;
    }
    final selectedStaff = activeStaff.firstWhere((st) => st.id == staffId);
    final summaryById = {
      for (final sum in staffSummaries) sum.staff.id: sum
    };

    final baseCtrl = TextEditingController(
      text: (existing?.baseSalary ?? selectedStaff.baseSalary).toStringAsFixed(0),
    );
    final otCtrl = TextEditingController(
      text: existing != null && existing.overtimeBonus > 0
          ? existing.overtimeBonus.toStringAsFixed(0)
          : '0',
    );
    final dedCtrl = TextEditingController(
      text: existing != null && existing.deductions > 0
          ? existing.deductions.toStringAsFixed(0)
          : '0',
    );
    final advCtrl = TextEditingController(
      text: existing != null
          ? existing.advanceDeducted.toStringAsFixed(0)
          : ((summaryById[staffId]?.pendingAdvanceBalance ?? 0)
                  .clamp(0, selectedStaff.baseSalary))
              .toStringAsFixed(0),
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    String status = existing?.status ?? 'draft';
    bool linkToAccounts =
        existing?.linkToAccounts ?? widget.profile.autoLinkPayrollToCashBank;
    String accountId = existing?.accountId ??
        (accounts.any((a) => a.id == widget.profile.defaultPayrollAccountId)
            ? widget.profile.defaultPayrollAccountId
            : accounts.first.id);
    if (!accounts.any((a) => a.id == accountId)) {
      accountId = accounts.first.id;
    }
    final modes = _payrollModes;
    String payMode = existing?.paymentMode ??
        (modes.contains(widget.profile.defaultPayrollPaymentMode)
            ? widget.profile.defaultPayrollPaymentMode
            : modes.first);
    if (!modes.contains(payMode)) payMode = modes.first;
    bool saving = false;

    double computeNet() {
      return PayrollRunModel.computeNetPayable(
        baseSalary: double.tryParse(baseCtrl.text.trim()) ?? 0,
        overtimeBonus: double.tryParse(otCtrl.text.trim()) ?? 0,
        deductions: double.tryParse(dedCtrl.text.trim()) ?? 0,
        advanceDeducted: double.tryParse(advCtrl.text.trim()) ?? 0,
      );
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final liveNet = computeNet();
          final pendingAdv = summaryById[staffId]?.pendingAdvanceBalance ?? 0;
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
                        ? '${s.t("edit_payroll_run")} ($_monthKey)'
                        : '${s.t("add_payroll_run")} ($_monthKey)',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: staffId,
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('staff_name'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: activeStaff
                        .map((st) => DropdownMenuItem(
                              value: st.id,
                              child: Text('${st.name} (${st.role})'),
                            ))
                        .toList(),
                    onChanged: existing != null
                        ? null
                        : (v) {
                            if (v == null) return;
                            final st =
                                activeStaff.firstWhere((e) => e.id == v);
                            setModal(() {
                              staffId = v;
                              baseCtrl.text = st.baseSalary.toStringAsFixed(0);
                              final pend =
                                  summaryById[v]?.pendingAdvanceBalance ?? 0;
                              advCtrl.text = pend
                                  .clamp(0, st.baseSalary)
                                  .toStringAsFixed(0);
                            });
                          },
                  ),
                  if (pendingAdv > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${s.t("pending_advance")}: ${TemplateEngine.formatMoney(pendingAdv)}',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.amber.shade900),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: baseCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('monthly_base_salary'),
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
                          controller: otCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('overtime_bonus'),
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
                        child: TextField(
                          controller: dedCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('salary_deductions'),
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
                          controller: advCtrl,
                          onChanged: (_) => setModal(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: s.t('advance_deducted'),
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
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                          value: 'draft',
                          label: Text(s.t('salary_status_draft'))),
                      ButtonSegment(
                          value: 'paid',
                          label: Text(s.t('salary_status_paid'))),
                    ],
                    selected: {status},
                    onSelectionChanged: (v) =>
                        setModal(() => status = v.first),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      s.t('link_to_accounts'),
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      s.t('link_to_accounts_sub'),
                      style: const TextStyle(fontSize: 11),
                    ),
                    value: linkToAccounts,
                    onChanged: (v) => setModal(() => linkToAccounts = v),
                  ),
                  if (linkToAccounts) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: accountId,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('account_label'),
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
                            initialValue: payMode,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: s.t('payment_mode'),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            items: modes
                                .map((m) => DropdownMenuItem(
                                    value: m, child: Text(m)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModal(() => payMode = v);
                            },
                          ),
                        ),
                      ],
                    ),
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
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.t('net_payable'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        Text(
                          TemplateEngine.formatMoney(liveNet),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Color(0xFF15803D),
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (existing != null)
                        IconButton(
                          tooltip: s.t('delete'),
                          onPressed: saving
                              ? null
                              : () async {
                                  final ok = await UiHelpers.confirmDialog(
                                    ctx,
                                    title: s.t('delete'),
                                    message:
                                        '${existing.staffName} (${existing.monthKey})?',
                                    confirmLabel: s.t('delete'),
                                    cancelLabel: s.t('cancel'),
                                    isDestructive: true,
                                  );
                                  if (!ok) return;
                                  await widget.service
                                      .softDeletePayrollRun(existing.id);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('payroll_deleted'));
                                  }
                                },
                          icon: Icon(Icons.delete_outline,
                              color: Colors.red.shade700),
                        ),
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
                                  setModal(() => saving = true);
                                  final st = activeStaff
                                      .firstWhere((e) => e.id == staffId);
                                  final month = existing?.monthKey ?? _monthKey;
                                  final docId = existing?.id ??
                                      PayrollRunModel.buildDocId(month, st.id);
                                  final wasPaid = existing?.isPaid ?? false;
                                  final nextPaidAt = status == 'paid'
                                      ? (wasPaid
                                          ? existing?.paidAt ?? DateTime.now()
                                          : DateTime.now())
                                      : null;
                                  try {
                                    await widget.service.savePayrollRun(
                                      PayrollRunModel(
                                        id: docId,
                                        monthKey: month,
                                        staffId: st.id,
                                        staffName: st.name,
                                        staffRole: st.role,
                                        baseSalary: double.tryParse(
                                                baseCtrl.text.trim()) ??
                                            0,
                                        overtimeBonus: double.tryParse(
                                                otCtrl.text.trim()) ??
                                            0,
                                        deductions: double.tryParse(
                                                dedCtrl.text.trim()) ??
                                            0,
                                        advanceDeducted: double.tryParse(
                                                advCtrl.text.trim()) ??
                                            0,
                                        netPayable: liveNet,
                                        status: status,
                                        paidAt: nextPaidAt,
                                        linkToAccounts: linkToAccounts,
                                        accountId: accountId,
                                        paymentMode: payMode,
                                        notes: notesCtrl.text.trim(),
                                        createdAt: existing?.createdAt ??
                                            DateTime.now(),
                                      ),
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) {
                                      UiHelpers.showFeedback(
                                          context, s.t('payroll_saved'));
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

  Future<void> _exportPayslipPdf(
    PayrollRunModel run,
    StaffModel? staff, {
    bool directDownload = true,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await PdfDocumentService.buildSalaryPayslipPdf(
        profile: widget.profile,
        run: run,
        staff: staff,
      );
      final safeName =
          run.staffName.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
      final file = 'payslip_${safeName}_${run.monthKey}.pdf';
      if (!mounted) return;
      if (directDownload) {
        await FileExportBridge.presentPdfActions(
          context,
          bytes: bytes,
          filename: file,
          title: '${widget.s.t("download_payslip_pdf")} — ${run.staffName}',
          s: widget.s,
        );
      } else {
        await PdfDocumentService.printOrPreviewA4(bytes, file);
      }
    } catch (e) {
      if (mounted) {
        UiHelpers.showFeedback(
          context,
          '${widget.s.t("action_failed")}: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePayslipWhatsApp(
      PayrollRunModel run, StaffModel? staff) async {
    final breakdown = [
      'Base Salary: ${TemplateEngine.formatMoney(run.baseSalary)}',
      if (run.overtimeBonus > 0)
        'Overtime / Bonus: +${TemplateEngine.formatMoney(run.overtimeBonus)}',
      if (run.deductions > 0)
        'Deductions: -${TemplateEngine.formatMoney(run.deductions)}',
      if (run.advanceDeducted > 0)
        'Advance Adjusted: -${TemplateEngine.formatMoney(run.advanceDeducted)}',
    ].join('\n');
    final payStatus = run.isPaid ? 'Paid (${run.paymentMode})' : 'Draft';
    final staffLabel =
        '${run.staffName}${run.staffRole.isNotEmpty ? " (${run.staffRole})" : ""}';
    final fallbackMsg = [
      '*${widget.profile.brandName} — Salary Payslip (${run.monthKey})*',
      'Staff: $staffLabel',
      breakdown,
      '*Net Paid: ${TemplateEngine.formatMoney(run.netPayable)}*',
      'Status: $payStatus',
    ].join('\n');

    final built = TemplateEngine.buildModuleMessage(
      templates: widget.service.currentTemplates,
      stage: 'staff_payslip',
      fallbackBody: fallbackMsg,
      profile: widget.profile,
      totalAmount: run.netPayable,
      paidAmount: run.isPaid ? run.netPayable : 0,
      paymentStatus: payStatus,
      paymentMode: run.paymentMode,
      customerName: run.staffName,
      customerPhone: staff?.phone ?? '',
      extraTokens: {
        '{{month_key}}': run.monthKey,
        '{{party_name}}': staffLabel,
        '{{net_payable}}': TemplateEngine.formatMoney(run.netPayable),
        '{{salary_breakdown}}': breakdown,
      },
    );

    await WhatsAppService.sendOrderMessage(
      phone: staff?.phone ?? '',
      message: built.message,
      profile: widget.profile,
      attachPaymentQr: built.includePaymentQr,
      attachBrandLogo: built.includeBrandLogo,
      logMeta: WhatsAppLogMeta(
        recipientName: run.staffName,
        templateId: built.template?.id ?? '',
        templateTitle: built.template?.title ?? 'Staff Payslip',
        stage: 'staff_payslip',
        lang: widget.profile.appLanguage,
        mode: 'staff_payslip',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final df = DateFormat('dd MMM yy');

    return StreamBuilder<List<StaffModel>>(
      stream: widget.service.watchStaff(),
      builder: (context, staffSnap) {
        final staffList = staffSnap.data ?? [];
        return StreamBuilder<List<StaffAdvanceModel>>(
          stream: widget.service.watchStaffAdvances(),
          builder: (context, advSnap) {
            final advances = advSnap.data ?? [];
            return StreamBuilder<List<PayrollRunModel>>(
              stream: widget.service.watchPayrollRuns(),
              builder: (context, runSnap) {
                final runs = runSnap.data ?? [];
                return StreamBuilder<List<CashAccount>>(
                  stream: widget.service.watchCashAccounts(),
                  builder: (context, accSnap) {
                    final accounts =
                        accSnap.data ?? CashAccount.defaultAccounts();
                    final staffById = {
                      for (final st in staffList) st.id: st
                    };
                    final summaries = AccountingService.buildStaffSummaries(
                      staff: staffList,
                      advances: advances,
                      payrollRuns: runs,
                    );
                    final summaryById = {
                      for (final sum in summaries) sum.staff.id: sum
                    };
                    final monthRuns = runs
                        .where((r) => !r.isDeleted && r.monthKey == _monthKey)
                        .toList();

                    final activeStaffCount = staffList
                        .where((st) => !st.isDeleted && st.active)
                        .length;
                    final totalPendingAdvances = summaries.fold<double>(
                        0, (a, b) => a + b.pendingAdvanceBalance);
                    final monthPayrollTotal = monthRuns.fold<double>(
                        0, (a, b) => a + b.netPayable);
                    final monthPaidTotal = monthRuns
                        .where((r) => r.isPaid)
                        .fold<double>(0, (a, b) => a + b.netPayable);

                    final body = Column(
                      children: [
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _KpiMini(
                                      label: s.t('active_staff'),
                                      value: '$activeStaffCount',
                                      color: primary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: _KpiMini(
                                      label: s.t('pending_advance'),
                                      value: TemplateEngine.formatMoney(
                                          totalPendingAdvances),
                                      color: Colors.amber.shade800,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: _KpiMini(
                                      label: '$_monthKey (${s.t("salary_status_paid")})',
                                      value:
                                          '${TemplateEngine.formatMoney(monthPaidTotal)} / ${TemplateEngine.formatMoney(monthPayrollTotal)}',
                                      color: const Color(0xFF16A34A),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 40,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TabBar(
                                        controller: _tabCtrl,
                                        isScrollable: true,
                                        tabAlignment: TabAlignment.start,
                                        labelColor: primary,
                                        unselectedLabelColor:
                                            Colors.grey.shade700,
                                        indicatorColor: primary,
                                        labelPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 12),
                                        labelStyle: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800),
                                        tabs: [
                                          Tab(text: s.t('tab_staff')),
                                          Tab(text: s.t('tab_advances')),
                                          Tab(text: s.t('tab_payroll_runs')),
                                        ],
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
                                              .buildPayrollRegisterXlsx(
                                            monthKey: _monthKey,
                                            staffSummaries: summaries,
                                            runs: monthRuns,
                                            advances: advances,
                                          );
                                          if (!context.mounted) return;
                                          await FileExportBridge
                                              .saveOrShareExport(
                                            context,
                                            bytes: bytes,
                                            filename:
                                                'orderdesk_payroll_$_monthKey.xlsx',
                                            mimeType:
                                                FileExportBridge.xlsxMime,
                                            title:
                                                '${s.t("staff_payroll_title")} ($_monthKey)',
                                            s: s,
                                          );
                                        } else if (choice == 'pdf') {
                                          final bytes = await PdfDocumentService
                                              .buildPayrollRegisterPdf(
                                            monthKey: _monthKey,
                                            staffSummaries: summaries,
                                            runs: monthRuns,
                                            profile: widget.profile,
                                          );
                                          if (!context.mounted) return;
                                          await FileExportBridge
                                              .presentPdfActions(
                                            context,
                                            bytes: bytes,
                                            filename:
                                                'orderdesk_payroll_$_monthKey.pdf',
                                            title:
                                                '${s.t("staff_payroll_title")} ($_monthKey)',
                                            s: s,
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_busy) const LinearProgressIndicator(minHeight: 2),
                        Expanded(
                          child: TabBarView(
                            controller: _tabCtrl,
                            children: [
                              _buildStaffTab(
                                staffList: staffList,
                                summaryById: summaryById,
                                accounts: accounts,
                                primary: primary,
                                s: s,
                              ),
                              _buildAdvancesTab(
                                staffList: staffList,
                                advances: advances,
                                accounts: accounts,
                                primary: primary,
                                df: df,
                                s: s,
                              ),
                              _buildPayrollTab(
                                staffList: staffList,
                                staffSummaries: summaries,
                                staffById: staffById,
                                monthRuns: monthRuns,
                                accounts: accounts,
                                primary: primary,
                                s: s,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    if (widget.embedded) {
                      return Scaffold(
                        backgroundColor: Colors.transparent,
                        body: body,
                      );
                    }
                    return Scaffold(
                      backgroundColor: const Color(0xFFF4F7F6),
                      appBar: AppBar(
                        title: Text(s.t('staff_payroll_title')),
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
  }

  Widget _buildStaffTab({
    required List<StaffModel> staffList,
    required Map<String, StaffSummary> summaryById,
    required List<CashAccount> accounts,
    required Color primary,
    required AppStrings s,
  }) {
    final activeList = staffList.where((e) => !e.isDeleted).toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${s.t("tab_staff")} (${activeList.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  FilledButton.icon(
                    style: CompactButtonStyles.filled(primary),
                    onPressed: () => _openStaffSheet(),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                    label: Text(
                      s.t('add_staff'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (activeList.isEmpty)
              _emptyBox(s.t('no_staff_yet'))
            else
              for (final st in activeList)
                Builder(builder: (context) {
                  final sum = summaryById[st.id];
                  final pendAdv = sum?.pendingAdvanceBalance ?? 0;
                  return Container(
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        st.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: st.active
                                              ? const Color(0xFFDCFCE7)
                                              : Colors.grey.shade200,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          st.active
                                              ? s.t('active_staff')
                                              : s.t('inactive_staff'),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: st.active
                                                ? const Color(0xFF166534)
                                                : Colors.grey.shade700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${st.role}${st.phone.isNotEmpty ? " · ${st.phone}" : ""}',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.grey.shade700),
                                  ),
                                  if (st.upiOrBank.isNotEmpty)
                                    Text(
                                      st.upiOrBank,
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade600),
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${TemplateEngine.formatMoney(st.baseSalary)}/mo',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: primary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                                ),
                                if (pendAdv > 0)
                                  Text(
                                    'Adv: ${TemplateEngine.formatMoney(pendAdv)}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.amber.shade800,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () => _openStaffSheet(existing: st),
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: Text(s.t('edit'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () => _openAdvanceSheet(
                                staffList: staffList,
                                accounts: accounts,
                                preselectedStaff: st,
                              ),
                              icon: const Icon(Icons.payments_outlined, size: 15),
                              label: Text(s.t('record_advance'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
          ],
        ),
      ),
    );
  }

  Widget _buildAdvancesTab({
    required List<StaffModel> staffList,
    required List<StaffAdvanceModel> advances,
    required List<CashAccount> accounts,
    required Color primary,
    required DateFormat df,
    required AppStrings s,
  }) {
    final q = _advSearch.trim().toLowerCase();
    final activeAdv = advances.where((a) {
      if (a.isDeleted) return false;
      if (!_advDateFilter.matches(a.date)) return false;
      if (q.isNotEmpty) {
        final match = a.staffName.toLowerCase().contains(q) ||
            a.notes.toLowerCase().contains(q) ||
            a.paymentMode.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${s.t("tab_advances")} (${activeAdv.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  FilledButton.icon(
                    style: CompactButtonStyles.filled(primary),
                    onPressed: () => _openAdvanceSheet(
                      staffList: staffList,
                      accounts: accounts,
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(
                      s.t('record_advance'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: CompactSearchField(
                      controller: _advSearchCtrl,
                      hintText: s.t('search'),
                      hasText: _advSearch.isNotEmpty,
                      onChanged: (v) => setState(() => _advSearch = v),
                      onClear: () {
                        _advSearchCtrl.clear();
                        setState(() => _advSearch = '');
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  CompactDateFilterButton(
                    selection: _advDateFilter,
                    onChanged: (sel) => setState(() => _advDateFilter = sel),
                    s: s,
                    primaryColor: primary,
                    maxWidth: 130,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (activeAdv.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  children: [
                    Text(
                      _advDateFilter.isAll
                          ? s.t('no_advances_yet')
                          : s.t('no_records_for_date'),
                      style: TextStyle(
                          color: Colors.grey.shade600, fontSize: 12.5),
                    ),
                    CompactDateEmptyHint(
                      s: s,
                      selection: _advDateFilter,
                      primaryColor: primary,
                      onShowAllDates: () => setState(
                          () => _advDateFilter = DateFilterSelection.all),
                    ),
                  ],
                ),
              )
            else
              for (final adv in activeAdv)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: ListTile(
                    dense: true,
                    onTap: () => _openAdvanceSheet(
                      staffList: staffList,
                      accounts: accounts,
                      existing: adv,
                    ),
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: adv.isGiven
                          ? Colors.amber.shade50
                          : Colors.green.shade50,
                      child: Icon(
                        adv.isGiven
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 17,
                        color: adv.isGiven
                            ? Colors.amber.shade800
                            : const Color(0xFF16A34A),
                      ),
                    ),
                    title: Text(
                      '${adv.staffName} · ${adv.isGiven ? s.t("advance_given") : s.t("advance_recovered")}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    subtitle: Text(
                      '${df.format(adv.date)} · ${adv.linkToAccounts ? adv.paymentMode : "Unlinked"}${adv.notes.isNotEmpty ? " · ${adv.notes}" : ""}',
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      TemplateEngine.formatMoney(adv.amount),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: adv.isGiven
                            ? Colors.amber.shade900
                            : const Color(0xFF16A34A),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildPayrollTab({
    required List<StaffModel> staffList,
    required List<StaffSummary> staffSummaries,
    required Map<String, StaffModel> staffById,
    required List<PayrollRunModel> monthRuns,
    required List<CashAccount> accounts,
    required Color primary,
    required AppStrings s,
  }) {
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: Colors.black12),
              ),
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    IconButton(
                      style: CompactButtonStyles.iconBox(
                          borderColor: Colors.black12),
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        monthLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      style: CompactButtonStyles.iconBox(
                          borderColor: Colors.black12),
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: s.t('add_payroll_run'),
                      style: CompactButtonStyles.iconBox(
                          fg: primary, borderColor: primary),
                      onPressed: () => _openPayrollSheet(
                        staffList: staffList,
                        staffSummaries: staffSummaries,
                        accounts: accounts,
                      ),
                      icon: const Icon(Icons.add, size: 17),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      style: CompactButtonStyles.filled(primary),
                      onPressed: _busy
                          ? null
                          : () => _generateMonthPayroll(
                                staffList: staffList,
                                staffSummaries: staffSummaries,
                                existingRuns: monthRuns,
                              ),
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                      label: Text(
                        s.t('generate_month_payroll'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (monthRuns.isEmpty)
              _emptyBox(s.t('no_payroll_yet'))
            else
              for (final run in monthRuns)
                Builder(builder: (context) {
                  final staff = staffById[run.staffId];
                  return Container(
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        run.staffName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: run.isPaid
                                              ? const Color(0xFFDCFCE7)
                                              : Colors.orange.shade50,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          run.isPaid
                                              ? s.t('salary_status_paid')
                                              : s.t('salary_status_draft'),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: run.isPaid
                                                ? const Color(0xFF166534)
                                                : Colors.orange.shade900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Base ${TemplateEngine.formatMoney(run.baseSalary)}'
                                    '${run.overtimeBonus > 0 ? " + OT/Bonus ${TemplateEngine.formatMoney(run.overtimeBonus)}" : ""}'
                                    '${run.deductions > 0 ? " - Ded ${TemplateEngine.formatMoney(run.deductions)}" : ""}'
                                    '${run.advanceDeducted > 0 ? " - Adv ${TemplateEngine.formatMoney(run.advanceDeducted)}" : ""}',
                                    style: TextStyle(
                                        fontSize: 11.2,
                                        color: Colors.grey.shade700),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              TemplateEngine.formatMoney(run.netPayable),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: run.isPaid
                                    ? const Color(0xFF15803D)
                                    : primary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () => _openPayrollSheet(
                                staffList: staffList,
                                staffSummaries: staffSummaries,
                                accounts: accounts,
                                existing: run,
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: Text(s.t('edit'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                            if (!run.isPaid)
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF15803D),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () async {
                                  await widget.service.savePayrollRun(
                                    run.copyWith(
                                      status: 'paid',
                                      paidAt: DateTime.now(),
                                    ),
                                  );
                                  if (mounted) {
                                    UiHelpers.showFeedback(
                                        context, s.t('payroll_saved'));
                                  }
                                },
                                icon: const Icon(Icons.check_circle_outline,
                                    size: 15),
                                label: Text(s.t('mark_salary_paid'),
                                    style: const TextStyle(fontSize: 11.5)),
                              ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: _busy
                                  ? null
                                  : () => _exportPayslipPdf(run, staff,
                                      directDownload: true),
                              icon: const Icon(Icons.picture_as_pdf_outlined,
                                  size: 15),
                              label: Text(s.t('download_payslip_pdf'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact),
                              onPressed: () =>
                                  _sharePayslipWhatsApp(run, staff),
                              icon: const Icon(Icons.chat_outlined, size: 15),
                              label: Text(s.t('share_whatsapp_payslip'),
                                  style: const TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
          ],
        ),
      ),
    );
  }

  Widget _emptyBox(String msg) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Center(
        child: Text(msg,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5)),
      ),
    );
  }
}

class _KpiMini extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiMini({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade700),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
