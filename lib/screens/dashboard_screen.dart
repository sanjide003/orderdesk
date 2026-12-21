import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../services/app_strings.dart';
import '../services/app_version_service.dart';
import '../services/firestore_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/update_dialog.dart';

class DashboardScreen extends StatefulWidget {
  final FirestoreService? service;
  final BusinessProfile profile;
  final List<OrderModel> orders;
  final AppStrings s;
  final void Function(int tabIndex) onNavigateTab;
  final VoidCallback onOpenBills;
  final VoidCallback onOpenProducts;
  final VoidCallback onOpenCustomers;
  final VoidCallback onOpenBulkWhatsApp;
  final VoidCallback onOpenMessageHistory;
  final VoidCallback onOpenBin;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenIncomeExpense;
  final VoidCallback onOpenCashBank;
  final VoidCallback onOpenGstReports;
  final VoidCallback onOpenErpPlan;
  final VoidCallback onOpenPurchases;
  final VoidCallback onOpenRawMaterials;
  final VoidCallback onOpenProduction;
  final VoidCallback onOpenStockLedger;
  final VoidCallback onOpenStaffPayroll;
  final VoidCallback? onOpenQuotationsReturns;
  final VoidCallback? onOpenGovernance;
  final VoidCallback? onOpenAnalyticsBackup;
  final VoidCallback? onOpenBranchTransfers;
  final VoidCallback? onOpenRoutesCommissions;
  final String currentRole;
  final void Function(String keyId)? onTogglePin;

