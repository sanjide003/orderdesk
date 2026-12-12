import React, { useMemo, useState } from 'react';
import {
  ArrowRightCircle,
  FileText,
  Plus,
  Trash2,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  OrderItem,
  SaleDocType,
  SaleDocumentModel,
  VoucherTypeKey,
  getEffectiveDueDate,
  orderItemLineSubtotal,
} from '../types/models';
import { calculateDeliveryBreakdown } from '../services/deliveryCalculator';
import { GeneratedPdfResult, generateSaleDocumentPdf } from '../services/pdfDocumentService';
import { CompactHeader, ConfirmDialog, Modal, PdfPreviewModal, StatusBadge, useActionLock } from '../components/CommonUi';

const META: Record<
  SaleDocType,
  { title: string; subtitle: string; voucherKey: VoucherTypeKey; createLabel: string }
> = {
  proforma: {
    title: 'Proforma Invoices',
    subtitle: 'Advance billing requests using unified commercial layout — convert directly to Tax Invoice',
    voucherKey: 'proforma',
    createLabel: 'New Proforma Invoice',
  },
  sale_order: {
    title: 'Sale Orders (Booked Commitments)',
    subtitle: 'Track confirmed B2B & retail sale orders before dispatch and invoicing',
    voucherKey: 'sale_order',
    createLabel: 'New Sale Order',
  },
  delivery_challan: {
    title: 'Delivery Challans (Transit & Consignment)',
    subtitle: 'Includes optional price-hidden challans, transporter & vehicle number fields',
    voucherKey: 'delivery_challan',
    createLabel: 'New Delivery Challan',
  },
};

