import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../models/voucher_models.dart';
import '../services/app_strings.dart';
import '../services/app_version_service.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/sidebar_search_service.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/brand_media_widgets.dart';
import '../widgets/compact_ui.dart';
import '../widgets/update_dialog.dart';
import 'analytics_backup_screen.dart';
import 'bills_screen.dart';
import 'bin_screen.dart';
import 'branch_transfers_screen.dart';
import 'bulk_whatsapp_screen.dart';
import 'cash_bank_screen.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'erp_plan_screen.dart';
import 'governance_security_screen.dart';
import 'gst_reports_screen.dart';
import 'income_expense_screen.dart';
import 'message_history_screen.dart';
import 'mobile_pos_screen.dart';
import 'new_order_screen.dart';
import 'orders_screen.dart';
import 'outlet_portal_screen.dart';
import 'party_ledger_screen.dart';
import 'payment_vouchers_screen.dart';
import 'production_screen.dart';
import 'products_screen.dart';
import 'purchase_orders_screen.dart';
import 'purchases_screen.dart';
import 'quotations_returns_screen.dart';
import 'raw_materials_screen.dart';
import 'routes_commissions_screen.dart';
import 'sale_documents_screen.dart';
import 'settings_screen.dart';
import 'staff_payroll_screen.dart';
import 'stock_ledger_screen.dart';
import 'templates_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _service = FirestoreService();
  int _tabIndex = 0; // 0..7 across all workspace sections
  final List<int> _tabHistory = [];
  DateTime? _lastBackPressedAt;
  Timer? _backExitTimer;
  bool _sidebarExpanded = true;
  bool _showShortcutsTable = false;
  final Set<String> _expandedCategoryIds = {'sale'};

  void _toggleCategory(String catId) {
    setState(() {
      if (_expandedCategoryIds.contains(catId)) {
        _expandedCategoryIds.remove(catId);
      } else {
        _expandedCategoryIds.add(catId);
      }
    });
  }
  final TextEditingController _sidebarSearchCtrl = TextEditingController();
  final FocusNode _sidebarSearchFocusNode = FocusNode();
  String _sidebarSearchQuery = '';
  CustomerModel? _prefilledCustomer;
  bool _checkedStartupUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkStartupUpdate());
  }

  @override
  void dispose() {
    _backExitTimer?.cancel();
    _sidebarSearchCtrl.dispose();
    _sidebarSearchFocusNode.dispose();
    super.dispose();
  }

  void _activateSidebarSearch() {
    if (!_sidebarExpanded) {
      setState(() => _sidebarExpanded = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _sidebarSearchFocusNode.requestFocus();
        _sidebarSearchCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _sidebarSearchCtrl.text.length,
        );
      });
    } else {
      _sidebarSearchFocusNode.requestFocus();
      _sidebarSearchCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _sidebarSearchCtrl.text.length,
      );
    }
  }

  void _clearSidebarSearch({bool unfocus = false}) {
    _sidebarSearchCtrl.clear();
    setState(() => _sidebarSearchQuery = '');
    if (unfocus) {
      _sidebarSearchFocusNode.unfocus();
    }
  }

  Future<void> _checkStartupUpdate() async {
    if (_checkedStartupUpdate) return;
    _checkedStartupUpdate = true;

    final installed = await AppVersionService.getInstalledVersion();
    await AppVersionService.cleanupStaleApks(
      installedBuildNumber: installed.buildNumber,
    );
    final latest = await AppVersionService.fetchLatest();
    if (!mounted || latest == null) return;
    if (AppVersionService.isRemoteNewer(latest, installed)) {
      final lang = _service.languageNotifier.value ?? 'en';
      final color = Color(_service.colorNotifier.value ?? 0xFF0F766E);
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => UpdateDialog(
          s: AppStrings(lang),
          installed: installed,
          latest: latest,
          primaryColor: color,
        ),
      );
    }
  }

  Future<void> _toggleLanguage(
      BuildContext context, String activeLang, AppStrings s) async {
    final nextLang = activeLang == 'ml' ? 'en' : 'ml';
    try {
      await _service.updateAppLanguage(nextLang);
      if (context.mounted) {
        UiHelpers.showFeedback(
          context,
          AppStrings(nextLang).t('language_updated'),
        );
      }
    } catch (_) {
      if (context.mounted) {
        UiHelpers.showFeedback(context, s.t('action_failed'), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 840;

    return ValueListenableBuilder<String?>(
      valueListenable: _service.languageNotifier,
      builder: (context, langOverride, _) {
        return ValueListenableBuilder<int?>(
          valueListenable: _service.colorNotifier,
          builder: (context, colorOverride, _) {
            return ValueListenableBuilder<List<String>?>(
              valueListenable: _service.pinnedTabsNotifier,
              builder: (context, pinnedOverride, _) {
                return StreamBuilder<BusinessProfile>(
                  stream: _service.watchBusinessProfile(),
                  builder: (context, profileSnap) {
                    final rawProfile =
                        profileSnap.data ?? LakfaSeedData.profile;
                    final activeLang = langOverride ?? rawProfile.appLanguage;
                    final activeColorHex =
                        colorOverride ?? rawProfile.primaryColorHex;
                    final activePinnedTabs =
                        pinnedOverride ?? rawProfile.pinnedTabs;
                    final profile = rawProfile.copyWith(
                      appLanguage: activeLang,
                      primaryColorHex: activeColorHex,
                      pinnedTabs: activePinnedTabs,
                    );
                    final s = AppStrings(activeLang);
                    final primary = Color(activeColorHex);
                    WhatsAppService.preloadProfileMedia(profile);

                return Theme(
                  data: CompactButtonStyles.applyCompactTheme(
                    ThemeData(
                      useMaterial3: true,
                      brightness: Brightness.light,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: primary,
                        brightness: Brightness.light,
                      ),
                      scaffoldBackgroundColor: const Color(0xFFF4F7F6),
                      canvasColor: const Color(0xFFF4F7F6),
                      cardColor: Colors.white,
                      dialogTheme:
                          const DialogThemeData(backgroundColor: Colors.white),
                      bottomSheetTheme: const BottomSheetThemeData(
                          backgroundColor: Colors.white),
                      inputDecorationTheme: const InputDecorationTheme(
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                      ),
                    ),
                    primary,
                  ),
                  child: StreamBuilder<DeliveryRules>(
                    stream: _service.watchDeliveryRules(),
                    builder: (context, rulesSnap) {
                      final rules =
                          rulesSnap.data ?? LakfaSeedData.deliveryRules;
                        return StreamBuilder<List<ProductModel>>(
                        stream: _service.watchProducts(),
                        builder: (context, prodSnap) {
                          final products =
                              prodSnap.data ?? LakfaSeedData.products;
                          final currentEmail =
                              FirebaseAuth.instance.currentUser?.email;
                          return StreamBuilder<StaffRoleAccess?>(
                            stream: _service.watchMyStaffRole(currentEmail),
                            builder: (context, myRoleSnap) {
                              if (myRoleSnap.connectionState ==
                                      ConnectionState.waiting &&
                                  !myRoleSnap.hasData) {
                                return const Scaffold(
                                  backgroundColor: Color(0xFFF4F7F6),
                                  body: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }
                              final myRoleDoc = myRoleSnap.data;
                              if (myRoleDoc != null &&
                                  myRoleDoc.active &&
                                  RolePermissionMatrix.isOutletPartner(
                                      myRoleDoc.role)) {
                                return StreamBuilder<BusinessUnitModel?>(
                                  stream: _service
                                      .watchBusinessUnit(myRoleDoc.unitId),
                                  builder: (context, unitSnap) {
                                    return OutletPortalScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      s: s,
                                      products: products,
                                      assignedUnit: unitSnap.data,
                                      myRoleDoc: myRoleDoc,
                                      onToggleLanguage: () => _toggleLanguage(
                                          context, activeLang, s),
                                      onSignOut: () =>
                                          FirebaseAuth.instance.signOut(),
                                    );
                                  },
                                );
                              }
                              return StreamBuilder<List<TemplateModel>>(
                                stream: _service.watchTemplates(),
                                builder: (context, tplSnap) {
                                  final templates =
                                      tplSnap.data ?? LakfaSeedData.templates;
                                  return StreamBuilder<List<OrderModel>>(
                                    stream: _service.watchOrders(),
                                    builder: (context, ordSnap) {
                                      final orders = ordSnap.data ?? [];
                                      return StreamBuilder<
                                          List<StaffRoleAccess>>(
                                        stream: _service.watchStaffRoles(),
                                        builder: (context, roleSnap) {
                                          final roleAssignments = roleSnap.data ??
                                              const <StaffRoleAccess>[];

                                          late final String currentRole;
                                          if (myRoleDoc != null) {
                                            currentRole = myRoleDoc.active
                                                ? myRoleDoc.role
                                                : 'disabled';
                                          } else if (roleSnap.hasError) {
                                            currentRole = 'unassigned';
                                          } else {
                                            currentRole =
                                                RolePermissionMatrix
                                                    .resolveUserRole(
                                              userEmail: currentEmail,
                                              roleAssignments: roleAssignments,
                                            );
                                          }
                                          return StreamBuilder<
                                              List<BusinessUnitModel>>(
                                            stream:
                                                _service.watchBusinessUnits(),
                                            builder: (context, unitListSnap) {
                                              final businessUnits =
                                                  unitListSnap.data ??
                                                      const <BusinessUnitModel>[];

                                              if (RolePermissionMatrix
                                                  .isDisabledOrUnassigned(
                                                      currentRole)) {
                                            return Scaffold(
                                              backgroundColor:
                                                  const Color(0xFFF4F7F6),
                                              body: SafeArea(
                                                child: Center(
                                                  child: ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                            maxWidth: 420),
                                                    child: Container(
                                                      margin:
                                                          const EdgeInsets.all(
                                                              20),
                                                      padding:
                                                          const EdgeInsets.all(
                                                              24),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(18),
                                                        border: Border.all(
                                                            color:
                                                                Colors.black12),
                                                      ),
                                                      child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          BusinessLogoAvatar(
                                                            profile: profile,
                                                            size: 68,
                                                            radius: 16,
                                                            backgroundColor:
                                                                primary
                                                                    .withValues(
                                                                        alpha:
                                                                            0.08),
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(4),
                                                          ),
                                                          const SizedBox(
                                                              height: 14),
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(10),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: Colors.red
                                                                  .withValues(
                                                                      alpha:
                                                                          0.1),
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                            child: const Icon(
                                                              Icons
                                                                  .lock_person_outlined,
                                                              color: Colors.red,
                                                              size: 28,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              height: 12),
                                                          Text(
                                                            s.t('access_disabled_title'),
                                                            textAlign: TextAlign
                                                                .center,
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 17,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              height: 8),
                                                          Text(
                                                            s.t('access_disabled_body'),
                                                            textAlign: TextAlign
                                                                .center,
                                                            style: TextStyle(
                                                              fontSize: 13,
                                                              height: 1.45,
                                                              color: Colors.grey
                                                                  .shade700,
                                                            ),
                                                          ),
                                                          if ((currentEmail ??
                                                                  '')
                                                              .isNotEmpty) ...[
                                                            const SizedBox(
                                                                height: 12),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 10,
                                                                vertical: 6,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: const Color(
                                                                    0xFFF1F5F9),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            8),
                                                              ),
                                                              child: Text(
                                                                (myRoleDoc !=
                                                                            null &&
                                                                        myRoleDoc
                                                                            .displayContact
                                                                            .isNotEmpty)
                                                                    ? myRoleDoc
                                                                        .displayContact
                                                                    : StaffRoleAccess
                                                                        .formatAuthIdentifier(
                                                                            currentEmail),
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                          const SizedBox(
                                                              height: 18),
                                                          SizedBox(
                                                            width:
                                                                double.infinity,
                                                            child: FilledButton
                                                                .icon(
                                                              onPressed: () =>
                                                                  FirebaseAuth
                                                                      .instance
                                                                      .signOut(),
                                                              icon: const Icon(
                                                                Icons
                                                                    .logout_rounded,
                                                                size: 18,
                                                              ),
                                                              label: Text(
                                                                  s.t('sign_out')),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          }

                                  final rawSidebarCategories = [
                                    _SidebarCategory(
                                      id: 'sale',
                                      title: s.t('ws_sale_suite'),
                                      icon: Icons.point_of_sale_outlined,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'mobile_pos',
                                          index: 23,
                                          icon: Icons.point_of_sale_outlined,
                                          selectedIcon:
                                              Icons.point_of_sale_rounded,
                                          label: s.t('tile_mobile_pos'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'new_order',
                                          index: 2,
                                          icon: Icons.add_shopping_cart_outlined,
                                          selectedIcon:
                                              Icons.add_shopping_cart_rounded,
                                          label: s.t('nav_new_order'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'orders',
                                          index: 3,
                                          icon: Icons.receipt_long_outlined,
                                          selectedIcon:
                                              Icons.receipt_long_rounded,
                                          label: s.t('tile_sale_invoice'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'payment_in',
                                          index: 27,
                                          icon: Icons.south_west_rounded,
                                          selectedIcon:
                                              Icons.south_west_rounded,
                                          label: s.t('tile_payment_in'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'sale_return',
                                          index: 28,
                                          icon: Icons.assignment_return_outlined,
                                          selectedIcon:
                                              Icons.assignment_return_rounded,
                                          label: s.t('tile_sale_return'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'quotations_returns',
                                          index: 20,
                                          icon: Icons.request_quote_outlined,
                                          selectedIcon:
                                              Icons.request_quote_rounded,
                                          label:
                                              s.t('tile_estimate_quotation'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'proforma_invoice',
                                          index: 24,
                                          icon: Icons.description_outlined,
                                          selectedIcon:
                                              Icons.description_rounded,
                                          label: s.t('tile_proforma_invoice'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'sale_order',
                                          index: 25,
                                          icon: Icons.shopping_cart_checkout_outlined,
                                          selectedIcon: Icons
                                              .shopping_cart_checkout_rounded,
                                          label: s.t('tile_sale_order'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'delivery_challan',
                                          index: 26,
                                          icon: Icons.local_shipping_outlined,
                                          selectedIcon:
                                              Icons.local_shipping_rounded,
                                          label: s.t('tile_delivery_challan'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'customer_ledger',
                                          index: 29,
                                          icon: Icons.menu_book_outlined,
                                          selectedIcon: Icons.menu_book_rounded,
                                          label: s.t('tile_customer_ledger'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'bills',
                                          index: 10,
                                          icon: Icons.picture_as_pdf_outlined,
                                          selectedIcon:
                                              Icons.picture_as_pdf_rounded,
                                          label: s.t('tile_bills_print'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'routes_commissions',
                                          index: 35,
                                          icon: Icons.route_outlined,
                                          selectedIcon: Icons.route_rounded,
                                          label:
                                              s.t('tile_routes_commissions'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      id: 'purchase',
                                      title: s.t('ws_purchase_suite'),
                                      icon: Icons.shopping_bag_outlined,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'purchases',
                                          index: 15,
                                          icon: Icons.shopping_bag_outlined,
                                          selectedIcon:
                                              Icons.shopping_bag_rounded,
                                          label: s.t('tile_purchase_bills'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'payment_out',
                                          index: 31,
                                          icon: Icons.north_east_rounded,
                                          selectedIcon:
                                              Icons.north_east_rounded,
                                          label: s.t('tile_payment_out'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'purchase_return',
                                          index: 32,
                                          icon: Icons.keyboard_return_rounded,
                                          selectedIcon:
                                              Icons.keyboard_return_rounded,
                                          label: s.t('tile_purchase_return'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'purchase_order',
                                          index: 30,
                                          icon: Icons.assignment_outlined,
                                          selectedIcon:
                                              Icons.assignment_rounded,
                                          label: s.t('tile_purchase_order'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'supplier_ledger',
                                          index: 33,
                                          icon: Icons.account_balance_wallet_outlined,
                                          selectedIcon: Icons
                                              .account_balance_wallet_rounded,
                                          label: s.t('tile_supplier_ledger'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      id: 'inventory',
                                      title: s.t('ws_inventory_mfg'),
                                      icon: Icons.inventory_2_outlined,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'products',
                                          index: 4,
                                          icon: Icons.inventory_2_outlined,
                                          selectedIcon:
                                              Icons.inventory_2_rounded,
                                          label: s.t('tile_products'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'raw_materials',
                                          index: 16,
                                          icon: Icons.grain_outlined,
                                          selectedIcon: Icons.grain_rounded,
                                          label: s.t('tile_raw_materials'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'production',
                                          index: 17,
                                          icon: Icons
                                              .precision_manufacturing_outlined,
                                          selectedIcon: Icons
                                              .precision_manufacturing_rounded,
                                          label: s.t('tile_production_batch'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'stock_ledger',
                                          index: 18,
                                          icon: Icons.warehouse_outlined,
                                          selectedIcon: Icons.warehouse_rounded,
                                          label: s.t('tile_stock_ledger'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'branch_transfers',
                                          index: 34,
                                          icon: Icons.compare_arrows_outlined,
                                          selectedIcon:
                                              Icons.compare_arrows_rounded,
                                          label: s.t('tile_branch_transfers'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      id: 'accounts',
                                      title: s.t('ws_accounts_gst'),
                                      icon: Icons.account_balance_outlined,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'income_expense',
                                          index: 11,
                                          icon: Icons
                                              .account_balance_wallet_outlined,
                                          selectedIcon: Icons
                                              .account_balance_wallet_rounded,
                                          label: s.t('tile_income_expense'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'cash_bank',
                                          index: 12,
                                          icon: Icons.account_balance_outlined,
                                          selectedIcon:
                                              Icons.account_balance_rounded,
                                          label: s.t('tile_cash_bank'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'staff_payroll',
                                          index: 19,
                                          icon: Icons.badge_outlined,
                                          selectedIcon: Icons.badge_rounded,
                                          label: s.t('tile_staff_payroll'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'gst_reports',
                                          index: 13,
                                          icon: Icons.assessment_outlined,
                                          selectedIcon:
                                              Icons.assessment_rounded,
                                          label: s.t('tile_gst_reports'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'analytics_backup',
                                          index: 22,
                                          icon: Icons.insights_outlined,
                                          selectedIcon: Icons.insights_rounded,
                                          label: s.t('tile_analytics_backup'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      id: 'crm',
                                      title: s.t('ws_customers_whatsapp'),
                                      icon: Icons.people_alt_outlined,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'customers',
                                          index: 5,
                                          icon: Icons.people_alt_outlined,
                                          selectedIcon:
                                              Icons.people_alt_rounded,
                                          label: s.t('tile_customers'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'templates',
                                          index: 1,
                                          icon: Icons
                                              .format_list_numbered_rounded,
                                          selectedIcon: Icons
                                              .format_list_numbered_rounded,
                                          label: s.t('tile_templates'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'bulk_whatsapp',
                                          index: 8,
                                          icon: Icons.campaign_outlined,
                                          selectedIcon: Icons.campaign_rounded,
                                          label: s.t('tile_bulk_whatsapp'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'message_logs',
                                          index: 9,
                                          icon: Icons.history_outlined,
                                          selectedIcon: Icons.history_rounded,
                                          label: s.t('tile_message_logs'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      id: 'settings',
                                      title: s.t('ws_system_settings'),
                                      icon: Icons.tune_rounded,
                                      items: [
                                        _SidebarItem(
                                          keyId: 'erp_plan',
                                          index: 14,
                                          icon: Icons.menu_book_outlined,
                                          selectedIcon:
                                              Icons.menu_book_rounded,
                                          label: s.t('tile_erp_plan'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'governance',
                                          index: 21,
                                          icon: Icons
                                              .admin_panel_settings_outlined,
                                          selectedIcon: Icons
                                              .admin_panel_settings_rounded,
                                          label: s.t('tile_governance'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'settings',
                                          index: 7,
                                          icon: Icons.settings_outlined,
                                          selectedIcon: Icons.settings_rounded,
                                          label: s.t('tile_business_app'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'bin',
                                          index: 6,
                                          icon: Icons.delete_outline_rounded,
                                          selectedIcon:
                                              Icons.delete_sweep_rounded,
                                          label: s.t('bin_title'),
                                        ),
                                      ],
                                    ),
                                  ];

                                  final sidebarCategories = [
                                    for (final cat in rawSidebarCategories)
                                      _SidebarCategory(
                                        id: cat.id,
                                        title: cat.title,
                                        icon: cat.icon,
                                        items: cat.items
                                            .where((item) =>
                                                RolePermissionMatrix
                                                    .canAccessTab(
                                                        currentRole, item.keyId))
                                            .toList(),
                                      ),
                                  ]
                                      .where((cat) => cat.items.isNotEmpty)
                                      .toList();

                                  String? owningCategoryId(int tabIdx) {
                                    for (final cat in sidebarCategories) {
                                      if (cat.items
                                          .any((item) => item.index == tabIdx)) {
                                        return cat.id;
                                      }
                                    }
                                    return null;
                                  }

                                  void selectTab(int i) {
                                    final ownerCat = owningCategoryId(i);
                                    if (i == _tabIndex) {
                                      if (ownerCat != null &&
                                          !_expandedCategoryIds
                                              .contains(ownerCat)) {
                                        setState(() =>
                                            _expandedCategoryIds.add(ownerCat));
                                      }
                                      return;
                                    }
                                    _backExitTimer?.cancel();
                                    setState(() {
                                      _lastBackPressedAt = null;
                                      _tabHistory.add(_tabIndex);
                                      if (_tabHistory.length > 25) {
                                        _tabHistory.removeAt(0);
                                      }
                                      _tabIndex = i;
                                      if (ownerCat != null) {
                                        _expandedCategoryIds.add(ownerCat);
                                      }
                                    });
                                  }

                                  final activeTab = _tabIndex;
                                  final mobileNavIndex = activeTab == 10
                                      ? 4
                                      : (activeTab <= 3 ? activeTab : 0);
                                  final canExitNow = _tabHistory.isEmpty &&
                                      activeTab == 0 &&
                                      _lastBackPressedAt != null &&
                                      DateTime.now().difference(
                                              _lastBackPressedAt!) <=
                                          const Duration(seconds: 2);

                                  void handleShellBack(bool didPop) {
                                    if (didPop) return;
                                    if (_tabHistory.isNotEmpty) {
                                      _backExitTimer?.cancel();
                                      setState(() {
                                        _lastBackPressedAt = null;
                                        final prev = _tabHistory.removeLast();
                                        _tabIndex = prev;
                                        final ownerCat = owningCategoryId(prev);
                                        if (ownerCat != null) {
                                          _expandedCategoryIds.add(ownerCat);
                                        }
                                      });
                                      return;
                                    }
                                    if (activeTab != 0) {
                                      _backExitTimer?.cancel();
                                      setState(() {
                                        _lastBackPressedAt = null;
                                        _tabIndex = 0;
                                      });
                                      return;
                                    }
                                    final now = DateTime.now();
                                    _backExitTimer?.cancel();
                                    setState(() => _lastBackPressedAt = now);
                                    _backExitTimer = Timer(
                                      const Duration(seconds: 2),
                                      () {
                                        if (mounted) {
                                          setState(
                                              () => _lastBackPressedAt = null);
                                        }
                                      },
                                    );
                                    UiHelpers.showFeedback(
                                        context, s.t('press_back_again'));
                                  }

                                  void openProducts() {
                                    if (isDesktop) {
                                      selectTab(4);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ProductsScreen(
                                          service: _service,
                                          initialProducts: products,
                                          initialStrings: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openCustomers() {
                                    if (isDesktop) {
                                      selectTab(5);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => CustomersScreen(
                                          service: _service,
                                          onTakeOrder: (customer) {
                                            _backExitTimer?.cancel();
                                            setState(() {
                                              _lastBackPressedAt = null;
                                              _prefilledCustomer = customer;
                                              if (_tabIndex != 2) {
                                                _tabHistory.add(_tabIndex);
                                                if (_tabHistory.length > 25) {
                                                  _tabHistory.removeAt(0);
                                                }
                                                _tabIndex = 2;
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    );
                                  }

                                  void openBulkWhatsApp() {
                                    if (isDesktop) {
                                      selectTab(8);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BulkWhatsAppScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          templates: templates,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openMessageHistory() {
                                    if (isDesktop) {
                                      selectTab(9);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => MessageHistoryScreen(
                                          service: _service,
                                          profile: profile,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openBin() {
                                    if (isDesktop) {
                                      selectTab(6);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BinScreen(
                                          service: _service,
                                          currentRole: currentRole,
                                        ),
                                      ),
                                    );
                                  }

                                  void openSettings() {
                                    if (isDesktop) {
                                      selectTab(7);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => SettingsScreen(
                                          service: _service,
                                          profile: profile,
                                          rules: rules,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openIncomeExpense() {
                                    if (isDesktop) {
                                      selectTab(11);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => IncomeExpenseScreen(
                                          service: _service,
                                          profile: profile,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openCashBank() {
                                    if (isDesktop) {
                                      selectTab(12);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => CashBankScreen(
                                          service: _service,
                                          profile: profile,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openGstReports() {
                                    if (isDesktop) {
                                      selectTab(13);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => GstReportsScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openErpPlan() {
                                    if (isDesktop) {
                                      selectTab(14);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ErpPlanScreen(
                                          profile: profile,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openPurchases() {
                                    if (isDesktop) {
                                      selectTab(15);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PurchasesScreen(
                                          service: _service,
                                          profile: profile,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openRawMaterials() {
                                    if (isDesktop) {
                                      selectTab(16);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RawMaterialsScreen(
                                          service: _service,
                                          profile: profile,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openProduction() {
                                    if (isDesktop) {
                                      selectTab(17);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ProductionScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openStockLedger() {
                                    if (isDesktop) {
                                      selectTab(18);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => StockLedgerScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openStaffPayroll() {
                                    if (isDesktop) {
                                      selectTab(19);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => StaffPayrollScreen(
                                          service: _service,
                                          profile: profile,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openQuotationsReturns() {
                                    if (isDesktop) {
                                      selectTab(20);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            QuotationsReturnsScreen(
                                          service: _service,
                                          profile: profile,
                                          rules: rules,
                                          products: products,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openGovernance() {
                                    if (isDesktop) {
                                      selectTab(21);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            GovernanceSecurityScreen(
                                          service: _service,
                                          profile: profile,
                                          s: s,
                                          currentRole: currentRole,
                                        ),
                                      ),
                                    );
                                  }

                                  void openAnalyticsBackup() {
                                    if (isDesktop) {
                                      selectTab(22);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => AnalyticsBackupScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openBranchTransfers() {
                                    if (isDesktop) {
                                      selectTab(34);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BranchTransfersScreen(
                                          service: _service,
                                          profile: profile,
                                          products: products,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  void openRoutesCommissions() {
                                    if (isDesktop) {
                                      selectTab(35);
                                      return;
                                    }
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => RoutesCommissionsScreen(
                                          service: _service,
                                          profile: profile,
                                          orders: orders,
                                          s: s,
                                        ),
                                      ),
                                    );
                                  }

                                  Future<void> togglePinTab(String keyId) async {
                                    final next =
                                        List<String>.from(profile.pinnedTabs);
                                    if (next.contains(keyId)) {
                                      next.remove(keyId);
                                    } else {
                                      next.add(keyId);
                                    }
                                    try {
                                      await _service.updatePinnedTabs(next);
                                    } catch (_) {
                                      if (context.mounted) {
                                        UiHelpers.showFeedback(
                                          context,
                                          s.t('action_failed'),
                                          isError: true,
                                        );
                                      }
                                    }
                                  }

                                  final allPages = [
                                    DashboardScreen(
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      onNavigateTab: selectTab,
                                      onOpenBills: () => selectTab(10),
                                      onOpenProducts: openProducts,
                                      onOpenCustomers: openCustomers,
                                      onOpenBulkWhatsApp: openBulkWhatsApp,
                                      onOpenMessageHistory: openMessageHistory,
                                      onOpenBin: openBin,
                                      onOpenSettings: openSettings,
                                      onOpenIncomeExpense: openIncomeExpense,
                                      onOpenCashBank: openCashBank,
                                      onOpenGstReports: openGstReports,
                                      onOpenErpPlan: openErpPlan,
                                      onOpenPurchases: openPurchases,
                                      onOpenRawMaterials: openRawMaterials,
                                      onOpenProduction: openProduction,
                                      onOpenStockLedger: openStockLedger,
                                      onOpenStaffPayroll: openStaffPayroll,
                                      onOpenQuotationsReturns:
                                          openQuotationsReturns,
                                      onOpenGovernance: openGovernance,
                                      onOpenAnalyticsBackup:
                                          openAnalyticsBackup,
                                      onOpenBranchTransfers:
                                          openBranchTransfers,
                                      onOpenRoutesCommissions:
                                          openRoutesCommissions,
                                      currentRole: currentRole,
                                      onTogglePin: togglePinTab,
                                    ),
                                    TemplatesScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      templates: templates,
                                      s: s,
                                    ),
                                    NewOrderScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      templates: templates,
                                      s: s,
                                      prefilledCustomer: _prefilledCustomer,
                                      businessUnits: businessUnits,
                                    ),
                                    OrdersScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      templates: templates,
                                      orders: orders,
                                      s: s,
                                      currentRole: currentRole,
                                      onOpenBin: isDesktop ? openBin : null,
                                      onOpenBulkPending: () {
                                        if (isDesktop) {
                                          selectTab(8);
                                        } else {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  BulkWhatsAppScreen(
                                                service: _service,
                                                profile: profile,
                                                products: products,
                                                templates: templates,
                                                orders: orders,
                                                s: s,
                                                initialAudience:
                                                    BulkAudienceFilter
                                                        .pendingPaymentOrders,
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                    ProductsScreen(
                                      service: _service,
                                      initialProducts: products,
                                      initialStrings: s,
                                      embedded: true,
                                      onOpenBin: openBin,
                                    ),
                                    CustomersScreen(
                                      service: _service,
                                      embedded: true,
                                      onTakeOrder: (customer) {
                                        _backExitTimer?.cancel();
                                        setState(() {
                                          _lastBackPressedAt = null;
                                          _prefilledCustomer = customer;
                                          if (_tabIndex != 2) {
                                            _tabHistory.add(_tabIndex);
                                            if (_tabHistory.length > 25) {
                                              _tabHistory.removeAt(0);
                                            }
                                            _tabIndex = 2;
                                          }
                                        });
                                      },
                                    ),
                                    BinScreen(
                                      service: _service,
                                      embedded: true,
                                      currentRole: currentRole,
                                    ),
                                    SettingsScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      s: s,
                                      embedded: true,
                                    ),
                                    BulkWhatsAppScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      templates: templates,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    MessageHistoryScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    BillsScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    IncomeExpenseScreen(
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    CashBankScreen(
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    GstReportsScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    ErpPlanScreen(
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    PurchasesScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    RawMaterialsScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    ProductionScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      s: s,
                                      embedded: true,
                                    ),
                                    StockLedgerScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    StaffPayrollScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    QuotationsReturnsScreen(
                                      key: const ValueKey('quotations_main'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    GovernanceSecurityScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      currentRole: currentRole,
                                      embedded: true,
                                    ),
                                    AnalyticsBackupScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    MobilePosScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                    SaleDocumentsScreen(
                                      key: const ValueKey('doc_proforma'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      s: s,
                                      docType: SaleDocumentModel.typeProforma,
                                      embedded: true,
                                    ),
                                    SaleDocumentsScreen(
                                      key: const ValueKey('doc_sale_order'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      s: s,
                                      docType: SaleDocumentModel.typeSaleOrder,
                                      embedded: true,
                                    ),
                                    SaleDocumentsScreen(
                                      key: const ValueKey('doc_challan'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      s: s,
                                      docType:
                                          SaleDocumentModel.typeDeliveryChallan,
                                      embedded: true,
                                    ),
                                    PaymentVouchersScreen(
                                      key: const ValueKey('pv_in'),
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      voucherType:
                                          PaymentVoucherModel.typeIn,
                                      embedded: true,
                                    ),
                                    QuotationsReturnsScreen(
                                      key: const ValueKey('credit_notes_only'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                      initialTabIndex: 1,
                                      lockedNoteType: 'credit_note',
                                      hideTabBarWhenLocked: true,
                                    ),
                                    PartyLedgerScreen(
                                      key: const ValueKey('ledger_customer'),
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      isCustomerMode: true,
                                      embedded: true,
                                    ),
                                    PurchaseOrdersScreen(
                                      service: _service,
                                      profile: profile,
                                      s: s,
                                      embedded: true,
                                    ),
                                    PaymentVouchersScreen(
                                      key: const ValueKey('pv_out'),
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      voucherType:
                                          PaymentVoucherModel.typeOut,
                                      embedded: true,
                                    ),
                                    QuotationsReturnsScreen(
                                      key: const ValueKey('debit_notes_only'),
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                      initialTabIndex: 1,
                                      lockedNoteType: 'debit_note',
                                      hideTabBarWhenLocked: true,
                                    ),
                                    PartyLedgerScreen(
                                      key: const ValueKey('ledger_supplier'),
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      isCustomerMode: false,
                                      embedded: true,
                                    ),
                                    BranchTransfersScreen(
                                      service: _service,
                                      profile: profile,
                                      products: products,
                                      s: s,
                                      embedded: true,
                                    ),
                                    RoutesCommissionsScreen(
                                      service: _service,
                                      profile: profile,
                                      orders: orders,
                                      s: s,
                                      embedded: true,
                                    ),
                                  ];

                                  final homeNavItem = _SidebarItem(
                                    keyId: 'home',
                                    index: 0,
                                    icon: Icons.dashboard_outlined,
                                    selectedIcon: Icons.dashboard_rounded,
                                    label: s.t('nav_home'),
                                    pinnable: false,
                                  );

                                  final allNavItems = [
                                    homeNavItem,
                                    for (final cat in sidebarCategories)
                                      ...cat.items,
                                  ];
                                  final effectiveTabIndex =
                                      allNavItems.any(
                                              (item) => item.index == _tabIndex)
                                          ? _tabIndex
                                          : 0;
                                  final navByKey = {
                                    for (final item in allNavItems)
                                      item.keyId: item,
                                  };
                                  final pinnedSet = profile.pinnedTabs.toSet();
                                  final pinnedSidebarItems = profile.pinnedTabs
                                      .map((k) => navByKey[k])
                                      .whereType<_SidebarItem>()
                                      .where((i) => i.pinnable)
                                      .toList();

                                  final isSearching =
                                      _sidebarSearchQuery.trim().isNotEmpty;
                                  final homeMatches = !isSearching ||
                                      SidebarSearchService.matches(
                                        query: _sidebarSearchQuery,
                                        keyId: homeNavItem.keyId,
                                        label: homeNavItem.label,
                                      );
                                  final filteredCategories = [
                                    for (final cat in sidebarCategories)
                                      _SidebarCategory(
                                        id: cat.id,
                                        title: cat.title,
                                        icon: cat.icon,
                                        items: isSearching
                                            ? cat.items
                                                .where((item) =>
                                                    SidebarSearchService.matches(
                                                      query:
                                                          _sidebarSearchQuery,
                                                      keyId: item.keyId,
                                                      label: item.label,
                                                      categoryTitle: cat.title,
                                                    ))
                                                .toList()
                                            : cat.items,
                                      ),
                                  ]
                                      .where((c) => c.items.isNotEmpty)
                                      .toList();

                                  final matchedItems = <_SidebarItem>[
                                    if (homeMatches) homeNavItem,
                                    for (final cat in filteredCategories)
                                      ...cat.items,
                                  ];
                                  final topMatchKeyId =
                                      isSearching && matchedItems.isNotEmpty
                                          ? matchedItems.first.keyId
                                          : null;

                                  Widget buildSidebarRow(_SidebarItem item) {
                                    final selected = _tabIndex == item.index;
                                    final isTopMatch =
                                        topMatchKeyId == item.keyId;
                                    final isPinned =
                                        pinnedSet.contains(item.keyId);
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Tooltip(
                                        message:
                                            _sidebarExpanded ? '' : item.label,
                                        child: InkWell(
                                          onTap: () => selectTab(item.index),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Container(
                                            height: 40,
                                            padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  _sidebarExpanded ? 10 : 0,
                                            ),
                                            decoration: BoxDecoration(
                                              color: selected
                                                  ? primary.withValues(
                                                      alpha: 0.12)
                                                  : (isTopMatch
                                                      ? primary.withValues(
                                                          alpha: 0.06)
                                                      : Colors.transparent),
                                              border: isTopMatch && !selected
                                                  ? Border.all(
                                                      color: primary.withValues(
                                                          alpha: 0.28),
                                                    )
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  _sidebarExpanded
                                                      ? MainAxisAlignment.start
                                                      : MainAxisAlignment
                                                          .center,
                                              children: [
                                                Icon(
                                                  selected
                                                      ? item.selectedIcon
                                                      : item.icon,
                                                  size: 20,
                                                  color: selected || isTopMatch
                                                      ? primary
                                                      : Colors.grey.shade700,
                                                ),
                                                if (_sidebarExpanded) ...[
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Text(
                                                      item.label,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight: selected ||
                                                                isTopMatch
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        color: selected
                                                            ? primary
                                                            : const Color(
                                                                0xFF1E293B),
                                                      ),
                                                    ),
                                                  ),
                                                  if (item.pinnable)
                                                    Tooltip(
                                                      message: isPinned
                                                          ? s.t('unpin_item')
                                                          : s.t('pin_item'),
                                                      child: InkWell(
                                                        onTap: () =>
                                                            togglePinTab(
                                                                item.keyId),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(5),
                                                          child: Icon(
                                                            isPinned
                                                                ? Icons
                                                                    .push_pin_rounded
                                                                : Icons
                                                                    .push_pin_outlined,
                                                            size: 15,
                                                            color: isPinned
                                                                ? primary
                                                                : Colors.grey
                                                                    .shade400,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }

                                  if (isDesktop) {
                                    final currentItem = allNavItems.firstWhere(
                                      (item) =>
                                          item.index == effectiveTabIndex,
                                      orElse: () => homeNavItem,
                                    );
                                    final currentTitle = currentItem.label;
                                    void goToTabKey(String keyId) {
                                      if (!RolePermissionMatrix.canAccessTab(
                                          currentRole, keyId)) {
                                        return;
                                      }
                                      final target = navByKey[keyId];
                                      if (target != null) {
                                        selectTab(target.index);
                                      }
                                    }

                                    void handleEscapeKey() {
                                      if (_showShortcutsTable) {
                                        setState(
                                            () => _showShortcutsTable = false);
                                      } else if (_sidebarSearchQuery
                                          .isNotEmpty) {
                                        _clearSidebarSearch(unfocus: true);
                                      }
                                    }

                                    final desktopShortcuts =
                                        <_DesktopShortcutItem>[
                                      _DesktopShortcutItem(
                                        keys: 'F1',
                                        label: _showShortcutsTable
                                            ? s.t('hide_shortcuts')
                                            : s.t('show_shortcuts'),
                                        onTrigger: () => setState(() =>
                                            _showShortcutsTable =
                                                !_showShortcutsTable),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'Ctrl+1',
                                        label: s.t('shortcut_home'),
                                        tabKeyId: 'home',
                                        onTrigger: () => selectTab(0),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F2',
                                        label: s.t('shortcut_new_order'),
                                        tabKeyId: 'new_order',
                                        onTrigger: () =>
                                            goToTabKey('new_order'),
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F3',
                                        label: s.t('shortcut_orders'),
                                        tabKeyId: 'orders',
                                        onTrigger: () => goToTabKey('orders'),
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F4',
                                        label: s.t('shortcut_pos'),
                                        tabKeyId: 'mobile_pos',
                                        onTrigger: () =>
                                            goToTabKey('mobile_pos'),
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F5',
                                        label: s.t('shortcut_customers'),
                                        tabKeyId: 'customers',
                                        onTrigger: () =>
                                            goToTabKey('customers'),
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F6',
                                        label: s.t('shortcut_products'),
                                        tabKeyId: 'products',
                                        onTrigger: () => goToTabKey('products'),
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F7',
                                        label: s.t('shortcut_templates'),
                                        tabKeyId: 'templates',
                                        onTrigger: () =>
                                            goToTabKey('templates'),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F8',
                                        label: s.t('shortcut_cash_bank'),
                                        tabKeyId: 'cash_bank',
                                        onTrigger: () =>
                                            goToTabKey('cash_bank'),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'F9',
                                        label: s.t('shortcut_settings'),
                                        tabKeyId: 'settings',
                                        onTrigger: () => goToTabKey('settings'),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'Ctrl+K',
                                        label: s.t('shortcut_search'),
                                        onTrigger: _activateSidebarSearch,
                                        pinnedInStrip: true,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'Ctrl+B',
                                        label: s.t('shortcut_sidebar'),
                                        onTrigger: () => setState(() =>
                                            _sidebarExpanded =
                                                !_sidebarExpanded),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'Ctrl+L',
                                        label: s.t('shortcut_language'),
                                        onTrigger: () => _toggleLanguage(
                                            context, activeLang, s),
                                        pinnedInStrip: false,
                                      ),
                                      _DesktopShortcutItem(
                                        keys: 'Esc',
                                        label: s.t('shortcut_close_clear'),
                                        onTrigger: handleEscapeKey,
                                        pinnedInStrip: false,
                                      ),
                                    ]
                                            .where((sc) =>
                                                sc.tabKeyId == null ||
                                                sc.tabKeyId == 'home' ||
                                                RolePermissionMatrix
                                                    .canAccessTab(currentRole,
                                                        sc.tabKeyId!))
                                            .toList();

                                    return CallbackShortcuts(
                                      bindings: <ShortcutActivator,
                                          VoidCallback>{
                                        const SingleActivator(
                                          LogicalKeyboardKey.f1,
                                        ): () => setState(() =>
                                            _showShortcutsTable =
                                                !_showShortcutsTable),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f2,
                                        ): () => goToTabKey('new_order'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f3,
                                        ): () => goToTabKey('orders'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f4,
                                        ): () => goToTabKey('mobile_pos'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f5,
                                        ): () => goToTabKey('customers'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f6,
                                        ): () => goToTabKey('products'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f7,
                                        ): () => goToTabKey('templates'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f8,
                                        ): () => goToTabKey('cash_bank'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.f9,
                                        ): () => goToTabKey('settings'),
                                        const SingleActivator(
                                          LogicalKeyboardKey.digit1,
                                          control: true,
                                        ): () => selectTab(0),
                                        const SingleActivator(
                                          LogicalKeyboardKey.digit1,
                                          meta: true,
                                        ): () => selectTab(0),
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyK,
                                          control: true,
                                        ): _activateSidebarSearch,
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyK,
                                          meta: true,
                                        ): _activateSidebarSearch,
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyB,
                                          control: true,
                                        ): () => setState(() =>
                                            _sidebarExpanded =
                                                !_sidebarExpanded),
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyB,
                                          meta: true,
                                        ): () => setState(() =>
                                            _sidebarExpanded =
                                                !_sidebarExpanded),
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyL,
                                          control: true,
                                        ): () => _toggleLanguage(
                                            context, activeLang, s),
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyL,
                                          meta: true,
                                        ): () => _toggleLanguage(
                                            context, activeLang, s),
                                        const SingleActivator(
                                          LogicalKeyboardKey.escape,
                                        ): handleEscapeKey,
                                      },
                                      child: PopScope(
                                      canPop: canExitNow,
                                      onPopInvokedWithResult: (didPop, _) =>
                                          handleShellBack(didPop),
                                      child: Scaffold(
                                      body: Row(
                                        children: [
                                          AnimatedContainer(
                                            duration: const Duration(
                                                milliseconds: 180),
                                            curve: Curves.easeOutCubic,
                                            width:
                                                _sidebarExpanded ? 256 : 74,
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              border: Border(
                                                right: BorderSide(
                                                    color: Colors.grey.shade200),
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                // Brand header
                                                Container(
                                                  height: 56,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 12),
                                                  child: Row(
                                                    children: [
                                                      BusinessLogoAvatar(
                                                        profile: profile,
                                                        size: 34,
                                                        radius: 9,
                                                        backgroundColor:
                                                            Colors.grey.shade50,
                                                        padding:
                                                            const EdgeInsets
                                                                .all(2),
                                                      ),
                                                        if (_sidebarExpanded) ...[
                                                          const SizedBox(
                                                              width: 10),
                                                          Expanded(
                                                            child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              mainAxisAlignment:
                                                                  MainAxisAlignment
                                                                      .center,
                                                              children: [
                                                                Text(
                                                                  profile
                                                                      .brandName,
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style:
                                                                      const TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w800,
                                                                    fontSize:
                                                                        15,
                                                                  ),
                                                                ),
                                                                if (roleAssignments
                                                                    .isNotEmpty)
                                                                  Text(
                                                                    '${s.t('current_role_label')}: ${currentRole.toUpperCase()}',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          10,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                      color:
                                                                          primary,
                                                                    ),
                                                                  ),
                                                              ],
                                                            ),
                                                          ),
                                                        ],
                                                      if (_sidebarExpanded)
                                                        IconButton(
                                                          tooltip: s.t(
                                                              'collapse_sidebar'),
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                          onPressed: () =>
                                                              setState(() =>
                                                                  _sidebarExpanded =
                                                                      false),
                                                          icon: const Icon(
                                                              Icons
                                                                  .menu_open_rounded,
                                                              size: 19),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                                if (!_sidebarExpanded) ...[
                                                  IconButton(
                                                    tooltip:
                                                        s.t('expand_sidebar'),
                                                    onPressed: () => setState(
                                                        () => _sidebarExpanded =
                                                            true),
                                                    icon: const Icon(
                                                        Icons.menu_rounded,
                                                        size: 20),
                                                  ),
                                                  IconButton(
                                                    tooltip: s.t(
                                                        'search_tabs_tooltip'),
                                                    onPressed:
                                                        _activateSidebarSearch,
                                                    icon: const Icon(
                                                        Icons.search_rounded,
                                                        size: 20),
                                                  ),
                                                ],
                                                const Divider(height: 1),
                                                if (_sidebarExpanded)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.fromLTRB(
                                                            10, 10, 10, 6),
                                                    child: CallbackShortcuts(
                                                      bindings: <
                                                          ShortcutActivator,
                                                          VoidCallback>{
                                                        const SingleActivator(
                                                          LogicalKeyboardKey
                                                              .escape,
                                                        ): () =>
                                                            _clearSidebarSearch(
                                                          unfocus:
                                                              _sidebarSearchQuery
                                                                  .isEmpty,
                                                        ),
                                                      },
                                                      child: TextField(
                                                        controller:
                                                            _sidebarSearchCtrl,
                                                        focusNode:
                                                            _sidebarSearchFocusNode,
                                                        onChanged: (v) =>
                                                            setState(() =>
                                                                _sidebarSearchQuery =
                                                                    v),
                                                        onSubmitted: (_) {
                                                          if (matchedItems
                                                              .isNotEmpty) {
                                                            selectTab(
                                                                matchedItems
                                                                    .first
                                                                    .index);
                                                          }
                                                        },
                                                        textInputAction:
                                                            TextInputAction.go,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          color:
                                                              Color(0xFF0F172A),
                                                        ),
                                                        decoration:
                                                            InputDecoration(
                                                          isDense: true,
                                                          filled: true,
                                                          fillColor:
                                                              const Color(
                                                                  0xFFF8FAFC),
                                                          hintText: s.t(
                                                              'search_tabs_hint'),
                                                          hintStyle: TextStyle(
                                                            fontSize: 12.5,
                                                            color: Colors
                                                                .grey.shade500,
                                                          ),
                                                          prefixIcon: Icon(
                                                            Icons
                                                                .search_rounded,
                                                            size: 17,
                                                            color: Colors
                                                                .grey.shade500,
                                                          ),
                                                          prefixIconConstraints:
                                                              const BoxConstraints(
                                                            minWidth: 34,
                                                            minHeight: 36,
                                                          ),
                                                          suffixIcon: isSearching
                                                              ? IconButton(
                                                                  tooltip: s.t(
                                                                      'clear_search'),
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  padding:
                                                                      EdgeInsets
                                                                          .zero,
                                                                  icon: Icon(
                                                                    Icons
                                                                        .close_rounded,
                                                                    size: 16,
                                                                    color: Colors
                                                                        .grey
                                                                        .shade600,
                                                                  ),
                                                                  onPressed: () =>
                                                                      _clearSidebarSearch(),
                                                                )
                                                              : Padding(
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .only(
                                                                          right:
                                                                              10),
                                                                  child: Center(
                                                                    widthFactor:
                                                                        1,
                                                                    child: Text(
                                                                      'Ctrl+K',
                                                                      style:
                                                                          TextStyle(
                                                                        fontFamily:
                                                                            'monospace',
                                                                        fontSize:
                                                                            10.5,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        color: Colors
                                                                            .grey
                                                                            .shade500,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                          suffixIconConstraints:
                                                              const BoxConstraints(
                                                            minWidth: 28,
                                                            minHeight: 36,
                                                          ),
                                                          contentPadding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 10,
                                                            vertical: 8,
                                                          ),
                                                          enabledBorder:
                                                              OutlineInputBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        9),
                                                            borderSide:
                                                                BorderSide(
                                                              color: Colors.grey
                                                                  .shade200,
                                                            ),
                                                          ),
                                                          focusedBorder:
                                                              OutlineInputBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        9),
                                                            borderSide:
                                                                BorderSide(
                                                              color: primary,
                                                              width: 1.3,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                Expanded(
                                                  child: isSearching &&
                                                          matchedItems.isEmpty
                                                      ? Center(
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(16),
                                                            child: Column(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .search_off_rounded,
                                                                  size: 26,
                                                                  color: Colors
                                                                      .grey
                                                                      .shade400,
                                                                ),
                                                                const SizedBox(
                                                                    height: 8),
                                                                Text(
                                                                  s.t('no_matching_tabs'),
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        12.5,
                                                                    color: Colors
                                                                        .grey
                                                                        .shade600,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                    height: 6),
                                                                TextButton(
                                                                  onPressed: () =>
                                                                      _clearSidebarSearch(),
                                                                  child: Text(
                                                                    s.t('clear_search'),
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                      color:
                                                                          primary,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        )
                                                      : ListView(
                                                    padding:
                                                        EdgeInsets.fromLTRB(
                                                      10,
                                                      _sidebarExpanded ? 4 : 10,
                                                      10,
                                                      10,
                                                    ),
                                                    children: [
                                                      if (homeMatches)
                                                        buildSidebarRow(
                                                            homeNavItem),
                                                      if (!isSearching &&
                                                          pinnedSidebarItems
                                                              .isNotEmpty) ...[
                                                        if (_sidebarExpanded)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .fromLTRB(
                                                                    8,
                                                                    10,
                                                                    8,
                                                                    4),
                                                            child: Row(
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .push_pin_rounded,
                                                                  size: 12,
                                                                  color:
                                                                      primary,
                                                                ),
                                                                const SizedBox(
                                                                    width: 5),
                                                                Expanded(
                                                                  child: Text(
                                                                    s.t('sidebar_pinned'),
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          11,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                      color: Colors
                                                                          .grey
                                                                          .shade600,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          )
                                                        else
                                                          Divider(
                                                            height: 12,
                                                            thickness: 1,
                                                            color: Colors
                                                                .grey.shade200,
                                                          ),
                                                        ...pinnedSidebarItems
                                                            .map(
                                                                buildSidebarRow),
                                                      ],
                                                      for (final cat
                                                          in filteredCategories) ...[
                                                        if (_sidebarExpanded) ...[
                                                          Builder(
                                                            builder: (context) {
                                                              final isCatOpen =
                                                                  isSearching ||
                                                                      _expandedCategoryIds
                                                                          .contains(
                                                                              cat.id);
                                                              final hasActiveItem =
                                                                  cat.items.any((it) =>
                                                                      it.index ==
                                                                      effectiveTabIndex);
                                                              return Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  const SizedBox(
                                                                      height: 4),
                                                                  InkWell(
                                                                    onTap: isSearching
                                                                        ? null
                                                                        : () => _toggleCategory(
                                                                            cat.id),
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(
                                                                                9),
                                                                    child:
                                                                        Container(
                                                                      padding: const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal:
                                                                              8,
                                                                          vertical:
                                                                              7),
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: isCatOpen ||
                                                                                hasActiveItem
                                                                            ? primary.withValues(
                                                                                alpha: 0.08)
                                                                            : Colors.grey.shade50,
                                                                        borderRadius:
                                                                            BorderRadius.circular(9),
                                                                      ),
                                                                      child:
                                                                          Row(
                                                                        children: [
                                                                          Icon(
                                                                            cat.icon,
                                                                            size:
                                                                                16,
                                                                            color: isCatOpen || hasActiveItem
                                                                                ? primary
                                                                                : Colors.grey.shade700,
                                                                          ),
                                                                          const SizedBox(
                                                                              width: 8),
                                                                          Expanded(
                                                                            child: Text(
                                                                              cat.title,
                                                                              maxLines: 1,
                                                                              overflow: TextOverflow.ellipsis,
                                                                              style: TextStyle(
                                                                                fontSize: 12,
                                                                                fontWeight: FontWeight.w800,
                                                                                color: isCatOpen || hasActiveItem ? primary : Colors.grey.shade800,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                          Icon(
                                                                            isCatOpen
                                                                                ? Icons.expand_less_rounded
                                                                                : Icons.expand_more_rounded,
                                                                            size:
                                                                                18,
                                                                            color: isCatOpen || hasActiveItem
                                                                                ? primary
                                                                                : Colors.grey.shade600,
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  if (isCatOpen) ...[
                                                                    const SizedBox(
                                                                        height:
                                                                            4),
                                                                    ...cat.items.map((item) => Padding(
                                                                          padding: const EdgeInsets.only(
                                                                              left: 6),
                                                                          child:
                                                                              buildSidebarRow(item),
                                                                        )),
                                                                  ],
                                                                ],
                                                              );
                                                            },
                                                          ),
                                                        ] else ...[
                                                          Divider(
                                                            height: 12,
                                                            thickness: 1,
                                                            color: Colors
                                                                .grey.shade200,
                                                          ),
                                                          ...cat.items.map(
                                                              buildSidebarRow),
                                                        ],
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                                const Divider(height: 1),
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.all(10),
                                                  child: Column(
                                                    children: [
                                                      InkWell(
                                                        onTap: () =>
                                                            _toggleLanguage(
                                                                context,
                                                                activeLang,
                                                                s),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                        child: Container(
                                                          height: 40,
                                                          padding: EdgeInsets
                                                              .symmetric(
                                                            horizontal:
                                                                _sidebarExpanded
                                                                    ? 12
                                                                    : 0,
                                                          ),
                                                          child: Row(
                                                            mainAxisAlignment:
                                                                _sidebarExpanded
                                                                    ? MainAxisAlignment
                                                                        .start
                                                                    : MainAxisAlignment
                                                                        .center,
                                                            children: [
                                                              Icon(
                                                                  Icons
                                                                      .translate_rounded,
                                                                  size: 19,
                                                                  color: primary),
                                                              if (_sidebarExpanded) ...[
                                                                const SizedBox(
                                                                    width: 12),
                                                                Expanded(
                                                                  child: Text(
                                                                    activeLang ==
                                                                            'ml'
                                                                        ? 'English'
                                                                        : 'മലയാളം',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: TextStyle(
                                                                        fontWeight:
                                                                            FontWeight
                                                                                .w700,
                                                                        fontSize:
                                                                            13,
                                                                        color:
                                                                            primary),
                                                                  ),
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      InkWell(
                                                        onTap: () async {
                                                          final ok =
                                                              await UiHelpers
                                                                  .confirmDialog(
                                                            context,
                                                            title: s.t(
                                                                'confirm_sign_out'),
                                                            message: s.t(
                                                                'sign_out_q'),
                                                            confirmLabel:
                                                                s.t('sign_out'),
                                                            cancelLabel:
                                                                s.t('cancel'),
                                                            isDestructive: true,
                                                          );
                                                          if (ok) {
                                                            await FirebaseAuth
                                                                .instance
                                                                .signOut();
                                                          }
                                                        },
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                        child: Container(
                                                          height: 40,
                                                          padding: EdgeInsets
                                                              .symmetric(
                                                            horizontal:
                                                                _sidebarExpanded
                                                                    ? 12
                                                                    : 0,
                                                          ),
                                                          child: Row(
                                                            mainAxisAlignment:
                                                                _sidebarExpanded
                                                                    ? MainAxisAlignment
                                                                        .start
                                                                    : MainAxisAlignment
                                                                        .center,
                                                            children: [
                                                              const Icon(
                                                                  Icons.logout,
                                                                  size: 19,
                                                                  color: Colors
                                                                      .red),
                                                              if (_sidebarExpanded) ...[
                                                                const SizedBox(
                                                                    width: 12),
                                                                Expanded(
                                                                  child: Text(
                                                                    s.t('sign_out'),
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: const TextStyle(
                                                                        fontWeight:
                                                                            FontWeight
                                                                                .w600,
                                                                        fontSize:
                                                                            13,
                                                                        color: Colors
                                                                            .red),
                                                                  ),
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: Column(
                                              children: [
                                                // Clean 3-zone top workspace header
                                                Container(
                                                  height: 56,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 20),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    border: Border(
                                                      bottom: BorderSide(
                                                          color: Colors
                                                              .grey.shade200),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          currentTitle,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 17,
                                                          ),
                                                        ),
                                                      ),
                                                      if (effectiveTabIndex !=
                                                              2 &&
                                                          RolePermissionMatrix
                                                              .canAccessTab(
                                                                  currentRole,
                                                                  'new_order'))
                                                        FilledButton.icon(
                                                          style: FilledButton
                                                              .styleFrom(
                                                            backgroundColor:
                                                                primary,
                                                          ),
                                                          onPressed: () =>
                                                              selectTab(2),
                                                          icon: const Icon(
                                                              Icons
                                                                  .add_shopping_cart_rounded,
                                                              size: 17),
                                                          label: Text(s.t(
                                                              'nav_new_order')),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                                // Desktop-only collapsible Keyboard Shortcuts Strip & Reference Table
                                                Container(
                                                  width: double.infinity,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFFF8FAFC),
                                                    border: Border(
                                                      bottom: BorderSide(
                                                        color: Colors
                                                            .grey.shade200,
                                                      ),
                                                    ),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      SizedBox(
                                                        height: 34,
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      16),
                                                          child: Row(
                                                            children: [
                                                              Icon(
                                                                Icons
                                                                    .keyboard_alt_outlined,
                                                                size: 15,
                                                                color: Colors
                                                                    .grey
                                                                    .shade700,
                                                              ),
                                                              const SizedBox(
                                                                  width: 6),
                                                              Text(
                                                                s.t('shortcuts_bar_title'),
                                                                style:
                                                                    TextStyle(
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: Colors
                                                                      .grey
                                                                      .shade700,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  width: 10),
                                                              Expanded(
                                                                child:
                                                                    SingleChildScrollView(
                                                                  scrollDirection:
                                                                      Axis
                                                                          .horizontal,
                                                                  child: Row(
                                                                    children: [
                                                                      for (final sc
                                                                          in desktopShortcuts
                                                                              .where((d) => d.pinnedInStrip))
                                                                        Padding(
                                                                          padding:
                                                                              const EdgeInsets.only(right: 6),
                                                                          child:
                                                                              InkWell(
                                                                            onTap:
                                                                                sc.onTrigger,
                                                                            borderRadius:
                                                                                BorderRadius.circular(6),
                                                                            child:
                                                                                Container(
                                                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                                              decoration: BoxDecoration(
                                                                                color: Colors.white,
                                                                                borderRadius: BorderRadius.circular(6),
                                                                                border: Border.all(color: Colors.grey.shade300),
                                                                              ),
                                                                              child: Row(
                                                                                mainAxisSize: MainAxisSize.min,
                                                                                children: [
                                                                                  Container(
                                                                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                                                    decoration: BoxDecoration(
                                                                                      color: primary.withValues(alpha: 0.1),
                                                                                      borderRadius: BorderRadius.circular(4),
                                                                                    ),
                                                                                    child: Text(
                                                                                      sc.keys,
                                                                                      style: TextStyle(
                                                                                        fontSize: 10,
                                                                                        fontWeight: FontWeight.w800,
                                                                                        color: primary,
                                                                                      ),
                                                                                    ),
                                                                                  ),
                                                                                  const SizedBox(width: 5),
                                                                                  Text(
                                                                                    sc.label,
                                                                                    style: const TextStyle(
                                                                                      fontSize: 11,
                                                                                      fontWeight: FontWeight.w600,
                                                                                      color: Color(0xFF334155),
                                                                                    ),
                                                                                  ),
                                                                                ],
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                    ],
                                                                  ),
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  width: 8),
                                                              InkWell(
                                                                onTap: () =>
                                                                    setState(
                                                                  () => _showShortcutsTable =
                                                                      !_showShortcutsTable,
                                                                ),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            6),
                                                                child:
                                                                    Container(
                                                                  padding: const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          8,
                                                                      vertical:
                                                                          3),
                                                                  decoration:
                                                                      BoxDecoration(
                                                                    color: _showShortcutsTable
                                                                        ? primary.withValues(
                                                                            alpha:
                                                                                0.12)
                                                                        : Colors
                                                                            .white,
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                            6),
                                                                    border: Border
                                                                        .all(
                                                                      color: _showShortcutsTable
                                                                          ? primary
                                                                          : Colors
                                                                              .grey
                                                                              .shade300,
                                                                    ),
                                                                  ),
                                                                  child: Row(
                                                                    mainAxisSize:
                                                                        MainAxisSize
                                                                            .min,
                                                                    children: [
                                                                      Text(
                                                                        _showShortcutsTable
                                                                            ? s.t('hide_shortcuts')
                                                                            : s.t('show_shortcuts'),
                                                                        style:
                                                                            TextStyle(
                                                                          fontSize:
                                                                              10.5,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                          color: _showShortcutsTable
                                                                              ? primary
                                                                              : const Color(0xFF334155),
                                                                        ),
                                                                      ),
                                                                      const SizedBox(
                                                                          width:
                                                                              2),
                                                                      Icon(
                                                                        _showShortcutsTable
                                                                            ? Icons.keyboard_arrow_up_rounded
                                                                            : Icons.keyboard_arrow_down_rounded,
                                                                        size:
                                                                            15,
                                                                        color: _showShortcutsTable
                                                                            ? primary
                                                                            : const Color(0xFF334155),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      if (_showShortcutsTable)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .fromLTRB(
                                                                  16, 4, 16, 10),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: Colors.white,
                                                            border: Border(
                                                              top: BorderSide(
                                                                color: Colors
                                                                    .grey
                                                                    .shade200,
                                                              ),
                                                            ),
                                                          ),
                                                          child: Wrap(
                                                            spacing: 8,
                                                            runSpacing: 6,
                                                            children: [
                                                              for (final sc
                                                                  in desktopShortcuts)
                                                                InkWell(
                                                                  onTap: sc
                                                                      .onTrigger,
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              8),
                                                                  child:
                                                                      Container(
                                                                    width: 176,
                                                                    padding: const EdgeInsets
                                                                        .symmetric(
                                                                        horizontal:
                                                                            8,
                                                                        vertical:
                                                                            5),
                                                                    decoration:
                                                                        BoxDecoration(
                                                                      color: const Color(
                                                                          0xFFF8FAFC),
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                              8),
                                                                      border: Border
                                                                          .all(
                                                                        color: Colors
                                                                            .grey
                                                                            .shade200,
                                                                      ),
                                                                    ),
                                                                    child: Row(
                                                                      children: [
                                                                        Container(
                                                                          padding: const EdgeInsets
                                                                              .symmetric(
                                                                              horizontal: 6,
                                                                              vertical: 2),
                                                                          decoration:
                                                                              BoxDecoration(
                                                                            color:
                                                                                primary.withValues(alpha: 0.12),
                                                                            borderRadius:
                                                                                BorderRadius.circular(5),
                                                                          ),
                                                                          child:
                                                                              Text(
                                                                            sc.keys,
                                                                            style:
                                                                                TextStyle(
                                                                              fontSize: 10.5,
                                                                              fontWeight: FontWeight.w800,
                                                                              color: primary,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                        const SizedBox(
                                                                            width:
                                                                                7),
                                                                        Expanded(
                                                                          child:
                                                                              Text(
                                                                            sc.label,
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style:
                                                                                const TextStyle(
                                                                              fontSize: 11.5,
                                                                              fontWeight: FontWeight.w600,
                                                                              color: Color(0xFF1E293B),
                                                                            ),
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
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Center(
                                                    child: ConstrainedBox(
                                                      constraints:
                                                          const BoxConstraints(
                                                              maxWidth: 1200),
                                                      child: allPages[
                                                          effectiveTabIndex],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ),
                                    );
                                  }

                                  // Mobile & Narrow Viewport Layout
                                  return PopScope(
                                    canPop: canExitNow,
                                    onPopInvokedWithResult: (didPop, _) =>
                                        handleShellBack(didPop),
                                    child: Scaffold(
                                      backgroundColor: const Color(0xFFF4F7F6),
                                    appBar: AppBar(
                                      title: Row(
                                        children: [
                                          BusinessLogoAvatar(
                                            profile: profile,
                                            size: 28,
                                            radius: 8,
                                            backgroundColor: Colors.white,
                                            padding: const EdgeInsets.all(2),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              effectiveTabIndex == 0
                                                  ? profile.brandName
                                                  : allNavItems
                                                      .firstWhere(
                                                        (it) =>
                                                            it.index ==
                                                            effectiveTabIndex,
                                                        orElse: () =>
                                                            homeNavItem,
                                                      )
                                                      .label,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 16),
                                            ),
                                          ),
                                        ],
                                      ),
                                      backgroundColor: primary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      toolbarHeight: 50,
                                      titleSpacing: 4,
                                      actions: [
                                        if (RolePermissionMatrix.canAccessTab(
                                            currentRole, 'mobile_pos'))
                                          IconButton(
                                            tooltip: s.t('tile_mobile_pos'),
                                            icon: const Icon(
                                                Icons.point_of_sale_rounded,
                                                size: 19),
                                            onPressed: () => selectTab(23),
                                          ),
                                        if (RolePermissionMatrix.canAccessTab(
                                            currentRole, 'customers'))
                                          IconButton(
                                            tooltip: s.t('tile_customers'),
                                            icon: const Icon(
                                                Icons.people_alt_outlined,
                                                size: 19),
                                            onPressed: openCustomers,
                                          ),
                                        IconButton(
                                          tooltip: s.t('app_language'),
                                          icon: Text(
                                            activeLang == 'ml' ? 'EN' : 'മ',
                                            style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white),
                                          ),
                                          onPressed: () => _toggleLanguage(
                                              context, activeLang, s),
                                        ),
                                        if (RolePermissionMatrix.canAccessTab(
                                            currentRole, 'settings'))
                                          IconButton(
                                            tooltip: s.t('tile_business_app'),
                                            icon: const Icon(
                                                Icons.settings_outlined,
                                                size: 19),
                                            onPressed: openSettings,
                                          ),
                                        const SizedBox(width: 4),
                                      ],
                                    ),
                                    drawer: Drawer(
                                      width: 288,
                                      backgroundColor: Colors.white,
                                      child: SafeArea(
                                        child: Column(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      14, 12, 10, 12),
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  bottom: BorderSide(
                                                    color: Colors.grey.shade200,
                                                  ),
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  BusinessLogoAvatar(
                                                    profile: profile,
                                                    size: 36,
                                                    radius: 9,
                                                    backgroundColor:
                                                        Colors.grey.shade50,
                                                    padding:
                                                        const EdgeInsets.all(2),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          profile.brandName,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 15,
                                                          ),
                                                        ),
                                                        if (roleAssignments
                                                            .isNotEmpty)
                                                          Text(
                                                            '${s.t("current_role_label")}: ${currentRole.toUpperCase()}',
                                                            style: TextStyle(
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color: primary,
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  IconButton(
                                                    onPressed: () =>
                                                        Navigator.pop(context),
                                                    icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 20),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              child: ListView(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        10, 8, 10, 16),
                                                children: [
                                                  ListTile(
                                                    dense: true,
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                    ),
                                                    selected:
                                                        effectiveTabIndex == 0,
                                                    selectedTileColor:
                                                        primary.withValues(
                                                            alpha: 0.12),
                                                    leading: Icon(
                                                      effectiveTabIndex == 0
                                                          ? Icons
                                                              .dashboard_rounded
                                                          : Icons
                                                              .dashboard_outlined,
                                                      color:
                                                          effectiveTabIndex == 0
                                                              ? primary
                                                              : Colors.grey
                                                                  .shade700,
                                                    ),
                                                    title: Text(
                                                      s.t('nav_home'),
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 13.5,
                                                        color:
                                                            effectiveTabIndex ==
                                                                    0
                                                                ? primary
                                                                : Colors
                                                                    .black87,
                                                      ),
                                                    ),
                                                    onTap: () {
                                                      Navigator.pop(context);
                                                      selectTab(0);
                                                    },
                                                  ),
                                                  if (pinnedSidebarItems
                                                      .isNotEmpty) ...[
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets
                                                              .fromLTRB(
                                                              8, 8, 8, 4),
                                                      child: Text(
                                                        s.t('sidebar_pinned'),
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: Colors
                                                              .grey.shade600,
                                                        ),
                                                      ),
                                                    ),
                                                    for (final item
                                                        in pinnedSidebarItems)
                                                      ListTile(
                                                        dense: true,
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(9),
                                                        ),
                                                        selected:
                                                            effectiveTabIndex ==
                                                                item.index,
                                                        selectedTileColor:
                                                            primary.withValues(
                                                                alpha: 0.12),
                                                        leading: Icon(
                                                          item.icon,
                                                          size: 19,
                                                          color:
                                                              effectiveTabIndex ==
                                                                      item.index
                                                                  ? primary
                                                                  : Colors.grey
                                                                      .shade700,
                                                        ),
                                                        title: Text(
                                                          item.label,
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                        onTap: () {
                                                          Navigator.pop(
                                                              context);
                                                          selectTab(item.index);
                                                        },
                                                      ),
                                                  ],
                                                  const SizedBox(height: 6),
                                                  for (final cat
                                                      in sidebarCategories) ...[
                                                    Builder(
                                                      builder: (ctx) {
                                                        final isOpen =
                                                            _expandedCategoryIds
                                                                .contains(
                                                                    cat.id);
                                                        final hasActive = cat
                                                            .items
                                                            .any((it) =>
                                                                it.index ==
                                                                effectiveTabIndex);
                                                        return Column(
                                                          children: [
                                                            const SizedBox(
                                                                height: 4),
                                                            InkWell(
                                                              onTap: () =>
                                                                  _toggleCategory(
                                                                      cat.id),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          10),
                                                              child: Container(
                                                                padding:
                                                                    const EdgeInsets
                                                                        .symmetric(
                                                                  horizontal:
                                                                      10,
                                                                  vertical: 9,
                                                                ),
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: isOpen ||
                                                                          hasActive
                                                                      ? primary.withValues(
                                                                          alpha:
                                                                              0.08)
                                                                      : Colors
                                                                          .grey
                                                                          .shade100,
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              10),
                                                                ),
                                                                child: Row(
                                                                  children: [
                                                                    Icon(
                                                                      cat.icon,
                                                                      size: 17,
                                                                      color: isOpen ||
                                                                              hasActive
                                                                          ? primary
                                                                          : Colors
                                                                              .grey
                                                                              .shade700,
                                                                    ),
                                                                    const SizedBox(
                                                                        width:
                                                                            9),
                                                                    Expanded(
                                                                      child:
                                                                          Text(
                                                                        cat.title,
                                                                        style:
                                                                            TextStyle(
                                                                          fontSize:
                                                                              13,
                                                                          fontWeight:
                                                                              FontWeight.w800,
                                                                          color: isOpen || hasActive
                                                                              ? primary
                                                                              : Colors.black87,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                    Icon(
                                                                      isOpen
                                                                          ? Icons
                                                                              .expand_less_rounded
                                                                          : Icons
                                                                              .expand_more_rounded,
                                                                      size: 19,
                                                                      color: isOpen ||
                                                                              hasActive
                                                                          ? primary
                                                                          : Colors
                                                                              .grey
                                                                              .shade600,
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                            if (isOpen)
                                                              for (final item
                                                                  in cat.items)
                                                                ListTile(
                                                                  dense: true,
                                                                  contentPadding:
                                                                      const EdgeInsets
                                                                          .only(
                                                                    left: 20,
                                                                    right: 8,
                                                                  ),
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  shape:
                                                                      RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(9),
                                                                  ),
                                                                  selected:
                                                                      effectiveTabIndex ==
                                                                          item.index,
                                                                  selectedTileColor:
                                                                      primary.withValues(
                                                                          alpha:
                                                                              0.12),
                                                                  leading: Icon(
                                                                    effectiveTabIndex ==
                                                                            item
                                                                                .index
                                                                        ? item
                                                                            .selectedIcon
                                                                        : item
                                                                            .icon,
                                                                    size: 18,
                                                                    color: effectiveTabIndex ==
                                                                            item
                                                                                .index
                                                                        ? primary
                                                                        : Colors
                                                                            .grey
                                                                            .shade700,
                                                                  ),
                                                                  title: Text(
                                                                    item.label,
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          12.5,
                                                                      fontWeight: effectiveTabIndex ==
                                                                              item.index
                                                                          ? FontWeight
                                                                              .w700
                                                                          : FontWeight
                                                                              .w500,
                                                                      color: effectiveTabIndex ==
                                                                              item.index
                                                                          ? primary
                                                                          : Colors
                                                                              .black87,
                                                                    ),
                                                                  ),
                                                                  onTap: () {
                                                                    Navigator.pop(
                                                                        ctx);
                                                                    selectTab(item
                                                                        .index);
                                                                  },
                                                                ),
                                                          ],
                                                        );
                                                      },
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const Divider(height: 1),
                                            ListTile(
                                              dense: true,
                                              leading: Icon(
                                                Icons.logout,
                                                color: Colors.red.shade700,
                                                size: 19,
                                              ),
                                              title: Text(
                                                s.t('sign_out'),
                                                style: TextStyle(
                                                  color: Colors.red.shade700,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              onTap: () async {
                                                Navigator.pop(context);
                                                final ok = await UiHelpers
                                                    .confirmDialog(
                                                  context,
                                                  title:
                                                      s.t('confirm_sign_out'),
                                                  message: s.t('sign_out_q'),
                                                  confirmLabel: s.t('sign_out'),
                                                  cancelLabel: s.t('cancel'),
                                                  isDestructive: true,
                                                );
                                                if (ok) {
                                                  await FirebaseAuth.instance
                                                      .signOut();
                                                }
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    body: allPages[effectiveTabIndex],
                                    bottomNavigationBar: NavigationBar(
                                      height: 60,
                                      selectedIndex: mobileNavIndex,
                                      labelBehavior:
                                          NavigationDestinationLabelBehavior
                                              .alwaysShow,
                                      onDestinationSelected: (navIdx) =>
                                          selectTab(navIdx == 4 ? 10 : navIdx),
                                      destinations: [
                                        NavigationDestination(
                                          icon: const Icon(
                                              Icons.dashboard_outlined,
                                              size: 21),
                                          selectedIcon: const Icon(
                                              Icons.dashboard,
                                              size: 21),
                                          label: s.t('nav_home'),
                                        ),
                                        NavigationDestination(
                                          icon: const Icon(
                                              Icons
                                                  .format_list_numbered_rounded,
                                              size: 21),
                                          selectedIcon: const Icon(
                                              Icons
                                                  .format_list_numbered_rounded,
                                              size: 21),
                                          label: s.t('nav_templates'),
                                        ),
                                        NavigationDestination(
                                          icon: const Icon(
                                              Icons.add_shopping_cart_rounded,
                                              size: 21),
                                          selectedIcon: const Icon(
                                              Icons.add_shopping_cart_rounded,
                                              size: 21),
                                          label: s.t('nav_new_order'),
                                        ),
                                        NavigationDestination(
                                          icon: const Icon(
                                              Icons.receipt_long_outlined,
                                              size: 21),
                                          selectedIcon: const Icon(
                                              Icons.receipt_long,
                                              size: 21),
                                          label: s.t('nav_orders'),
                                        ),
                                        NavigationDestination(
                                          icon: const Icon(
                                              Icons.picture_as_pdf_outlined,
                                              size: 21),
                                          selectedIcon: const Icon(
                                              Icons.picture_as_pdf_rounded,
                                              size: 21),
                                          label: s.t('nav_bills'),
                                        ),
                                      ],
                                    ),
                                    ),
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
                    },
                  ),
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

class _SidebarCategory {
  final String id;
  final String title;
  final IconData icon;
  final List<_SidebarItem> items;

  const _SidebarCategory({
    required this.id,
    required this.title,
    required this.icon,
    required this.items,
  });
}

class _SidebarItem {
  final String keyId;
  final int index;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool pinnable;

  const _SidebarItem({
    required this.keyId,
    required this.index,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.pinnable = true,
  });
}

class _DesktopShortcutItem {
  final String keys;
  final String label;
  final String? tabKeyId;
  final VoidCallback onTrigger;
  final bool pinnedInStrip;

  const _DesktopShortcutItem({
    required this.keys,
    required this.label,
    required this.onTrigger,
    this.tabKeyId,
    this.pinnedInStrip = false,
  });
}
