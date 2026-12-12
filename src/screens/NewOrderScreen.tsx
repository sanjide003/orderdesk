import React, { useMemo, useState } from 'react';
import {
  AlertTriangle,
  Check,
  Copy,
  MapPin,
  Minus,
  Plus,
  QrCode,
  ScanBarcode,
  Send,
  ShoppingBag,
  Sparkles,
  Trash2,
  UserPlus,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import { AppStrings } from '../services/appStrings';
import {
  ORDER_CHANNEL_TYPES,
  ORDER_PAYMENT_MODES,
  ORDER_STATUS_FLOW,
  OrderChannelType,
  OrderItem,
  OrderModel,
  buildOrderPackSummary,
  getEffectiveDueDate,
  normalizePhoneDigits,
  orderItemLineSubtotal,
  packPriceForChannel,
  packStockForUnit,
  phonesMatch,
} from '../types/models';
import { calculateDeliveryBreakdown } from '../services/deliveryCalculator';
import { lookupPincode, verifyInterStateSupply } from '../services/pincodeService';
import { checkOrderStockShortages } from '../services/inventoryService';
import { buildOrderStatusMessage } from '../services/templateEngine';
import { copyTextToClipboard, shareOrderWithMediaOnWeb } from '../services/whatsappService';
import { BarcodeScannerModal, CompactHeader, ConfirmDialog, StatusBadge } from '../components/CommonUi';

export const NewOrderScreen: React.FC<{
  onNavigateTab?: (keyId: string) => void;
}> = ({ onNavigateTab }) => {
  const {
    profile,
    deliveryRules,
    products,
    customers,
    templates,
    businessUnits,
    deliveryRoutes,
    staff,
    assignedUnit,
    effectiveRole,
    activeEmail,
    allocateNextVoucherNumber,
    saveOrder,
    upsertCustomerContact,
    logMessage,
    showToast,
  } = useDataStore();

  const s = new AppStrings(profile.appLanguage);
  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const activeUnits = useMemo(() => businessUnits.filter((u) => !u.isDeleted && u.active), [businessUnits]);
  const activeCustomers = useMemo(() => customers.filter((c) => !c.isDeleted), [customers]);
  const activeRoutes = useMemo(() => deliveryRoutes.filter((r) => !r.isDeleted && r.active), [deliveryRoutes]);
  const salesmen = useMemo(() => staff.filter((st) => !st.isDeleted && st.active), [staff]);

  const [customerId, setCustomerId] = useState('');
  const [customerName, setCustomerName] = useState('');
  const [phone, setPhone] = useState('');
  const [address, setAddress] = useState('');
  const [pincode, setPincode] = useState('');
  const [placeOfSupply, setPlaceOfSupply] = useState(profile.businessState || 'Kerala');
  const [customerGstin, setCustomerGstin] = useState('');
  const [pincodeHint, setPincodeHint] = useState('');
  const [lookingUpPin, setLookingUpPin] = useState(false);

  const [unitId, setUnitId] = useState(() => assignedUnit?.id || activeUnits[0]?.id || 'unit_main');
  const [channelType, setChannelType] = useState<OrderChannelType>('direct');
  const [status, setStatus] = useState<string>('Address Collected');
  const [paymentMode, setPaymentMode] = useState<string>('UPI');
  const [paymentStatus, setPaymentStatus] = useState<string>('Unpaid');
  const [paidInput, setPaidInput] = useState<string>('0');
  const [trackingId, setTrackingId] = useState('');
  const [notes, setNotes] = useState('');
  const [isPromotional, setIsPromotional] = useState(false);
  const [routeId, setRouteId] = useState('');
  const [salesmanId, setSalesmanId] = useState('');

  const [discountMode, setDiscountMode] = useState<'pct' | 'flat'>('pct');
  const [discountVal, setDiscountVal] = useState('0');
  const [manualDelivery, setManualDelivery] = useState('');
  const [waLang, setWaLang] = useState<'ml' | 'en' | 'manglish'>(
    profile.appLanguage === 'ml' ? 'ml' : 'en',
  );

  const [cart, setCart] = useState<OrderItem[]>([]);
  const [catalogSearch, setCatalogSearch] = useState('');
  const [scanOpen, setScanOpen] = useState(false);
  const [shortageConfirmOpen, setShortageConfirmOpen] = useState(false);
  const [pendingShareWa, setPendingShareWa] = useState(false);
  const [saving, setSaving] = useState(false);
  const [savingContact, setSavingContact] = useState(false);
  const savingRef = React.useRef(false);
  const savingContactRef = React.useRef(false);

  const selectedUnit = activeUnits.find((u) => u.id === unitId) || activeUnits[0];

  const isInterState = useMemo(() => {
    const res = verifyInterStateSupply({
      businessState: profile.businessState,
      businessStateCode: profile.businessStateCode,
      businessPincode: profile.businessPincode,
      customerState: placeOfSupply,
      customerPincode: pincode,
    });
    return res ?? false;
  }, [profile.businessState, profile.businessStateCode, profile.businessPincode, placeOfSupply, pincode]);

  const breakdown = useMemo(() => {
    const dNum = Number(discountVal) || 0;
    const manualDel = manualDelivery.trim() !== '' ? Number(manualDelivery) || 0 : null;
    return calculateDeliveryBreakdown({
      items: cart,
      rules: deliveryRules,
      manualDeliveryOverride: isPromotional ? 0 : manualDel,
      discountPercent: discountMode === 'pct' ? dNum : null,
      discountFlatAmount: discountMode === 'flat' ? dNum : null,
    });
  }, [cart, deliveryRules, manualDelivery, discountMode, discountVal, isPromotional]);

  const finalTotal = isPromotional ? 0 : breakdown.total;
  const resolvedPaidAmount = useMemo(() => {
    if (isPromotional) return 0;
    if (paymentStatus === 'Paid') return finalTotal;
    if (paymentStatus === 'Unpaid') return 0;
    return Math.max(0, Math.min(finalTotal, Number(paidInput) || 0));
  }, [isPromotional, paymentStatus, finalTotal, paidInput]);

  const balanceDue = Math.max(0, Math.round((finalTotal - resolvedPaidAmount) * 100) / 100);

  const matchingCustomers = useMemo(() => {
    const qName = customerName.trim().toLowerCase();
    const qPhoneRaw = phone.trim();
    const qPhoneDigits = qPhoneRaw.replace(/[^0-9]/g, '');
    if (qName.length < 2 && qPhoneDigits.length < 3) return [];
    return activeCustomers
      .filter((c) => {
        const nameHit = qName.length >= 2 && c.name.toLowerCase().includes(qName);
        const cDigits = c.phone.replace(/[^0-9]/g, '');
        const phoneHit =
          qPhoneDigits.length >= 3 &&
          (cDigits.includes(qPhoneDigits) ||
            (qPhoneDigits.length >= 10 && phonesMatch(c.phone, qPhoneDigits)));
        return nameHit || phoneHit;
      })
      .slice(0, 6);
  }, [activeCustomers, customerName, phone]);

  const exactPhoneMatch = useMemo(() => {
    if (customerId || normalizePhoneDigits(phone).length < 7) return null;
    return activeCustomers.find((c) => phonesMatch(c.phone, phone)) ?? null;
  }, [activeCustomers, customerId, phone]);

  const applyCustomerPick = (c: (typeof activeCustomers)[0]) => {
    setCustomerId(c.id);
    setCustomerName(c.name);
    setPhone(c.phone);
    setAddress(c.address);
    setPincode(c.pincode);
    if (c.state) setPlaceOfSupply(c.state);
    if (c.gstin) setCustomerGstin(c.gstin);
  };

  const handleSaveContactOnly = async () => {
    if (savingContactRef.current) return;
    if (!phone.trim() && !customerName.trim()) {
      showToast('Enter a phone number (or name) to save customer contact', true);
      return;
    }
    savingContactRef.current = true;
    setSavingContact(true);
    try {
      const res = await upsertCustomerContact({
        name: customerName,
        phone: phone.trim() || customerName.trim(),
        address,
        pincode,
        state: placeOfSupply,
        gstin: customerGstin,
        notes,
      });
      setCustomerId(res.id);
      if (!customerName.trim()) setCustomerName(res.customer.name);
      showToast(
        res.created
          ? `Contact ${res.customer.name} saved to Customers (No order created)`
          : `Existing customer ${res.customer.name} updated (No order created)`,
      );
    } finally {
      savingContactRef.current = false;
      setSavingContact(false);
    }
  };

  const handlePincodeCheck = async (pinInput: string) => {
    const clean = pinInput.replace(/[^0-9]/g, '').slice(0, 6);
    setPincode(clean);
    if (clean.length === 6) {
      setLookingUpPin(true);
      const res = await lookupPincode(clean);
      setLookingUpPin(false);
      if (res) {
        setPlaceOfSupply(res.state);
        setPincodeHint(`${res.postOfficeName || res.district}, ${res.state}${res.fromApi ? '' : ' (Offline)'}`);
      } else {
        setPincodeHint('State auto-detect unavailable — choose manually');
      }
    } else {
      setPincodeHint('');
    }
  };

  const addPackToCart = (productId: string, packLabel: string) => {
    const prod = activeProducts.find((p) => p.id === productId);
    const pack = prod?.packs.find((pk) => pk.label === packLabel);
    if (!prod || !pack) return;

    setCart((prev) => {
      const idx = prev.findIndex((i) => i.productId === prod.id && i.packLabel === pack.label);
      if (idx >= 0) {
        const next = [...prev];
        const qty = next[idx].quantity + 1;
        next[idx] = {
          ...next[idx],
          quantity: qty,
          unitPrice: packPriceForChannel(pack, channelType, qty),
        };
        return next;
      }
      return [
        ...prev,
        {
          productId: prod.id,
          productName: prod.name,
          packLabel: pack.label,
          quantity: 1,
          unitPrice: packPriceForChannel(pack, channelType, 1),
          deliveryPerUnit: pack.deliveryCharge,
          hsnCode: prod.hsnCode,
          gstPercent: prod.gstPercent,
          gstInclusive: prod.gstInclusive,
          taxableAmount: 0,
          taxAmount: 0,
        },
      ];
    });
  };

  const handleChannelChange = (nextChannel: OrderChannelType) => {
    setChannelType(nextChannel);
    setCart((prev) =>
      prev.map((it) => {
        const prod = activeProducts.find((p) => p.id === it.productId);
        const pack = prod?.packs.find((pk) => pk.label === it.packLabel);
        if (!pack) return it;
        return {
          ...it,
          unitPrice: packPriceForChannel(pack, nextChannel, it.quantity),
        };
      }),
    );
  };

  const handleBarcodeDetected = (code: string) => {
    const clean = code.trim().toLowerCase();
    for (const p of activeProducts) {
      for (const pk of p.packs) {
        if (pk.barcode.trim().toLowerCase() === clean || `${p.id.slice(0, 6)}-${pk.label}`.toLowerCase() === clean) {
          addPackToCart(p.id, pk.label);
          showToast(`Added ${p.name} (${pk.label})`);
          return;
        }
      }
    }
    showToast(`No product pack found for barcode ${code}`, true);
  };

  const previewMsg = useMemo(() => {
    const due = getEffectiveDueDate(profile, new Date());
    return buildOrderStatusMessage({
      profile,
      products,
      templates,
      lang: waLang,
      orderStatus: status,
      paymentStatus: isPromotional ? 'Paid' : paymentStatus,
      paymentMode,
      orderItems: breakdown.resolvedItems,
      subtotal: breakdown.subtotal,
      discountAmount: breakdown.discountAmount,
      discountPercent: breakdown.discountPercent,
      taxAmount: breakdown.taxTotal,
      exclusiveTaxAdded: breakdown.exclusiveTaxAdded,
      deliveryCharge: isPromotional ? 0 : breakdown.deliveryCharge,
      totalAmount: finalTotal,
      paidAmount: resolvedPaidAmount,
      balanceDue,
      customerName: customerName || 'Customer',
      customerPhone: phone,
      customerAddress: address,
      invoiceNumber: 'DRAFT',
      packSummary: buildOrderPackSummary(breakdown.resolvedItems),
      trackingId,
      dueDate: due,
      isPromotional,
    });
  }, [
    profile,
    products,
    templates,
    waLang,
    status,
    paymentStatus,
    paymentMode,
    breakdown,
    finalTotal,
    resolvedPaidAmount,
    balanceDue,
    customerName,
    phone,
    address,
    trackingId,
    isPromotional,
  ]);

  const shortages = useMemo(
    () =>
      checkOrderStockShortages({
        targetStatus: status,
        isDeleted: false,
        targetItems: cart,
        products,
        autoDeductEnabled: profile.autoDeductStockOnConfirm,
        unitId,
      }),
    [status, cart, products, profile.autoDeductStockOnConfirm, unitId],
  );

  const executeSave = async (shareWa: boolean) => {
    if (savingRef.current) return;
    if (!customerName.trim() && !phone.trim()) {
      showToast('Enter customer name or phone number', true);
      return;
    }
    if (cart.length === 0) {
      showToast('Add at least one item to the order', true);
      return;
    }
    savingRef.current = true;
    setSaving(true);
    try {
      const now = new Date();
      const invNo = await allocateNextVoucherNumber('sale_invoice', now);
      const route = activeRoutes.find((r) => r.id === routeId);
      const salesRep = salesmen.find((st) => st.id === salesmanId);
      const needsApproval = effectiveRole === 'outlet_partner';

      const order: OrderModel = {
        id: '',
        customerId,
        customerName: customerName.trim() || phone.trim(),
        phone: phone.trim(),
        address: address.trim(),
        pincode: pincode.trim(),
        placeOfSupply: placeOfSupply.trim(),
        customerGstin: customerGstin.trim().toUpperCase(),
        isInterState,
        isPromotional,
        isRto: false,
        rtoLossCharge: 0,
        rtoAt: null,
        invoiceNumber: invNo,
        orderNumber: invNo,
        items: breakdown.resolvedItems,
        packSummary: buildOrderPackSummary(breakdown.resolvedItems),
        subtotal: breakdown.subtotal,
        discountPercent: breakdown.discountPercent,
        discountAmount: breakdown.discountAmount,
        taxableSubtotal: breakdown.taxableTotal,
        totalTax: breakdown.taxTotal,
        exclusiveTaxAdded: breakdown.exclusiveTaxAdded,
        deliveryCharge: isPromotional ? 0 : breakdown.deliveryCharge,
        totalAmount: finalTotal,
        paidAmount: resolvedPaidAmount,
        paymentBreakdown: resolvedPaidAmount > 0 ? { [paymentMode]: resolvedPaidAmount } : {},
        paymentStatus: isPromotional ? 'Paid' : paymentStatus,
        paymentMode: isPromotional ? 'Sample' : paymentMode,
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
        unitId: selectedUnit?.id || 'unit_main',
        unitName: selectedUnit?.name || 'Main Production & Head Office',
        channelType,
        approvalStatus: needsApproval ? 'pending_approval' : 'approved',
        requestedByEmail: activeEmail,
        approvedByEmail: needsApproval ? '' : activeEmail,
        approvedAt: needsApproval ? null : now,
        dueDate: getEffectiveDueDate(profile, now),
        routeId: route?.id || '',
        routeName: route?.name || '',
        salesmanId: salesRep?.id || '',
        salesmanName: salesRep?.name || '',
        status,
        trackingId: trackingId.trim(),
        notes: notes.trim(),
        stockDeducted: false,
        stockDeductedUnitId: selectedUnit?.id || 'unit_main',
        stockDeductedItems: [],
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
        paidAt: paymentStatus === 'Paid' ? now : null,
        dispatchedAt: status === 'Dispatched' ? now : null,
      };

      const orderId = await saveOrder(order, false);
      showToast(`Order ${invNo} saved successfully`);

      if (shareWa) {
        const finalWa = buildOrderStatusMessage({
          profile,
          products,
          templates,
          lang: waLang,
          orderStatus: order.status,
          paymentStatus: order.paymentStatus,
          paymentMode: order.paymentMode,
          orderItems: order.items,
          subtotal: order.subtotal,
          discountAmount: order.discountAmount,
          discountPercent: order.discountPercent,
          taxAmount: order.totalTax,
          exclusiveTaxAdded: order.exclusiveTaxAdded,
          deliveryCharge: order.deliveryCharge,
          totalAmount: order.totalAmount,
          paidAmount: order.paidAmount,
          balanceDue,
          customerName: order.customerName,
          customerPhone: order.phone,
          customerAddress: order.address,
          invoiceNumber: invNo,
          packSummary: order.packSummary,
          trackingId: order.trackingId,
          dueDate: order.dueDate,
          isPromotional: order.isPromotional,
        });
        await shareOrderWithMediaOnWeb({
          phone: order.phone,
          message: finalWa.message,
          profile,
          includeBrandLogo: finalWa.includeBrandLogo,
          includePaymentQr: finalWa.includePaymentQr,
          upiAmount: balanceDue > 0 ? balanceDue : order.totalAmount,
          upiNote: `Invoice ${invNo}`,
          upiTrRef: invNo,
        });
        await logMessage({
          customerName: order.customerName,
          phone: order.phone,
          templateTitle: finalWa.template?.title || `Order ${finalWa.stage}`,
          language: waLang,
          messagePreview: finalWa.message.slice(0, 120),
          fullMessage: finalWa.message,
          orderId,
        });
      }

      // Reset cart for next entry
      setCart([]);
      setCustomerId('');
      setCustomerName('');
      setPhone('');
      setAddress('');
      setPincode('');
      setCustomerGstin('');
      setTrackingId('');
      setNotes('');
      setManualDelivery('');
      setDiscountVal('0');
      setPaidInput('0');
    } finally {
      savingRef.current = false;
      setSaving(false);
    }
  };

  const triggerSave = (shareWa: boolean) => {
    if (savingRef.current || saving) return;
    if (shortages.length > 0) {
      setPendingShareWa(shareWa);
      setShortageConfirmOpen(true);
      return;
    }
    void executeSave(shareWa);
  };

  const filteredProducts = useMemo(() => {
    const q = catalogSearch.trim().toLowerCase();
    if (!q) return activeProducts;
    return activeProducts.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.hsnCode.toLowerCase().includes(q) ||
        p.packs.some((pk) => pk.label.toLowerCase().includes(q) || pk.barcode.toLowerCase().includes(q)),
    );
  }, [activeProducts, catalogSearch]);

  return (
    <div className="space-y-4">
      <CompactHeader
        title={`${s.t('nav_new_order')} & ${s.t('calc_and_share')}`}
        subtitle="Auto-GST State Detection, Channel Pricing, Live Stock Check & WhatsApp Reply Builder"
        actions={
          <>
            <button
              type="button"
              onClick={() => setScanOpen(true)}
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50"
            >
              <ScanBarcode className="h-3.5 w-3.5" />
              Scan Barcode
            </button>
            {onNavigateTab && (
              <button
                type="button"
                onClick={() => onNavigateTab('orders')}
                className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50"
              >
                <ShoppingBag className="h-3.5 w-3.5" />
                Orders CRM
              </button>
            )}
          </>
        }
      />

      <div className="grid grid-cols-1 gap-4 xl:grid-cols-12">
        {/* Left: Customer, Unit/Channel & Catalog */}
        <div className="space-y-4 xl:col-span-7">
          {/* Customer Details Card */}
          <div className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
              <h2 className="text-sm font-bold text-slate-900">1. Customer &amp; Delivery Destination</h2>
              <div className="flex items-center gap-2">
                <StatusBadge
                  label={isInterState ? `IGST (Inter-State: ${placeOfSupply || 'Other'})` : `CGST + SGST (Intra-State: ${placeOfSupply || profile.businessState})`}
                  tone={isInterState ? 'amber' : 'green'}
                />
              </div>
            </div>

            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div className="relative">
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">
                  Customer Name (Optional for contact-only)
                </label>
                <input
                  type="text"
                  value={customerName}
                  onChange={(e) => {
                    setCustomerName(e.target.value);
                    if (customerId) setCustomerId('');
                  }}
                  placeholder="Type name to search or leave blank for phone-only..."
                  className="od-input"
                />
                {matchingCustomers.length > 0 && !customerId && (
                  <div className="absolute z-20 mt-1 w-full rounded-lg border border-slate-200 bg-white shadow-lg">
                    {matchingCustomers.map((c) => (
                      <button
                        key={c.id}
                        type="button"
                        onClick={() => applyCustomerPick(c)}
                        className="flex w-full items-center justify-between px-3 py-2 text-left text-xs hover:bg-slate-50"
                      >
                        <span className="font-semibold text-slate-800">{c.name}</span>
                        <span className="text-[11px] text-slate-500">{c.phone}</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
              <div className="relative">
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">WhatsApp / Mobile *</label>
                <input
                  type="tel"
                  value={phone}
                  onChange={(e) => {
                    setPhone(e.target.value);
                    if (customerId) setCustomerId('');
                  }}
                  placeholder="10-digit mobile"
                  className="od-input"
                />
                {exactPhoneMatch && (
                  <div className="mt-1 flex items-center justify-between gap-2 rounded-lg border border-teal-200 bg-teal-50 px-2.5 py-1.5 text-[11px]">
                    <span className="truncate font-semibold text-teal-900">
                      Saved: {exactPhoneMatch.name} ({exactPhoneMatch.phone})
                    </span>
                    <button
                      type="button"
                      onClick={() => applyCustomerPick(exactPhoneMatch)}
                      className="whitespace-nowrap rounded bg-teal-700 px-2 py-0.5 text-[10px] font-bold text-white"
                    >
                      Use Saved
                    </button>
                  </div>
                )}
                {!exactPhoneMatch && matchingCustomers.length > 0 && !customerId && phone.replace(/[^0-9]/g, '').length >= 3 && (
                  <div className="absolute z-20 mt-1 w-full rounded-lg border border-slate-200 bg-white shadow-lg">
                    {matchingCustomers.map((c) => (
                      <button
                        key={`ph_${c.id}`}
                        type="button"
                        onClick={() => applyCustomerPick(c)}
                        className="flex w-full items-center justify-between px-3 py-2 text-left text-xs hover:bg-slate-50"
                      >
                        <span className="font-semibold text-slate-800">{c.name}</span>
                        <span className="text-[11px] text-slate-500">{c.phone}</span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
              <div className="sm:col-span-2">
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Full Delivery Address</label>
                <textarea
                  rows={2}
                  value={address}
                  onChange={(e) => setAddress(e.target.value)}
                  placeholder="House / Building, Street, Landmark..."
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">
                  Pincode {lookingUpPin && <span className="text-teal-600">(Checking India Post...)</span>}
                </label>
                <div className="relative">
                  <input
                    type="text"
                    value={pincode}
                    onChange={(e) => handlePincodeCheck(e.target.value)}
                    placeholder="6-digit PIN"
                    maxLength={6}
                    className="od-input pr-8"
                  />
                  <MapPin className="pointer-events-none absolute right-2.5 top-2 h-4 w-4 text-slate-400" />
                </div>
                {pincodeHint && <p className="mt-0.5 text-[10px] text-teal-700">{pincodeHint}</p>}
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Place of Supply (State)</label>
                <input
                  type="text"
                  value={placeOfSupply}
                  onChange={(e) => setPlaceOfSupply(e.target.value)}
                  placeholder="Kerala / Lakshadweep / Tamil Nadu"
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Customer GSTIN (B2B Optional)</label>
                <input
                  type="text"
                  value={customerGstin}
                  onChange={(e) => setCustomerGstin(e.target.value.toUpperCase())}
                  placeholder="e.g. 32AABCU9603R1ZM"
                  maxLength={15}
                  className="od-input font-mono uppercase"
                />
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Dispatch Unit &amp; Pricing Channel</label>
                <div className="flex gap-2">
                  <select
                    value={unitId}
                    onChange={(e) => setUnitId(e.target.value)}
                    className="od-input flex-1"
                  >
                    {activeUnits.map((u) => (
                      <option key={u.id} value={u.id}>
                        {u.name} ({u.code})
                      </option>
                    ))}
                  </select>
                  <select
                    value={channelType}
                    onChange={(e) => handleChannelChange(e.target.value as OrderChannelType)}
                    className="od-input w-36 capitalize"
                  >
                    {ORDER_CHANNEL_TYPES.map((ch) => (
                      <option key={ch} value={ch}>
                        {ch}
                      </option>
                    ))}
                  </select>
                </div>
              </div>
            </div>
            <div className="mt-3 flex flex-wrap items-center justify-between gap-2 border-t border-slate-100 pt-2.5">
              <span className="text-[11px] text-slate-500">
                Need to save a WhatsApp lead without billing an order?
              </span>
              <button
                type="button"
                disabled={savingContact || (!phone.trim() && !customerName.trim())}
                onClick={handleSaveContactOnly}
                className="inline-flex items-center gap-1.5 whitespace-nowrap rounded-lg border border-teal-300 bg-teal-50 px-3 py-1.5 text-xs font-bold text-teal-800 hover:bg-teal-100 disabled:opacity-45"
              >
                <UserPlus className="h-3.5 w-3.5" />
                {savingContact ? 'Saving Contact...' : 'Save Contact Only (No Order)'}
              </button>
            </div>
          </div>

          {/* Product Picker */}
          <div className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
              <h2 className="text-sm font-bold text-slate-900">2. Select Products &amp; Packs</h2>
              <input
                type="text"
                value={catalogSearch}
                onChange={(e) => setCatalogSearch(e.target.value)}
                placeholder="Search item, pack or barcode..."
                className="od-input w-56"
              />
            </div>

            <div className="grid max-h-[380px] grid-cols-1 gap-2.5 overflow-y-auto sm:grid-cols-2">
              {filteredProducts.map((p) => (
                <div key={p.id} className="rounded-lg border border-slate-200 bg-slate-50/60 p-2.5">
                  <div className="flex items-center justify-between">
                    <div className="text-xs font-bold text-slate-900">{p.name}</div>
                    <span className="text-[10px] font-medium text-slate-500">
                      HSN {p.hsnCode} · {p.gstPercent}% GST
                    </span>
                  </div>
                  <div className="mt-2 flex flex-wrap gap-1.5">
                    {p.packs.map((pk) => {
                      const stock = packStockForUnit(pk, unitId);
                      const price = packPriceForChannel(pk, channelType, 1);
                      return (
                        <button
                          key={pk.label}
                          type="button"
                          onClick={() => addPackToCart(p.id, pk.label)}
                          className="flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-left text-[11px] hover:border-teal-500 hover:bg-teal-50/40"
                        >
                          <Plus className="h-3 w-3 text-teal-700" />
                          <div>
                            <div className="font-bold text-slate-800">
                              {pk.label} · ₹{price}
                            </div>
                            <div className={`text-[9px] ${stock <= 5 ? 'font-bold text-rose-600' : 'text-slate-400'}`}>
                              Stock: {stock}
                            </div>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>

        {/* Right: Cart Summary, Payment, & Live WhatsApp Preview */}
        <div className="space-y-4 xl:col-span-5">
          <div className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="mb-2 flex items-center justify-between">
              <h2 className="text-sm font-bold text-slate-900">3. Order Cart &amp; Totals</h2>
              <label className="inline-flex cursor-pointer items-center gap-1.5 text-xs font-semibold text-amber-700">
                <input
                  type="checkbox"
                  checked={isPromotional}
                  onChange={(e) => setIsPromotional(e.target.checked)}
                />
                <Sparkles className="h-3.5 w-3.5" />
                Free Promo / Sample
              </label>
            </div>

            {cart.length === 0 ? (
              <p className="rounded-lg border border-dashed border-slate-200 py-6 text-center text-xs text-slate-400">
                Click any product pack on the left to add items.
              </p>
            ) : (
              <div className="space-y-2">
                {cart.map((it, idx) => (
                  <div
                    key={`${it.productId}_${it.packLabel}`}
                    className="flex items-center justify-between gap-2 rounded-lg border border-slate-100 bg-slate-50 px-2.5 py-2 text-xs"
                  >
                    <div className="min-w-0 flex-1">
                      <div className="truncate font-bold text-slate-800">{it.productName}</div>
                      <div className="text-[11px] text-slate-500">
                        {it.packLabel} · ₹{it.unitPrice} / unit
                      </div>
                    </div>
                    <div className="flex items-center gap-1">
                      <button
                        type="button"
                        onClick={() =>
                          setCart((prev) =>
                            prev
                              .map((row, i) =>
                                i === idx ? { ...row, quantity: row.quantity - 1 } : row,
                              )
                              .filter((row) => row.quantity > 0),
                          )
                        }
                        className="rounded border border-slate-200 bg-white p-1 hover:bg-slate-100"
                      >
                        <Minus className="h-3 w-3" />
                      </button>
                      <span className="w-7 text-center font-bold">{it.quantity}</span>
                      <button
                        type="button"
                        onClick={() => addPackToCart(it.productId, it.packLabel)}
                        className="rounded border border-slate-200 bg-white p-1 hover:bg-slate-100"
                      >
                        <Plus className="h-3 w-3" />
                      </button>
                    </div>
                    <div className="w-16 text-right font-bold text-slate-900">
                      ₹{orderItemLineSubtotal(it).toFixed(0)}
                    </div>
                    <button
                      type="button"
                      onClick={() => setCart((prev) => prev.filter((_, i) => i !== idx))}
                      className="text-slate-400 hover:text-rose-600"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))}
              </div>
            )}

            {shortages.length > 0 && (
              <div className="mt-2 rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">
                <div className="flex items-center gap-1.5 font-bold">
                  <AlertTriangle className="h-3.5 w-3.5" />
                  Low Stock in {selectedUnit?.name}:
                </div>
                {shortages.map((sh) => (
                  <div key={`${sh.productId}_${sh.packLabel}`}>
                    {sh.productName} ({sh.packLabel}): need {sh.requiredDelta}, available {sh.availableStock}
                  </div>
                ))}
              </div>
            )}

            <div className="mt-3 grid grid-cols-2 gap-2 text-xs">
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Discount</label>
                <div className="flex gap-1">
                  <select
                    value={discountMode}
                    onChange={(e) => setDiscountMode(e.target.value as 'pct' | 'flat')}
                    className="od-input w-16"
                  >
                    <option value="pct">%</option>
                    <option value="flat">₹</option>
                  </select>
                  <input
                    type="number"
                    min="0"
                    value={discountVal}
                    onChange={(e) => setDiscountVal(e.target.value)}
                    className="od-input"
                  />
                </div>
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Courier Override (₹)</label>
                <input
                  type="number"
                  min="0"
                  value={manualDelivery}
                  onChange={(e) => setManualDelivery(e.target.value)}
                  placeholder={`Auto: ₹${breakdown.deliveryCharge}`}
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Order Status</label>
                <select value={status} onChange={(e) => setStatus(e.target.value)} className="od-input">
                  {ORDER_STATUS_FLOW.map((st) => (
                    <option key={st} value={st}>
                      {st}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Payment Mode</label>
                <select value={paymentMode} onChange={(e) => setPaymentMode(e.target.value)} className="od-input">
                  {ORDER_PAYMENT_MODES.map((m) => (
                    <option key={m} value={m}>
                      {m}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Payment Status</label>
                <select
                  value={paymentStatus}
                  onChange={(e) => setPaymentStatus(e.target.value)}
                  className="od-input"
                  disabled={isPromotional}
                >
                  <option value="Unpaid">Unpaid</option>
                  <option value="Partial">Partial</option>
                  <option value="Paid">Paid</option>
                </select>
              </div>
              {paymentStatus === 'Partial' && !isPromotional && (
                <div>
                  <label className="mb-1 block text-[11px] font-semibold text-slate-600">Received Amount (₹)</label>
                  <input
                    type="number"
                    min="0"
                    max={finalTotal}
                    value={paidInput}
                    onChange={(e) => setPaidInput(e.target.value)}
                    className="od-input"
                  />
                </div>
              )}
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Delivery Route (Optional)</label>
                <select value={routeId} onChange={(e) => setRouteId(e.target.value)} className="od-input">
                  <option value="">-- Direct / Courier --</option>
                  {activeRoutes.map((r) => (
                    <option key={r.id} value={r.id}>
                      {r.name} ({r.dayLabel})
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Salesman (Commission)</label>
                <select value={salesmanId} onChange={(e) => setSalesmanId(e.target.value)} className="od-input">
                  <option value="">-- Self / Direct --</option>
                  {salesmen.map((st) => (
                    <option key={st.id} value={st.id}>
                      {st.name} ({st.commissionPercent}%)
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Tracking / AWB ID</label>
                <input
                  type="text"
                  value={trackingId}
                  onChange={(e) => setTrackingId(e.target.value)}
                  placeholder="Courier tracking no."
                  className="od-input"
                />
              </div>
              <div>
                <label className="mb-1 block text-[11px] font-semibold text-slate-600">Notes</label>
                <input
                  type="text"
                  value={notes}
                  onChange={(e) => setNotes(e.target.value)}
                  placeholder="Optional remark"
                  className="od-input"
                />
              </div>
            </div>

            <div className="mt-3 space-y-1 rounded-lg bg-slate-900 px-3.5 py-2.5 text-xs text-white">
              <div className="flex justify-between text-slate-300">
                <span>Items Subtotal</span>
                <span>₹{breakdown.subtotal.toFixed(2)}</span>
              </div>
              {breakdown.discountAmount > 0 && (
                <div className="flex justify-between text-amber-300">
                  <span>Discount</span>
                  <span>-₹{breakdown.discountAmount.toFixed(2)}</span>
                </div>
              )}
              <div className="flex justify-between text-slate-300">
                <span>GST ({isInterState ? 'IGST' : 'CGST+SGST'})</span>
                <span>₹{breakdown.taxTotal.toFixed(2)}</span>
              </div>
              <div className="flex justify-between text-slate-300">
                <span>Courier / Shipping</span>
                <span>₹{(isPromotional ? 0 : breakdown.deliveryCharge).toFixed(2)}</span>
              </div>
              <div className="flex justify-between border-t border-slate-700 pt-1.5 text-sm font-extrabold">
                <span>Grand Total</span>
                <span>₹{finalTotal.toFixed(2)}</span>
              </div>
              {balanceDue > 0 && (
                <div className="flex justify-between text-[11px] text-amber-300">
                  <span>Balance Due</span>
                  <span>₹{balanceDue.toFixed(2)}</span>
                </div>
              )}
            </div>
          </div>

          {/* WhatsApp Message Builder Preview */}
          <div className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="mb-2 flex items-center justify-between">
              <div className="flex items-center gap-2">
                <h2 className="text-sm font-bold text-slate-900">4. WhatsApp Reply Preview</h2>
                {previewMsg.includePaymentQr && (
                  <span className="inline-flex items-center gap-1 rounded bg-emerald-50 px-2 py-0.5 text-[10px] font-bold text-emerald-700">
                    <QrCode className="h-3 w-3" /> QR Attached
                  </span>
                )}
              </div>
              <div className="flex rounded-lg border border-slate-200 p-0.5 text-[11px] font-bold">
                {(['ml', 'en', 'manglish'] as const).map((l) => (
                  <button
                    key={l}
                    type="button"
                    onClick={() => setWaLang(l)}
                    className={`rounded-md px-2 py-0.5 uppercase ${
                      waLang === l ? 'od-primary-bg text-white' : 'text-slate-600'
                    }`}
                  >
                    {l}
                  </button>
                ))}
              </div>
            </div>
            <pre className="max-h-44 overflow-y-auto whitespace-pre-wrap rounded-lg border border-slate-200 bg-slate-50 p-2.5 font-sans text-[11px] leading-relaxed text-slate-700">
              {previewMsg.message}
            </pre>
            <div className="mt-3 flex flex-wrap justify-end gap-2">
              <button
                type="button"
                onClick={async () => {
                  await copyTextToClipboard(previewMsg.message);
                  showToast('WhatsApp message copied');
                }}
                className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-bold text-slate-700 hover:bg-slate-50"
              >
                <Copy className="h-3.5 w-3.5" />
                Copy Text
              </button>
              <button
                type="button"
                disabled={saving}
                onClick={() => triggerSave(false)}
                className="inline-flex items-center gap-1.5 rounded-lg border border-teal-700 bg-white px-3.5 py-2 text-xs font-bold text-teal-800 hover:bg-teal-50 disabled:opacity-50"
              >
                <Check className="h-3.5 w-3.5" />
                Save Order Only
              </button>
              <button
                type="button"
                disabled={saving}
                onClick={() => triggerSave(true)}
                className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-4 py-2 text-xs font-bold text-white hover:opacity-90 disabled:opacity-50"
              >
                <Send className="h-3.5 w-3.5" />
                Save &amp; Share WhatsApp
              </button>
            </div>
          </div>
        </div>
      </div>

      <BarcodeScannerModal open={scanOpen} onClose={() => setScanOpen(false)} onDetected={handleBarcodeDetected} />
      <ConfirmDialog
        open={shortageConfirmOpen}
        title="Stock Shortage Warning"
        message={`Some packs have insufficient stock in ${selectedUnit?.name}. Save order anyway?`}
        confirmLabel="Save Order Anyway"
        onConfirm={() => executeSave(pendingShareWa)}
        onCancel={() => setShortageConfirmOpen(false)}
      />
    </div>
  );
};
