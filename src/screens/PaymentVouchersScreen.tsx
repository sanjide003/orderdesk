import React, { useMemo, useState } from 'react';
import {
  FileText,
  Plus,
  Printer,
  Trash2,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  ORDER_PAYMENT_MODES,
  PaymentAllocation,
  PaymentVoucherModel,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
} from '../types/models';
import { GeneratedPdfResult, generatePaymentVoucherPdf } from '../services/pdfDocumentService';
import { buildEscPosPaymentReceipt } from '../services/escPosBuilder';
import { sendEscPosViaBluetooth } from '../services/thermalPrintService';
import { CompactHeader, ConfirmDialog, Modal, PdfPreviewModal, StatusBadge, useActionLock } from '../components/CommonUi';

export const PaymentVouchersScreen: React.FC<{
  voucherType: 'payment_in' | 'payment_out';
}> = ({ voucherType }) => {
  const {
    profile,
    customers,
    suppliers,
    orders,
    purchases,
    cashAccounts,
    paymentVouchers,
    allocateNextVoucherNumber,
    savePaymentVoucher,
    softDeletePaymentVoucher,
    showToast,
  } = useDataStore();

  const isPayIn = voucherType === 'payment_in';
  const list = useMemo(
    () => paymentVouchers.filter((pv) => !pv.isDeleted && pv.voucherType === voucherType),
    [paymentVouchers, voucherType],
  );
  const activeAccounts = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);

  const [createOpen, setCreateOpen] = useState(false);
  const [partyName, setPartyName] = useState('');
  const [partyId, setPartyId] = useState('');
  const [partyPhone, setPartyPhone] = useState('');
  const [amount, setAmount] = useState('');
  const [accountId, setAccountId] = useState(activeAccounts[0]?.id || 'acc_upi');
  const [payMode, setPayMode] = useState('UPI');
  const [refNo, setRefNo] = useState('');
  const [notes, setNotes] = useState('');

  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<PaymentVoucherModel | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const unpaidDocs = useMemo(() => {
    if (!partyName.trim()) return [];
    const low = partyName.trim().toLowerCase();
    if (isPayIn) {
      return orders
        .filter((o) => !o.isDeleted && !o.isRto && !o.isPromotional && getOrderBalanceDue(o) > 0.01)
        .filter((o) => o.customerName.toLowerCase() === low || (partyPhone && o.phone === partyPhone))
        .map((o) => ({ id: o.id, number: getOrderDisplayInvoiceNumber(o), due: getOrderBalanceDue(o) }));
    }
    return purchases
      .filter((p) => !p.isDeleted && p.grandTotal - p.paidAmount > 0.01)
      .filter((p) => p.supplierName.toLowerCase() === low || (partyId && p.supplierId === partyId))
      .map((p) => ({
        id: p.id,
        number: p.billNumber,
        due: Math.round((p.grandTotal - p.paidAmount) * 100) / 100,
      }));
  }, [isPayIn, partyName, partyPhone, partyId, orders, purchases]);

  const handleSave = async () => {
    const amt = Number(amount) || 0;
    if (!partyName.trim() || amt <= 0) {
      showToast('Select party and enter positive amount', true);
      return;
    }
    await runLocked('save_pv', async () => {
      const now = new Date();
      const vNo = await allocateNextVoucherNumber(voucherType, now);

      // FIFO auto-allocate to unpaid bills
      let rem = amt;
      const allocations: PaymentAllocation[] = [];
      for (const d of unpaidDocs) {
        if (rem <= 0.01) break;
        const alloc = Math.min(rem, d.due);
        allocations.push({
          targetId: d.id,
          targetNumber: d.number,
          allocatedAmount: Math.round(alloc * 100) / 100,
        });
        rem = Math.round((rem - alloc) * 100) / 100;
      }

      const pv: PaymentVoucherModel = {
        id: '',
        voucherType,
        voucherNumber: vNo,
        date: now,
        partyId,
        partyName: partyName.trim(),
        partyPhone: partyPhone.trim(),
        partyGstin: '',
        accountId,
        paymentMode: payMode,
        referenceNo: refNo.trim(),
        totalAmount: amt,
        allocations,
        notes: notes.trim(),
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };

      await savePaymentVoucher(pv);
      showToast(`${vNo} saved & allocated across ${allocations.length} bill(s)`);
      setCreateOpen(false);
      setPartyName('');
      setAmount('');
      setRefNo('');
      setNotes('');
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title={isPayIn ? 'Payment-In Receipts (Customer Collections)' : 'Payment-Out Vouchers (Supplier Settlements)'}
        subtitle="FIFO Bill Allocation, Cash/Bank Ledger Sync, PDF Vouchers & Thermal Receipt Print"
        actions={
          <button
            type="button"
            onClick={() => setCreateOpen(true)}
            className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
          >
            <Plus className="h-3.5 w-3.5" />
            {isPayIn ? 'Record Payment-In' : 'Record Payment-Out'}
          </button>
        }
      />

      <div className="space-y-2.5">
        {list.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            No {isPayIn ? 'Payment-In' : 'Payment-Out'} vouchers recorded yet.
          </div>
        ) : (
          list.map((pv) => (
            <div
              key={pv.id}
              className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5"
            >
              <div className="space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-mono text-xs font-extrabold text-teal-800">{pv.voucherNumber}</span>
                  <span className="text-xs font-bold text-slate-900">{pv.partyName}</span>
                  <StatusBadge label={pv.paymentMode} tone="blue" />
                  {pv.allocations.length > 0 && (
                    <StatusBadge
                      label={`Settled ${pv.allocations.map((a) => a.targetNumber).join(', ')}`}
                      tone="green"
                    />
                  )}
                </div>
                <div className="text-[11px] text-slate-500">
                  {pv.date.toLocaleDateString('en-IN')} · Ref: {pv.referenceNo || '-'}
                </div>
              </div>
              <div className="flex items-center gap-2">
                <span className="text-sm font-extrabold text-slate-900">₹{pv.totalAmount.toFixed(2)}</span>
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generatePaymentVoucherPdf(pv, profile))}
                  className="rounded-lg border border-slate-200 bg-white px-2.5 py-1 text-xs font-bold text-slate-700"
                >
                  <FileText className="mr-1 inline h-3.5 w-3.5" /> PDF
                </button>
                <button
                  type="button"
                  onClick={async () => {
                    const ok = await sendEscPosViaBluetooth(
                      buildEscPosPaymentReceipt(pv, profile, profile.thermalPaperWidthMm),
                    );
                    showToast(ok ? 'Printed on Bluetooth thermal printer' : 'Connect Bluetooth printer in Settings first', !ok);
                  }}
                  className="rounded-lg border border-slate-200 bg-white px-2 py-1 text-xs font-bold text-slate-700"
                >
                  <Printer className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => setDeleteTarget(pv)}
                  className="rounded-lg p-1.5 text-slate-400 hover:bg-rose-50 hover:text-rose-600"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          ))
        )}
      </div>

      <Modal
        open={createOpen}
        onClose={() => setCreateOpen(false)}
        title={isPayIn ? 'New Payment-In Receipt' : 'New Payment-Out Voucher'}
        maxWidth="max-w-lg"
      >
        <div className="space-y-3 text-xs">
          <div>
            <label className="mb-1 block font-semibold">{isPayIn ? 'Customer Name *' : 'Supplier Name *'}</label>
            <input
              list="pv-party-list"
              value={partyName}
              onChange={(e) => {
                setPartyName(e.target.value);
                if (isPayIn) {
                  const c = customers.find((x) => !x.isDeleted && x.name === e.target.value);
                  if (c) {
                    setPartyId(c.id);
                    setPartyPhone(c.phone);
                  }
                } else {
                  const s = suppliers.find((x) => !x.isDeleted && x.name === e.target.value);
                  if (s) {
                    setPartyId(s.id);
                    setPartyPhone(s.phone);
                  }
                }
              }}
              className="od-input"
            />
            <datalist id="pv-party-list">
              {(isPayIn ? customers : suppliers)
                .filter((x) => !x.isDeleted)
                .map((x) => (
                  <option key={x.id} value={x.name} />
                ))}
            </datalist>
          </div>
          {unpaidDocs.length > 0 && (
            <div className="rounded-lg bg-amber-50 p-2.5 text-[11px] text-amber-900">
              <div className="font-bold">Open Unpaid Bills (Auto-allocated FIFO):</div>
              {unpaidDocs.map((d) => (
                <div key={d.id} className="flex justify-between">
                  <span>{d.number}</span>
                  <span>Due ₹{d.due.toFixed(2)}</span>
                </div>
              ))}
            </div>
          )}
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block font-semibold">Amount (₹) *</label>
              <input type="number" value={amount} onChange={(e) => setAmount(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Payment Mode</label>
              <select value={payMode} onChange={(e) => setPayMode(e.target.value)} className="od-input">
                {ORDER_PAYMENT_MODES.filter((m) => m !== 'Split').map((m) => (
                  <option key={m} value={m}>
                    {m}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Cash / Bank Account</label>
              <select value={accountId} onChange={(e) => setAccountId(e.target.value)} className="od-input">
                {activeAccounts.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.name}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">UTR / Cheque / Ref No.</label>
              <input value={refNo} onChange={(e) => setRefNo(e.target.value)} className="od-input" />
            </div>
          </div>
          <div>
            <label className="mb-1 block font-semibold">Notes</label>
            <input value={notes} onChange={(e) => setNotes(e.target.value)} className="od-input" />
          </div>
          <div className="flex justify-end gap-2 pt-2">
            <button type="button" onClick={() => setCreateOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_pv')}
              onClick={handleSave}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_pv') ? 'Saving...' : 'Save Voucher'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Reverse & Delete Payment Voucher?"
        message={`Deleting ${deleteTarget?.voucherNumber} reverses its allocated payments on linked bills.`}
        danger
        onConfirm={async () => {
          if (deleteTarget) {
            await softDeletePaymentVoucher(deleteTarget.id);
            showToast('Voucher reversed and moved to Bin');
          }
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
