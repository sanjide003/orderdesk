import React, { useMemo } from 'react';
import {
  AlertTriangle,
  ArrowRight,
  Clock,
  FileText,
  IndianRupee,
  Plus,
  ShoppingBag,
  Sparkles,
  Truck,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import { AppStrings } from '../services/appStrings';
import {
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
  getOrderEffectivePaidAmount,
} from '../types/models';
import { buildExpiryAndReorderAlerts } from '../services/accountingService';
import { AppVersionUpdateCard, CompactHeader, KpiCard, StatusBadge } from '../components/CommonUi';

export const DashboardScreen: React.FC<{
  onNavigateTab: (tabKeyId: string) => void;
}> = ({ onNavigateTab }) => {
  const { profile, orders, products, rawMaterials, productionBatches, stockMovements, showToast } = useDataStore();
  const s = new AppStrings(profile.appLanguage);

  const activeOrders = useMemo(() => orders.filter((o) => !o.isDeleted), [orders]);
  const stats = useMemo(() => {
    const now = new Date();
    const todayOrders = activeOrders.filter(
      (o) =>
        o.createdAt.getDate() === now.getDate() &&
        o.createdAt.getMonth() === now.getMonth() &&
        o.createdAt.getFullYear() === now.getFullYear(),
    );
    const pendingPay = activeOrders.filter(
      (o) => !o.isPromotional && !o.isRto && getOrderBalanceDue(o) > 0.01,
    );
    const toDispatch = activeOrders.filter(
      (o) => !o.isRto && (o.status === 'Paid' || o.status === 'Address Collected'),
    );
    const reviewDue = activeOrders.filter((o) => o.status === 'Delivered');
    const revenue = activeOrders
      .filter((o) => !o.isPromotional && !o.isRto)
      .reduce((sum, o) => sum + getOrderEffectivePaidAmount(o), 0);
    return {
      todayCount: todayOrders.length,
      pendingCount: pendingPay.length,
      dispatchCount: toDispatch.length,
      reviewCount: reviewDue.length,
      revenue,
    };
  }, [activeOrders]);

  const alerts = useMemo(
    () =>
      buildExpiryAndReorderAlerts({
        batches: productionBatches,
        rawMaterials,
        stockMovements,
      }),
    [productionBatches, rawMaterials, stockMovements],
  );

  const lowFinishedCount = useMemo(() => {
    let count = 0;
    for (const p of products) {
      if (p.isDeleted) continue;
      for (const pk of p.packs) if (pk.finishedStock <= 5) count++;
    }
    return count;
  }, [products]);

  const recentOrders = useMemo(() => activeOrders.slice(0, 8), [activeOrders]);

  return (
    <div className="space-y-4">
      <CompactHeader
        title={`${profile.brandName || 'OrderDesk'} — ${s.t('nav_home')}`}
        subtitle={profile.tagline || 'Smart WhatsApp Reply, GST Billing & Operations Overview'}
        actions={
          <>
            <button
              type="button"
              onClick={() => onNavigateTab('mobile_pos')}
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50"
            >
              <ShoppingBag className="h-3.5 w-3.5" />
              Mobile POS
            </button>
            <button
              type="button"
              onClick={() => onNavigateTab('new_order')}
              className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white hover:opacity-90"
            >
              <Plus className="h-3.5 w-3.5" />
              {s.t('nav_new_order')}
            </button>
          </>
        }
      />

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-5">
        <KpiCard label={s.t('today_orders')} value={String(stats.todayCount)} tone="teal" />
        <KpiCard label={s.t('pending_pay')} value={String(stats.pendingCount)} tone="amber" />
        <KpiCard label={s.t('to_dispatch')} value={String(stats.dispatchCount)} tone="blue" />
        <KpiCard label={s.t('review_due')} value={String(stats.reviewCount)} tone="slate" />
        <KpiCard
          label={s.t('total_revenue')}
          value={`₹${stats.revenue.toLocaleString('en-IN', { maximumFractionDigits: 0 })}`}
          tone="emerald"
        />
      </div>

      {/* Quick Workspace Modules + Inventory Alerts */}
      <div className="grid gap-4 lg:grid-cols-3">
        <div className="od-card p-4 lg:col-span-2">
          <div className="mb-3 flex items-center justify-between">
            <h2 className="text-xs font-bold uppercase tracking-wider text-slate-500">
              {s.t('recent_orders')}
            </h2>
            <button
              type="button"
              onClick={() => onNavigateTab('orders')}
              className="od-primary-text inline-flex items-center gap-1 text-xs font-bold hover:underline"
            >
              {s.t('view_all')} <ArrowRight className="h-3 w-3" />
            </button>
          </div>
          {recentOrders.length === 0 ? (
            <div className="py-10 text-center text-xs text-slate-400">{s.t('no_orders_yet')}</div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead className="border-b border-slate-200 text-[11px] font-bold text-slate-500">
                  <tr>
                    <th className="pb-2">Order / Inv</th>
                    <th className="pb-2">Customer</th>
                    <th className="pb-2">Items</th>
                    <th className="pb-2 text-right">Amount</th>
                    <th className="pb-2 text-right">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {recentOrders.map((o) => (
                    <tr
                      key={o.id}
                      onClick={() => onNavigateTab('orders')}
                      className="cursor-pointer hover:bg-slate-50"
                    >
                      <td className="py-2 font-bold text-slate-800">{getOrderDisplayInvoiceNumber(o)}</td>
                      <td className="py-2">
                        <div className="font-medium text-slate-800">{o.customerName}</div>
                        <div className="text-[10px] text-slate-400">{o.phone}</div>
                      </td>
                      <td className="max-w-[200px] truncate py-2 text-slate-600">{o.packSummary}</td>
                      <td className="py-2 text-right font-bold">₹{o.totalAmount.toFixed(0)}</td>
                      <td className="py-2 text-right">
                        <StatusBadge
                          label={o.status}
                          tone={
                            o.status === 'Delivered' || o.status === 'Paid'
                              ? 'green'
                              : o.status === 'Dispatched'
                                ? 'blue'
                                : 'amber'
                          }
                        />
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>

        <div className="space-y-3">
          <div className="od-card p-4">
            <h2 className="mb-2.5 text-xs font-bold uppercase tracking-wider text-slate-500">
              Quick Actions
            </h2>
            <div className="grid grid-cols-2 gap-2">
              {[
                ['mobile_pos', 'Mobile POS', IndianRupee],
                ['bills', 'Print Invoices', FileText],
                ['branch_transfers', 'Branch Transfers', Truck],
                ['templates', 'WA Templates', Sparkles],
                ['stock_ledger', 'Stock Valuation', Clock],
                ['gst_reports', 'GST & P&L', AlertTriangle],
              ].map(([key, label, Icon]) => {
                const Comp = Icon as React.ComponentType<{ className?: string }>;
                return (
                  <button
                    key={key as string}
                    type="button"
                    onClick={() => onNavigateTab(key as string)}
                    className="flex items-center gap-2 rounded-lg border border-slate-200 bg-slate-50/70 px-2.5 py-2 text-left text-[11px] font-bold text-slate-700 hover:border-teal-300 hover:bg-teal-50/50"
                  >
                    <Comp className="od-primary-text h-3.5 w-3.5 shrink-0" />
                    <span className="truncate">{label as string}</span>
                  </button>
                );
              })}
            </div>
          </div>

          <div className="od-card p-4">
            <h2 className="mb-2 text-xs font-bold uppercase tracking-wider text-slate-500">
              Stock &amp; Expiry Radar
            </h2>
            <div className="space-y-2 text-xs">
              <div className="flex items-center justify-between rounded-lg bg-slate-50 px-3 py-2">
                <span className="text-slate-600">Low Finished Packs (≤ 5)</span>
                <StatusBadge label={String(lowFinishedCount)} tone={lowFinishedCount > 0 ? 'amber' : 'green'} />
              </div>
              <div className="flex items-center justify-between rounded-lg bg-slate-50 px-3 py-2">
                <span className="text-slate-600">Raw Material Reorder Alerts</span>
                <StatusBadge
                  label={String(alerts.reorderSuggestions.length)}
                  tone={alerts.reorderSuggestions.length > 0 ? 'amber' : 'green'}
                />
              </div>
              <div className="flex items-center justify-between rounded-lg bg-slate-50 px-3 py-2">
                <span className="text-slate-600">Batch Expiry (&le; 30d)</span>
                <StatusBadge
                  label={String(alerts.expiryAlerts.length)}
                  tone={alerts.expiryAlerts.length > 0 ? 'red' : 'green'}
                />
              </div>
            </div>
          </div>
        </div>
      </div>

      <AppVersionUpdateCard profile={profile} onNotify={showToast} />
    </div>
  );
};
