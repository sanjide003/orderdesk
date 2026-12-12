import React, { useMemo, useState } from 'react';
import {
  ArrowDownToLine,
  Building2,
  ClipboardPlus,
  Languages,
  LogOut,
  Package,
  ShoppingCart,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import { AppStrings } from '../services/appStrings';
import {
  BusinessUnitModel,
  OrderItem,
  ProductionRequestItem,
  channelForUnitType,
  packPriceForChannel,
  packStockForUnit,
} from '../types/models';
import { calculateDeliveryBreakdown } from '../services/deliveryCalculator';
import { ConfirmDialog, KpiCard, StatusBadge, useActionLock } from '../components/CommonUi';

export const OutletPortalScreen: React.FC = () => {
  const {
    profile,
    deliveryRules,
    products,
    assignedUnit,
    myRoleDoc,
    orders,
    stockTransfers,
    productionRequests,
    activeEmail,
    saveOrder,
    saveProductionRequest,
    receiveStockTransfer,
    updateAppLanguage,
    signOut,
    showToast,
  } = useDataStore();

  const s = new AppStrings(profile.appLanguage);
  const unit: BusinessUnitModel | null = assignedUnit;
  const unitId = unit?.id || myRoleDoc?.unitId || 'unit_main';
  const unitName = unit?.name || myRoleDoc?.unitName || 'Assigned Outlet';
  const channel = unit ? channelForUnitType(unit.unitType) : 'retail';

  const [tab, setTab] = useState<'stock' | 'order' | 'requests' | 'transfers'>('stock');
  const [customerName, setCustomerName] = useState(unitName);
  const [phone, setPhone] = useState(unit?.phone || '');
  const [address, setAddress] = useState(unit?.address || '');
  const [cart, setCart] = useState<Record<string, number>>({});
  const [reqCart, setReqCart] = useState<Record<string, number>>({});
  const [reqNotes, setReqNotes] = useState('');
  const [confirmReceiveId, setConfirmReceiveId] = useState<string | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const incomingTransfers = useMemo(
    () => stockTransfers.filter((t) => !t.isDeleted && t.toUnitId === unitId),
    [stockTransfers, unitId],
  );
  const unitOrders = useMemo(
    () => orders.filter((o) => !o.isDeleted && o.unitId === unitId),
    [orders, unitId],
  );
  const unitRequests = useMemo(
    () => productionRequests.filter((r) => !r.isDeleted && r.unitId === unitId),
    [productionRequests, unitId],
  );

  const handleSubmitOutletOrder = async () => {
    const items: OrderItem[] = [];
    for (const p of activeProducts) {
      for (const pk of p.packs) {
        const qty = cart[`${p.id}__${pk.label}`] || 0;
        if (qty <= 0) continue;
        items.push({
          productId: p.id,
          productName: p.name,
          packLabel: pk.label,
          quantity: qty,
          unitPrice: packPriceForChannel(pk, channel, qty),
          deliveryPerUnit: pk.deliveryCharge,
          hsnCode: p.hsnCode,
          gstPercent: p.gstPercent,
          gstInclusive: p.gstInclusive,
          taxableAmount: 0,
          taxAmount: 0,
        });
      }
    }
    if (items.length === 0) {
      showToast('Select at least one pack quantity', true);
      return;
    }
    await runLocked('out_order', async () => {
    const calc = calculateDeliveryBreakdown({ items, rules: deliveryRules });
    await saveOrder(
      {
        id: '',
        customerId: '',
        customerName: customerName.trim() || unitName,
        phone: phone.trim(),
        address: address.trim(),
        pincode: unit?.pincode || '',
        placeOfSupply: unit?.state || profile.businessState,
        customerGstin: unit?.gstin || '',
        isInterState: false,
        isPromotional: false,
        isRto: false,
        rtoLossCharge: 0,
        rtoAt: null,
        invoiceNumber: '',
        orderNumber: `OUT-${Date.now().toString(36).slice(-5).toUpperCase()}`,
        items: calc.resolvedItems,
        packSummary: '',
        subtotal: calc.subtotal,
        discountPercent: 0,
        discountAmount: 0,
        taxableSubtotal: calc.taxableTotal,
        totalTax: calc.taxTotal,
        exclusiveTaxAdded: calc.exclusiveTaxAdded,
        deliveryCharge: calc.deliveryCharge,
        totalAmount: calc.total,
        paidAmount: 0,
        paymentBreakdown: {},
        paymentStatus: 'Unpaid',
        paymentMode: 'Bank Transfer',
        upiRefId: '',
        upiTransactionUtr: '',
        upiVerifyStatus: 'none',
        upiVerifiedAt: null,
        codRemitted: false,
        codRemittedAt: null,
        voucherAllocatedAmount: 0,
        sourceDocType: '',
        sourceDocId: '',
        sourceDocNumber: '',
        unitId,
        unitName,
        channelType: channel,
        approvalStatus: 'pending_approval',
        requestedByEmail: activeEmail,
        approvedByEmail: '',
        approvedAt: null,
        dueDate: null,
        routeId: '',
        routeName: '',
        salesmanId: '',
        salesmanName: '',
        status: 'New Inquiry',
        trackingId: '',
        notes: 'Submitted from Outlet Portal',
        stockDeducted: false,
        stockDeductedUnitId: unitId,
        stockDeductedItems: [],
        isDeleted: false,
        deletedAt: null,
        createdAt: new Date(),
        paidAt: null,
        dispatchedAt: null,
      },
      false,
    );
    setCart({});
    showToast('Outlet order submitted for Head Office approval!');
    });
  };

  const handleSubmitProductionRequest = async () => {
    const items: ProductionRequestItem[] = [];
    for (const p of activeProducts) {
      for (const pk of p.packs) {
        const qty = reqCart[`${p.id}__${pk.label}`] || 0;
        if (qty <= 0) continue;
        items.push({
          productId: p.id,
          productName: p.name,
          packLabel: pk.label,
          requestedQty: qty,
          fulfilledQty: 0,
          notes: '',
        });
      }
    }
    if (items.length === 0) {
      showToast('Enter quantities to request from Production', true);
      return;
    }
    await runLocked('out_req', async () => {
    await saveProductionRequest({
      id: '',
      requestNumber: '',
      requestDate: new Date(),
      neededByDate: null,
      unitId,
      unitName,
      unitType: unit?.unitType || 'retail',
      items,
      priority: 'normal',
      status: 'requested',
      linkedTransferId: '',
      linkedBatchIds: [],
      notes: reqNotes,
      requestedByEmail: activeEmail,
      isDeleted: false,
      deletedAt: null,
      createdAt: new Date(),
    });
    setReqCart({});
    setReqNotes('');
    showToast('Replenishment request sent to Production!');
    });
  };

  return (
    <div className="min-h-screen bg-[#F4F7F6]">
      <header className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 bg-white px-5 py-3">
        <div className="flex items-center gap-3">
          <div className="od-primary-bg flex h-9 w-9 items-center justify-center rounded-lg text-white">
            <Building2 className="h-5 w-5" />
          </div>
          <div>
            <div className="text-sm font-bold text-slate-900">
              {unitName} · Outlet Partner Portal
            </div>
            <div className="text-[11px] text-slate-500">
              {activeEmail} · Channel: {channel.toUpperCase()}
            </div>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => updateAppLanguage(profile.appLanguage === 'ml' ? 'en' : 'ml')}
            className="inline-flex items-center gap-1 rounded-lg border border-slate-300 px-2.5 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
          >
            <Languages className="h-3.5 w-3.5" />
            {profile.appLanguage.toUpperCase()}
          </button>
          <button
            type="button"
            onClick={signOut}
            className="inline-flex items-center gap-1 rounded-lg border border-rose-200 bg-rose-50 px-2.5 py-1.5 text-xs font-semibold text-rose-700 hover:bg-rose-100"
          >
            <LogOut className="h-3.5 w-3.5" />
            {s.t('sign_out')}
          </button>
        </div>
      </header>

      <div className="mx-auto max-w-6xl space-y-4 p-4">
        <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
          <KpiCard label="Outlet Orders" value={String(unitOrders.length)} tone="teal" />
          <KpiCard
            label="Pending Approval"
            value={String(unitOrders.filter((o) => o.approvalStatus === 'pending_approval').length)}
            tone="amber"
          />
          <KpiCard
            label="Incoming Transfers"
            value={String(incomingTransfers.filter((t) => t.status === 'dispatched').length)}
            tone="blue"
          />
          <KpiCard label="Open Requests" value={String(unitRequests.length)} tone="emerald" />
        </div>

        <div className="flex flex-wrap gap-2">
          {(
            [
              ['stock', 'Branch Stock', Package],
              ['order', 'Place Outlet Order', ShoppingCart],
              ['requests', 'Request Stock', ClipboardPlus],
              ['transfers', 'Incoming Transfers', ArrowDownToLine],
            ] as const
          ).map(([id, lbl, Icon]) => (
            <button
              key={id}
              type="button"
              onClick={() => setTab(id)}
              className={`inline-flex items-center gap-1.5 rounded-lg px-3.5 py-2 text-xs font-bold ${
                tab === id
                  ? 'od-primary-bg text-white'
                  : 'border border-slate-200 bg-white text-slate-700 hover:bg-slate-50'
              }`}
            >
              <Icon className="h-3.5 w-3.5" />
              {lbl}
            </button>
          ))}
        </div>

        {tab === 'stock' && (
          <div className="od-card overflow-hidden">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-slate-200 bg-slate-50 text-[11px] font-bold text-slate-600">
                <tr>
                  <th className="px-4 py-2.5">Product</th>
                  <th className="px-4 py-2.5">Pack</th>
                  <th className="px-4 py-2.5 text-right">Channel Rate</th>
                  <th className="px-4 py-2.5 text-right">Unit Stock</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {activeProducts.flatMap((p) =>
                  p.packs.map((pk) => {
                    const stk = packStockForUnit(pk, unitId);
                    return (
                      <tr key={`${p.id}_${pk.label}`}>
                        <td className="px-4 py-2.5 font-semibold text-slate-800">{p.name}</td>
                        <td className="px-4 py-2.5 text-slate-600">{pk.label}</td>
                        <td className="px-4 py-2.5 text-right">
                          ₹{packPriceForChannel(pk, channel).toFixed(2)}
                        </td>
                        <td className="px-4 py-2.5 text-right font-bold">{stk}</td>
                      </tr>
                    );
                  }),
                )}
              </tbody>
            </table>
          </div>
        )}

        {tab === 'order' && (
          <div className="od-card space-y-4 p-4">
            <div className="grid gap-3 md:grid-cols-3">
              <input
                value={customerName}
                onChange={(e) => setCustomerName(e.target.value)}
                placeholder="Customer / Outlet Name"
                className="od-input"
              />
              <input
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                placeholder="Phone"
                className="od-input"
              />
              <input
                value={address}
                onChange={(e) => setAddress(e.target.value)}
                placeholder="Delivery Address"
                className="od-input"
              />
            </div>
            <div className="divide-y divide-slate-100 rounded-lg border border-slate-200">
              {activeProducts.flatMap((p) =>
                p.packs.map((pk) => {
                  const key = `${p.id}__${pk.label}`;
                  return (
                    <div key={key} className="flex items-center justify-between px-3.5 py-2.5 text-xs">
                      <div>
                        <span className="font-semibold text-slate-800">
                          {p.name} ({pk.label})
                        </span>
                        <span className="ml-2 text-slate-500">
                          Rate: ₹{packPriceForChannel(pk, channel)}
                        </span>
                      </div>
                      <input
                        type="number"
                        min={0}
                        value={cart[key] || 0}
                        onChange={(e) =>
                          setCart((prev) => ({ ...prev, [key]: Math.max(0, Number(e.target.value) || 0) }))
                        }
                        className="od-input w-20 text-center"
                      />
                    </div>
                  );
                }),
              )}
            </div>
            <button
              type="button"
              disabled={isBusy('out_order')}
              onClick={handleSubmitOutletOrder}
              className="od-primary-bg rounded-lg px-4 py-2 text-xs font-bold text-white disabled:opacity-50"
            >
              {isBusy('out_order') ? 'Submitting...' : 'Submit Order for Approval'}
            </button>
          </div>
        )}

        {tab === 'requests' && (
          <div className="space-y-4">
            <div className="od-card space-y-3 p-4">
              <h3 className="text-xs font-bold text-slate-800">Request Production / Stock Replenishment</h3>
              {activeProducts.flatMap((p) =>
                p.packs.map((pk) => {
                  const key = `${p.id}__${pk.label}`;
                  return (
                    <div key={key} className="flex items-center justify-between border-b border-slate-100 py-2 text-xs">
                      <span className="font-medium text-slate-800">
                        {p.name} ({pk.label})
                      </span>
                      <input
                        type="number"
                        min={0}
                        value={reqCart[key] || 0}
                        onChange={(e) =>
                          setReqCart((prev) => ({ ...prev, [key]: Math.max(0, Number(e.target.value) || 0) }))
                        }
                        className="od-input w-24 text-center"
                      />
                    </div>
                  );
                }),
              )}
              <input
                value={reqNotes}
                onChange={(e) => setReqNotes(e.target.value)}
                placeholder="Urgency / batch notes..."
                className="od-input"
              />
              <button
                type="button"
                disabled={isBusy('out_req')}
                onClick={handleSubmitProductionRequest}
                className="od-primary-bg rounded-lg px-4 py-2 text-xs font-bold text-white disabled:opacity-50"
              >
                {isBusy('out_req') ? 'Sending...' : 'Send Request to Production'}
              </button>
            </div>
            <div className="od-card divide-y divide-slate-100">
              {unitRequests.map((r) => (
                <div key={r.id} className="flex items-center justify-between px-4 py-2.5 text-xs">
                  <div>
                    <div className="font-bold text-slate-800">{r.requestNumber}</div>
                    <div className="text-[11px] text-slate-500">
                      {r.items.map((it) => `${it.productName} ${it.packLabel} × ${it.requestedQty}`).join(', ')}
                    </div>
                  </div>
                  <StatusBadge label={r.status.toUpperCase()} tone={r.status === 'received' ? 'green' : 'amber'} />
                </div>
              ))}
            </div>
          </div>
        )}

        {tab === 'transfers' && (
          <div className="od-card divide-y divide-slate-100">
            {incomingTransfers.length === 0 && (
              <div className="p-6 text-center text-xs text-slate-400">No incoming stock transfers yet.</div>
            )}
            {incomingTransfers.map((tr) => (
              <div key={tr.id} className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 text-xs">
                <div>
                  <div className="font-bold text-slate-800">
                    {tr.transferNumber} ← {tr.fromUnitName}
                  </div>
                  <div className="text-[11px] text-slate-500">
                    {tr.items.map((it) => `${it.productName} ${it.packLabel} × ${it.qty}`).join(', ')}
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <StatusBadge label={tr.status.toUpperCase()} tone={tr.status === 'received' ? 'green' : 'blue'} />
                  {tr.status === 'dispatched' && (
                    <button
                      type="button"
                      disabled={isBusy(`recv_${tr.id}`)}
                      onClick={() => setConfirmReceiveId(tr.id)}
                      className="od-primary-bg rounded-lg px-3 py-1.5 text-xs font-bold text-white disabled:opacity-50"
                    >
                      Confirm Receipt
                    </button>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      <ConfirmDialog
        open={Boolean(confirmReceiveId)}
        title="Confirm Transfer Receipt?"
        message="Mark this incoming stock transfer as received and add its packs to branch stock?"
        confirmLabel="Confirm Receipt"
        onConfirm={async () => {
          if (!confirmReceiveId) return;
          await runLocked(`recv_${confirmReceiveId}`, async () => {
            await receiveStockTransfer(confirmReceiveId);
            showToast('Stock received into branch inventory!');
          });
        }}
        onCancel={() => setConfirmReceiveId(null)}
      />
    </div>
  );
};
