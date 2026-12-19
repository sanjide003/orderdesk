import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/customer_model.dart';
import '../models/expansion_models.dart';
import '../models/order_model.dart';
import '../models/staff_models.dart';
import '../services/app_strings.dart';
import '../services/firestore_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';

class RoutesCommissionsScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final bool embedded;

  const RoutesCommissionsScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.orders,
    required this.s,
    this.embedded = false,
  });

  @override
  State<RoutesCommissionsScreen> createState() =>
      _RoutesCommissionsScreenState();
}

class _RoutesCommissionsScreenState extends State<RoutesCommissionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  String _selectedRouteId = '';
  String _selectedMonthKey = DateFormat('yyyy-MM').format(DateTime.now());

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCreateOrEditRouteDialog({
    DeliveryRouteModel? existing,
    required List<StaffModel> staffList,
    required List<BusinessUnitModel> units,
    required List<CustomerModel> customers,
  }) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final pctCtrl = TextEditingController(
      text: (existing?.commissionPercent ??
              widget.profile.defaultSalesCommissionPercent)
          .toStringAsFixed(1),
    );
    final perPackCtrl = TextEditingController(
      text: (existing?.perPackBonus ?? 0).toStringAsFixed(0),
    );
    String dayOfWeek = existing?.dayOfWeek ?? 'Daily';
    String staffId = existing?.assignedStaffId ??
        (staffList.isNotEmpty ? staffList.first.id : '');
    String unitId = existing?.assignedUnitId ?? '';
    final selectedCustIds = Set<String>.from(existing?.customerIds ?? const []);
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
                  existing == null ? s.t('new_route') : s.t('edit_route'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('route_name'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        decoration: InputDecoration(
                          labelText: s.t('route_code'),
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
                        initialValue: DeliveryRouteModel.scheduleDays
                                .contains(dayOfWeek)
                            ? dayOfWeek
                            : 'Daily',
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('route_day_label'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: DeliveryRouteModel.scheduleDays
                            .map((d) =>
                                DropdownMenuItem(value: d, child: Text(d)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setM(() => dayOfWeek = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: staffList.any((st) => st.id == staffId)
                            ? staffId
                            : '',
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.t('assigned_salesman'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: [
                          const DropdownMenuItem(
                              value: '', child: Text('Unassigned')),
                          ...staffList.map((st) => DropdownMenuItem(
                                value: st.id,
                                child: Text(st.name,
                                    overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (v) => setM(() => staffId = v ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: pctCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('commission_percent_label'),
                          suffixText: '%',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: perPackCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('per_pack_bonus_label'),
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
                if (units.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue:
                        units.any((u) => u.id == unitId) ? unitId : '',
                    isDense: true,
                    decoration: InputDecoration(
                      labelText: s.t('route_van_unit'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Head Office')),
                      ...units.map((u) => DropdownMenuItem(
                            value: u.id,
                            child: Text(u.name),
                          )),
                    ],
                    onChanged: (v) => setM(() => unitId = v ?? ''),
                  ),
                const SizedBox(height: 10),
                Text(
                  '${s.t('route_customers_stops')} (${selectedCustIds.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: customers.length,
                    itemBuilder: (_, idx) {
                      final c = customers[idx];
                      final checked = selectedCustIds.contains(c.id);
                      return CheckboxListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        value: checked,
                        title: Text(c.name,
                            style: const TextStyle(fontSize: 12.5)),
                        subtitle: Text(
                          '${c.phone}${c.district.isNotEmpty ? " · ${c.district}" : ""}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onChanged: (v) => setM(() {
                          if (v == true) {
                            selectedCustIds.add(c.id);
                          } else {
                            selectedCustIds.remove(c.id);
                          }
                        }),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: CompactButtonStyles.filled(primary),
                  onPressed: saving
                      ? null
                      : () async {
                          if (saving) return;
                          if (nameCtrl.text.trim().isEmpty) return;
                          if (existing != null) {
                            final ok = await UiHelpers.confirmDialog(
                              mCtx,
                              title: s.t('confirm_save'),
                              message: s.t('save_changes_q'),
                              confirmLabel: s.t('save'),
                              cancelLabel: s.t('cancel'),
                            );
                            if (!ok || saving) return;
                          }
                          setM(() => saving = true);
                          try {
                            final st = staffList
                                .where((e) => e.id == staffId)
                                .firstOrNull;
                            final u = units
                                .where((e) => e.id == unitId)
                                .firstOrNull;
                            final model = DeliveryRouteModel(
                              id: existing?.id ?? '',
                              name: nameCtrl.text.trim(),
                              code: codeCtrl.text.trim(),
                              dayOfWeek: dayOfWeek,
                              assignedStaffId: st?.id ?? '',
                              assignedStaffName: st?.name ?? '',
                              assignedStaffEmail:
                                  existing?.assignedStaffEmail ?? '',
                              assignedUnitId: u?.id ?? '',
                              assignedUnitName: u?.name ?? '',
                              customerIds: selectedCustIds.toList(),
                              commissionPercent:
                                  double.tryParse(pctCtrl.text.trim()) ?? 2.0,
                              perPackBonus:
                                  double.tryParse(perPackCtrl.text.trim()) ?? 0,
                              createdAt: existing?.createdAt ?? DateTime.now(),
                            );
                            await widget.service.saveDeliveryRoute(model);
                            if (mCtx.mounted) Navigator.pop(mCtx);
                            if (mounted) {
                              UiHelpers.showFeedback(
                                  context, s.t('route_saved'));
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
                      : const Icon(Icons.save, size: 17),
                  label: Text(s.t('save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    codeCtrl.dispose();
    pctCtrl.dispose();
    perPackCtrl.dispose();
  }

  Future<void> _openCollectPaymentDialog({
    required DeliveryRouteModel route,
    required CustomerModel customer,
    OrderModel? linkedOrder,
  }) async {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final cashCtrl = TextEditingController(
      text: linkedOrder != null && linkedOrder.balanceDue > 0
          ? linkedOrder.balanceDue.toStringAsFixed(0)
          : '',
    );
    final upiCtrl = TextEditingController();
    final chequeCtrl = TextEditingController();
    final utrCtrl = TextEditingController();
    final packsCtrl = TextEditingController(
      text: linkedOrder != null
          ? '${linkedOrder.items.fold<int>(0, (sum, i) => sum + i.quantity)}'
          : '0',
    );
    final notesCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setD) => AlertDialog(
          title: Text(
            '${s.t('collect_stop_payment')} · ${customer.name}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (linkedOrder != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Bill ${linkedOrder.displayInvoiceNumber} · Due ${TemplateEngine.formatMoney(linkedOrder.balanceDue)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                TextField(
                  controller: cashCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('cash_collected'),
                    prefixText: '₹',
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
                        controller: upiCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('upi_collected'),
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
                        controller: chequeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.t('cheque_collected'),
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
                TextField(
                  controller: utrCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: s.t('upi_utr_label'),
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
                        controller: packsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.t('packs_sold_count'),
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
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
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dCtx),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              style: CompactButtonStyles.filled(primary),
              onPressed: saving
                  ? null
                  : () async {
                      if (saving) return;
                      final cash = double.tryParse(cashCtrl.text.trim()) ?? 0;
                      final upi = double.tryParse(upiCtrl.text.trim()) ?? 0;
                      final chq = double.tryParse(chequeCtrl.text.trim()) ?? 0;
                      final packs = int.tryParse(packsCtrl.text.trim()) ?? 0;
                      final total = cash + upi + chq;
                      if (total <= 0 && packs <= 0) return;
                      setD(() => saving = true);
                      try {
                        final comm =
                            CommissionCalculationHelper.computeEntryCommission(
                          netCollectedAmount: total,
                          packsSold: packs,
                          commissionPercent: route.commissionPercent,
                          perPackBonus: route.perPackBonus,
                        );
                        final now = DateTime.now();
                        await widget.service.saveRouteCollection(
                          RouteCollectionEntry(
                            id: '',
                            routeId: route.id,
                            routeName: route.name,
                            staffId: route.assignedStaffId,
                            staffName: route.assignedStaffName,
                            staffEmail: route.assignedStaffEmail.isNotEmpty
                                ? route.assignedStaffEmail
                                : (FirebaseAuth.instance.currentUser?.email ??
                                    ''),
                            customerId: customer.id,
                            customerName: customer.name,
                            customerPhone: customer.phone,
                            orderId: linkedOrder?.id ?? '',
                            invoiceNumber:
                                linkedOrder?.displayInvoiceNumber ?? '',
                            collectedCash: cash,
                            collectedUpi: upi,
                            collectedCheque: chq,
                            upiUtrRef: utrCtrl.text.trim().toUpperCase(),
                            packsSold: packs,
                            commissionEarned: comm,
                            date: now,
                            notes: notesCtrl.text.trim(),
                            createdAt: now,
                          ),
                        );
                        if (dCtx.mounted) Navigator.pop(dCtx);
                        if (mounted) {
                          UiHelpers.showFeedback(
                              context, s.t('route_collection_saved'));
                        }
                      } catch (_) {
                        if (dCtx.mounted) setD(() => saving = false);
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
          ],
        ),
      ),
    );
    cashCtrl.dispose();
    upiCtrl.dispose();
    chequeCtrl.dispose();
    utrCtrl.dispose();
    packsCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _openCashHandoverDialog({
    required DeliveryRouteModel route,
    required List<RouteCollectionEntry> unsettled,
    required List<CashAccount> accounts,
  }) async {
    final s = widget.s;
    final totalCash = unsettled.fold<double>(0, (sum, e) => sum + e.collectedCash);
    if (totalCash <= 0 || accounts.isEmpty) return;
    String accId = accounts.first.id;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setD) => AlertDialog(
          title: Text(
            s.t('cash_handover_title'),
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${route.name} (${route.assignedStaffName})',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                '${s.t('cash_to_handover')}: ${TemplateEngine.formatMoney(totalCash)} (${unsettled.length} stops)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: Colors.green.shade800,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: accId,
                isDense: true,
                decoration: InputDecoration(
                  labelText: s.t('deposit_to_account'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                items: accounts
                    .map((a) =>
                        DropdownMenuItem(value: a.id, child: Text(a.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setD(() => accId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: Text(s.t('confirm_handover_btn')),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await widget.service.settleRouteCashHandover(
        entries: unsettled,
        targetAccountId: accId,
        routeName: route.name,
        staffName: route.assignedStaffName,
      );
      if (mounted) {
        UiHelpers.showFeedback(context, s.t('handover_settled_ok'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);

    return Scaffold(
      backgroundColor:
          widget.embedded ? Colors.transparent : const Color(0xFFF4F7F6),
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(s.t('tile_routes_commissions')),
              backgroundColor: primary,
              foregroundColor: Colors.white,
            ),
      body: StreamBuilder<List<DeliveryRouteModel>>(
        stream: widget.service.watchDeliveryRoutes(),
        builder: (context, routeSnap) {
          final routes = routeSnap.data ?? const <DeliveryRouteModel>[];
          return StreamBuilder<List<RouteCollectionEntry>>(
            stream: widget.service.watchRouteCollections(),
            builder: (context, colSnap) {
              final collections =
                  colSnap.data ?? const <RouteCollectionEntry>[];
              return StreamBuilder<List<CustomerModel>>(
                stream: widget.service.watchCustomers(),
                builder: (context, custSnap) {
                  final customers = custSnap.data ?? const <CustomerModel>[];
                  return StreamBuilder<List<StaffModel>>(
                    stream: widget.service.watchStaff(),
                    builder: (context, staffSnap) {
                      final staffList = staffSnap.data ?? const <StaffModel>[];
                      return StreamBuilder<List<BusinessUnitModel>>(
                        stream: widget.service.watchBusinessUnits(),
                        builder: (context, unitSnap) {
                          final units =
                              unitSnap.data ?? const <BusinessUnitModel>[];
                          return StreamBuilder<List<CashAccount>>(
                            stream: widget.service.watchCashAccounts(),
                            builder: (context, accSnap) {
                              final accounts = accSnap.data ??
                                  CashAccount.defaultAccounts();

                              if (routes.isNotEmpty &&
                                  (_selectedRouteId.isEmpty ||
                                      !routes.any(
                                          (r) => r.id == _selectedRouteId))) {
                                final myEmail = FirebaseAuth
                                        .instance.currentUser?.email
                                        ?.toLowerCase() ??
                                    '';
                                final mine = routes.where((r) =>
                                    r.assignedStaffEmail.toLowerCase() ==
                                    myEmail);
                                _selectedRouteId = mine.isNotEmpty
                                    ? mine.first.id
                                    : routes.first.id;
                              }

                              return Column(
                                children: [
                                  Container(
                                    color: Colors.white,
                                    child: TabBar(
                                      controller: _tabCtrl,
                                      labelColor: primary,
                                      unselectedLabelColor:
                                          Colors.grey.shade700,
                                      indicatorColor: primary,
                                      labelStyle: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      tabs: [
                                        Tab(text: s.t('tab_route_collections')),
                                        Tab(text: s.t('tab_routes_setup')),
                                        Tab(
                                            text:
                                                s.t('tab_commissions_payroll')),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      controller: _tabCtrl,
                                      children: [
                                        _buildCollectionsTab(
                                          routes: routes,
                                          collections: collections,
                                          customers: customers,
                                          accounts: accounts,
                                          primary: primary,
                                        ),
                                        _buildRoutesSetupTab(
                                          routes: routes,
                                          staffList: staffList,
                                          units: units,
                                          customers: customers,
                                          primary: primary,
                                        ),
                                        _buildCommissionsTab(
                                          collections: collections,
                                          staffList: staffList,
                                          primary: primary,
                                        ),
                                      ],
                                    ),
                                  ),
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
            },
          );
        },
      ),
    );
  }

  Widget _buildCollectionsTab({
    required List<DeliveryRouteModel> routes,
    required List<RouteCollectionEntry> collections,
    required List<CustomerModel> customers,
    required List<CashAccount> accounts,
    required Color primary,
  }) {
    final s = widget.s;
    final activeRoute = routes.isEmpty
        ? null
        : routes.firstWhere(
            (r) => r.id == _selectedRouteId,
            orElse: () => routes.first,
          );
    final routeCustomers = activeRoute == null
        ? const <CustomerModel>[]
        : customers.where((c) => activeRoute.customerIds.contains(c.id)).toList();

    final routeCollections = activeRoute == null
        ? const <RouteCollectionEntry>[]
        : collections.where((e) => e.routeId == activeRoute.id).toList();
    final unsettledCashEntries = routeCollections
        .where((e) => !e.handoverSettled && e.collectedCash > 0)
        .toList();
    final pendingHandoverCash =
        unsettledCashEntries.fold<double>(0, (sum, e) => sum + e.collectedCash);

    return Column(
      children: [
        CompactHeaderBar(
          line1Left: activeRoute == null
              ? Text(s.t('no_routes_yet'),
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700))
              : DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: activeRoute.id,
                    isDense: true,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                    items: routes
                        .map((r) => DropdownMenuItem(
                              value: r.id,
                              child: Text('${r.name} (${r.dayOfWeek})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedRouteId = v);
                    },
                  ),
                ),
          line1Trailing: [
            if (activeRoute != null && pendingHandoverCash > 0)
              FilledButton.tonalIcon(
                style: CompactButtonStyles.filledTonal(primary),
                onPressed: () => _openCashHandoverDialog(
                  route: activeRoute,
                  unsettled: unsettledCashEntries,
                  accounts: accounts,
                ),
                icon: const Icon(Icons.account_balance_wallet_outlined,
                    size: 16),
                label: Text(
                    '${s.t('handover_cash_btn')} ₹${pendingHandoverCash.toStringAsFixed(0)}'),
              ),
          ],
        ),
        Expanded(
          child: activeRoute == null
              ? Center(
                  child: Text(
                    s.t('no_routes_yet'),
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Text(
                      '${s.t('route_customers_stops')} (${routeCustomers.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    if (routeCustomers.isEmpty)
                      Text(
                        s.t('assign_customers_to_route_hint'),
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600),
                      )
                    else
                      ...routeCustomers.map((c) {
                        final unpaidOrder = widget.orders
                            .where((o) =>
                                !o.isDeleted &&
                                o.balanceDue > 0.01 &&
                                (o.phone == c.phone ||
                                    o.customerName.trim().toLowerCase() ==
                                        c.name.trim().toLowerCase()))
                            .firstOrNull;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13),
                                    ),
                                    Text(
                                      '${c.phone}${c.district.isNotEmpty ? " · ${c.district}" : ""}',
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade600),
                                    ),
                                    if (unpaidOrder != null)
                                      Text(
                                        'Due ${unpaidOrder.displayInvoiceNumber}: ₹${unpaidOrder.balanceDue.toStringAsFixed(0)}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.red.shade700,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              FilledButton.icon(
                                style: CompactButtonStyles.filled(primary),
                                onPressed: () => _openCollectPaymentDialog(
                                  route: activeRoute,
                                  customer: c,
                                  linkedOrder: unpaidOrder,
                                ),
                                icon: const Icon(Icons.payments_outlined,
                                    size: 16),
                                label: Text(s.t('collect_btn')),
                              ),
                            ],
                          ),
                        );
                      }),
                    if (routeCollections.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        s.t('recent_route_collections'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      ...routeCollections.take(20).map((e) => Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.black12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.customerName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5),
                                      ),
                                      Text(
                                        [
                                          if (e.collectedCash > 0)
                                            'Cash ₹${e.collectedCash.toStringAsFixed(0)}',
                                          if (e.collectedUpi > 0)
                                            'UPI ₹${e.collectedUpi.toStringAsFixed(0)}',
                                          if (e.collectedCheque > 0)
                                            'Chq ₹${e.collectedCheque.toStringAsFixed(0)}',
                                          if (e.commissionEarned > 0)
                                            'Comm ₹${e.commissionEarned.toStringAsFixed(0)}',
                                        ].join(' · '),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: e.handoverSettled
                                        ? Colors.green.shade50
                                        : Colors.orange.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    e.handoverSettled
                                        ? s.t('settled_badge')
                                        : s.t('open_badge'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: e.handoverSettled
                                          ? Colors.green.shade800
                                          : Colors.orange.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildRoutesSetupTab({
    required List<DeliveryRouteModel> routes,
    required List<StaffModel> staffList,
    required List<BusinessUnitModel> units,
    required List<CustomerModel> customers,
    required Color primary,
  }) {
    final s = widget.s;
    return Column(
      children: [
        CompactHeaderBar(
          line1Left: Text(
            '${routes.length} ${s.t('routes_count_label')}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
          line1Trailing: [
            FilledButton.icon(
              style: CompactButtonStyles.filled(primary),
              onPressed: () => _openCreateOrEditRouteDialog(
                staffList: staffList,
                units: units,
                customers: customers,
              ),
              icon: const Icon(Icons.add, size: 17),
              label: Text(s.t('new_route')),
            ),
          ],
        ),
        Expanded(
          child: routes.isEmpty
              ? Center(
                  child: Text(
                    s.t('no_routes_yet'),
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: routes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final r = routes[idx];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.name}${r.code.isNotEmpty ? " (${r.code})" : ""}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5),
                                ),
                                Text(
                                  '${r.dayOfWeek} · ${r.assignedStaffName.isNotEmpty ? r.assignedStaffName : "Unassigned"} · ${r.customerIds.length} stops',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade700),
                                ),
                                Text(
                                  'Comm: ${r.commissionPercent.toStringAsFixed(1)}%${r.perPackBonus > 0 ? " + ₹${r.perPackBonus.toStringAsFixed(0)}/pack" : ""}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: primary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _openCreateOrEditRouteDialog(
                              existing: r,
                              staffList: staffList,
                              units: units,
                              customers: customers,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: Colors.red),
                            onPressed: () async {
                              final ok = await UiHelpers.confirmDialog(
                                context,
                                title: s.t('confirm_delete'),
                                message: 'Remove route "${r.name}"?',
                                confirmLabel: s.t('delete'),
                                cancelLabel: s.t('cancel'),
                                isDestructive: true,
                              );
                              if (!ok) return;
                              await widget.service.softDeleteDeliveryRoute(r.id);
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCommissionsTab({
    required List<RouteCollectionEntry> collections,
    required List<StaffModel> staffList,
    required Color primary,
  }) {
    final s = widget.s;
    final monthCollections = collections.where((e) {
      final mk = DateFormat('yyyy-MM').format(e.date);
      return mk == _selectedMonthKey;
    }).toList();

    final summaryByStaff = <String, ({double collected, int packs, double commission, String staffName})>{};
    for (final e in monthCollections) {
      final key = e.staffId.isNotEmpty ? e.staffId : e.staffName;
      if (key.trim().isEmpty) continue;
      final prev = summaryByStaff[key];
      summaryByStaff[key] = (
        collected: (prev?.collected ?? 0) + e.totalCollected,
        packs: (prev?.packs ?? 0) + e.packsSold,
        commission: (prev?.commission ?? 0) + e.commissionEarned,
        staffName: e.staffName.isNotEmpty ? e.staffName : key,
      );
    }

    return Column(
      children: [
        CompactHeaderBar(
          line1Left: Text(
            '${s.t('commission_month_label')}: $_selectedMonthKey',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          line1Trailing: [
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2023),
                  lastDate: DateTime(2035),
                );
                if (picked != null && mounted) {
                  setState(() {
                    _selectedMonthKey = DateFormat('yyyy-MM').format(picked);
                  });
                }
              },
              icon: const Icon(Icons.calendar_month_outlined, size: 16),
              label: Text(s.t('change_month')),
            ),
          ],
        ),
        Expanded(
          child: summaryByStaff.isEmpty
              ? Center(
                  child: Text(
                    s.t('no_commissions_month'),
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: summaryByStaff.entries.map((entry) {
                    final st = staffList
                        .where((e) => e.id == entry.key)
                        .firstOrNull;
                    final data = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.black12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  data.staffName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14),
                                ),
                                Text(
                                  '${s.t('total_collected')}: ${TemplateEngine.formatMoney(data.collected)} · ${data.packs} pcs',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade700),
                                ),
                                Text(
                                  '${s.t('earned_commission')}: ${TemplateEngine.formatMoney(data.commission)}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (st != null && data.commission > 0)
                            FilledButton.tonalIcon(
                              style: CompactButtonStyles.filledTonal(primary),
                              onPressed: () async {
                                await widget.service.postCommissionToPayroll(
                                  staff: st,
                                  monthKey: _selectedMonthKey,
                                  commissionAmount: data.commission,
                                );
                                if (mounted) {
                                  UiHelpers.showFeedback(context,
                                      s.t('commission_posted_payroll'));
                                }
                              },
                              icon: const Icon(Icons.badge_outlined, size: 16),
                              label: Text(s.t('post_to_payroll')),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }
}
