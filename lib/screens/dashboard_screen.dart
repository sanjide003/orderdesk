import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/order_model.dart';
import '../services/app_strings.dart';
import '../services/app_version_service.dart';
import '../services/template_engine.dart';
import '../services/ui_helpers.dart';
import '../widgets/update_dialog.dart';

class DashboardScreen extends StatefulWidget {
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

  const DashboardScreen({
    super.key,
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

  void _openComingSoonPreview({
    required IconData icon,
    required Color color,
    required String title,
    required String phaseLabel,
    required String description,
    required List<String> features,
  }) {
    final s = widget.s;
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${s.t("coming_soon_badge")}  ·  ${s.t("roadmap_phase_label")}: $phaseLabel',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade800,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('roadmap_preview_title'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final feat in features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: 15,
                              color: color,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                feat,
                                style: const TextStyle(
                                  fontSize: 12.2,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: color),
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.t('close')),
              ),
            ],
          ),
        ),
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
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/images/app_logo.png',
                  width: isWide ? 52 : 44,
                  height: isWide ? 52 : 44,
                  fit: BoxFit.cover,
                ),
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
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: primary,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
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

        final recentOrdersSection = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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

        final modulesGrid = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('all_modules'),
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            workspaceSection(s.t('ws_sales_billing'), [
              _ModuleTile(
                icon: Icons.add_shopping_cart_rounded,
                color: primary,
                title: s.t('tile_new_order'),
                onTap: () => widget.onNavigateTab(2),
              ),
              _ModuleTile(
                icon: Icons.receipt_long_rounded,
                color: Colors.blue.shade700,
                title: s.t('tile_orders'),
                onTap: () => widget.onNavigateTab(3),
              ),
              _ModuleTile(
                icon: Icons.picture_as_pdf_rounded,
                color: const Color(0xFFEA580C),
                title: s.t('tile_bills_print'),
                onTap: widget.onOpenBills,
              ),
              _ModuleTile(
                icon: Icons.inventory_2_rounded,
                color: Colors.amber.shade800,
                title: s.t('tile_products'),
                onTap: widget.onOpenProducts,
              ),
            ]),
            const SizedBox(height: 10),
            workspaceSection(s.t('ws_purchase_manufacturing'), [
              _ModuleTile(
                icon: Icons.grain_rounded,
                color: Colors.brown.shade700,
                title: s.t('tile_raw_materials'),
                badgeText: s.t('coming_soon_tag'),
                onTap: () => _openComingSoonPreview(
                  icon: Icons.grain_rounded,
                  color: Colors.brown.shade700,
                  title: s.t('tile_raw_materials'),
                  phaseLabel: 'Phase 4',
                  description: s.isMl
                      ? 'സ്പൈസസ്, ഓയിൽ, ടിന്നുകൾ, ലേബലുകൾ തുടങ്ങിയ അസംസ്കൃത വസ്തുക്കളുടെ സ്റ്റോക്കും ശരാശരി വിലയും ഇവിടെ മാനേജ് ചെയ്യാം.'
                      : 'Manage ingredients, packaging supplies, units (kg/g/L/pcs), weighted average cost, and low-stock reorder levels.',
                  features: s.isMl
                      ? const [
                          'ഓരോ അസംസ്കൃത വസ്തുവിന്റെയും അളവും യൂണിറ്റും (kg, g, litre, pcs)',
                          'കുറഞ്ഞ സ്റ്റോക്ക് (Low Stock) മുന്നറിയിപ്പുകൾ',
                          'പർച്ചേസ് അനുസരിച്ച് തനിയെ അപ്ഡേറ്റാകുന്ന ശരാശരി വില',
                          'ഓരോ പ്രോഡക്റ്റ് പാക്കിനും ആവശ്യമായ റെസിപ്പി (BOM) ലിങ്ക്',
                        ]
                      : const [
                          'Track ingredients & packaging units (kg, g, L, pcs)',
                          'Minimum stock alerts before items run out',
                          'Automatic weighted-average unit cost updates',
                          'Recipe / Bill of Materials (BOM) mapping per product pack',
                        ],
                ),
              ),
              _ModuleTile(
                icon: Icons.shopping_bag_rounded,
                color: Colors.deepOrange.shade700,
                title: s.t('tile_purchases'),
                badgeText: s.t('coming_soon_tag'),
                onTap: () => _openComingSoonPreview(
                  icon: Icons.shopping_bag_rounded,
                  color: Colors.deepOrange.shade700,
                  title: s.t('tile_purchases'),
                  phaseLabel: 'Phase 3',
                  description: s.isMl
                      ? 'സപ്ലയർമാരിൽ നിന്ന് സാധനം വാങ്ങുന്ന ബില്ലുകളും GST ഇൻപുട്ട് ടാക്സ് ക്രെഡിറ്റും (ITC) കൊടുക്കാനുള്ള തുകയും രേഖപ്പെടുത്താം.'
                      : 'Record supplier purchase bills with GSTIN, HSN, Input Tax Credit (ITC), and supplier payable balances.',
                  features: s.isMl
                      ? const [
                          'സപ്ലയർ ഡയറക്ടറിയും GSTIN വിവരങ്ങളും',
                          'CGST/SGST & IGST ഇൻപുട്ട് ടാക്സ് ക്രെഡിറ്റ് (ITC) രജിസ്റ്റർ',
                          'കടം/ക്രെഡിറ്റ് പർച്ചേസുകളും ബാക്കി കൊടുക്കാനുള്ള തുകയും',
                          'ബിൽ സേവ് ചെയ്യുമ്പോൾ റോ മെറ്റീരിയൽ സ്റ്റോക്ക് തനിയെ കൂടൽ',
                        ]
                      : const [
                          'Supplier directory with GSTIN & state code',
                          'CGST/SGST & IGST Input Tax Credit (ITC) capture',
                          'Credit purchases & supplier payable balance tracking',
                          'Automatic raw material stock addition on bill save',
                        ],
                ),
              ),
              _ModuleTile(
                icon: Icons.precision_manufacturing_rounded,
                color: Colors.cyan.shade800,
                title: s.t('tile_production_batch'),
                badgeText: s.t('coming_soon_tag'),
                onTap: () => _openComingSoonPreview(
                  icon: Icons.precision_manufacturing_rounded,
                  color: Colors.cyan.shade800,
                  title: s.t('tile_production_batch'),
                  phaseLabel: 'Phase 4',
                  description: s.isMl
                      ? 'ഉൽപ്പാദന ബാച്ചുകൾ ലോഗ് ചെയ്യാനും അസംസ്കൃത വസ്തുക്കൾ കുറച്ച് പായ്ക്ക് ചെയ്ത പ്രോഡക്റ്റ് സ്റ്റോക്കിലേക്ക് ചേർക്കാനും.'
                      : 'Log manufacturing batches, convert raw materials via BOM recipes into finished packs, and compute unit production cost.',
                  features: s.isMl
                      ? const [
                          'ബാച്ച് നമ്പറും ഉൽപ്പാദന തീയതിയും (Batch Tracking)',
                          'BOM അനുസരിച്ച് അസംസ്കൃത വസ്തുക്കൾ ഓട്ടോമാറ്റിക്കായി കുറയ്ക്കൽ',
                          'വേസ്റ്റേജ്/ലോസ് രേഖപ്പെടുത്തലും യഥാർത്ഥ പാക്ക് ചെലവും (COGS)',
                          'പൂർത്തിയായ ഫിനിഷ്ഡ് പാക്ക് സ്റ്റോക്കിലേക്ക് തനിയെ ചേർക്കൽ',
                        ]
                      : const [
                          'Batch numbers, production dates & expiry tracking',
                          'Auto-consume raw materials using product BOM recipes',
                          'Record wastage & calculate true Cost of Goods (COGS)',
                          'Auto-credit finished packed units into sellable inventory',
                        ],
                ),
              ),
              _ModuleTile(
                icon: Icons.warehouse_rounded,
                color: Colors.teal.shade700,
                title: s.t('tile_stock_ledger'),
                badgeText: s.t('coming_soon_tag'),
                onTap: () => _openComingSoonPreview(
                  icon: Icons.warehouse_rounded,
                  color: Colors.teal.shade700,
                  title: s.t('tile_stock_ledger'),
                  phaseLabel: 'Phase 4',
                  description: s.isMl
                      ? 'ഓരോ ഉൽപ്പന്നത്തിന്റെയും ബാക്കി സ്റ്റോക്ക്, ഓർഡറുകളും പ്രൊമോഷനുകളും വഴിയുള്ള ഓട്ടോ സ്റ്റോക്ക് കുറയ്ക്കൽ എന്നിവ തത്സമയം കാണാം.'
                      : 'Real-time finished & raw stock ledger with automatic deduction on confirmed orders and promotional samples.',
                  features: s.isMl
                      ? const [
                          'ഓർഡറുകൾ സേവ്/ഡിസ്പാച്ച് ചെയ്യുമ്പോൾ ഓട്ടോ സ്റ്റോക്ക് കുറയ്ക്കൽ',
                          'പ്രൊമോഷൻ സാമ്പിളുകളുടെ സ്റ്റോക്ക് & കോസ്റ്റ് വേർതിരിച്ചറിയൽ',
                          'സ്റ്റോക്ക് ഇൻ / ഔട്ട് / അഡ്ജസ്റ്റ്മെന്റ് ഹിസ്റ്ററി',
                          'ക്ലോസിംഗ് സ്റ്റോക്ക് വാല്യൂ റിപ്പോർട്ട്',
                        ]
                      : const [
                          'Auto-deduct finished pack stock on order sale & dispatch',
                          'Separate tracking for promotional / free sample stock',
                          'Complete Stock In / Out / Wastage audit trail',
                          'Live inventory valuation for P&L and Balance Sheet',
                        ],
                ),
              ),
            ]),
            const SizedBox(height: 10),
            workspaceSection(s.t('ws_accounts_gst'), [
              _ModuleTile(
                icon: Icons.account_balance_wallet_rounded,
                color: const Color(0xFF047857),
                title: s.t('tile_income_expense'),
                onTap: widget.onOpenIncomeExpense,
              ),
              _ModuleTile(
                icon: Icons.account_balance_rounded,
                color: Colors.blue.shade800,
                title: s.t('tile_cash_bank'),
                onTap: widget.onOpenCashBank,
              ),
              _ModuleTile(
                icon: Icons.badge_rounded,
                color: Colors.purple.shade700,
                title: s.t('tile_staff_payroll'),
                badgeText: s.t('coming_soon_tag'),
                onTap: () => _openComingSoonPreview(
                  icon: Icons.badge_rounded,
                  color: Colors.purple.shade700,
                  title: s.t('tile_staff_payroll'),
                  phaseLabel: 'Phase 5',
                  description: s.isMl
                      ? 'സ്റ്റാഫ് വിവരങ്ങൾ, ദിവസേനയുള്ള ഹാജർ, അഡ്വാൻസ്, മാസശമ്പളം, അക്കൗണ്ട്സ് ചെലവ് ലിങ്കിംഗ് എന്നിവയെല്ലാം ഒരിടത്ത്.'
                      : 'Complete staff attendance, overtime, salary advances, monthly payroll calculation, and automatic expense ledger posting.',
                  features: s.isMl
                      ? const [
                          'പ്രതിദിന ഹാജർ (Present / Half-Day / Leave / OT)',
                          'ശമ്പള അഡ്വാൻസുകളും തവണയായി തിരിച്ചുപിടിക്കലും',
                          'മാസാവസാന ശമ്പള കാൽക്കുലേഷനും പേ സ്ലിപ്പും',
                          'ശമ്പളം നൽകുമ്പോൾ അക്കൗണ്ട്സ് & ക്യാഷ്/ബാങ്കിൽ ഓട്ടോ എൻട്രി',
                        ]
                      : const [
                          'Daily attendance (Present / Half-Day / Leave / Overtime)',
                          'Staff salary advances & auto-deduction at payroll',
                          'Monthly salary computation & printable Salary Slip',
                          'Auto-posts paid salaries to Expenses & Cash/Bank ledger',
                        ],
                ),
              ),
              _ModuleTile(
                icon: Icons.assessment_rounded,
                color: Colors.indigo.shade800,
                title: s.t('tile_gst_reports'),
                onTap: widget.onOpenGstReports,
              ),
            ]),
            const SizedBox(height: 10),
            workspaceSection(s.t('ws_customers_whatsapp'), [
              _ModuleTile(
                icon: Icons.people_alt_rounded,
                color: Colors.indigo.shade700,
                title: s.t('tile_customers'),
                onTap: widget.onOpenCustomers,
              ),
              _ModuleTile(
                icon: Icons.format_list_numbered_rounded,
                color: const Color(0xFF16A34A),
                title: s.t('tile_templates'),
                onTap: () => widget.onNavigateTab(1),
              ),
              _ModuleTile(
                icon: Icons.campaign_rounded,
                color: const Color(0xFF0D9488),
                title: s.t('tile_bulk_whatsapp'),
                onTap: widget.onOpenBulkWhatsApp,
              ),
              _ModuleTile(
                icon: Icons.history_rounded,
                color: Colors.deepPurple.shade600,
                title: s.t('tile_message_logs'),
                onTap: widget.onOpenMessageHistory,
              ),
            ]),
            const SizedBox(height: 10),
            workspaceSection(s.t('ws_system_settings'), [
              _ModuleTile(
                icon: Icons.fact_check_rounded,
                color: primary,
                title: s.t('tile_erp_plan'),
                onTap: widget.onOpenErpPlan,
              ),
              _ModuleTile(
                icon: Icons.tune_rounded,
                color: Colors.blueGrey.shade700,
                title: s.t('tile_business_app'),
                onTap: widget.onOpenSettings,
              ),
              _ModuleTile(
                icon: Icons.delete_sweep_rounded,
                color: Colors.red.shade700,
                title: s.t('tile_bin'),
                onTap: widget.onOpenBin,
              ),
            ]),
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
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 30,
                        height: 30,
                        fit: BoxFit.cover,
                      ),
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
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            hasUpdate ? Colors.orange.shade800 : primary,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        if (hasUpdate) {
                          _openUpdateDialog(Colors.orange.shade800);
                        } else {
                          AppVersionService.downloadApk(_latestInfo?.apkUrl);
                        }
                      },
                      icon: const Icon(Icons.system_update_alt_rounded,
                          size: 18),
                      label: Text(
                        hasUpdate
                            ? (kIsWeb && _latestInfo?.isWebManifest == true
                                ? s.t('reload_web_update')
                                : s.t('update_now'))
                            : s.t('download_apk'),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  if (kIsWeb &&
                      !AppVersionService.isPwaStandalone() &&
                      (AppVersionService.canInstallPwa() ||
                          AppVersionService.isIosSafari())) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primary,
                          side: BorderSide(color: primary),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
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
                    ),
                  ],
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
                        modulesGrid,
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

class _ModuleTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? badgeText;
  final VoidCallback onTap;

  const _ModuleTile({
    required this.icon,
    required this.color,
    required this.title,
    this.badgeText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: badgeText != null
                ? color.withValues(alpha: 0.22)
                : Colors.black12,
          ),
        ),
        child: Stack(
          children: [
            Center(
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
            if (badgeText != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                      letterSpacing: 0.2,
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
