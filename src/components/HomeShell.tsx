import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Archive,
  BarChart3,
  BookOpen,
  Boxes,
  Building2,
  Calculator,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  ClipboardCheck,
  CreditCard,
  Factory,
  FileCheck2,
  FileSpreadsheet,
  FileText,
  History,
  Home,
  Keyboard,
  Landmark,
  Languages,
  Layers,
  ListChecks,
  LogOut,
  MapPin,
  Menu,
  MessageSquare,
  Package,
  Pin,
  PinOff,
  Receipt,
  RotateCcw,
  RotateCw,
  ScanBarcode,
  Search,
  Send,
  Settings,
  ShieldCheck,
  ShoppingBag,
  Smartphone,
  Sparkles,
  Truck,
  Users,
  Wallet,
  X,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import { AppStrings } from '../services/appStrings';
import { ROLE_PERMISSION_MATRIX, isNativeCapacitorApp, resolveApkDownloadUrl } from '../types/models';
import { sidebarSearchMatches } from '../services/sidebarSearchService';
import { Modal } from './CommonUi';

export interface NavEntry {
  keyId: string;
  labelKey: string;
  fallbackLabel: string;
  icon: React.ComponentType<{ className?: string }>;
  categoryId: string;
}

export interface NavCategory {
  id: string;
  titleKey: string;
  fallbackTitle: string;
}

export const NAV_CATEGORIES: NavCategory[] = [
  { id: 'sale', titleKey: 'cat_sale', fallbackTitle: 'Sale & Billing' },
  { id: 'purchase', titleKey: 'cat_purchase', fallbackTitle: 'Purchase & Payables' },
  { id: 'inventory', titleKey: 'cat_inventory', fallbackTitle: 'Inventory & Mfg' },
  { id: 'accounts', titleKey: 'cat_accounts', fallbackTitle: 'Accounts & GST' },
  { id: 'crm', titleKey: 'cat_crm', fallbackTitle: 'Customers & WhatsApp' },
  { id: 'system', titleKey: 'cat_system', fallbackTitle: 'Governance & Settings' },
];