  const DashboardScreen({
    super.key,
    this.service,
    required this.profile,
    required this.orders,
    required this.s,
    required this.onNavigateTab,
    required this.onOpenBills,
    required this.onOpenProducts,
    required this.onOpenCustomers,
    required this.onOpenBulkWhatsApp,
    required this.onOpenMessageHistory,
    required this.onOpenBin,
    required this.onOpenSettings,
    required this.onOpenIncomeExpense,
    required this.onOpenCashBank,
    required this.onOpenGstReports,
    required this.onOpenErpPlan,
    required this.onOpenPurchases,
    required this.onOpenRawMaterials,
    required this.onOpenProduction,
    required this.onOpenStockLedger,
    required this.onOpenStaffPayroll,
    this.onOpenQuotationsReturns,
    this.onOpenGovernance,
    this.onOpenAnalyticsBackup,
    this.onOpenBranchTransfers,
    this.onOpenRoutesCommissions,
    this.currentRole = 'owner',
    this.onTogglePin,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  InstalledAppVersion _installed = const InstalledAppVersion(
    version: AppVersionService.fallbackVersion,
    buildNumber: AppVersionService.fallbackBuildNumber,
  );
  AppVersionInfo? _latestInfo;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _checkVersion(showFeedback: false);
  }

  Future<void> _checkVersion({bool showFeedback = true}) async {
    setState(() => _checking = true);
    final installed = await AppVersionService.getInstalledVersion();
    await AppVersionService.cleanupStaleApks(
      installedBuildNumber: installed.buildNumber,
    );
    final info = await AppVersionService.fetchLatest();
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _latestInfo = info;
      _checking = false;
    });
    if (showFeedback) {
      if (info == null) {
        UiHelpers.showFeedback(context, widget.s.t('update_check_failed'),
            isError: true);
      } else if (AppVersionService.isRemoteNewer(info, installed)) {
        _openUpdateDialog(Color(widget.profile.primaryColorHex));
      } else {
        UiHelpers.showFeedback(
          context,
          '${widget.s.t('up_to_date')} (v${installed.version})',
        );
      }
    }
  }

  void _openUpdateDialog(Color primary) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(
        s: widget.s,
        installed: _installed,
        latest: _latestInfo,
        primaryColor: primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final orders = widget.orders;
    final primary = Color(widget.profile.primaryColorHex);
    final now = DateTime.now();

    final todayCount = orders
        .where((o) =>
            o.createdAt.year == now.year &&
            o.createdAt.month == now.month &&
            o.createdAt.day == now.day)
        .length;
    final pendingPay = orders.where((o) => o.isPaymentPending).length;
    final toDispatch = orders
        .where((o) =>
            o.status == 'New Inquiry' ||
            o.status == 'Address Received' ||
            o.status == 'Confirmed')
        .length;
    final revenue = orders.fold<double>(
        0, (sum, o) => sum + o.effectivePaidAmount);

    final hasUpdate = _latestInfo != null &&
        AppVersionService.isRemoteNewer(_latestInfo!, _installed);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;

        final headerCard = Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [primary, primary.withValues(alpha: 0.85)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              BusinessLogoAvatar(
                profile: widget.profile,
                size: isWide ? 54 : 46,
                radius: 12,
                backgroundColor: Colors.white,
                padding: const EdgeInsets.all(4),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.profile.brandName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (widget.profile.tagline.isNotEmpty)
                      Text(
                        widget.profile.tagline,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11.5),
                      ),
                    if (!isWide) ...[
                      const SizedBox(height: 8),
                      Text(s.t('total_revenue'),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11)),
                      Text(
                        TemplateEngine.formatMoney(revenue),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!isWide)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _MiniBadge(label: s.t('today_orders'), count: todayCount),
                    const SizedBox(height: 6),
                    _MiniBadge(label: s.t('pending_pay'), count: pendingPay),
                  ],
                )
              else if (RolePermissionMatrix.canAccessTab(
                  widget.currentRole, 'new_order'))
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: primary,
                    minimumSize: const Size(0, 34),
                    maximumSize: const Size.fromHeight(35),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => widget.onNavigateTab(2),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: Text(
                    s.t('nav_new_order'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        );

        final kpiStrip = Row(
          children: [
            Expanded(
              child: _KpiBox(
                label: s.t('total_revenue'),
                value: TemplateEngine.formatMoney(revenue),
                color: primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiBox(
                label: s.t('today_orders'),
                value: '$todayCount',
                color: Colors.blue.shade700,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiBox(
                label: s.t('pending_pay'),
                value: '$pendingPay',
                color: Colors.amber.shade800,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiBox(
                label: s.t('to_dispatch'),
                value: '$toDispatch',
                color: Colors.green.shade700,
              ),
            ),
          ],
        );

        final recurringBanner = (widget.service != null &&
                RolePermissionMatrix.canAccessTab(
                    widget.currentRole, 'income_expense'))
            ? StreamBuilder<List<RecurringExpenseModel>>(
                stream: widget.service!.watchRecurringExpenses(),
                builder: (context, recSnap) {
                  final nowDt = DateTime.now();
                  final dueItems = (recSnap.data ?? [])
                      .where((r) => r.isDueOrUpcoming(nowDt))
                      .toList();
                  if (dueItems.isEmpty) return const SizedBox.shrink();
                  final hasOverdue = dueItems.any((r) => r.isOverdue(nowDt));
                  final first = dueItems.first;
                  final totalDueAmt = dueItems.fold<double>(
                      0, (sum, r) => sum + r.amount);
                  final accent = hasOverdue
                      ? Colors.red.shade700
                      : Colors.orange.shade800;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      onTap: widget.onOpenIncomeExpense,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: hasOverdue
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: accent.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.notifications_active_outlined,
                                color: accent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${s.t("recurring_due_banner")} (${dueItems.length})',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${first.title} · ${DateFormat("dd MMM").format(first.nextDueDate)} · ${TemplateEngine.formatMoney(totalDueAmt)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.grey.shade800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: accent),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )
            : const SizedBox.shrink();

        final pendingOutletOrders = RolePermissionMatrix.canApproveOutletOrders(
                widget.currentRole)
            ? orders.where((o) => o.isPendingApproval).toList()
            : const <OrderModel>[];
        final pendingOutletTotal = pendingOutletOrders.fold<double>(
            0, (sum, o) => sum + o.totalAmount);
        final pendingApprovalBanner = pendingOutletOrders.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () => widget.onNavigateTab(3),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.shade800.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.amber.shade700.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.storefront_rounded,
                            color: Colors.amber.shade900,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${s.t("pending_outlet_approvals")} (${pendingOutletOrders.length})',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${pendingOutletOrders.first.unitName.isNotEmpty ? pendingOutletOrders.first.unitName : pendingOutletOrders.first.customerName} · ${TemplateEngine.formatMoney(pendingOutletTotal)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade800,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.amber.shade900,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink();

        final recentOrdersSection = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            pendingApprovalBanner,
            recurringBanner,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.t('recent_orders'),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800)),
                InkWell(
                  onTap: () => widget.onNavigateTab(3),
                  child: Text(s.t('view_all'),
                      style: TextStyle(
                          fontSize: 12,
                          color: primary,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (orders.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                child: Center(
                  child: Text(s.t('no_orders_yet'),
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                ),
              )
            else if (isWide)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: orders.length > 6 ? 6 : orders.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final o = orders[i];
                    return ListTile(
                      dense: true,
                      onTap: () => widget.onNavigateTab(3),
                      title: Text(
                        '${o.customerName}  ·  ${o.phone}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        o.itemsSummary.isEmpty
                            ? '${o.status} · ${o.paymentStatus}'
                            : '${o.itemsSummary} · ${o.status} · ${o.paymentStatus}',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            TemplateEngine.formatMoney(o.totalAmount),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: primary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                          Text(
                            DateFormat('dd MMM').format(o.createdAt),
                            style: TextStyle(
                                fontSize: 10.5, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              )
            else
              SizedBox(
                height: 88,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: orders.length > 10 ? 10 : orders.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final o = orders[i];
                    return InkWell(
                      onTap: () => widget.onNavigateTab(3),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 195,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    o.customerName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  TemplateEngine.formatMoney(o.totalAmount),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: primary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ]),
                                ),
                              ],
                            ),
                            Text(
                              o.itemsSummary.isEmpty
                                  ? o.phone
                                  : o.itemsSummary,
                              style: TextStyle(
                                  fontSize: 11, color: Colors.grey.shade600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${o.status} · ${o.paymentStatus}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(DateFormat('dd MMM').format(o.createdAt),
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey.shade500)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );

        final salesModules = [
          _DashboardModuleDef(
            keyId: 'mobile_pos',
            icon: Icons.point_of_sale_rounded,
            color: primary,
            title: s.t('tile_mobile_pos'),
            onTap: () => widget.onNavigateTab(23),
          ),
          _DashboardModuleDef(
            keyId: 'new_order',
            icon: Icons.add_shopping_cart_rounded,
            color: primary,
            title: s.t('tile_new_order'),
            onTap: () => widget.onNavigateTab(2),
          ),
          _DashboardModuleDef(
            keyId: 'orders',
            icon: Icons.receipt_long_rounded,
            color: Colors.blue.shade700,
            title: s.t('tile_sale_invoice'),
            onTap: () => widget.onNavigateTab(3),
          ),
          _DashboardModuleDef(
            keyId: 'payment_in',
            icon: Icons.south_west_rounded,
            color: const Color(0xFF15803D),
            title: s.t('tile_payment_in'),
            onTap: () => widget.onNavigateTab(27),
          ),
          _DashboardModuleDef(
            keyId: 'sale_return',
            icon: Icons.assignment_return_rounded,
            color: Colors.deepOrange.shade600,
            title: s.t('tile_sale_return'),
            onTap: () => widget.onNavigateTab(28),
          ),
          _DashboardModuleDef(
            keyId: 'quotations_returns',
            icon: Icons.request_quote_rounded,
            color: Colors.teal.shade700,
            title: s.t('tile_estimate_quotation'),
            onTap: widget.onOpenQuotationsReturns ??
                () => widget.onNavigateTab(20),
          ),
          _DashboardModuleDef(
            keyId: 'proforma_invoice',
            icon: Icons.description_rounded,
            color: Colors.indigo.shade600,
            title: s.t('tile_proforma_invoice'),
            onTap: () => widget.onNavigateTab(24),
          ),
          _DashboardModuleDef(
            keyId: 'sale_order',
            icon: Icons.shopping_cart_checkout_rounded,
            color: Colors.cyan.shade700,
            title: s.t('tile_sale_order'),
            onTap: () => widget.onNavigateTab(25),
          ),
          _DashboardModuleDef(
            keyId: 'delivery_challan',
            icon: Icons.local_shipping_rounded,
            color: Colors.blueGrey.shade700,
            title: s.t('tile_delivery_challan'),
            onTap: () => widget.onNavigateTab(26),
          ),
          _DashboardModuleDef(
            keyId: 'customer_ledger',
            icon: Icons.menu_book_rounded,
            color: Colors.indigo.shade800,
            title: s.t('tile_customer_ledger'),
            onTap: () => widget.onNavigateTab(29),
          ),
          _DashboardModuleDef(
            keyId: 'bills',
            icon: Icons.picture_as_pdf_rounded,
            color: const Color(0xFFEA580C),
            title: s.t('tile_bills_print'),
            onTap: widget.onOpenBills,
          ),
          _DashboardModuleDef(
            keyId: 'routes_commissions',
            icon: Icons.route_rounded,
            color: Colors.teal.shade800,
            title: s.t('tile_routes_commissions'),
            onTap: widget.onOpenRoutesCommissions ??
                () => widget.onNavigateTab(35),
          ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final purchaseModules = [
          _DashboardModuleDef(
            keyId: 'purchases',
            icon: Icons.shopping_bag_rounded,
            color: Colors.deepOrange.shade700,
            title: s.t('tile_purchase_bills'),
            onTap: widget.onOpenPurchases,
          ),
          _DashboardModuleDef(
            keyId: 'payment_out',
            icon: Icons.north_east_rounded,
            color: Colors.red.shade700,
            title: s.t('tile_payment_out'),
            onTap: () => widget.onNavigateTab(31),
          ),
          _DashboardModuleDef(
            keyId: 'purchase_return',
            icon: Icons.keyboard_return_rounded,
            color: Colors.amber.shade800,
            title: s.t('tile_purchase_return'),
            onTap: () => widget.onNavigateTab(32),
          ),
          _DashboardModuleDef(
            keyId: 'purchase_order',
            icon: Icons.assignment_rounded,
            color: Colors.brown.shade700,
            title: s.t('tile_purchase_order'),
            onTap: () => widget.onNavigateTab(30),
          ),
          _DashboardModuleDef(
            keyId: 'supplier_ledger',
            icon: Icons.account_balance_wallet_rounded,
            color: Colors.blueGrey.shade800,
            title: s.t('tile_supplier_ledger'),
            onTap: () => widget.onNavigateTab(33),
          ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final inventoryMfgModules = [
          _DashboardModuleDef(
            keyId: 'products',
            icon: Icons.inventory_2_rounded,
            color: Colors.amber.shade800,
            title: s.t('tile_products'),
            onTap: widget.onOpenProducts,
          ),
          _DashboardModuleDef(
            keyId: 'raw_materials',
            icon: Icons.grain_rounded,
            color: Colors.brown.shade700,
            title: s.t('tile_raw_materials'),
            onTap: widget.onOpenRawMaterials,
          ),
          _DashboardModuleDef(
            keyId: 'production',
            icon: Icons.precision_manufacturing_rounded,
            color: Colors.cyan.shade800,
            title: s.t('tile_production_batch'),
            onTap: widget.onOpenProduction,
          ),
          _DashboardModuleDef(
            keyId: 'stock_ledger',
            icon: Icons.warehouse_rounded,
            color: Colors.teal.shade700,
            title: s.t('tile_stock_ledger'),
            onTap: widget.onOpenStockLedger,
          ),
          _DashboardModuleDef(
            keyId: 'branch_transfers',
            icon: Icons.compare_arrows_rounded,
            color: Colors.indigo.shade700,
            title: s.t('tile_branch_transfers'),
            onTap: widget.onOpenBranchTransfers ??
                () => widget.onNavigateTab(34),
          ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final accountsGstModules = [
          _DashboardModuleDef(
            keyId: 'income_expense',
            icon: Icons.account_balance_wallet_rounded,
            color: const Color(0xFF047857),
            title: s.t('tile_income_expense'),
            onTap: widget.onOpenIncomeExpense,
          ),
          _DashboardModuleDef(
            keyId: 'cash_bank',
            icon: Icons.account_balance_rounded,
            color: Colors.blue.shade800,
            title: s.t('tile_cash_bank'),
            onTap: widget.onOpenCashBank,
          ),
          _DashboardModuleDef(
            keyId: 'staff_payroll',
            icon: Icons.badge_rounded,
            color: Colors.purple.shade700,
            title: s.t('tile_staff_payroll'),
            onTap: widget.onOpenStaffPayroll,
          ),
          _DashboardModuleDef(
            keyId: 'gst_reports',
            icon: Icons.assessment_rounded,
            color: Colors.indigo.shade800,
            title: s.t('tile_gst_reports'),
            onTap: widget.onOpenGstReports,
          ),
          if (widget.onOpenAnalyticsBackup != null)
            _DashboardModuleDef(
              keyId: 'analytics_backup',
              icon: Icons.insights_rounded,
              color: Colors.teal.shade800,
              title: s.t('tile_analytics_backup'),
              onTap: widget.onOpenAnalyticsBackup!,
            ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final customersWaModules = [
          _DashboardModuleDef(
            keyId: 'customers',
            icon: Icons.people_alt_rounded,
            color: Colors.indigo.shade700,
            title: s.t('tile_customers'),
            onTap: widget.onOpenCustomers,
          ),
          _DashboardModuleDef(
            keyId: 'templates',
            icon: Icons.format_list_numbered_rounded,
            color: const Color(0xFF16A34A),
            title: s.t('tile_templates'),
            onTap: () => widget.onNavigateTab(1),
          ),
          _DashboardModuleDef(
            keyId: 'bulk_whatsapp',
            icon: Icons.campaign_rounded,
            color: const Color(0xFF0D9488),
            title: s.t('tile_bulk_whatsapp'),
            onTap: widget.onOpenBulkWhatsApp,
          ),
          _DashboardModuleDef(
            keyId: 'message_logs',
            icon: Icons.history_rounded,
            color: Colors.deepPurple.shade600,
            title: s.t('tile_message_logs'),
            onTap: widget.onOpenMessageHistory,
          ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final systemModules = [
          _DashboardModuleDef(
            keyId: 'erp_plan',
            icon: Icons.menu_book_rounded,
            color: primary,
            title: s.t('tile_erp_plan'),
            onTap: widget.onOpenErpPlan,
          ),
          if (widget.onOpenGovernance != null)
            _DashboardModuleDef(
              keyId: 'governance',
              icon: Icons.admin_panel_settings_rounded,
              color: Colors.indigo.shade700,
              title: s.t('tile_governance'),
              onTap: widget.onOpenGovernance!,
            ),
          _DashboardModuleDef(
            keyId: 'settings',
            icon: Icons.tune_rounded,
            color: Colors.blueGrey.shade700,
            title: s.t('tile_business_app'),
            onTap: widget.onOpenSettings,
          ),
          _DashboardModuleDef(
            keyId: 'bin',
            icon: Icons.delete_sweep_rounded,
            color: Colors.red.shade700,
            title: s.t('tile_bin'),
            onTap: widget.onOpenBin,
          ),
        ]
            .where((m) =>
                RolePermissionMatrix.canAccessTab(widget.currentRole, m.keyId))
            .toList();

        final allModulesMap = <String, _DashboardModuleDef>{
          for (final m in [
            ...salesModules,
            ...purchaseModules,
            ...inventoryMfgModules,
            ...accountsGstModules,
            ...customersWaModules,
            ...systemModules,
          ])
            m.keyId: m,
        };

        final pinnedKeys = widget.profile.pinnedTabs;
        final pinnedSet = pinnedKeys.toSet();
        final pinnedModules = pinnedKeys
            .map((k) => allModulesMap[k])
            .whereType<_DashboardModuleDef>()
            .toList();

        Widget buildModuleTile(_DashboardModuleDef m) {
          final isPinned = pinnedSet.contains(m.keyId);
          return _ModuleTile(
            icon: m.icon,
            color: m.color,
            title: m.title,
            onTap: m.onTap,
            isPinned: isPinned,
            pinTooltip: isPinned ? s.t('unpin_item') : s.t('pin_item'),
            onTogglePin: widget.onTogglePin == null
                ? null
                : () => widget.onTogglePin!(m.keyId),
          );
        }

        Widget workspaceSection(String subHeading, List<Widget> tiles) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6, top: 2),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 12,
                      decoration: BoxDecoration(
                        color: primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      subHeading,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
                childAspectRatio: isWide ? 1.12 : 0.88,
                children: tiles,
              ),
            ],
          );
        }

        final desktopPinnedWorkspace = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.push_pin_rounded, size: 15, color: primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.t('pinned_workspace'),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
                if (pinnedModules.isNotEmpty)
                  Text(
                    '${pinnedModules.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (pinnedModules.isEmpty)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  children: [
                    Icon(Icons.push_pin_outlined,
                        size: 24, color: Colors.grey.shade400),
                    const SizedBox(height: 8),
                    Text(
                      s.t('pinned_empty_hint'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              )
            else
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.32,
                children: pinnedModules.map(buildModuleTile).toList(),
              ),
          ],
        );

        final modulesGrid = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('all_modules'),
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (pinnedModules.isNotEmpty) ...[
              workspaceSection(
                s.t('sidebar_pinned'),
                pinnedModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (salesModules.isNotEmpty) ...[
              workspaceSection(
                s.t('ws_sale_suite'),
                salesModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (purchaseModules.isNotEmpty) ...[
              workspaceSection(
                s.t('ws_purchase_suite'),
                purchaseModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (inventoryMfgModules.isNotEmpty) ...[
              workspaceSection(
                s.t('ws_inventory_mfg'),
                inventoryMfgModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (accountsGstModules.isNotEmpty) ...[
              workspaceSection(
                s.t('ws_accounts_gst'),
                accountsGstModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (customersWaModules.isNotEmpty) ...[
              workspaceSection(
                s.t('ws_customers_whatsapp'),
                customersWaModules.map(buildModuleTile).toList(),
              ),
              const SizedBox(height: 10),
            ],
            if (systemModules.isNotEmpty)
              workspaceSection(
                s.t('ws_system_settings'),
                systemModules.map(buildModuleTile).toList(),
              ),
          ],
        );

        final versionCard = InkWell(
          onTap: _checking ? null : () => _checkVersion(showFeedback: true),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasUpdate ? Colors.orange.shade400 : Colors.black12,
                width: hasUpdate ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    BusinessLogoAvatar(
                      profile: widget.profile,
                      size: 32,
                      radius: 8,
                      backgroundColor: Colors.grey.shade50,
                      padding: const EdgeInsets.all(2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('app_version_card'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          Text(
                            hasUpdate
                                ? '${s.t("update_available")}: v${_latestInfo!.version} (Build ${_latestInfo!.buildNumber})'
                                : '${s.t("current_ver")}: v${_installed.version} (Build ${_installed.buildNumber}) · ${s.t("up_to_date")}',
                            style: TextStyle(
                                fontSize: 11,
                                color: hasUpdate
                                    ? Colors.orange.shade800
                                    : Colors.grey.shade700,
                                fontWeight: hasUpdate
                                    ? FontWeight.w700
                                    : FontWeight.normal),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: s.t('check_updates'),
                      onPressed: _checking
                          ? null
                          : () => _checkVersion(showFeedback: true),
                      icon: _checking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              hasUpdate
                                  ? Icons.system_update_rounded
                                  : Icons.verified_outlined,
                              size: 20,
                              color:
                                  hasUpdate ? Colors.orange.shade800 : primary,
                            ),
                    ),
                  ],
                ),
                if (kIsWeb || hasUpdate) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              hasUpdate ? Colors.orange.shade800 : primary,
                          minimumSize: const Size(0, 35),
                          maximumSize: const Size.fromHeight(36),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 0),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9)),
                        ),
                        onPressed: () {
                          if (hasUpdate) {
                            _openUpdateDialog(Colors.orange.shade800);
                          } else {
                            AppVersionService.downloadApk(_latestInfo?.apkUrl);
                          }
                        },
                        icon: const Icon(Icons.system_update_alt_rounded,
                            size: 16),
                        label: Text(
                          hasUpdate
                              ? (kIsWeb && _latestInfo?.isWebManifest == true
                                  ? s.t('reload_web_update')
                                  : s.t('update_now'))
                              : s.t('download_apk'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (kIsWeb &&
                          !AppVersionService.isPwaStandalone() &&
                          (AppVersionService.canInstallPwa() ||
                              AppVersionService.isIosSafari()))
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primary,
                            side: BorderSide(color: primary),
                            minimumSize: const Size(0, 35),
                            maximumSize: const Size.fromHeight(36),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 0),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9)),
                          ),
                          onPressed: () async {
                            if (AppVersionService.canInstallPwa()) {
                              await AppVersionService.promptPwaInstall();
                              if (mounted) setState(() {});
                            } else if (AppVersionService.isIosSafari() &&
                                mounted) {
                              showDialog(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: Text(s.t('ios_install_title')),
                                  content: Text(s.t('ios_install_steps')),
                                  actions: [
                                    FilledButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text(s.t('ok')),
                                  ),
                                ],
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.install_desktop_rounded,
                            size: 17),
                        label: Text(
                          s.t('install_pwa_app'),
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );

        return ListView(
          padding: EdgeInsets.fromLTRB(
              isWide ? 20 : 12, isWide ? 18 : 12, isWide ? 20 : 12, 24),
          children: [
            headerCard,
            if (isWide) ...[
              const SizedBox(height: 14),
              kpiStrip,
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: recentOrdersSection,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        desktopPinnedWorkspace,
                        const SizedBox(height: 14),
                        versionCard,
                      ],
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 14),
              recentOrdersSection,
              const SizedBox(height: 16),
              modulesGrid,
              const SizedBox(height: 16),
              versionCard,
            ],
          ],
        );
      },
    );
  }
}

class _KpiBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _KpiBox({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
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

class _MiniBadge extends StatelessWidget {
  final String label;
  final int count;
  const _MiniBadge({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label: $count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _DashboardModuleDef {
  final String keyId;
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  const _DashboardModuleDef({
    required this.keyId,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });
}

class _ModuleTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;
  final bool isPinned;
  final VoidCallback? onTogglePin;
  final String? pinTooltip;

  const _ModuleTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.isPinned = false,
    this.onTogglePin,
    this.pinTooltip,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black12),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 18, color: color),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 10.5,
                        height: 1.15,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            if (onTogglePin != null)
              Positioned(
                top: 2,
                right: 2,
                child: Tooltip(
                  message: pinTooltip ?? '',
                  child: InkWell(
                    onTap: onTogglePin,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 13,
                        color: isPinned ? color : Colors.grey.shade400,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
