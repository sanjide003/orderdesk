import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/business_profile.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/template_model.dart';
import '../services/app_strings.dart';
import '../services/app_version_service.dart';
import '../services/firestore_service.dart';
import '../services/lakfa_seed_data.dart';
import '../services/sidebar_search_service.dart';
import '../services/ui_helpers.dart';
import '../widgets/compact_ui.dart';
import '../widgets/update_dialog.dart';
import 'analytics_backup_screen.dart';
import 'bills_screen.dart';
import 'bin_screen.dart';
import 'bulk_whatsapp_screen.dart';
import 'cash_bank_screen.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'erp_plan_screen.dart';
import 'governance_security_screen.dart';
import 'gst_reports_screen.dart';
import 'income_expense_screen.dart';
import 'message_history_screen.dart';
import 'new_order_screen.dart';
import 'orders_screen.dart';
import 'production_screen.dart';
import 'products_screen.dart';
import 'purchases_screen.dart';
import 'quotations_returns_screen.dart';
import 'raw_materials_screen.dart';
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
                          return StreamBuilder<List<TemplateModel>>(
                            stream: _service.watchTemplates(),
                            builder: (context, tplSnap) {
                              final templates =
                                  tplSnap.data ?? LakfaSeedData.templates;
                              return StreamBuilder<List<OrderModel>>(
                                stream: _service.watchOrders(),
                                builder: (context, ordSnap) {
                                  final orders = ordSnap.data ?? [];
                                  return StreamBuilder<List<StaffRoleAccess>>(
                                    stream: _service.watchStaffRoles(),
                                    builder: (context, roleSnap) {
                                      final roleAssignments = roleSnap.data ??
                                          const <StaffRoleAccess>[];
                                      final currentRole =
                                          RolePermissionMatrix.resolveUserRole(
                                        userEmail: FirebaseAuth
                                            .instance.currentUser?.email,
                                        roleAssignments: roleAssignments,
                                      );

                                  void selectTab(int i) {
                                    if (i == _tabIndex) return;
                                    _backExitTimer?.cancel();
                                    setState(() {
                                      _lastBackPressedAt = null;
                                      _tabHistory.add(_tabIndex);
                                      if (_tabHistory.length > 25) {
                                        _tabHistory.removeAt(0);
                                      }
                                      _tabIndex = i;
                                    });
                                  }

                                  final isMobileShellTab =
                                      _tabIndex <= 3 || _tabIndex == 10;
                                  final mobileTab =
                                      isMobileShellTab ? _tabIndex : 0;
                                  final mobileNavIndex = _tabIndex == 10
                                      ? 4
                                      : (mobileTab <= 3 ? mobileTab : 0);
                                  final activeTab =
                                      isDesktop ? _tabIndex : mobileTab;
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
                                        var prev = _tabHistory.removeLast();
                                        if (!isDesktop &&
                                            prev > 3 &&
                                            prev != 10) {
                                          prev = 0;
                                        }
                                        _tabIndex = prev;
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
                                    ),
                                    OrdersScreen(
                                      service: _service,
                                      profile: profile,
                                      rules: rules,
                                      products: products,
                                      templates: templates,
                                      orders: orders,
                                      s: s,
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
                                  ];

                                  final homeNavItem = _SidebarItem(
                                    keyId: 'home',
                                    index: 0,
                                    icon: Icons.dashboard_outlined,
                                    selectedIcon: Icons.dashboard_rounded,
                                    label: s.t('nav_home'),
                                    pinnable: false,
                                  );

                                  final rawSidebarCategories = [
                                    _SidebarCategory(
                                      title: s.t('ws_sales_billing'),
                                      items: [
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
                                          label: s.t('tile_orders'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'quotations_returns',
                                          index: 20,
                                          icon:
                                              Icons.assignment_return_outlined,
                                          selectedIcon:
                                              Icons.assignment_return_rounded,
                                          label:
                                              s.t('tile_quotations_returns'),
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
                                          keyId: 'products',
                                          index: 4,
                                          icon: Icons.inventory_2_outlined,
                                          selectedIcon:
                                              Icons.inventory_2_rounded,
                                          label: s.t('tile_products'),
                                        ),
                                      ],
                                    ),
                                    _SidebarCategory(
                                      title: s.t('ws_purchase_manufacturing'),
                                      items: [
                                        _SidebarItem(
                                          keyId: 'raw_materials',
                                          index: 16,
                                          icon: Icons.grain_outlined,
                                          selectedIcon: Icons.grain_rounded,
                                          label: s.t('tile_raw_materials'),
                                        ),
                                        _SidebarItem(
                                          keyId: 'purchases',
                                          index: 15,
                                          icon: Icons.shopping_bag_outlined,
                                          selectedIcon:
                                              Icons.shopping_bag_rounded,
                                          label: s.t('tile_purchases'),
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
                                      ],
                                    ),
                                    _SidebarCategory(
                                      title: s.t('ws_accounts_gst'),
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
                                      title: s.t('ws_customers_whatsapp'),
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
                                      title: s.t('ws_system_settings'),
                                      items: [
                                        _SidebarItem(
                                          keyId: 'erp_plan',
                                          index: 14,
                                          icon: Icons.fact_check_outlined,
                                          selectedIcon:
                                              Icons.fact_check_rounded,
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
                                        title: cat.title,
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
                                        title: cat.title,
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
                                    return CallbackShortcuts(
                                      bindings: <ShortcutActivator,
                                          VoidCallback>{
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyK,
                                          control: true,
                                        ): _activateSidebarSearch,
                                        const SingleActivator(
                                          LogicalKeyboardKey.keyK,
                                          meta: true,
                                        ): _activateSidebarSearch,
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
                                                      ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(9),
                                                        child: Image.asset(
                                                          'assets/images/app_logo.png',
                                                          width: 32,
                                                          height: 32,
                                                          fit: BoxFit.cover,
                                                        ),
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
                                                          if (homeMatches ||
                                                              !isSearching ||
                                                              cat !=
                                                                  filteredCategories
                                                                      .first)
                                                            Divider(
                                                              height: 14,
                                                              thickness: 1,
                                                              color: Colors.grey
                                                                  .shade200,
                                                            ),
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .fromLTRB(
                                                                    8,
                                                                    2,
                                                                    8,
                                                                    5),
                                                            child: Text(
                                                              cat.title,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: Colors
                                                                    .grey
                                                                    .shade600,
                                                              ),
                                                            ),
                                                          ),
                                                        ] else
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
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: Image.asset(
                                              'assets/images/app_logo.png',
                                              width: 28,
                                              height: 28,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Text(
                                              profile.brandName,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 17),
                                            ),
                                          ),
                                        ],
                                      ),
                                      backgroundColor: primary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      toolbarHeight: 50,
                                      titleSpacing: 12,
                                      actions: [
                                        IconButton(
                                          tooltip: s.t('tile_customers'),
                                          icon: const Icon(
                                              Icons.people_alt_outlined,
                                              size: 19),
                                          onPressed: openCustomers,
                                        ),
                                        IconButton(
                                          tooltip: s.t('bin_title'),
                                          icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 19),
                                          onPressed: openBin,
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
                                    body: allPages[mobileTab],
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
  final String title;
  final List<_SidebarItem> items;

  const _SidebarCategory({
    required this.title,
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
