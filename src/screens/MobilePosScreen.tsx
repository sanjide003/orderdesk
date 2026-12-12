import React, { useMemo, useRef, useState } from 'react';
import {
  CheckCircle2,
  Minus,
  Plus,
  Printer,
  QrCode,
  Receipt,
  ScanBarcode,
  Trash2,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  ORDER_CHANNEL_TYPES,
  OrderChannelType,
  OrderItem,
  OrderModel,
  buildOrderPackSummary,
  getEffectiveDueDate,
  orderItemLineSubtotal,
  packPriceForChannel,
  packStockForUnit,
} from '../types/models';
import { calculateDeliveryBreakdown } from '../services/deliveryCalculator';
import { buildEscPosOrderReceipt } from '../services/escPosBuilder';
import { sendEscPosViaBluetooth } from '../services/thermalPrintService';
import { GeneratedPdfResult, generateOrderInvoicePdf, generateThermalReceiptPdf } from '../services/pdfDocumentService';
import {
  BarcodeScannerModal,
  CompactHeader,
  PdfPreviewModal,
  UpiVerificationModal,
} from '../components/CommonUi';

export const MobilePosScreen: React.FC = () => {
  const {
    profile,
    deliveryRules,
    products,
    customers,
    businessUnits,
    assignedUnit,
    activeEmail,
    allocateNextVoucherNumber,
    saveOrder,
    showToast,
  } = useDataStore();

  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const activeUnits = useMemo(() => businessUnits.filter((u) => !u.isDeleted && u.active), [businessUnits]);
  const activeCustomers = useMemo(() => customers.filter((c) => !c.isDeleted), [customers]);

  const [unitId, setUnitId] = useState(() => assignedUnit?.id || activeUnits[0]?.id || 'unit_main');
  const [channel, setChannel] = useState<OrderChannelType>('retail');
  const [search, setSearch] = useState('');
  const [usbScanInput, setUsbScanInput] = useState('');
  const [scanOpen, setScanOpen] = useState(false);

  const [cart, setCart] = useState<OrderItem[]>([]);
  const [custName, setCustName] = useState('Walk-in Customer');
  const [custPhone, setCustPhone] = useState('');
  const [discountAmt, setDiscountAmt] = useState('0');
  const [payMode, setPayMode] = useState<'Cash' | 'UPI' | 'Bank Transfer' | 'Split'>('Cash');
  const [cashSplit, setCashSplit] = useState('');
  const [upiSplit, setUpiSplit] = useState('');
  const [cardSplit, setCardSplit] = useState('');
  const [upiVerifyInfo, setUpiVerifyInfo] = useState<{ refId: string; utr: string; verified: boolean } | null>(null);
  const [upiModalOpen, setUpiModalOpen] = useState(false);

  const [lastSavedOrder, setLastSavedOrder] = useState<OrderModel | null>(null);
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [saving, setSaving] = useState(false);
  const savingRef = useRef(false);

  const breakdown = useMemo(
    () =>
      calculateDeliveryBreakdown({
        items: cart,
        rules: { ...deliveryRules, mode: 'flat_per_order', flatCharge: 0 },
        manualDeliveryOverride: 0,
        discountFlatAmount: Number(discountAmt) || 0,
      }),
    [cart, deliveryRules, discountAmt],
  );

  const addPack = (prodId: string, packLabel: string) => {
    const p = activeProducts.find((x) => x.id === prodId);
    const pk = p?.packs.find((x) => x.label === packLabel);
    if (!p || !pk) return;
    setCart((prev) => {
      const idx = prev.findIndex((i) => i.productId === p.id && i.packLabel === pk.label);
      if (idx >= 0) {
        const next = [...prev];
        const qty = next[idx].quantity + 1;
        next[idx] = { ...next[idx], quantity: qty, unitPrice: packPriceForChannel(pk, channel, qty) };
        return next;
      }
      return [
        ...prev,
        {
          productId: p.id,
          productName: p.name,
          packLabel: pk.label,
          quantity: 1,
          unitPrice: packPriceForChannel(pk, channel, 1),
          deliveryPerUnit: 0,
          hsnCode: p.hsnCode,
          gstPercent: p.gstPercent,
          gstInclusive: p.gstInclusive,
          taxableAmount: 0,
          taxAmount: 0,
        },
      ];
    });
  };

  const handleBarcode = (code: string) => {
    const clean = code.trim().toLowerCase();
    if (!clean) return;
    for (const p of activeProducts) {
      for (const pk of p.packs) {
        if (pk.barcode.trim().toLowerCase() === clean || `${p.id.slice(0, 6)}-${pk.label}`.toLowerCase() === clean) {
          addPack(p.id, pk.label);
          showToast(`Scanned: ${p.name} (${pk.label})`);
          return;
        }
      }
    }
    showToast(`Barcode "${code}" not matched`, true);
  };

  const handleCheckout = async (printNow: boolean) => {
    if (savingRef.current) return;
    if (cart.length === 0) {
      showToast('Add items to POS cart first', true);
      return;
    }
    let paymentBreakdown: Record<string, number> = { [payMode]: breakdown.total };
    if (payMode === 'Split') {
      const c = Number(cashSplit) || 0;
      const u = Number(upiSplit) || 0;
      const b = Number(cardSplit) || 0;
      if (Math.abs(c + u + b - breakdown.total) > 1) {
        showToast(`Split total (₹${(c + u + b).toFixed(2)}) must equal ₹${breakdown.total.toFixed(2)}`, true);
        return;
      }
      paymentBreakdown = { Cash: c, UPI: u, 'Bank Transfer': b };
    }

    savingRef.current = true;
    setSaving(true);
    try {
      const now = new Date();
      const posNo = await allocateNextVoucherNumber('mobile_pos', now);
      const unit = activeUnits.find((u) => u.id === unitId) || activeUnits[0];
      const order: OrderModel = {
        id: '',
        customerId: '',
        customerName: custName.trim() || 'Walk-in Customer',
        phone: custPhone.trim(),
        address: 'Counter POS Sale',
        pincode: profile.businessPincode,
        placeOfSupply: profile.businessState || 'Kerala',
        customerGstin: '',
        isInterState: false,
        isPromotional: false,
        isRto: false,
        rtoLossCharge: 0,
        rtoAt: null,
        invoiceNumber: posNo,
        orderNumber: posNo,
        items: breakdown.resolvedItems,
        packSummary: buildOrderPackSummary(breakdown.resolvedItems),
        subtotal: breakdown.subtotal,
        discountPercent: breakdown.discountPercent,
        discountAmount: breakdown.discountAmount,
        taxableSubtotal: breakdown.taxableTotal,
        totalTax: breakdown.taxTotal,
        exclusiveTaxAdded: breakdown.exclusiveTaxAdded,
        deliveryCharge: 0,
        totalAmount: breakdown.total,
        paidAmount: breakdown.total,
        paymentBreakdown,
        paymentStatus: 'Paid',
        paymentMode: payMode,
        upiRefId: upiVerifyInfo?.refId || '',
        upiTransactionUtr: upiVerifyInfo?.utr || '',
        upiVerifyStatus: upiVerifyInfo?.verified ? 'verified' : payMode === 'UPI' ? 'pending' : 'none',
        upiVerifiedAt: upiVerifyInfo?.verified ? now : null,
        codRemitted: false,
        codRemittedAt: null,
        voucherAllocatedAmount: 0,
        sourceDocType: 'mobile_pos',
        sourceDocId: '',
        sourceDocNumber: posNo,
        unitId: unit?.id || 'unit_main',
        unitName: unit?.name || 'Main Counter',
        channelType: channel,
        approvalStatus: 'approved',
        requestedByEmail: activeEmail,
        approvedByEmail: activeEmail,
        approvedAt: now,
        dueDate: getEffectiveDueDate(profile, now),
        routeId: '',
        routeName: '',
        salesmanId: '',
        salesmanName: '',
        status: 'Delivered',
        trackingId: '',
        notes: 'Counter POS Sale',
        stockDeducted: false,
        stockDeductedUnitId: unit?.id || 'unit_main',
        stockDeductedItems: [],
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
        paidAt: now,
        dispatchedAt: now,
      };

      const savedId = await saveOrder(order, false);
      const savedOrder = { ...order, id: savedId };
      setLastSavedOrder(savedOrder);
      setCart([]);
      setDiscountAmt('0');
      setUpiVerifyInfo(null);
      showToast(`POS Bill ${posNo} completed (₹${order.totalAmount.toFixed(2)})`);

      if (printNow || profile.autoPrintThermalAfterPos) {
        const bytes = buildEscPosOrderReceipt(savedOrder, profile, profile.thermalPaperWidthMm);
        const sentBt = await sendEscPosViaBluetooth(bytes);
        if (!sentBt) {
          const pdf = await generateThermalReceiptPdf(savedOrder, profile, profile.thermalPaperWidthMm);
          setPdfPreview(pdf);
        } else {
          showToast('Receipt sent to Bluetooth thermal printer');
        }
      }
    } finally {
      savingRef.current = false;
      setSaving(false);
    }
  };

  const filteredProducts = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return activeProducts;
    return activeProducts.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.packs.some((pk) => pk.label.toLowerCase().includes(q) || pk.barcode.toLowerCase().includes(q)),
    );
  }, [activeProducts, search]);

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Mobile POS & Counter Billing"
        subtitle="Rapid Touch Billing, USB / Camera Barcode Scan, Split Payment & 58/80mm Thermal Receipt Print"
        actions={
          <>
            <select
              value={unitId}
              onChange={(e) => setUnitId(e.target.value)}
              className="od-input w-48"
            >
              {activeUnits.map((u) => (
                <option key={u.id} value={u.id}>
                  {u.name}
                </option>
              ))}
            </select>
            <select
              value={channel}
              onChange={(e) => setChannel(e.target.value as OrderChannelType)}
              className="od-input w-32 capitalize"
            >
              {ORDER_CHANNEL_TYPES.map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
            <button
              type="button"
              onClick={() => setScanOpen(true)}
              className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-bold text-white"
            >
              <ScanBarcode className="h-3.5 w-3.5" />
              Camera Scan
            </button>
          </>
        }
      />

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-12">
        {/* Catalog Tiles */}
        <div className="space-y-3 lg:col-span-7">
          <div className="flex flex-wrap gap-2 rounded-xl border border-slate-200 bg-white p-3">
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Filter items..."
              className="od-input flex-1"
            />
            <form
              onSubmit={(e) => {
                e.preventDefault();
                handleBarcode(usbScanInput);
                setUsbScanInput('');
              }}
              className="flex gap-1.5"
            >
              <input
                type="text"
                value={usbScanInput}
                onChange={(e) => setUsbScanInput(e.target.value)}
                placeholder="USB Barcode Enter..."
                className="od-input w-44"
              />
              <button
                type="submit"
                className="rounded-lg border border-slate-300 px-2.5 text-xs font-bold text-slate-700 hover:bg-slate-50"
              >
                Add
              </button>
            </form>
          </div>

          <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-2">
            {filteredProducts.map((p) => (
              <div key={p.id} className="rounded-xl border border-slate-200 bg-white p-3">
                <div className="text-xs font-bold text-slate-900">{p.name}</div>
                <div className="mt-2 flex flex-wrap gap-1.5">
                  {p.packs.map((pk) => {
                    const stk = packStockForUnit(pk, unitId);
                    const price = packPriceForChannel(pk, channel, 1);
                    return (
                      <button
                        key={pk.label}
                        type="button"
                        onClick={() => addPack(p.id, pk.label)}
                        className="flex items-center gap-1.5 rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-1.5 text-xs font-semibold hover:border-teal-600 hover:bg-teal-50/50"
                      >
                        <Plus className="h-3 w-3 text-teal-700" />
                        <span>{pk.label}</span>
                        <span className="font-extrabold text-teal-800">₹{price}</span>
                        <span className="text-[10px] text-slate-400">({stk})</span>
                      </button>
                    );
                  })}
                </div>
              </div>
            ))}
          </div>
        </div>

        {/* POS Ticket */}
        <div className="space-y-3 lg:col-span-5">
          <div className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="mb-3 grid grid-cols-2 gap-2">
              <div>
                <label className="mb-1 block text-[10px] font-bold uppercase text-slate-500">Customer</label>
                <input
                  list="pos-customers"
                  value={custName}
                  onChange={(e) => {
                    setCustName(e.target.value);
                    const hit = activeCustomers.find((c) => c.name === e.target.value);
                    if (hit) setCustPhone(hit.phone);
                  }}
                  className="od-input"
                />
                <datalist id="pos-customers">
                  <option value="Walk-in Customer" />
                  {activeCustomers.map((c) => (
                    <option key={c.id} value={c.name} />
                  ))}
                </datalist>
              </div>
              <div>
                <label className="mb-1 block text-[10px] font-bold uppercase text-slate-500">Phone</label>
                <input
                  type="tel"
                  value={custPhone}
                  onChange={(e) => setCustPhone(e.target.value)}
                  placeholder="Optional"
                  className="od-input"
                />
              </div>
            </div>

            <div className="max-h-60 space-y-1.5 overflow-y-auto border-y border-slate-100 py-2">
              {cart.length === 0 ? (
                <p className="py-8 text-center text-xs text-slate-400">Tap any item pack to start POS ticket</p>
              ) : (
                cart.map((it, idx) => (
                  <div key={`${it.productId}_${it.packLabel}`} className="flex items-center justify-between gap-2 text-xs">
                    <div className="min-w-0 flex-1">
                      <div className="truncate font-semibold text-slate-800">{it.productName}</div>
                      <div className="text-[10px] text-slate-500">{it.packLabel} × ₹{it.unitPrice}</div>
                    </div>
                    <div className="flex items-center gap-1">
                      <button
                        type="button"
                        onClick={() =>
                          setCart((prev) =>
                            prev
                              .map((r, i) => (i === idx ? { ...r, quantity: r.quantity - 1 } : r))
                              .filter((r) => r.quantity > 0),
                          )
                        }
                        className="rounded border border-slate-200 p-1"
                      >
                        <Minus className="h-3 w-3" />
                      </button>
                      <span className="w-6 text-center font-bold">{it.quantity}</span>
                      <button
                        type="button"
                        onClick={() => addPack(it.productId, it.packLabel)}
                        className="rounded border border-slate-200 p-1"
                      >
                        <Plus className="h-3 w-3" />
                      </button>
                    </div>
                    <div className="w-16 text-right font-bold">₹{orderItemLineSubtotal(it).toFixed(0)}</div>
                    <button
                      type="button"
                      onClick={() => setCart((prev) => prev.filter((_, i) => i !== idx))}
                      className="text-slate-400 hover:text-rose-600"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))
              )}
            </div>

            <div className="mt-3 space-y-2 text-xs">
              <div className="flex items-center justify-between gap-2">
                <span className="text-slate-600">Discount (₹)</span>
                <input
                  type="number"
                  min="0"
                  value={discountAmt}
                  onChange={(e) => setDiscountAmt(e.target.value)}
                  className="od-input w-24 text-right"
                />
              </div>
              <div className="flex items-center justify-between text-base font-extrabold text-slate-900">
                <span>Payable Total</span>
                <span>₹{breakdown.total.toFixed(2)}</span>
              </div>
              <div className="grid grid-cols-4 gap-1.5 pt-1">
                {(['Cash', 'UPI', 'Bank Transfer', 'Split'] as const).map((m) => (
                  <button
                    key={m}
                    type="button"
                    onClick={() => setPayMode(m)}
                    className={`rounded-lg border py-1.5 text-[11px] font-bold ${
                      payMode === m ? 'od-primary-bg border-transparent text-white' : 'border-slate-200 bg-white text-slate-700'
                    }`}
                  >
                    {m === 'Bank Transfer' ? 'Card/Bank' : m}
                  </button>
                ))}
              </div>
              {payMode === 'UPI' && breakdown.total > 0 && (
                <button
                  type="button"
                  onClick={() => setUpiModalOpen(true)}
                  className="flex w-full items-center justify-center gap-1.5 rounded-lg border border-teal-300 bg-teal-50 py-1.5 text-xs font-bold text-teal-800"
                >
                  <QrCode className="h-3.5 w-3.5" />
                  {upiVerifyInfo?.verified
                    ? `UPI Verified (UTR ${upiVerifyInfo.utr})`
                    : 'Show Dynamic UPI QR & Verify UTR'}
                </button>
              )}
              {payMode === 'Split' && (
                <div className="grid grid-cols-3 gap-1.5 rounded-lg bg-slate-50 p-2">
                  <input
                    type="number"
                    placeholder="Cash ₹"
                    value={cashSplit}
                    onChange={(e) => setCashSplit(e.target.value)}
                    className="od-input"
                  />
                  <input
                    type="number"
                    placeholder="UPI ₹"
                    value={upiSplit}
                    onChange={(e) => setUpiSplit(e.target.value)}
                    className="od-input"
                  />
                  <input
                    type="number"
                    placeholder="Card ₹"
                    value={cardSplit}
                    onChange={(e) => setCardSplit(e.target.value)}
                    className="od-input"
                  />
                </div>
              )}

              <div className="grid grid-cols-2 gap-2 pt-2">
                <button
                  type="button"
                  disabled={saving}
                  onClick={() => handleCheckout(false)}
                  className="flex items-center justify-center gap-1.5 rounded-lg border border-teal-700 bg-white py-2.5 text-xs font-bold text-teal-800 hover:bg-teal-50 disabled:opacity-50"
                >
                  <CheckCircle2 className="h-4 w-4" />
                  {saving ? 'Saving...' : 'Complete Bill'}
                </button>
                <button
                  type="button"
                  disabled={saving}
                  onClick={() => handleCheckout(true)}
                  className="od-primary-bg flex items-center justify-center gap-1.5 rounded-lg py-2.5 text-xs font-bold text-white hover:opacity-90 disabled:opacity-50"
                >
                  <Printer className="h-4 w-4" />
                  {saving ? 'Processing...' : 'Complete & Print'}
                </button>
              </div>
            </div>
          </div>

          {lastSavedOrder && (
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-emerald-200 bg-emerald-50 p-3 text-xs">
              <div>
                <div className="font-bold text-emerald-900">
                  Last Bill: {lastSavedOrder.invoiceNumber} · ₹{lastSavedOrder.totalAmount.toFixed(2)}
                </div>
                <div className="text-[11px] text-emerald-700">{lastSavedOrder.customerName}</div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generateThermalReceiptPdf(lastSavedOrder, profile, profile.thermalPaperWidthMm))}
                  className="rounded-lg border border-emerald-300 bg-white px-2.5 py-1 font-bold text-emerald-800"
                >
                  <Receipt className="mr-1 inline h-3.5 w-3.5" />
                  Thermal PDF
                </button>
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generateOrderInvoicePdf(lastSavedOrder, profile))}
                  className="rounded-lg border border-emerald-300 bg-white px-2.5 py-1 font-bold text-emerald-800"
                >
                  A4 Invoice
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      <BarcodeScannerModal open={scanOpen} onClose={() => setScanOpen(false)} onDetected={handleBarcode} />
      <UpiVerificationModal
        open={upiModalOpen}
        onClose={() => setUpiModalOpen(false)}
        profile={profile}
        docNumber="POS-LIVE"
        amount={breakdown.total}
        onVerified={(info) => {
          setUpiVerifyInfo(info);
          showToast(`UPI Verified: UTR ${info.utr}`);
        }}
      />
      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