export const ALL_NAV_ENTRIES: NavEntry[] = [
  { keyId: 'home', labelKey: 'nav_home', fallbackLabel: 'Dashboard', icon: Home, categoryId: 'sale' },
  { keyId: 'mobile_pos', labelKey: 'nav_mobile_pos', fallbackLabel: 'Mobile POS', icon: ScanBarcode, categoryId: 'sale' },
  { keyId: 'new_order', labelKey: 'nav_new_order', fallbackLabel: 'New Order', icon: Calculator, categoryId: 'sale' },
  { keyId: 'orders', labelKey: 'nav_orders', fallbackLabel: 'Orders CRM', icon: ListChecks, categoryId: 'sale' },
  { keyId: 'bills', labelKey: 'nav_bills', fallbackLabel: 'Bills & Print', icon: FileText, categoryId: 'sale' },
  { keyId: 'payment_in', labelKey: 'nav_payment_in', fallbackLabel: 'Payment-In', icon: CreditCard, categoryId: 'sale' },
  { keyId: 'sale_return', labelKey: 'nav_sale_return', fallbackLabel: 'Sale Return / CN', icon: RotateCcw, categoryId: 'sale' },
  { keyId: 'quotations_returns', labelKey: 'nav_quotes_returns', fallbackLabel: 'Quotes & Returns', icon: FileCheck2, categoryId: 'sale' },
  { keyId: 'proforma_invoice', labelKey: 'nav_proforma', fallbackLabel: 'Proforma Invoice', icon: FileSpreadsheet, categoryId: 'sale' },
  { keyId: 'sale_order', labelKey: 'nav_sale_order', fallbackLabel: 'Sale Order', icon: ShoppingBag, categoryId: 'sale' },
  { keyId: 'delivery_challan', labelKey: 'nav_delivery_challan', fallbackLabel: 'Delivery Challan', icon: Truck, categoryId: 'sale' },
  { keyId: 'customer_ledger', labelKey: 'nav_customer_ledger', fallbackLabel: 'Customer Ledger', icon: BookOpen, categoryId: 'sale' },
  { keyId: 'routes_commissions', labelKey: 'tile_routes_commissions', fallbackLabel: 'Routes & Commissions', icon: MapPin, categoryId: 'sale' },

  { keyId: 'purchases', labelKey: 'nav_purchases', fallbackLabel: 'Purchases', icon: Receipt, categoryId: 'purchase' },
  { keyId: 'purchase_order', labelKey: 'nav_purchase_order', fallbackLabel: 'Purchase Order', icon: ClipboardCheck, categoryId: 'purchase' },
  { keyId: 'payment_out', labelKey: 'nav_payment_out', fallbackLabel: 'Payment-Out', icon: Wallet, categoryId: 'purchase' },
  { keyId: 'purchase_return', labelKey: 'nav_purchase_return', fallbackLabel: 'Purchase Return / DN', icon: RotateCw, categoryId: 'purchase' },
  { keyId: 'supplier_ledger', labelKey: 'nav_supplier_ledger', fallbackLabel: 'Supplier Ledger', icon: Building2, categoryId: 'purchase' },

  { keyId: 'products', labelKey: 'tile_products', fallbackLabel: 'Products & Packs', icon: Package, categoryId: 'inventory' },
  { keyId: 'raw_materials', labelKey: 'nav_raw_materials', fallbackLabel: 'Raw Materials', icon: Boxes, categoryId: 'inventory' },
  { keyId: 'production', labelKey: 'nav_production', fallbackLabel: 'Production & BOM', icon: Factory, categoryId: 'inventory' },
  { keyId: 'stock_ledger', labelKey: 'nav_stock_ledger', fallbackLabel: 'Stock Valuation', icon: Layers, categoryId: 'inventory' },
  { keyId: 'branch_transfers', labelKey: 'tile_branch_transfers', fallbackLabel: 'Branch Transfers', icon: Truck, categoryId: 'inventory' },

  { keyId: 'income_expense', labelKey: 'nav_income_expense', fallbackLabel: 'Income & Expense', icon: Wallet, categoryId: 'accounts' },
  { keyId: 'cash_bank', labelKey: 'nav_cash_bank', fallbackLabel: 'Cash & Bank', icon: Landmark, categoryId: 'accounts' },
  { keyId: 'staff_payroll', labelKey: 'nav_staff_payroll', fallbackLabel: 'Staff & Payroll', icon: Users, categoryId: 'accounts' },
  { keyId: 'gst_reports', labelKey: 'nav_gst_reports', fallbackLabel: 'P&L, GST & Balance', icon: BarChart3, categoryId: 'accounts' },
  { keyId: 'analytics_backup', labelKey: 'nav_analytics_backup', fallbackLabel: 'Analytics & Backup', icon: Sparkles, categoryId: 'accounts' },

  { keyId: 'customers', labelKey: 'nav_customers', fallbackLabel: 'Customers', icon: Users, categoryId: 'crm' },
  { keyId: 'templates', labelKey: 'nav_templates', fallbackLabel: 'WA Templates', icon: MessageSquare, categoryId: 'crm' },
  { keyId: 'bulk_whatsapp', labelKey: 'nav_bulk_wa', fallbackLabel: 'Bulk WhatsApp', icon: Send, categoryId: 'crm' },
  { keyId: 'message_logs', labelKey: 'nav_logs', fallbackLabel: 'Message Logs', icon: History, categoryId: 'crm' },

  { keyId: 'erp_plan', labelKey: 'nav_erp_plan', fallbackLabel: 'App Guide & Modules', icon: BookOpen, categoryId: 'system' },
  { keyId: 'governance', labelKey: 'nav_governance', fallbackLabel: 'Roles, Units & Audit', icon: ShieldCheck, categoryId: 'system' },
  { keyId: 'settings', labelKey: 'nav_settings', fallbackLabel: 'Settings & Profile', icon: Settings, categoryId: 'system' },
  { keyId: 'bin', labelKey: 'nav_bin', fallbackLabel: 'Recycle Bin', icon: Archive, categoryId: 'system' },
];

