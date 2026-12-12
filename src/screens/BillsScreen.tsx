import React, { useMemo, useState } from 'react';
import {
  CheckSquare,
  Download,
  FileCode2,
  FileText,
  Layers,
  PackageCheck,
  Printer,
  Square,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  OrderModel,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
} from '../types/models';
import {
  GeneratedPdfResult,
  generateOrderInvoicePdf,
  generatePackingSlipsPdf,
  generatePickListPdf,
  generateThermalReceiptPdf,
} from '../services/pdfDocumentService';
import { buildEwayBillJson } from '../services/accountingService';
import { buildEscPosOrderReceipt } from '../services/escPosBuilder';
import { sendEscPosViaBluetooth } from '../services/thermalPrintService';
import { triggerBlobDownload } from '../services/whatsappService';
import { CompactHeader, Modal, PdfPreviewModal, StatusBadge } from '../components/CommonUi';

export const BillsScreen: React.FC = () => {
  const { profile, orders, products, showToast } = useDataStore();
  const [search, setSearch] = useState('');
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [ewayModal, setEwayModal] = useState<{ invoiceNo: string; json: string } | null>(null);

  const activeOrders = useMemo(() => {
    const q = search.trim().toLowerCase();
    return orders.filter((o) => {
      if (o.isDeleted) return false;
      if (!q) return true;
      return (
        getOrderDisplayInvoiceNumber(o).toLowerCase().includes(q) ||
        o.customerName.toLowerCase().includes(q) ||
        o.phone.includes(q)
      );
    });
  }, [orders, search]);

  const selectedOrders = useMemo(
    () => activeOrders.filter((o) => selectedIds.includes(o.id)),
    [activeOrders, selectedIds],
  );

  const toggleId = (id: string) => {
    setSelectedIds((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  };

  const toggleAll = () => {
    if (selectedIds.length === activeOrders.length) setSelectedIds([]);
    else setSelectedIds(activeOrders.map((o) => o.id));
  };

  const handleThermalPrint = async (o: OrderModel) => {
    const bytes = buildEscPosOrderReceipt(o, profile, profile.thermalPaperWidthMm);
    const btSent = await sendEscPosViaBluetooth(bytes);
    if (btSent) {
      showToast('Sent to connected Bluetooth printer');
    } else {
      setPdfPreview(await generateThermalReceiptPdf(o, profile, profile.thermalPaperWidthMm));
    }
  };

  const handleEwayJson = (o: OrderModel) => {
    const json = buildEwayBillJson({
      order: o,
      profile,
      products,
      transporterName: profile.courierName,
    });
    setEwayModal({
      invoiceNo: getOrderDisplayInvoiceNumber(o),
      json,
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Bills, Invoices, Packing Slips & E-Way JSON"
        subtitle="Commercial A4 PDF Invoices (color logo, transparent PNG support, bank/QR footer), 58/80mm Thermal Receipts & Bulk Warehouse Print"
        actions={
          <>
            <button
              type="button"
              disabled={selectedOrders.length === 0}
              onClick={async () =>
                setPdfPreview(await generatePackingSlipsPdf(selectedOrders, profile))
              }
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50 disabled:opacity-40"
            >
              <PackageCheck className="h-3.5 w-3.5" />
              Packing Slips ({selectedOrders.length})
            </button>
            <button
              type="button"
              disabled={selectedOrders.length === 0}
              onClick={async () =>
                setPdfPreview(await generatePickListPdf(selectedOrders, profile))
              }
              className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-bold text-white disabled:opacity-40"
            >
              <Layers className="h-3.5 w-3.5" />
              Pick List ({selectedOrders.length})
            </button>
          </>
        }
      />

      <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-3">
        <input
          type="text"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search bill number, customer name, or phone..."
          className="od-input max-w-md"
        />
        <button
          type="button"
          onClick={toggleAll}
          className="inline-flex items-center gap-1.5 text-xs font-bold text-slate-700"
        >
          {selectedIds.length === activeOrders.length && activeOrders.length > 0 ? (
            <CheckSquare className="h-4 w-4 text-teal-700" />
          ) : (
            <Square className="h-4 w-4 text-slate-400" />
          )}
          Select All ({activeOrders.length})
        </button>
      </div>

      <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
              <tr>
                <th className="px-3 py-2.5 w-8"></th>
                <th className="px-3 py-2.5">Invoice No.</th>
                <th className="px-3 py-2.5">Date</th>
                <th className="px-3 py-2.5">Customer</th>
                <th className="px-3 py-2.5 text-right">Total</th>
                <th className="px-3 py-2.5 text-right">Due</th>
                <th className="px-3 py-2.5 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {activeOrders.map((o) => {
                const checked = selectedIds.includes(o.id);
                const due = getOrderBalanceDue(o);
                return (
                  <tr key={o.id} className="hover:bg-slate-50/70">
                    <td className="px-3 py-2.5">
                      <button type="button" onClick={() => toggleId(o.id)}>
                        {checked ? (
                          <CheckSquare className="h-4 w-4 text-teal-700" />
                        ) : (
                          <Square className="h-4 w-4 text-slate-300" />
                        )}
                      </button>
                    </td>
                    <td className="px-3 py-2.5 font-mono font-bold text-teal-800">
                      {getOrderDisplayInvoiceNumber(o)}
                    </td>
                    <td className="px-3 py-2.5 text-slate-500">
                      {o.createdAt.toLocaleDateString('en-IN')}
                    </td>
                    <td className="px-3 py-2.5">
                      <div className="font-semibold text-slate-900">{o.customerName}</div>
                      <div className="text-[10px] text-slate-400">{o.placeOfSupply || '-'}</div>
                    </td>
                    <td className="px-3 py-2.5 text-right font-bold">₹{o.totalAmount.toFixed(2)}</td>
                    <td className="px-3 py-2.5 text-right">
                      {due > 0 ? (
                        <StatusBadge label={`₹${due.toFixed(0)}`} tone="amber" />
                      ) : (
                        <StatusBadge label="Paid" tone="green" />
                      )}
                    </td>
                    <td className="px-3 py-2.5 text-right">
                      <div className="inline-flex flex-wrap justify-end gap-1.5">
                        <button
                          type="button"
                          onClick={async () => setPdfPreview(await generateOrderInvoicePdf(o, profile))}
                          className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-2.5 py-1 text-[11px] font-bold text-white"
                        >
                          <FileText className="h-3 w-3" /> A4 PDF
                        </button>
                        <button
                          type="button"
                          onClick={() => handleThermalPrint(o)}
                          className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2 py-1 text-[11px] font-bold text-slate-700"
                        >
                          <Printer className="h-3 w-3" /> {profile.thermalPaperWidthMm}mm
                        </button>
                        <button
                          type="button"
                          onClick={() => handleEwayJson(o)}
                          className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2 py-1 text-[11px] font-bold text-slate-700"
                        >
                          <FileCode2 className="h-3 w-3" /> E-Way
                        </button>
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>

      <Modal
        open={Boolean(ewayModal)}
        onClose={() => setEwayModal(null)}
        title={`NIC E-Way Bill JSON — ${ewayModal?.invoiceNo || ''}`}
        maxWidth="max-w-2xl"
      >
        {ewayModal && (
          <div className="space-y-3">
            <pre className="max-h-96 overflow-auto rounded-lg bg-slate-900 p-3 text-[11px] text-emerald-300">
              {ewayModal.json}
            </pre>
            <div className="flex justify-end">
              <button
                type="button"
                onClick={() =>
                  triggerBlobDownload(
                    new Blob([ewayModal.json], { type: 'application/json' }),
                    `EWay_${ewayModal.invoiceNo}.json`,
                  )
                }
                className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
              >
                <Download className="h-3.5 w-3.5" /> Download JSON
              </button>
            </div>
          </div>
        )}
      </Modal>

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
