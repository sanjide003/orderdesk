import React, { useMemo, useState } from 'react';
import {
  ArrowRightCircle,
  CheckCircle2,
  FileText,
  MapPin,
  Plus,
  Trash2,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  CreditDebitNoteItem,
  CreditDebitNoteModel,
  DeliveryRouteModel,
  ORDER_PAYMENT_MODES,
  PurchaseItem,
  PurchaseModel,
  PurchaseOrderItem,
  PurchaseOrderModel,
  QuotationModel,
  RouteCollectionModel,
  SupplierModel,
  buildPurchaseModel,
  buildSalesmanCommissions,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
} from '../types/models';
import {
  buildCustomerStatementMovements,
  buildSupplierStatementMovements,
  buildSupplierSummaries,
} from '../services/accountingService';
import { calculateDeliveryBreakdown } from '../services/deliveryCalculator';
import {
  GeneratedPdfResult,
  generateCreditDebitNotePdf,
  generatePartyStatementPdf,
  generatePurchaseBillPdf,
  generatePurchaseOrderPdf,
  generateQuotationPdf,
} from '../services/pdfDocumentService';
import { CompactHeader, ConfirmDialog, Modal, PdfPreviewModal, StatusBadge, useActionLock } from '../components/CommonUi';

// ============================================================================
// 1. Purchases & Suppliers Screen
// ============================================================================
export const PurchasesScreen: React.FC = () => {
  const {
    profile,
    suppliers,
    purchases,
    rawMaterials,
    cashAccounts,
    saveSupplier,
    savePurchase,
    recordPurchasePayment,
    softDeletePurchase,
    showToast,
  } = useDataStore();

  const activeSuppliers = useMemo(() => suppliers.filter((s) => !s.isDeleted), [suppliers]);
  const activePurchases = useMemo(() => purchases.filter((p) => !p.isDeleted), [purchases]);
  const activeRaws = useMemo(() => rawMaterials.filter((r) => !r.isDeleted), [rawMaterials]);
  const activeAccounts = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);

  const [tab, setTab] = useState<'bills' | 'suppliers'>('bills');
  const [supModal, setSupModal] = useState<SupplierModel | null>(null);
  const [billModal, setBillModal] = useState(false);
  const [payModal, setPayModal] = useState<PurchaseModel | null>(null);
  const [payAmt, setPayAmt] = useState('');
  const [payMode, setPayMode] = useState('Bank Transfer');
  const [payAcc, setPayAcc] = useState(activeAccounts[1]?.id || activeAccounts[0]?.id || 'acc_bank');

  const [supId, setSupId] = useState(activeSuppliers[0]?.id || '');
  const [billNo, setBillNo] = useState('');
  const [isItc, setIsItc] = useState(true);
  const [billItems, setBillItems] = useState<PurchaseItem[]>([]);
  const [paidNow, setPaidNow] = useState('0');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<PurchaseModel | null>(null);
  const [saveConfirmSup, setSaveConfirmSup] = useState(false);
  const [payConfirmOpen, setPayConfirmOpen] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const supSummaries = useMemo(
    () => buildSupplierSummaries({ suppliers, purchases }),
    [suppliers, purchases],
  );

  const handleSaveBill = async () => {
    const sup = activeSuppliers.find((s) => s.id === supId);
    if (!sup || !billNo.trim() || billItems.length === 0) {
      showToast('Select supplier, enter bill number and add items', true);
      return;
    }
    await runLocked('save_bill', async () => {
      const now = new Date();
      const paid = Number(paidNow) || 0;
      const model = buildPurchaseModel({
        supplierId: sup.id,
        supplierName: sup.name,
        supplierGstin: sup.gstin,
        supplierState: sup.state || profile.businessState,
        billNumber: billNo.trim(),
        billDate: now,
        isInterState: sup.state.trim().toLowerCase() !== (profile.businessState || '').trim().toLowerCase(),
        isEligibleItc: isItc,
        items: billItems,
        paidAmount: paid,
        accountId: payAcc,
        paymentMode: payMode,
        payments:
          paid > 0
            ? [
                {
                  id: `pp_${Date.now()}`,
                  amount: paid,
                  date: now,
                  accountId: payAcc,
                  paymentMode: payMode,
                  referenceNo: billNo.trim(),
                  notes: 'Initial bill payment',
                  voucherId: '',
                },
              ]
            : [],
      });
      await savePurchase(model);
      showToast(`Purchase Bill ${billNo} saved & raw stock updated`);
      setBillModal(false);
      setBillNo('');
      setBillItems([]);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Purchases, Raw Stock Intake & Suppliers"
        subtitle="Record supplier GST bills with Input Tax Credit (ITC), raw material WACC stock update & partial payments"
        actions={
          <>
            <button
              type="button"
              onClick={() =>
                setSupModal({
                  id: '',
                  name: '',
                  phone: '',
                  gstin: '',
                  state: profile.businessState || 'Kerala',
                  address: '',
                  category: 'Raw Materials',
                  openingPayable: 0,
                  notes: '',
                  isDeleted: false,
                  deletedAt: null,
                  createdAt: new Date(),
                })
              }
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <Plus className="h-3.5 w-3.5" /> Add Supplier
            </button>
            <button
              type="button"
              onClick={() => setBillModal(true)}
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <Plus className="h-3.5 w-3.5" /> New Purchase Bill
            </button>
          </>
        }
      />

      <div className="flex gap-2">
        <button
          type="button"
          onClick={() => setTab('bills')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'bills' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Purchase Bills ({activePurchases.length})
        </button>
        <button
          type="button"
          onClick={() => setTab('suppliers')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'suppliers' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Suppliers ({activeSuppliers.length})
        </button>
      </div>

      {tab === 'bills' ? (
        <div className="space-y-2.5">
          {activePurchases.length === 0 ? (
            <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
              No purchase bills recorded yet.
            </div>
          ) : (
            activePurchases.map((p) => {
              const due = Math.max(0, p.grandTotal - p.paidAmount);
              return (
                <div key={p.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
                  <div>
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="font-mono text-xs font-extrabold text-teal-800">{p.billNumber}</span>
                      <span className="text-xs font-bold text-slate-900">{p.supplierName}</span>
                      <StatusBadge
                        label={p.paymentStatus}
                        tone={p.paymentStatus === 'Paid' ? 'green' : p.paymentStatus === 'Partial' ? 'amber' : 'red'}
                      />
                      {p.isEligibleItc && <StatusBadge label="ITC Eligible" tone="blue" />}
                    </div>
                    <div className="mt-1 text-[11px] text-slate-500">
                      {p.billDate.toLocaleDateString('en-IN')} · Total ₹{p.grandTotal.toFixed(2)} · Due ₹{due.toFixed(2)}
                    </div>
                  </div>
                  <div className="flex gap-1.5">
                    <button
                      type="button"
                      onClick={async () => setPdfPreview(await generatePurchaseBillPdf(p, profile))}
                      className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold text-slate-700"
                    >
                      <FileText className="mr-1 inline h-3.5 w-3.5" /> PDF
                    </button>
                    {due > 0.01 && (
                      <button
                        type="button"
                        onClick={() => {
                          setPayModal(p);
                          setPayAmt(String(due.toFixed(2)));
                        }}
                        className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white"
                      >
                        Record Payment
                      </button>
                    )}
                    <button
                      type="button"
                      onClick={() => setDeleteTarget(p)}
                      className="rounded-lg p-1 text-slate-400 hover:text-rose-600"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                </div>
              );
            })
          )}
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {supSummaries.map((row) => (
            <div key={row.supplier.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="text-xs font-bold text-slate-900">{row.supplier.name}</div>
                <div className="text-[11px] text-slate-500">
                  {row.supplier.phone} · GSTIN: {row.supplier.gstin || 'URP'} · Bills: {row.billCount}
                </div>
              </div>
              <div className="text-right text-xs">
                <div className="font-bold text-rose-700">Payable: ₹{row.balanceDue.toFixed(2)}</div>
                <button
                  type="button"
                  onClick={() => setSupModal(row.supplier)}
                  className="mt-1 text-[11px] font-bold text-teal-700 hover:underline"
                >
                  Edit
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {/* Supplier Modal */}
      <Modal open={Boolean(supModal)} onClose={() => setSupModal(null)} title="Supplier Profile" maxWidth="max-w-md">
        {supModal && (
          <div className="space-y-3 text-xs">
            <input
              placeholder="Supplier / Vendor Name *"
              value={supModal.name}
              onChange={(e) => setSupModal({ ...supModal, name: e.target.value })}
              className="od-input"
            />
            <div className="grid grid-cols-2 gap-2">
              <input
                placeholder="Phone"
                value={supModal.phone}
                onChange={(e) => setSupModal({ ...supModal, phone: e.target.value })}
                className="od-input"
              />
              <input
                placeholder="GSTIN"
                value={supModal.gstin}
                onChange={(e) => setSupModal({ ...supModal, gstin: e.target.value.toUpperCase() })}
                className="od-input"
              />
              <input
                placeholder="State"
                value={supModal.state}
                onChange={(e) => setSupModal({ ...supModal, state: e.target.value })}
                className="od-input"
              />
              <input
                type="number"
                placeholder="Opening Payable ₹"
                value={supModal.openingPayable}
                onChange={(e) => setSupModal({ ...supModal, openingPayable: Number(e.target.value) || 0 })}
                className="od-input"
              />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setSupModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_sup')}
                onClick={async () => {
                  if (!supModal.name.trim()) {
                    showToast('Enter supplier name', true);
                    return;
                  }
                  if (supModal.id) {
                    setSaveConfirmSup(true);
                    return;
                  }
                  await runLocked('save_sup', async () => {
                    const id = await saveSupplier(supModal);
                    setSupId(id);
                    showToast('Supplier saved');
                    setSupModal(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_sup') ? 'Saving...' : 'Save Supplier'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      {/* New Purchase Bill Modal */}
      <Modal open={billModal} onClose={() => setBillModal(false)} title="Record Purchase Bill" maxWidth="max-w-2xl">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block font-semibold">Supplier *</label>
              <select value={supId} onChange={(e) => setSupId(e.target.value)} className="od-input">
                <option value="">-- Choose Supplier --</option>
                {activeSuppliers.map((s) => (
                  <option key={s.id} value={s.id}>
                    {s.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Vendor Bill No. *</label>
              <input value={billNo} onChange={(e) => setBillNo(e.target.value)} className="od-input" />
            </div>
          </div>
          <label className="flex items-center gap-2 font-semibold">
            <input type="checkbox" checked={isItc} onChange={(e) => setIsItc(e.target.checked)} />
            Eligible for GSTR-3B Input Tax Credit (ITC)
          </label>
          <div>
            <div className="mb-1 flex items-center justify-between">
              <span className="font-bold">Purchase Line Items</span>
              <button
                type="button"
                onClick={() => {
                  const rm = activeRaws[0];
                  setBillItems((prev) => [
                    ...prev,
                    {
                      rawMaterialId: rm?.id || '',
                      name: rm?.name || 'Material / Expense',
                      hsnCode: rm?.hsnCode || '0910',
                      qty: 1,
                      unit: rm?.unit || 'kg',
                      unitRate: rm?.weightedAvgCost || 100,
                      gstPercent: rm?.gstPercent ?? 5,
                      taxableAmount: 0,
                      taxAmount: 0,
                      lineTotal: 0,
                    },
                  ]);
                }}
                className="rounded border border-slate-300 px-2 py-0.5 font-bold"
              >
                + Add Line
              </button>
            </div>
            {billItems.map((it, idx) => (
              <div key={idx} className="mb-1.5 grid grid-cols-5 gap-1.5">
                <select
                  value={it.rawMaterialId}
                  onChange={(e) => {
                    const rm = activeRaws.find((x) => x.id === e.target.value);
                    setBillItems((prev) =>
                      prev.map((x, i) =>
                        i === idx
                          ? {
                              ...x,
                              rawMaterialId: e.target.value,
                              name: rm?.name || x.name,
                              unit: rm?.unit || x.unit,
                              gstPercent: rm?.gstPercent ?? x.gstPercent,
                            }
                          : x,
                      ),
                    );
                  }}
                  className="od-input col-span-2"
                >
                  <option value="">-- Custom Item --</option>
                  {activeRaws.map((rm) => (
                    <option key={rm.id} value={rm.id}>
                      {rm.name} ({rm.unit})
                    </option>
                  ))}
                </select>
                <input
                  type="number"
                  placeholder="Qty"
                  value={it.qty}
                  onChange={(e) =>
                    setBillItems((prev) =>
                      prev.map((x, i) => (i === idx ? { ...x, qty: Number(e.target.value) || 0 } : x)),
                    )
                  }
                  className="od-input"
                />
                <input
                  type="number"
                  placeholder="Rate ₹"
                  value={it.unitRate}
                  onChange={(e) =>
                    setBillItems((prev) =>
                      prev.map((x, i) => (i === idx ? { ...x, unitRate: Number(e.target.value) || 0 } : x)),
                    )
                  }
                  className="od-input"
                />
                <input
                  type="number"
                  placeholder="GST%"
                  value={it.gstPercent}
                  onChange={(e) =>
                    setBillItems((prev) =>
                      prev.map((x, i) => (i === idx ? { ...x, gstPercent: Number(e.target.value) || 0 } : x)),
                    )
                  }
                  className="od-input"
                />
              </div>
            ))}
          </div>
          <div className="grid grid-cols-3 gap-2">
            <div>
              <label className="mb-1 block font-semibold">Paid Immediately (₹)</label>
              <input type="number" value={paidNow} onChange={(e) => setPaidNow(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Account</label>
              <select value={payAcc} onChange={(e) => setPayAcc(e.target.value)} className="od-input">
                {activeAccounts.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Mode</label>
              <select value={payMode} onChange={(e) => setPayMode(e.target.value)} className="od-input">
                {ORDER_PAYMENT_MODES.filter((m) => m !== 'Split').map((m) => (
                  <option key={m} value={m}>
                    {m}
                  </option>
                ))}
              </select>
            </div>
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setBillModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_bill')}
              onClick={handleSaveBill}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_bill') ? 'Saving...' : 'Save Purchase Bill'}
            </button>
          </div>
        </div>
      </Modal>

      {/* Record Payment Modal */}
      <Modal open={Boolean(payModal)} onClose={() => setPayModal(null)} title={`Pay Bill ${payModal?.billNumber}`} maxWidth="max-w-sm">
        {payModal && (
          <div className="space-y-3 text-xs">
            <input type="number" value={payAmt} onChange={(e) => setPayAmt(e.target.value)} placeholder="Amount ₹" className="od-input" />
            <select value={payAcc} onChange={(e) => setPayAcc(e.target.value)} className="od-input">
              {activeAccounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setPayModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  if ((Number(payAmt) || 0) <= 0) {
                    showToast('Enter positive payment amount', true);
                    return;
                  }
                  setPayConfirmOpen(true);
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white"
              >
                Save Payment
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={saveConfirmSup && Boolean(supModal)}
        title="Save Supplier Changes?"
        message={`Update vendor profile for ${supModal?.name || 'this supplier'}?`}
        confirmLabel="Save Changes"
        onConfirm={async () => {
          if (!supModal) return;
          const id = await saveSupplier(supModal);
          setSupId(id);
          showToast('Supplier updated');
          setSupModal(null);
        }}
        onCancel={() => setSaveConfirmSup(false)}
      />

      <ConfirmDialog
        open={payConfirmOpen && Boolean(payModal)}
        title="Confirm Supplier Payment?"
        message={`Record ₹${(Number(payAmt) || 0).toFixed(2)} payment against Bill ${payModal?.billNumber}?`}
        confirmLabel="Record Payment"
        onConfirm={async () => {
          if (!payModal) return;
          await recordPurchasePayment(payModal.id, {
            id: `pp_${Date.now()}`,
            amount: Number(payAmt) || 0,
            date: new Date(),
            accountId: payAcc,
            paymentMode: payMode,
            referenceNo: payModal.billNumber,
            notes: 'Partial/Final settlement',
            voucherId: '',
          });
          showToast('Purchase payment recorded');
          setPayModal(null);
        }}
        onCancel={() => setPayConfirmOpen(false)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Purchase Bill?"
        message={`Move Purchase Bill ${deleteTarget?.billNumber} (${deleteTarget?.supplierName}) to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteTarget) return;
          await softDeletePurchase(deleteTarget.id);
          showToast('Purchase bill moved to Bin');
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 2. Purchase Orders Screen
// ============================================================================
export const PurchaseOrdersScreen: React.FC = () => {
  const {
    profile,
    suppliers,
    rawMaterials,
    purchaseOrders,
    allocateNextVoucherNumber,
    savePurchaseOrder,
    convertPurchaseOrderToBill,
    softDeletePurchaseOrder,
    showToast,
  } = useDataStore();

  const activeSups = useMemo(() => suppliers.filter((s) => !s.isDeleted), [suppliers]);
  const activeRaws = useMemo(() => rawMaterials.filter((r) => !r.isDeleted), [rawMaterials]);
  const activePos = useMemo(() => purchaseOrders.filter((p) => !p.isDeleted), [purchaseOrders]);

  const [open, setOpen] = useState(false);
  const [supId, setSupId] = useState(activeSups[0]?.id || '');
  const [items, setItems] = useState<PurchaseOrderItem[]>([]);
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<PurchaseOrderModel | null>(null);
  const [convertTarget, setConvertTarget] = useState<PurchaseOrderModel | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const handleSave = async () => {
    const sup = activeSups.find((s) => s.id === supId);
    if (!sup || items.length === 0) {
      showToast('Select supplier and add at least one item', true);
      return;
    }
    await runLocked('save_po', async () => {
      const now = new Date();
      const poNo = await allocateNextVoucherNumber('purchase_order', now);
      const resolved = items.map((it) => {
        const taxab = Math.round(it.qty * it.unitRate * 100) / 100;
        const tx = Math.round(taxab * (it.gstPercent / 100) * 100) / 100;
        return { ...it, taxableAmount: taxab, taxAmount: tx, lineTotal: taxab + tx };
      });
      const subtotalTaxable = resolved.reduce((s, i) => s + i.taxableAmount, 0);
      const taxTotal = resolved.reduce((s, i) => s + i.taxAmount, 0);
      const isInter = sup.state.trim().toLowerCase() !== (profile.businessState || '').trim().toLowerCase();

      const po: PurchaseOrderModel = {
        id: '',
        poNumber: poNo,
        poDate: now,
        expectedDate: new Date(now.getTime() + 5 * 86400000),
        supplierId: sup.id,
        supplierName: sup.name,
        supplierPhone: sup.phone,
        supplierGstin: sup.gstin,
        supplierState: sup.state,
        isInterState: isInter,
        items: resolved,
        subtotalTaxable,
        cgstTotal: isInter ? 0 : taxTotal / 2,
        sgstTotal: isInter ? 0 : taxTotal / 2,
        igstTotal: isInter ? taxTotal : 0,
        otherCharges: 0,
        grandTotal: subtotalTaxable + taxTotal,
        status: 'Draft',
        convertedPurchaseId: '',
        convertedBillNumber: '',
        notes: '',
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };
      await savePurchaseOrder(po);
      showToast(`Purchase Order ${poNo} created`);
      setOpen(false);
      setItems([]);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Purchase Orders (PO)"
        subtitle="Issue raw material POs to vendors, generate PDF & convert to Purchase Bills on delivery"
        actions={
          <button
            type="button"
            onClick={() => setOpen(true)}
            className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
          >
            <Plus className="h-3.5 w-3.5" /> New Purchase Order
          </button>
        }
      />

      <div className="space-y-2.5">
        {activePos.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            No purchase orders created yet.
          </div>
        ) : (
          activePos.map((po) => (
            <div key={po.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">{po.poNumber}</span>
                  <span className="text-xs font-bold text-slate-900">{po.supplierName}</span>
                  <StatusBadge label={po.status} tone={po.status === 'Converted' ? 'green' : 'blue'} />
                </div>
                <div className="text-[11px] text-slate-500">
                  {po.poDate.toLocaleDateString('en-IN')} · Grand Total: ₹{po.grandTotal.toFixed(2)}
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generatePurchaseOrderPdf(po, profile))}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold text-slate-700"
                >
                  PDF
                </button>
                {po.status !== 'Converted' && (
                  <button
                    type="button"
                    onClick={() => setConvertTarget(po)}
                    className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white"
                  >
                    <ArrowRightCircle className="mr-1 inline h-3.5 w-3.5" /> Convert to Bill
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => setDeleteTarget(po)}
                  className="rounded-lg p-1 text-slate-400 hover:text-rose-600"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          ))
        )}
      </div>

      <Modal open={open} onClose={() => setOpen(false)} title="Create Purchase Order" maxWidth="max-w-lg">
        <div className="space-y-3 text-xs">
          <select value={supId} onChange={(e) => setSupId(e.target.value)} className="od-input">
            <option value="">-- Select Supplier --</option>
            {activeSups.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
          <div className="flex flex-wrap gap-1.5">
            {activeRaws.map((rm) => (
              <button
                key={rm.id}
                type="button"
                onClick={() =>
                  setItems((prev) => [
                    ...prev,
                    {
                      rawMaterialId: rm.id,
                      name: rm.name,
                      hsnCode: rm.hsnCode,
                      qty: 10,
                      unit: rm.unit,
                      unitRate: rm.weightedAvgCost || 100,
                      gstPercent: rm.gstPercent,
                      taxableAmount: 0,
                      taxAmount: 0,
                      lineTotal: 0,
                    },
                  ])
                }
                className="rounded border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold"
              >
                + {rm.name}
              </button>
            ))}
          </div>
          {items.map((it, idx) => (
            <div key={idx} className="grid grid-cols-3 gap-2">
              <span className="self-center font-semibold">{it.name}</span>
              <input
                type="number"
                value={it.qty}
                onChange={(e) =>
                  setItems((prev) => prev.map((x, i) => (i === idx ? { ...x, qty: Number(e.target.value) || 0 } : x)))
                }
                className="od-input"
              />
              <input
                type="number"
                value={it.unitRate}
                onChange={(e) =>
                  setItems((prev) =>
                    prev.map((x, i) => (i === idx ? { ...x, unitRate: Number(e.target.value) || 0 } : x)),
                  )
                }
                className="od-input"
              />
            </div>
          ))}
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_po')}
              onClick={handleSave}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_po') ? 'Creating...' : 'Create PO'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(convertTarget)}
        title={`Convert ${convertTarget?.poNumber} to Purchase Bill?`}
        message={`Create a Purchase Bill for ${convertTarget?.supplierName} (₹${convertTarget?.grandTotal.toFixed(2)}) and receive raw material stock?`}
        confirmLabel="Convert to Bill"
        onConfirm={async () => {
          if (!convertTarget) return;
          await convertPurchaseOrderToBill(convertTarget);
          showToast(`${convertTarget.poNumber} converted to Purchase Bill & raw stock added`);
        }}
        onCancel={() => setConvertTarget(null)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Purchase Order?"
        message={`Move ${deleteTarget?.poNumber} (${deleteTarget?.supplierName}) to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteTarget) return;
          await softDeletePurchaseOrder(deleteTarget.id);
          showToast('Purchase Order moved to Bin');
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 3. Party Ledger Screen (Customer Ledger & Supplier Ledger)
// ============================================================================
export const PartyLedgerScreen: React.FC<{
  mode: 'customer' | 'supplier';
}> = ({ mode }) => {
  const {
    profile,
    customers,
    suppliers,
    orders,
    purchases,
    creditDebitNotes,
    paymentVouchers,
  } = useDataStore();

  const isCust = mode === 'customer';
  const list = isCust ? customers.filter((c) => !c.isDeleted) : suppliers.filter((s) => !s.isDeleted);
  const [selectedId, setSelectedId] = useState(list[0]?.id || '');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);

  const selectedCust = isCust ? customers.find((c) => c.id === selectedId) || list[0] : null;
  const selectedSup = !isCust ? suppliers.find((s) => s.id === selectedId) || list[0] : null;

  const rows = useMemo(() => {
    if (isCust && selectedCust) {
      return buildCustomerStatementMovements({
        customer: selectedCust as typeof customers[0],
        orders,
        creditNotes: creditDebitNotes,
        paymentVouchers,
      });
    }
    if (!isCust && selectedSup) {
      return buildSupplierStatementMovements({
        supplier: selectedSup as typeof suppliers[0],
        purchases,
        debitNotes: creditDebitNotes,
        paymentVouchers,
      });
    }
    return [];
  }, [isCust, selectedCust, selectedSup, orders, purchases, creditDebitNotes, paymentVouchers]);

  const partyName = isCust ? selectedCust?.name || '' : selectedSup?.name || '';

  return (
    <div className="space-y-4">
      <CompactHeader
        title={isCust ? 'Customer Ledger Statement' : 'Supplier Ledger Statement'}
        subtitle="Complete Debit / Credit Statement with Invoices, Bills, Payment Vouchers & Credit/Debit Notes"
        actions={
          <button
            type="button"
            disabled={!partyName}
            onClick={async () =>
              setPdfPreview(
                await generatePartyStatementPdf({
                  title: isCust ? 'Customer Account Statement' : 'Supplier Account Statement',
                  partyName,
                  rows,
                  profile,
                }),
              )
            }
            className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white disabled:opacity-40"
          >
            <FileText className="h-3.5 w-3.5" /> Export Statement PDF
          </button>
        }
      />

      <div className="rounded-xl border border-slate-200 bg-white p-3">
        <select value={selectedId} onChange={(e) => setSelectedId(e.target.value)} className="od-input max-w-md">
          {list.map((p) => (
            <option key={p.id} value={p.id}>
              {p.name} ({p.phone || 'No Phone'})
            </option>
          ))}
        </select>
      </div>

      <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <table className="w-full text-left text-xs">
          <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
            <tr>
              <th className="px-3 py-2.5">Date</th>
              <th className="px-3 py-2.5">Ref No.</th>
              <th className="px-3 py-2.5">Particulars</th>
              <th className="px-3 py-2.5 text-right">Debit</th>
              <th className="px-3 py-2.5 text-right">Credit</th>
              <th className="px-3 py-2.5 text-right">Running Bal</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {rows.length === 0 ? (
              <tr>
                <td colSpan={6} className="py-10 text-center text-slate-400">
                  No ledger entries for this party.
                </td>
              </tr>
            ) : (
              rows.map((r, i) => (
                <tr key={i}>
                  <td className="px-3 py-2 text-slate-500">{r.date.toLocaleDateString('en-IN')}</td>
                  <td className="px-3 py-2 font-mono font-bold text-teal-800">{r.refNo}</td>
                  <td className="px-3 py-2 text-slate-800">{r.description}</td>
                  <td className="px-3 py-2 text-right">{r.debit > 0 ? `₹${r.debit.toFixed(2)}` : '-'}</td>
                  <td className="px-3 py-2 text-right">{r.credit > 0 ? `₹${r.credit.toFixed(2)}` : '-'}</td>
                  <td className="px-3 py-2 text-right font-bold">₹{r.runningBalance.toFixed(2)}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 4. Quotations, Sale/Purchase Returns (CN/DN) & COD Reconciliation
// ============================================================================
export const QuotationsReturnsScreen: React.FC<{
  initialTab?: 'quotes' | 'credit_notes' | 'debit_notes' | 'cod';
}> = ({ initialTab = 'quotes' }) => {
  const {
    profile,
    deliveryRules,
    products,
    customers,
    suppliers,
    quotations,
    creditDebitNotes,
    orders,
    allocateNextVoucherNumber,
    saveQuotation,
    convertQuotationToOrder,
    saveCreditDebitNote,
    saveOrder,
    showToast,
  } = useDataStore();

  const [tab, setTab] = useState<'quotes' | 'credit_notes' | 'debit_notes' | 'cod'>(initialTab);
  const [quoteOpen, setQuoteOpen] = useState(false);
  const [noteOpen, setNoteOpen] = useState<'credit_note' | 'debit_note' | null>(null);
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);

  const [qCust, setQCust] = useState('');
  const [qPhone, setQPhone] = useState('');
  const [qItems, setQItems] = useState<QuotationModel['items']>([]);

  const [nParty, setNParty] = useState('');
  const [nRefNo, setNRefNo] = useState('');
  const [nReason, setNReason] = useState('Damaged / Quality Return');
  const [nRestock, setNRestock] = useState(true);
  const [nItems, setNItems] = useState<CreditDebitNoteItem[]>([]);
  const [convertQuoteTarget, setConvertQuoteTarget] = useState<QuotationModel | null>(null);
  const [codSettleTarget, setCodSettleTarget] = useState<typeof orders[0] | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const activeProducts = useMemo(() => products.filter((p) => !p.isDeleted && p.active), [products]);
  const activeQuotes = useMemo(() => quotations.filter((q) => !q.isDeleted), [quotations]);
  const activeNotes = useMemo(() => creditDebitNotes.filter((n) => !n.isDeleted), [creditDebitNotes]);
  const codOrders = useMemo(
    () => orders.filter((o) => !o.isDeleted && !o.isRto && o.paymentMode === 'COD'),
    [orders],
  );

  const handleSaveQuote = async () => {
    if (!qCust.trim() || qItems.length === 0) {
      showToast('Enter customer name and add items', true);
      return;
    }
    await runLocked('save_quote', async () => {
    const now = new Date();
    const qNo = await allocateNextVoucherNumber('quotation', now);
    const bd = calculateDeliveryBreakdown({ items: qItems, rules: deliveryRules });
    const q: QuotationModel = {
      id: '',
      quoteNumber: qNo,
      customerId: '',
      customerName: qCust.trim(),
      phone: qPhone.trim(),
      address: '',
      pincode: '',
      placeOfSupply: profile.businessState || 'Kerala',
      customerGstin: '',
      isInterState: false,
      items: bd.resolvedItems,
      subtotal: bd.subtotal,
      discountPercent: 0,
      discountAmount: 0,
      taxableSubtotal: bd.taxableTotal,
      totalTax: bd.taxTotal,
      exclusiveTaxAdded: bd.exclusiveTaxAdded,
      deliveryCharge: bd.deliveryCharge,
      totalAmount: bd.total,
      status: 'Sent',
      validUntil: new Date(now.getTime() + 14 * 86400000),
      convertedOrderId: '',
      notes: '',
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    };
    await saveQuotation(q);
    showToast(`Quotation ${qNo} saved`);
    setQuoteOpen(false);
    setQItems([]);
    });
  };

  const handleSaveNote = async () => {
    if (!noteOpen || !nParty.trim() || nItems.length === 0) {
      showToast('Enter party and add return items', true);
      return;
    }
    await runLocked('save_note', async () => {
    const now = new Date();
    const vNo = await allocateNextVoucherNumber(noteOpen, now);
    const resolved = nItems.map((it) => {
      const txab = Math.round(it.qty * it.unitRate * 100) / 100;
      const tx = Math.round(txab * (it.gstPercent / 100) * 100) / 100;
      return { ...it, taxableAmount: txab, taxAmount: tx, lineTotal: txab + tx };
    });
    const subtotalTaxable = resolved.reduce((s, i) => s + i.taxableAmount, 0);
    const taxSum = resolved.reduce((s, i) => s + i.taxAmount, 0);
    const note: CreditDebitNoteModel = {
      id: '',
      noteType: noteOpen,
      noteNumber: vNo,
      linkedDocId: '',
      linkedDocNumber: nRefNo.trim(),
      partyName: nParty.trim(),
      partyPhone: '',
      partyGstin: '',
      partyState: profile.businessState || 'Kerala',
      isInterState: false,
      reason: nReason,
      items: resolved,
      subtotalTaxable,
      cgstTotal: taxSum / 2,
      sgstTotal: taxSum / 2,
      igstTotal: 0,
      totalAmount: subtotalTaxable + taxSum,
      restockItems: nRestock,
      stockAdjusted: false,
      settledViaCash: false,
      accountId: 'acc_cash',
      paymentMode: 'Cash',
      notes: '',
      date: now,
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    };
    await saveCreditDebitNote(note);
    showToast(`${vNo} saved`);
    setNoteOpen(null);
    setNItems([]);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Quotations, Sale/Purchase Returns & COD Reconciliation"
        subtitle="Manage Estimates, Credit Notes (Sale Return), Debit Notes (Purchase Return) & Courier COD Payouts"
        actions={
          <>
            <button
              type="button"
              onClick={() => setNoteOpen('credit_note')}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + Credit Note
            </button>
            <button
              type="button"
              onClick={() => setNoteOpen('debit_note')}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + Debit Note
            </button>
            <button
              type="button"
              onClick={() => setQuoteOpen(true)}
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              + New Quotation
            </button>
          </>
        }
      />

      <div className="flex flex-wrap gap-2">
        {(
          [
            ['quotes', `Quotations (${activeQuotes.length})`],
            ['credit_notes', `Sale Returns / CN (${activeNotes.filter((n) => n.noteType === 'credit_note').length})`],
            ['debit_notes', `Purchase Returns / DN (${activeNotes.filter((n) => n.noteType === 'debit_note').length})`],
            ['cod', `COD Reconciliation (${codOrders.length})`],
          ] as const
        ).map(([k, lbl]) => (
          <button
            key={k}
            type="button"
            onClick={() => setTab(k)}
            className={`rounded-lg px-3 py-1.5 text-xs font-bold ${
              tab === k ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
            }`}
          >
            {lbl}
          </button>
        ))}
      </div>

      {tab === 'quotes' && (
        <div className="space-y-2.5">
          {activeQuotes.map((q) => (
            <div key={q.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">{q.quoteNumber}</span>
                  <span className="text-xs font-bold">{q.customerName}</span>
                  <StatusBadge label={q.status} tone={q.status === 'Converted' ? 'green' : 'blue'} />
                </div>
                <div className="text-[11px] text-slate-500">
                  Total ₹{q.totalAmount.toFixed(2)} · Valid until {q.validUntil.toLocaleDateString('en-IN')}
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generateQuotationPdf(q, profile))}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  PDF
                </button>
                {q.status !== 'Converted' && (
                  <button
                    type="button"
                    onClick={() => setConvertQuoteTarget(q)}
                    className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white"
                  >
                    Convert to Order
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {(tab === 'credit_notes' || tab === 'debit_notes') && (
        <div className="space-y-2.5">
          {activeNotes
            .filter((n) => n.noteType === (tab === 'credit_notes' ? 'credit_note' : 'debit_note'))
            .map((n) => (
              <div key={n.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
                <div>
                  <div className="flex items-center gap-2">
                    <span className="font-mono text-xs font-extrabold text-teal-800">{n.noteNumber}</span>
                    <span className="text-xs font-bold">{n.partyName}</span>
                    <StatusBadge label={n.reason} tone="amber" />
                  </div>
                  <div className="text-[11px] text-slate-500">
                    {n.date.toLocaleDateString('en-IN')} · Total ₹{n.totalAmount.toFixed(2)}
                  </div>
                </div>
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generateCreditDebitNotePdf(n, profile))}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  PDF
                </button>
              </div>
            ))}
        </div>
      )}

      {tab === 'cod' && (
        <div className="space-y-2.5">
          {codOrders.map((o) => (
            <div key={o.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">
                    {getOrderDisplayInvoiceNumber(o)}
                  </span>
                  <span className="text-xs font-bold">{o.customerName}</span>
                  <StatusBadge label={o.codRemitted ? 'COD Remitted' : 'COD Pending'} tone={o.codRemitted ? 'green' : 'amber'} />
                </div>
                <div className="text-[11px] text-slate-500">
                  Amount ₹{o.totalAmount.toFixed(2)} · Balance Due ₹{getOrderBalanceDue(o).toFixed(2)}
                </div>
              </div>
              {!o.codRemitted && (
                <button
                  type="button"
                  onClick={() => setCodSettleTarget(o)}
                  className="od-primary-bg rounded-lg px-3 py-1 text-xs font-bold text-white"
                >
                  <CheckCircle2 className="mr-1 inline h-3.5 w-3.5" /> Mark COD Settled
                </button>
              )}
            </div>
          ))}
        </div>
      )}

      <Modal open={quoteOpen} onClose={() => setQuoteOpen(false)} title="Create Quotation / Estimate" maxWidth="max-w-lg">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-2 gap-2">
            <input
              list="q-cust-list"
              placeholder="Customer Name *"
              value={qCust}
              onChange={(e) => {
                setQCust(e.target.value);
                const c = customers.find((x) => x.name === e.target.value);
                if (c) setQPhone(c.phone);
              }}
              className="od-input"
            />
            <datalist id="q-cust-list">
              {customers.filter((c) => !c.isDeleted).map((c) => (
                <option key={c.id} value={c.name} />
              ))}
            </datalist>
            <input placeholder="Phone" value={qPhone} onChange={(e) => setQPhone(e.target.value)} className="od-input" />
          </div>
          <div className="flex max-h-36 flex-wrap gap-1.5 overflow-y-auto rounded-lg border border-slate-200 p-2">
            {activeProducts.flatMap((p) =>
              p.packs.map((pk) => (
                <button
                  key={`${p.id}_${pk.label}`}
                  type="button"
                  onClick={() =>
                    setQItems((prev) => [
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
                    ])
                  }
                  className="rounded border border-slate-200 bg-slate-50 px-2 py-1 text-[11px] font-semibold"
                >
                  + {p.name} ({pk.label})
                </button>
              )),
            )}
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setQuoteOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_quote')}
              onClick={handleSaveQuote}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_quote') ? 'Saving...' : 'Save Quote'}
            </button>
          </div>
        </div>
      </Modal>

      <Modal
        open={Boolean(noteOpen)}
        onClose={() => setNoteOpen(null)}
        title={noteOpen === 'credit_note' ? 'New Credit Note (Sale Return)' : 'New Debit Note (Purchase Return)'}
        maxWidth="max-w-lg"
      >
        <div className="space-y-3 text-xs">
          <input
            list="note-party-list"
            placeholder={noteOpen === 'credit_note' ? 'Customer Name *' : 'Supplier Name *'}
            value={nParty}
            onChange={(e) => setNParty(e.target.value)}
            className="od-input"
          />
          <datalist id="note-party-list">
            {(noteOpen === 'credit_note' ? customers : suppliers)
              .filter((x) => !x.isDeleted)
              .map((x) => (
                <option key={x.id} value={x.name} />
              ))}
          </datalist>
          <div className="grid grid-cols-2 gap-2">
            <input placeholder="Ref Bill/Invoice No." value={nRefNo} onChange={(e) => setNRefNo(e.target.value)} className="od-input" />
            <input placeholder="Reason" value={nReason} onChange={(e) => setNReason(e.target.value)} className="od-input" />
          </div>
          <button
            type="button"
            onClick={() => {
              const p = activeProducts[0];
              setNItems((prev) => [
                ...prev,
                {
                  itemType: noteOpen === 'credit_note' ? 'finished' : 'raw',
                  itemId: p?.id || '',
                  name: p?.name || 'Returned Item',
                  packLabel: p?.packs[0]?.label || '',
                  hsnCode: p?.hsnCode || '2103',
                  qty: 1,
                  unitRate: p?.packs[0]?.price || 100,
                  gstPercent: p?.gstPercent ?? 5,
                  taxableAmount: 0,
                  taxAmount: 0,
                  lineTotal: 0,
                },
              ]);
            }}
            className="rounded border border-slate-300 px-2.5 py-1 font-bold"
          >
            + Add Return Item
          </button>
          {nItems.map((it, idx) => (
            <div key={idx} className="grid grid-cols-3 gap-2">
              <input
                value={it.name}
                onChange={(e) =>
                  setNItems((prev) => prev.map((x, i) => (i === idx ? { ...x, name: e.target.value } : x)))
                }
                className="od-input"
              />
              <input
                type="number"
                value={it.qty}
                onChange={(e) =>
                  setNItems((prev) => prev.map((x, i) => (i === idx ? { ...x, qty: Number(e.target.value) || 0 } : x)))
                }
                className="od-input"
              />
              <input
                type="number"
                value={it.unitRate}
                onChange={(e) =>
                  setNItems((prev) =>
                    prev.map((x, i) => (i === idx ? { ...x, unitRate: Number(e.target.value) || 0 } : x)),
                  )
                }
                className="od-input"
              />
            </div>
          ))}
          <label className="flex items-center gap-2 font-semibold">
            <input type="checkbox" checked={nRestock} onChange={(e) => setNRestock(e.target.checked)} />
            Adjust Inventory Stock Automatically
          </label>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setNoteOpen(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_note')}
              onClick={handleSaveNote}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_note') ? 'Saving...' : 'Save Note'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(convertQuoteTarget)}
        title={`Convert ${convertQuoteTarget?.quoteNumber} to Sales Order?`}
        message={`Create a live Sales Order for ${convertQuoteTarget?.customerName} (₹${convertQuoteTarget?.totalAmount.toFixed(2)})?`}
        confirmLabel="Convert to Order"
        onConfirm={async () => {
          if (!convertQuoteTarget) return;
          await convertQuotationToOrder(convertQuoteTarget);
          showToast(`Converted ${convertQuoteTarget.quoteNumber} to Order`);
        }}
        onCancel={() => setConvertQuoteTarget(null)}
      />

      <ConfirmDialog
        open={Boolean(codSettleTarget)}
        title="Mark COD Remitted & Settled?"
        message={`Confirm ₹${codSettleTarget?.totalAmount.toFixed(2)} received from courier for order ${codSettleTarget ? getOrderDisplayInvoiceNumber(codSettleTarget) : ''}?`}
        confirmLabel="Mark Settled"
        onConfirm={async () => {
          if (!codSettleTarget) return;
          await saveOrder({
            ...codSettleTarget,
            codRemitted: true,
            codRemittedAt: new Date(),
            paymentStatus: 'Paid',
            paidAmount: codSettleTarget.totalAmount,
            paidAt: codSettleTarget.paidAt ?? new Date(),
          });
          showToast('Marked COD remitted & settled');
        }}
        onCancel={() => setCodSettleTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 5. Delivery Routes, Collections & Salesman Commissions Screen
// ============================================================================
export const RoutesCommissionsScreen: React.FC = () => {
  const {
    staff,
    orders,
    deliveryRoutes,
    routeCollections,
    cashAccounts,
    businessUnits,
    saveDeliveryRoute,
    saveRouteCollection,
    settleRouteCollection,
    showToast,
  } = useDataStore();

  const activeRoutes = useMemo(() => deliveryRoutes.filter((r) => !r.isDeleted), [deliveryRoutes]);
  const activeCols = useMemo(() => routeCollections.filter((c) => !c.isDeleted), [routeCollections]);
  const activeStaff = useMemo(() => staff.filter((s) => !s.isDeleted && s.active), [staff]);
  const activeAccounts = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);
  const activeUnits = useMemo(() => businessUnits.filter((u) => !u.isDeleted), [businessUnits]);

  const [tab, setTab] = useState<'routes' | 'collections' | 'commissions'>('routes');
  const [monthKey, setMonthKey] = useState(() => new Date().toISOString().slice(0, 7));

  const [routeModal, setRouteModal] = useState<DeliveryRouteModel | null>(null);
  const [colModal, setColModal] = useState(false);
  const [colRouteId, setColRouteId] = useState(activeRoutes[0]?.id || '');
  const [colCust, setColCust] = useState('');
  const [colAmt, setColAmt] = useState('');
  const [colMode, setColMode] = useState('Cash');
  const [colAcc, setColAcc] = useState(activeAccounts[0]?.id || 'acc_cash');
  const [saveConfirmRoute, setSaveConfirmRoute] = useState(false);
  const [settleTarget, setSettleTarget] = useState<RouteCollectionModel | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const commissions = useMemo(
    () => buildSalesmanCommissions({ staff, orders, routeCollections, monthKey }),
    [staff, orders, routeCollections, monthKey],
  );

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Delivery Routes, Route Collections & Salesman Commissions"
        subtitle="Manage field delivery beats, salesman cash/UPI handovers, and monthly commission payouts"
        actions={
          <>
            <button
              type="button"
              onClick={() => setColModal(true)}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + Log Collection
            </button>
            <button
              type="button"
              onClick={() =>
                setRouteModal({
                  id: '',
                  name: '',
                  code: 'RT-01',
                  dayLabel: 'Mon / Thu',
                  unitId: activeUnits[0]?.id || 'unit_main',
                  unitName: activeUnits[0]?.name || '',
                  salesmanId: activeStaff[0]?.id || '',
                  salesmanName: activeStaff[0]?.name || '',
                  customerIds: [],
                  customerNames: [],
                  active: true,
                  notes: '',
                  isDeleted: false,
                  deletedAt: null,
                  createdAt: new Date(),
                })
              }
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              + New Route
            </button>
          </>
        }
      />

      <div className="flex gap-2">
        {(
          [
            ['routes', `Delivery Routes (${activeRoutes.length})`],
            ['collections', `Route Collections (${activeCols.length})`],
            ['commissions', 'Salesman Commissions'],
          ] as const
        ).map(([k, l]) => (
          <button
            key={k}
            type="button"
            onClick={() => setTab(k)}
            className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
              tab === k ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
            }`}
          >
            {l}
          </button>
        ))}
      </div>

      {tab === 'routes' && (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {activeRoutes.map((r) => (
            <div key={r.id} className="rounded-xl border border-slate-200 bg-white p-4">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <MapPin className="h-4 w-4 text-teal-700" />
                  <span className="text-sm font-bold text-slate-900">{r.name}</span>
                  <StatusBadge label={r.code} tone="blue" />
                </div>
                <button
                  type="button"
                  onClick={() => setRouteModal(r)}
                  className="text-xs font-bold text-teal-700 hover:underline"
                >
                  Edit
                </button>
              </div>
              <div className="mt-1 text-xs text-slate-500">
                Schedule: {r.dayLabel} · Salesman: {r.salesmanName || 'Unassigned'} · Unit: {r.unitName}
              </div>
            </div>
          ))}
        </div>
      )}

      {tab === 'collections' && (
        <div className="space-y-2.5">
          {activeCols.map((c) => (
            <div key={c.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="flex items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">{c.collectionNumber}</span>
                  <span className="text-xs font-bold">{c.customerName}</span>
                  <StatusBadge label={c.settledToAccount ? 'Settled' : 'Pending Handover'} tone={c.settledToAccount ? 'green' : 'amber'} />
                </div>
                <div className="text-[11px] text-slate-500">
                  Route: {c.routeName || '-'} · Salesman: {c.salesmanName || '-'} · Mode: {c.paymentMode}
                </div>
              </div>
              <div className="flex items-center gap-2">
                <span className="text-sm font-extrabold">₹{c.amount.toFixed(2)}</span>
                {!c.settledToAccount && (
                  <button
                    type="button"
                    onClick={() => setSettleTarget(c)}
                    className="od-primary-bg rounded-lg px-3 py-1 text-xs font-bold text-white"
                  >
                    Settle Handover
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {tab === 'commissions' && (
        <div className="space-y-3">
          <div className="rounded-xl border border-slate-200 bg-white p-3">
            <label className="mr-2 text-xs font-bold text-slate-700">Month:</label>
            <input type="month" value={monthKey} onChange={(e) => setMonthKey(e.target.value)} className="od-input w-44" />
          </div>
          <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
                <tr>
                  <th className="px-3 py-2.5">Salesman</th>
                  <th className="px-3 py-2.5 text-right">Orders</th>
                  <th className="px-3 py-2.5 text-right">Eligible Sales</th>
                  <th className="px-3 py-2.5 text-right">Route Collected</th>
                  <th className="px-3 py-2.5 text-right">Rate %</th>
                  <th className="px-3 py-2.5 text-right">Commission Earned</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {commissions.map((row) => (
                  <tr key={row.salesman.id}>
                    <td className="px-3 py-2.5 font-bold">{row.salesman.name}</td>
                    <td className="px-3 py-2.5 text-right">{row.orderCount}</td>
                    <td className="px-3 py-2.5 text-right">₹{row.eligibleSalesTotal.toFixed(2)}</td>
                    <td className="px-3 py-2.5 text-right">₹{row.routeCollectedAmount.toFixed(2)}</td>
                    <td className="px-3 py-2.5 text-right">{row.commissionPercent}%</td>
                    <td className="px-3 py-2.5 text-right font-extrabold text-teal-800">
                      ₹{row.earnedCommission.toFixed(2)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      <Modal open={Boolean(routeModal)} onClose={() => setRouteModal(null)} title="Delivery Route" maxWidth="max-w-md">
        {routeModal && (
          <div className="space-y-3 text-xs">
            <input
              placeholder="Route Name *"
              value={routeModal.name}
              onChange={(e) => setRouteModal({ ...routeModal, name: e.target.value })}
              className="od-input"
            />
            <div className="grid grid-cols-2 gap-2">
              <input
                placeholder="Code"
                value={routeModal.code}
                onChange={(e) => setRouteModal({ ...routeModal, code: e.target.value })}
                className="od-input"
              />
              <input
                placeholder="Schedule Days"
                value={routeModal.dayLabel}
                onChange={(e) => setRouteModal({ ...routeModal, dayLabel: e.target.value })}
                className="od-input"
              />
            </div>
            <select
              value={routeModal.salesmanId}
              onChange={(e) => {
                const st = activeStaff.find((x) => x.id === e.target.value);
                setRouteModal({ ...routeModal, salesmanId: e.target.value, salesmanName: st?.name || '' });
              }}
              className="od-input"
            >
              <option value="">-- Assign Salesman --</option>
              {activeStaff.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name}
                </option>
              ))}
            </select>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setRouteModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_route')}
                onClick={async () => {
                  if (!routeModal.name.trim()) {
                    showToast('Enter route name', true);
                    return;
                  }
                  if (routeModal.id) {
                    setSaveConfirmRoute(true);
                    return;
                  }
                  await runLocked('save_route', async () => {
                    await saveDeliveryRoute(routeModal);
                    showToast('Delivery route saved');
                    setRouteModal(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_route') ? 'Saving...' : 'Save Route'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={colModal} onClose={() => setColModal(false)} title="Record Route Collection" maxWidth="max-w-md">
        <div className="space-y-3 text-xs">
          <select value={colRouteId} onChange={(e) => setColRouteId(e.target.value)} className="od-input">
            <option value="">-- Choose Route --</option>
            {activeRoutes.map((r) => (
              <option key={r.id} value={r.id}>
                {r.name} ({r.salesmanName})
              </option>
            ))}
          </select>
          <input placeholder="Customer / Shop Name *" value={colCust} onChange={(e) => setColCust(e.target.value)} className="od-input" />
          <div className="grid grid-cols-2 gap-2">
            <input type="number" placeholder="Amount ₹ *" value={colAmt} onChange={(e) => setColAmt(e.target.value)} className="od-input" />
            <select value={colMode} onChange={(e) => setColMode(e.target.value)} className="od-input">
              <option value="Cash">Cash</option>
              <option value="UPI">UPI</option>
            </select>
          </div>
          <select value={colAcc} onChange={(e) => setColAcc(e.target.value)} className="od-input">
            {activeAccounts.map((a) => (
              <option key={a.id} value={a.id}>
                {a.name}
              </option>
            ))}
          </select>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setColModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_col')}
              onClick={async () => {
                if (!colCust.trim() || (Number(colAmt) || 0) <= 0) {
                  showToast('Enter customer name and positive amount', true);
                  return;
                }
                await runLocked('save_col', async () => {
                  const rt = activeRoutes.find((r) => r.id === colRouteId);
                  const col: RouteCollectionModel = {
                    id: '',
                    collectionNumber: `RC-${Date.now().toString().slice(-6)}`,
                    date: new Date(),
                    routeId: rt?.id || '',
                    routeName: rt?.name || 'Field Beat',
                    salesmanId: rt?.salesmanId || '',
                    salesmanName: rt?.salesmanName || '',
                    orderId: '',
                    invoiceNumber: '',
                    customerName: colCust.trim(),
                    amount: Number(colAmt) || 0,
                    paymentMode: colMode,
                    accountId: colAcc,
                    referenceNo: '',
                    settledToAccount: false,
                    settledAt: null,
                    notes: '',
                    isDeleted: false,
                    deletedAt: null,
                    createdAt: new Date(),
                  };
                  await saveRouteCollection(col, false);
                  showToast('Route collection logged (Pending settlement)');
                  setColModal(false);
                });
              }}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_col') ? 'Saving...' : 'Save Collection'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={saveConfirmRoute && Boolean(routeModal)}
        title="Save Route Changes?"
        message={`Update delivery route "${routeModal?.name || ''}"?`}
        confirmLabel="Save Changes"
        onConfirm={async () => {
          if (!routeModal) return;
          await saveDeliveryRoute(routeModal);
          showToast('Delivery route updated');
          setRouteModal(null);
        }}
        onCancel={() => setSaveConfirmRoute(false)}
      />

      <ConfirmDialog
        open={Boolean(settleTarget)}
        title="Settle Route Collection?"
        message={`Post ${settleTarget?.collectionNumber} (₹${settleTarget?.amount.toFixed(2)} from ${settleTarget?.customerName}) into Cash/Bank ledger?`}
        confirmLabel="Settle Handover"
        onConfirm={async () => {
          if (!settleTarget) return;
          await settleRouteCollection(settleTarget.id);
          showToast('Collection settled to Cash/Bank ledger');
        }}
        onCancel={() => setSettleTarget(null)}
      />
    </div>
  );
};