export const HomeShell: React.FC<{
  activeTab: string;
  onSelectTab: (keyId: string) => void;
  children: React.ReactNode;
}> = ({ activeTab, onSelectTab, children }) => {
  const {
    profile,
    effectiveRole,
    activeEmail,
    assignedUnit,
    isDemoMode,
    syncStatus,
    syncError,
    updateAppLanguage,
    togglePinnedTab,
    signOut,
  } = useDataStore();

  const s = new AppStrings(profile.appLanguage);
  const [sidebarExpanded, setSidebarExpanded] = useState(true);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [expandedCats, setExpandedCats] = useState<string[]>(() => {
    const entry = ALL_NAV_ENTRIES.find((x) => x.keyId === activeTab);
    return [entry?.categoryId || 'sale'];
  });
  const [searchQuery, setSearchQuery] = useState('');
  const [showShortcuts, setShowShortcuts] = useState(false);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const apkUrl = resolveApkDownloadUrl(profile);
  const showApkLink = !isNativeCapacitorApp() && Boolean(apkUrl);

  const labelFor = (e: NavEntry) => {
    const t = s.t(e.labelKey);
    return t === e.labelKey ? e.fallbackLabel : t;
  };
  const catTitleFor = (c: NavCategory) => {
    const t = s.t(c.titleKey);
    return t === c.titleKey ? c.fallbackTitle : t;
  };

  const allowedEntries = useMemo(
    () => ALL_NAV_ENTRIES.filter((e) => ROLE_PERMISSION_MATRIX.canAccessTab(effectiveRole, e.keyId)),
    [effectiveRole],
  );

  const filteredEntries = useMemo(() => {
    if (!searchQuery.trim()) return allowedEntries;
    return allowedEntries.filter((e) => {
      const cat = NAV_CATEGORIES.find((c) => c.id === e.categoryId);
      return sidebarSearchMatches({
        query: searchQuery,
        keyId: e.keyId,
        label: labelFor(e),
        categoryTitle: cat ? catTitleFor(cat) : '',
      });
    });
  }, [allowedEntries, searchQuery, profile.appLanguage]);

  const pinnedEntries = useMemo(
    () =>
      profile.pinnedTabs
        .map((id) => allowedEntries.find((e) => e.keyId === id))
        .filter((x): x is NavEntry => Boolean(x)),
    [profile.pinnedTabs, allowedEntries],
  );

  // Global keyboard shortcuts matching HomeShell
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setSidebarExpanded(true);
        setTimeout(() => searchInputRef.current?.focus(), 20);
      } else if (e.key === '?' && (e.altKey || e.shiftKey) && document.activeElement?.tagName !== 'INPUT' && document.activeElement?.tagName !== 'TEXTAREA') {
        e.preventDefault();
        setShowShortcuts((v) => !v);
      } else if (e.altKey && e.key.toLowerCase() === 'b') {
        e.preventDefault();
        setSidebarExpanded((v) => !v);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  const toggleCategory = (catId: string) => {
    setExpandedCats((prev) =>
      prev.includes(catId) ? prev.filter((id) => id !== catId) : [...prev, catId],
    );
  };

  const handleNav = (keyId: string) => {
    onSelectTab(keyId);
    setMobileMenuOpen(false);
    const entry = ALL_NAV_ENTRIES.find((x) => x.keyId === keyId);
    if (entry) {
      setExpandedCats((prev) =>
        prev.includes(entry.categoryId) ? prev : [...prev, entry.categoryId],
      );
    }
  };

  const renderSidebarBody = (compact: boolean) => (
    <div className="flex h-full flex-col bg-white">
      {/* Brand header */}
      <div className="flex items-center justify-between border-b border-slate-200 px-3 py-3">
        {!compact && (
          <div className="flex min-w-0 items-center gap-2.5">
            <img
              src={`${import.meta.env.BASE_URL}favicon.png`}
              alt="OrderDesk"
              className="h-8 w-8 shrink-0 rounded-lg border border-slate-200 object-contain p-0.5"
            />
            <div className="min-w-0">
              <div className="truncate text-xs font-extrabold text-slate-900">
                {profile.brandName || 'OrderDesk'}
              </div>
              <div className="truncate text-[10px] text-slate-500">
                {ROLE_PERMISSION_MATRIX.roleLabel(effectiveRole)}
                {isDemoMode ? ' (Local)' : ''}
              </div>
            </div>
          </div>
        )}
        <button
          type="button"
          onClick={() => setSidebarExpanded((v) => !v)}
          title="Toggle Sidebar (Alt+B)"
          className="hidden rounded-lg p-1.5 text-slate-500 hover:bg-slate-100 lg:inline-flex"
        >
          {compact ? <ChevronRight className="h-4 w-4" /> : <ChevronLeft className="h-4 w-4" />}
        </button>
      </div>

      {/* Bilingual search */}
      {!compact && (
        <div className="border-b border-slate-100 px-2.5 py-2">
          <div className="relative">
            <Search className="pointer-events-none absolute left-2.5 top-2 h-3.5 w-3.5 text-slate-400" />
            <input
              ref={searchInputRef}
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search (Ctrl+K)..."
              className="w-full rounded-lg border border-slate-200 bg-slate-50 py-1.5 pl-8 pr-7 text-xs focus:border-teal-600 focus:bg-white focus:outline-none"
            />
            {searchQuery && (
              <button
                type="button"
                onClick={() => setSearchQuery('')}
                className="absolute right-2 top-1.5 text-slate-400 hover:text-slate-700"
              >
                <X className="h-3.5 w-3.5" />
              </button>
            )}
          </div>
        </div>
      )}

      {/* Navigation list */}
      <div className="flex-1 overflow-y-auto px-2 py-2">
        {/* Pinned shortcuts */}
        {!compact && !searchQuery && pinnedEntries.length > 0 && (
          <div className="mb-3">
            <div className="mb-1 px-2 text-[10px] font-bold uppercase tracking-wider text-slate-400">
              Quick Access
            </div>
            <div className="space-y-0.5">
              {pinnedEntries.map((e) => {
                const Icon = e.icon;
                const active = activeTab === e.keyId;
                return (
                  <button
                    key={`pin_${e.keyId}`}
                    type="button"
                    onClick={() => handleNav(e.keyId)}
                    className={`flex w-full items-center gap-2 rounded-lg px-2.5 py-1.5 text-xs font-semibold transition-colors ${
                      active
                        ? 'od-primary-bg text-white'
                        : 'text-slate-700 hover:bg-slate-100'
                    }`}
                  >
                    <Icon className="h-3.5 w-3.5 shrink-0" />
                    <span className="truncate">{labelFor(e)}</span>
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Search results OR Categorized accordions */}
        {searchQuery ? (
          <div className="space-y-0.5">
            {filteredEntries.map((e) => {
              const Icon = e.icon;
              const active = activeTab === e.keyId;
              return (
                <button
                  key={e.keyId}
                  type="button"
                  onClick={() => handleNav(e.keyId)}
                  className={`flex w-full items-center gap-2 rounded-lg px-2.5 py-1.5 text-xs font-semibold ${
                    active ? 'od-primary-bg text-white' : 'text-slate-700 hover:bg-slate-100'
                  }`}
                >
                  <Icon className="h-3.5 w-3.5 shrink-0" />
                  <span className="truncate">{labelFor(e)}</span>
                </button>
              );
            })}
            {filteredEntries.length === 0 && (
              <div className="p-3 text-center text-xs text-slate-400">No matching modules</div>
            )}
          </div>
        ) : compact ? (
          <div className="space-y-1">
            {allowedEntries.map((e) => {
              const Icon = e.icon;
              const active = activeTab === e.keyId;
              return (
                <button
                  key={e.keyId}
                  type="button"
                  title={labelFor(e)}
                  onClick={() => handleNav(e.keyId)}
                  className={`flex w-full items-center justify-center rounded-lg p-2 ${
                    active ? 'od-primary-bg text-white' : 'text-slate-600 hover:bg-slate-100'
                  }`}
                >
                  <Icon className="h-4 w-4" />
                </button>
              );
            })}
          </div>
        ) : (
          <div className="space-y-1.5">
            {NAV_CATEGORIES.map((cat) => {
              const items = allowedEntries.filter((e) => e.categoryId === cat.id);
              if (items.length === 0) return null;
              const isOpen = expandedCats.includes(cat.id);
              return (
                <div key={cat.id} className="rounded-lg border border-slate-100 bg-slate-50/40">
                  <button
                    type="button"
                    aria-expanded={isOpen}
                    onClick={() => toggleCategory(cat.id)}
                    className="flex w-full items-center justify-between px-2.5 py-1.5 text-[11px] font-bold uppercase tracking-wide text-slate-600 hover:text-slate-900"
                  >
                    <span>{catTitleFor(cat)}</span>
                    {isOpen ? <ChevronUp className="h-3.5 w-3.5" /> : <ChevronDown className="h-3.5 w-3.5" />}
                  </button>
                  {isOpen && (
                    <div className="space-y-0.5 px-1 pb-1.5">
                      {items.map((e) => {
                        const Icon = e.icon;
                        const active = activeTab === e.keyId;
                        const isPinned = profile.pinnedTabs.includes(e.keyId);
                        return (
                          <div
                            key={e.keyId}
                            className={`group flex items-center rounded-lg ${
                              active ? 'od-primary-bg text-white' : 'text-slate-700 hover:bg-white'
                            }`}
                          >
                            <button
                              type="button"
                              onClick={() => handleNav(e.keyId)}
                              className="flex min-w-0 flex-1 items-center gap-2 px-2 py-1.5 text-left text-xs font-medium"
                            >
                              <Icon className="h-3.5 w-3.5 shrink-0" />
                              <span className="truncate">{labelFor(e)}</span>
                            </button>
                            <button
                              type="button"
                              title={isPinned ? 'Unpin' : 'Pin to Quick Access'}
                              onClick={() => togglePinnedTab(e.keyId)}
                              className={`mr-1 rounded p-1 opacity-0 transition-opacity group-hover:opacity-100 ${
                                active ? 'text-white/80 hover:text-white' : 'text-slate-400 hover:text-slate-700'
                              }`}
                            >
                              {isPinned ? <PinOff className="h-3 w-3" /> : <Pin className="h-3 w-3" />}
                            </button>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Footer actions */}
      <div className="border-t border-slate-200 p-2">
        {!compact && showApkLink && (
          <a
            href={apkUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="mb-2 flex items-center justify-center gap-1.5 rounded-lg border border-teal-200 bg-teal-50/70 px-2.5 py-1.5 text-[11px] font-bold text-teal-800 hover:bg-teal-100/70"
          >
            <Smartphone className="h-3.5 w-3.5 shrink-0" />
            <span className="truncate">Download Android APK</span>
          </a>
        )}
        {!compact && (
          <div className="mb-2 truncate px-2 text-[10px] text-slate-500">
            {activeEmail}
            {assignedUnit ? ` · ${assignedUnit.code}` : ''}
          </div>
        )}
        <div className={`flex ${compact ? 'flex-col gap-1' : 'items-center justify-between gap-1'}`}>
          <button
            type="button"
            title="Switch Language (EN / ML)"
            onClick={() => updateAppLanguage(profile.appLanguage === 'ml' ? 'en' : 'ml')}
            className="inline-flex items-center justify-center gap-1 rounded-lg border border-slate-200 px-2 py-1.5 text-[11px] font-bold text-slate-700 hover:bg-slate-50"
          >
            <Languages className="h-3.5 w-3.5" />
            {!compact && profile.appLanguage.toUpperCase()}
          </button>
          {!compact && (
            <button
              type="button"
              title="Keyboard Shortcuts"
              onClick={() => setShowShortcuts(true)}
              className="rounded-lg border border-slate-200 p-1.5 text-slate-600 hover:bg-slate-50"
            >
              <Keyboard className="h-3.5 w-3.5" />
            </button>
          )}
          <button
            type="button"
            title={s.t('sign_out')}
            onClick={signOut}
            className="inline-flex items-center justify-center gap-1 rounded-lg border border-rose-200 bg-rose-50 px-2 py-1.5 text-[11px] font-bold text-rose-700 hover:bg-rose-100"
          >
            <LogOut className="h-3.5 w-3.5" />
            {!compact && <span>Exit</span>}
          </button>
        </div>
      </div>
    </div>
  );

  return (
    <div className="flex h-screen w-screen overflow-hidden bg-[#F4F7F6]">
      {/* Desktop Sidebar */}
      <aside
        className={`no-print hidden h-full shrink-0 border-r border-slate-200 transition-all duration-150 lg:block ${
          sidebarExpanded ? 'w-64' : 'w-16'
        }`}
      >
        {renderSidebarBody(!sidebarExpanded)}
      </aside>

      {/* Mobile Drawer */}
      {mobileMenuOpen && (
        <div
          className="fixed inset-0 z-50 flex bg-slate-900/50 lg:hidden"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setMobileMenuOpen(false);
          }}
        >
          <div className="h-full w-72 bg-white shadow-xl">{renderSidebarBody(false)}</div>
        </div>
      )}

      {/* Main Content */}
      <div className="flex min-w-0 flex-1 flex-col overflow-hidden">
        {/* Mobile Top Bar */}
        <header className="no-print flex items-center justify-between border-b border-slate-200 bg-white px-3 py-2 lg:hidden">
          <button
            type="button"
            onClick={() => setMobileMenuOpen(true)}
            className="rounded-lg p-1.5 text-slate-700 hover:bg-slate-100"
          >
            <Menu className="h-5 w-5" />
          </button>
          <div className="text-xs font-extrabold text-slate-900">
            {profile.brandName || 'OrderDesk'}
          </div>
          <button
            type="button"
            onClick={() => updateAppLanguage(profile.appLanguage === 'ml' ? 'en' : 'ml')}
            className="rounded-lg border border-slate-200 px-2 py-1 text-[11px] font-bold"
          >
            {profile.appLanguage.toUpperCase()}
          </button>
        </header>

        <main className="flex-1 overflow-y-auto p-3 md:p-5">
          {isDemoMode && (
            <div className="no-print mb-3 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-amber-200 bg-amber-50 px-3.5 py-2 text-xs text-amber-900">
              <span>
                <strong>Local Workspace Only:</strong> Data here is stored only on this browser. Sign in with your Cloud account so Mobile and Desktop update each other immediately.
              </span>
              <button
                type="button"
                onClick={signOut}
                className="whitespace-nowrap rounded-lg bg-amber-900 px-3 py-1 text-[11px] font-bold text-white hover:bg-amber-800"
              >
                Sign In for Live Sync
              </button>
            </div>
          )}
          {!isDemoMode && syncStatus === 'error' && syncError && (
            <div className="no-print mb-3 rounded-xl border border-rose-200 bg-rose-50 px-3.5 py-2 text-xs font-medium text-rose-800">
              {syncError}
            </div>
          )}
          {children}
        </main>

        {/* Mobile Bottom Bar */}
        <nav className="no-print grid grid-cols-4 border-t border-slate-200 bg-white py-1 lg:hidden">
          {[
            ['home', s.t('nav_home'), Home],
            ['mobile_pos', 'POS', ScanBarcode],
            ['new_order', s.t('nav_new_order'), Calculator],
            ['orders', s.t('nav_orders'), ListChecks],
          ].map(([id, lbl, Icon]) => {
            const Comp = Icon as React.ComponentType<{ className?: string }>;
            const active = activeTab === id;
            return (
              <button
                key={id as string}
                type="button"
                onClick={() => handleNav(id as string)}
                className={`flex flex-col items-center py-1 text-[10px] font-bold ${
                  active ? 'od-primary-text' : 'text-slate-500'
                }`}
              >
                <Comp className="mb-0.5 h-4 w-4" />
                <span className="truncate">{lbl as string}</span>
              </button>
            );
          })}
        </nav>
      </div>

      <Modal open={showShortcuts} onClose={() => setShowShortcuts(false)} title="Keyboard Shortcuts" maxWidth="max-w-md">
        <div className="space-y-2 text-xs">
          <div className="flex justify-between border-b border-slate-100 pb-1.5">
            <span className="text-slate-600">Focus Module Search</span>
            <kbd className="rounded bg-slate-100 px-2 py-0.5 font-mono text-[11px]">Ctrl + K</kbd>
          </div>
          <div className="flex justify-between border-b border-slate-100 pb-1.5">
            <span className="text-slate-600">Collapse / Expand Sidebar</span>
            <kbd className="rounded bg-slate-100 px-2 py-0.5 font-mono text-[11px]">Alt + B</kbd>
          </div>
          <div className="flex justify-between">
            <span className="text-slate-600">Close Active Dialog</span>
            <kbd className="rounded bg-slate-100 px-2 py-0.5 font-mono text-[11px]">Esc</kbd>
          </div>
        </div>
      </Modal>
    </div>
  );
};