export const SaleDocumentsScreen: React.FC<{
  docType: SaleDocType;
}> = ({ docType }) => {
  const {
    profile,
    deliveryRules,
    products,
    customers,
    saleDocuments,
    allocateNextVoucherNumber,
    saveSaleDocument,
    convertSaleDocumentToOrder,
    softDeleteSaleDocument,
    showToast,
  } = useDataStore();

  const meta = META[docType];
  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const activeCustomers = useMemo(() => customers.filter((c) => !c.isDeleted), [customers]);
  const list = useMemo(
    () => saleDocuments.filter((d) => !d.isDeleted && d.docType === docType),
    [saleDocuments, docType],
  );

  const [createOpen, setCreateOpen] = useState(false);
  const [custName, setCustName] = useState('');
  const [phone, setPhone] = useState('');
  const [address, setAddress] = useState('');
  const [placeOfSupply, setPlaceOfSupply] = useState(profile.businessState || 'Kerala');
  const [custGstin, setCustGstin] = useState('');
  const [vehicleNo, setVehicleNo] = useState('');
  const [transporter, setTransporter] = useState(profile.courierName);
  const [hidePrice, setHidePrice] = useState(docType === 'delivery_challan');
  const [notes, setNotes] = useState('');
  const [items, setItems] = useState<OrderItem[]>([]);

  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<SaleDocumentModel | null>(null);
  const [convertTarget, setConvertTarget] = useState<SaleDocumentModel | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const breakdown = useMemo(
    () => calculateDeliveryBreakdown({ items, rules: deliveryRules }),
    [items, deliveryRules],
  );

  const addItem = (prodId: string, packLabel: string) => {
    const p = activeProducts.find((x) => x.id === prodId);
    const pk = p?.packs.find((x) => x.label === packLabel);
    if (!p || !pk) return;
    setItems((prev) => {
      const idx = prev.findIndex((i) => i.productId === p.id && i.packLabel === pk.label);
      if (idx >= 0) {
        const next = [...prev];
        next[idx] = { ...next[idx], quantity: next[idx].quantity + 1 };
        return next;
      }
      return [
        ...prev,
        {
          productId: p.id,
          productName: p.name,
          packLabel: pk.label,
          quantity: 1,
          unitPrice: pk.price,
          deliveryPerUnit: pk.deliveryCharge,
          hsnCode: p.hsnCode,
          gstPercent: p.gstPercent,
          gstInclusive: p.gstInclusive,
          taxableAmount: 0,
          taxAmount: 0,
        },
      ];
    });
  };

  const handleSave = async () => {
    if (!custName.trim() || items.length === 0) {
      showToast('Enter customer name and add at least one item', true);
      return;
    }
    await runLocked('save_sdoc', async () => {
      const now = new Date();
      const docNo = await allocateNextVoucherNumber(meta.voucherKey, now);
      const docItem: SaleDocumentModel = {
        id: '',
        docType,
        docNumber: docNo,
        docDate: now,
        dueDate: getEffectiveDueDate(profile, now),
        customerId: '',
        customerName: custName.trim(),
        phone: phone.trim(),
        address: address.trim(),
        pincode: '',
        placeOfSupply: placeOfSupply.trim(),
        customerGstin: custGstin.trim().toUpperCase(),
        isInterState:
          placeOfSupply.trim().toLowerCase() !== (profile.businessState || '').trim().toLowerCase(),
        items: breakdown.resolvedItems,
        subtotal: breakdown.subtotal,
        discountPercent: 0,
        discountAmount: 0,
        taxableSubtotal: breakdown.taxableTotal,
        totalTax: breakdown.taxTotal,
        exclusiveTaxAdded: breakdown.exclusiveTaxAdded,
        deliveryCharge: breakdown.deliveryCharge,
        totalAmount: breakdown.total,
        status: 'Open',
        vehicleNumber: vehicleNo.trim(),
        transporterName: transporter.trim(),
        hidePriceOnPdf: hidePrice,
        linkedOrderId: '',
        linkedOrderNumber: '',
        stockDeducted: false,
        stockDeductedItems: [],
        notes: notes.trim(),
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };
      await saveSaleDocument(docItem);
      showToast(`${docNo} saved`);
      setCreateOpen(false);
      setItems([]);
      setCustName('');
      setPhone('');
      setAddress('');
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title={meta.title}
        subtitle={meta.subtitle}
        actions={
          <button
            type="button"
            onClick={() => setCreateOpen(true)}
            className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
          >
            <Plus className="h-3.5 w-3.5" />
            {meta.createLabel}
          </button>
        }
      />

      <div className="space-y-2.5">
        {list.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            No {meta.title.toLowerCase()} yet.
          </div>
        ) : (
          list.map((d) => (
            <div
              key={d.id}
              className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5"
            >
              <div className="space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">{d.docNumber}</span>
                  <span className="text-xs font-bold text-slate-900">{d.customerName}</span>
                  <StatusBadge
                    label={d.status}
                    tone={d.status === 'Converted' ? 'green' : 'blue'}
                  />
                  {d.linkedOrderNumber && (
                    <span className="text-[11px] font-semibold text-emerald-700">
                      → Invoice {d.linkedOrderNumber}
                    </span>
                  )}
                </div>
                <div className="text-[11px] text-slate-500">
                  {d.docDate.toLocaleDateString('en-IN')} · {d.items.length} item(s) · Total: ₹
                  {d.totalAmount.toFixed(2)}
                </div>
              </div>
              <div className="flex flex-wrap items-center gap-1.5">
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generateSaleDocumentPdf(d, profile))}
                  className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1 text-xs font-bold text-slate-700 hover:bg-slate-50"
                >
                  <FileText className="h-3.5 w-3.5" /> PDF
                </button>
                {d.status !== 'Converted' && (
                  <button
                    type="button"
                    disabled={isBusy(`conv_${d.id}`)}
                    onClick={() => setConvertTarget(d)}
                    className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-2.5 py-1 text-xs font-bold text-white disabled:opacity-50"
                  >
                    <ArrowRightCircle className="h-3.5 w-3.5" /> Convert to Invoice
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => setDeleteTarget(d)}
                  className="rounded-lg p-1.5 text-slate-400 hover:bg-rose-50 hover:text-rose-600"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          ))
        )}
      </div>

      <Modal open={createOpen} onClose={() => setCreateOpen(false)} title={meta.createLabel} maxWidth="max-w-2xl">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
            <div>
              <label className="mb-1 block font-semibold">Customer Name *</label>
              <input
                list="sdoc-cust-list"
                value={custName}
                onChange={(e) => {
                  setCustName(e.target.value);
                  const hit = activeCustomers.find((c) => c.name === e.target.value);
                  if (hit) {
                    setPhone(hit.phone);
                    setAddress(hit.address);
                    if (hit.state) setPlaceOfSupply(hit.state);
                    setCustGstin(hit.gstin);
                  }
                }}
                className="od-input"
              />
              <datalist id="sdoc-cust-list">
                {activeCustomers.map((c) => (
                  <option key={c.id} value={c.name} />
                ))}
              </datalist>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Phone</label>
              <input value={phone} onChange={(e) => setPhone(e.target.value)} className="od-input" />
            </div>
            <div className="sm:col-span-2">
              <label className="mb-1 block font-semibold">Address</label>
              <input value={address} onChange={(e) => setAddress(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Place of Supply (State)</label>
              <input value={placeOfSupply} onChange={(e) => setPlaceOfSupply(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">GSTIN (Optional)</label>
              <input value={custGstin} onChange={(e) => setCustGstin(e.target.value)} className="od-input" />
            </div>
            {docType === 'delivery_challan' && (
              <>
                <div>
                  <label className="mb-1 block font-semibold">Transporter</label>
                  <input value={transporter} onChange={(e) => setTransporter(e.target.value)} className="od-input" />
                </div>
                <div>
                  <label className="mb-1 block font-semibold">Vehicle Number</label>
                  <input value={vehicleNo} onChange={(e) => setVehicleNo(e.target.value)} className="od-input" />
                </div>
                <label className="col-span-2 flex items-center gap-2 font-semibold text-slate-700">
                  <input type="checkbox" checked={hidePrice} onChange={(e) => setHidePrice(e.target.checked)} />
                  Hide Prices on Delivery Challan PDF (Quantity-only dispatch)
                </label>
              </>
            )}
          </div>

          <div>
            <label className="mb-1 block font-semibold">Add Items</label>
            <div className="flex max-h-36 flex-wrap gap-1.5 overflow-y-auto rounded-lg border border-slate-200 p-2">
              {activeProducts.flatMap((p) =>
                p.packs.map((pk) => (
                  <button
                    key={`${p.id}_${pk.label}`}
                    type="button"
                    onClick={() => addItem(p.id, pk.label)}
                    className="rounded border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold hover:border-teal-600"
                  >
                    + {p.name} ({pk.label}) · ₹{pk.price}
                  </button>
                )),
              )}
            </div>
          </div>

          {items.length > 0 && (
            <div className="space-y-1 rounded-lg bg-slate-50 p-2.5">
              {items.map((it, idx) => (
                <div key={`${it.productId}_${it.packLabel}`} className="flex items-center justify-between">
                  <span>
                    {it.productName} ({it.packLabel}) × {it.quantity}
                  </span>
                  <div className="flex items-center gap-2">
                    <span className="font-bold">₹{orderItemLineSubtotal(it).toFixed(2)}</span>
                    <button
                      type="button"
                      onClick={() => setItems((prev) => prev.filter((_, i) => i !== idx))}
                      className="text-rose-600"
                    >
                      Remove
                    </button>
                  </div>
                </div>
              ))}
              <div className="border-t border-slate-200 pt-1 text-right font-extrabold">
                Total: ₹{breakdown.total.toFixed(2)}
              </div>
            </div>
          )}

          <div>
            <label className="mb-1 block font-semibold">Notes</label>
            <input value={notes} onChange={(e) => setNotes(e.target.value)} className="od-input" />
          </div>

          <div className="flex justify-end gap-2 pt-2">
            <button
              type="button"
              onClick={() => setCreateOpen(false)}
              className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold"
            >
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_sdoc')}
              onClick={handleSave}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_sdoc') ? 'Saving...' : 'Save Document'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Document?"
        message={`Remove ${deleteTarget?.docNumber}?`}
        danger
        onConfirm={async () => {
          if (deleteTarget) {
            await softDeleteSaleDocument(deleteTarget.id);
            showToast('Document deleted');
          }
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <ConfirmDialog
        open={Boolean(convertTarget)}
        title="Convert to Tax Invoice?"
        message={`Convert ${convertTarget?.docNumber} for ${convertTarget?.customerName} into a Tax Invoice order?`}
        confirmLabel="Convert to Invoice"
        onConfirm={async () => {
          if (!convertTarget) return;
          await runLocked(`conv_${convertTarget.id}`, async () => {
            await convertSaleDocumentToOrder(convertTarget);
            showToast(`Converted ${convertTarget.docNumber} to Invoice`);
          });
        }}
        onCancel={() => setConvertTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
