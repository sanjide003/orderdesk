import React, { useMemo, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Download,
  FileText,
  QrCode,
  Search,
  Send,
  Trash2,
  Truck,
  XCircle,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  ORDER_STATUS_FLOW,
  OrderModel,
  ROLE_PERMISSION_MATRIX,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
  getOrderEffectivePaidAmount,
} from '../types/models';
import { buildOrderStatusMessage } from '../services/templateEngine';
import { shareOrderWithMediaOnWeb } from '../services/whatsappService';
import { exportOrdersExcel } from '../services/excelService';
import { GeneratedPdfResult, generateOrderInvoicePdf } from '../services/pdfDocumentService';
import {
  CompactHeader,
  ConfirmDialog,
  Modal,
  PdfPreviewModal,
  StatusBadge,
  UpiVerificationModal,
  useActionLock,
} from '../components/CommonUi';

export const OrdersScreen: React.FC = () => {
  const {
    profile,
    orders,
    products,
    templates,
    effectiveRole,
    updateOrderStatus,
    markOrderRto,
    approveOutletOrder,
    softDeleteOrder,
    logMessage,
    showToast,
  } = useDataStore();

  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [approvalFilter, setApprovalFilter] = useState<'all' | 'pending_approval'>('all');

  const [editOrder, setEditOrder] = useState<OrderModel | null>(null);
  const [editStatus, setEditStatus] = useState('');
  const [editPayStatus, setEditPayStatus] = useState('');
  const [editPaidAmt, setEditPaidAmt] = useState('');
  const [editPayMode, setEditPayMode] = useState('');
  const [editTracking, setEditTracking] = useState('');

  const [upiOrder, setUpiOrder] = useState<OrderModel | null>(null);
  const [rtoOrder, setRtoOrder] = useState<OrderModel | null>(null);
  const [rtoLoss, setRtoLoss] = useState('120');
  const [deleteTarget, setDeleteTarget] = useState<OrderModel | null>(null);
  const [confirmSaveEdit, setConfirmSaveEdit] = useState(false);
  const [confirmRto, setConfirmRto] = useState(false);
  const [confirmApproval, setConfirmApproval] = useState<{ order: OrderModel; approve: boolean } | null>(null);
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const activeOrders = useMemo(() => orders.filter((o) => !o.isDeleted), [orders]);
  const pendingApprovalCount = useMemo(
    () => activeOrders.filter((o) => o.approvalStatus === 'pending_approval').length,
    [activeOrders],
  );

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    return activeOrders.filter((o) => {
      if (approvalFilter === 'pending_approval' && o.approvalStatus !== 'pending_approval') return false;
      if (statusFilter === 'RTO' && !o.isRto) return false;
      if (statusFilter === 'UNPAID' && (o.isRto || o.isPromotional || getOrderBalanceDue(o) <= 0.01)) return false;
      if (statusFilter !== 'ALL' && statusFilter !== 'RTO' && statusFilter !== 'UNPAID' && o.status !== statusFilter) {
        return false;
      }
      if (!q) return true;
      return (
        o.customerName.toLowerCase().includes(q) ||
        o.phone.includes(q) ||
        getOrderDisplayInvoiceNumber(o).toLowerCase().includes(q) ||
        o.packSummary.toLowerCase().includes(q) ||
        o.trackingId.toLowerCase().includes(q)
      );
    });
  }, [activeOrders, search, statusFilter, approvalFilter]);

  const openEditModal = (o: OrderModel) => {
    setEditOrder(o);
    setEditStatus(o.status);
    setEditPayStatus(o.paymentStatus);
    setEditPaidAmt(String(getOrderEffectivePaidAmount(o)));
    setEditPayMode(o.paymentMode);
    setEditTracking(o.trackingId);
  };

  const handleSaveStatus = async () => {
    if (!editOrder) return;
    await runLocked(`edit_${editOrder.id}`, async () => {
      await updateOrderStatus({
        orderId: editOrder.id,
        status: editStatus,
        paymentStatus: editPayStatus,
        paidAmount: Number(editPaidAmt) || 0,
        paymentMode: editPayMode,
        trackingId: editTracking.trim(),
      });
      showToast(`Updated ${getOrderDisplayInvoiceNumber(editOrder)}`);
      setEditOrder(null);
    });
  };

  const handleShareWhatsApp = async (o: OrderModel) => {
    const lang = profile.appLanguage === 'ml' ? 'ml' : 'en';
    const msg = buildOrderStatusMessage({
      profile,
      products,
      templates,
      lang,
      orderStatus: o.status,
      paymentStatus: o.paymentStatus,
      paymentMode: o.paymentMode,
      orderItems: o.items,
      subtotal: o.subtotal,
      discountAmount: o.discountAmount,
      discountPercent: o.discountPercent,
      taxAmount: o.totalTax,
      exclusiveTaxAdded: o.exclusiveTaxAdded,
      deliveryCharge: o.deliveryCharge,
      totalAmount: o.totalAmount,
      paidAmount: getOrderEffectivePaidAmount(o),
      balanceDue: getOrderBalanceDue(o),
      customerName: o.customerName,
      customerPhone: o.phone,
      customerAddress: o.address,
      invoiceNumber: getOrderDisplayInvoiceNumber(o),
      packSummary: o.packSummary,
      trackingId: o.trackingId,
      dueDate: o.dueDate,
      isPromotional: o.isPromotional,
    });
    await shareOrderWithMediaOnWeb({
      phone: o.phone,
      message: msg.message,
      profile,
      includeBrandLogo: msg.includeBrandLogo,
      includePaymentQr: msg.includePaymentQr,
      upiAmount: getOrderBalanceDue(o) > 0 ? getOrderBalanceDue(o) : o.totalAmount,
      upiNote: `Bill ${getOrderDisplayInvoiceNumber(o)}`,
      upiTrRef: getOrderDisplayInvoiceNumber(o),
    });
    await logMessage({
      customerName: o.customerName,
      phone: o.phone,
      templateTitle: msg.template?.title || `Status: ${o.status}`,
      language: lang,
      messagePreview: msg.message.slice(0, 120),
      fullMessage: msg.message,
      orderId: o.id,
    });
    showToast('WhatsApp reply shared');
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Orders CRM & Dispatch Pipeline"
        subtitle={`${filtered.length} matching orders · Track status, tracking IDs, UPI UTR verification, RTO & Outlet approvals`}
        actions={
          <>
            {pendingApprovalCount > 0 && (
              <button
                type="button"
                onClick={() =>
                  setApprovalFilter((prev) => (prev === 'pending_approval' ? 'all' : 'pending_approval'))
                }
                className={`inline-flex items-center gap-1.5 rounded-lg border px-3 py-1.5 text-xs font-bold ${
                  approvalFilter === 'pending_approval'
                    ? 'border-amber-600 bg-amber-600 text-white'
                    : 'border-amber-300 bg-amber-50 text-amber-800'
                }`}
              >
                <AlertTriangle className="h-3.5 w-3.5" />
                Outlet Requests ({pendingApprovalCount})
              </button>
            )}
            <button
              type="button"
              onClick={() => exportOrdersExcel(filtered)}
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 hover:bg-slate-50"
            >
              <Download className="h-3.5 w-3.5" />
              Export Excel
            </button>
          </>
        }
      />

      <div className="flex flex-wrap items-center gap-2 rounded-xl border border-slate-200 bg-white p-3">
        <div className="relative flex-1 min-w-[200px]">
          <Search className="pointer-events-none absolute left-2.5 top-2 h-4 w-4 text-slate-400" />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Search invoice, customer, phone, tracking..."
            className="od-input pl-8"
          />
        </div>
        <select
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
          className="od-input w-48"
        >
          <option value="ALL">All Statuses ({activeOrders.length})</option>
          <option value="UNPAID">Unpaid / Partial Due</option>
          {ORDER_STATUS_FLOW.map((st) => (
            <option key={st} value={st}>
              {st}
            </option>
          ))}
          <option value="RTO">RTO / Returned</option>
        </select>
      </div>

      <div className="space-y-2.5">
        {filtered.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            No orders match your filter.
          </div>
        ) : (
          filtered.map((o) => {
            const due = getOrderBalanceDue(o);
            const invNo = getOrderDisplayInvoiceNumber(o);
            return (
              <div
                key={o.id}
                className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5 hover:border-slate-300"
              >
                <div className="min-w-0 flex-1 space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-mono text-xs font-extrabold text-teal-800">{invNo}</span>
                    <span className="text-xs font-bold text-slate-900">{o.customerName}</span>
                    <span className="text-[11px] text-slate-500">{o.phone}</span>
                    <StatusBadge label={o.status} tone={o.isRto ? 'red' : o.status === 'Delivered' || o.status === 'Review Sent' ? 'green' : 'blue'} />
                    {o.approvalStatus === 'pending_approval' && <StatusBadge label="Pending Outlet Approval" tone="amber" />}
                    {o.approvalStatus === 'rejected' && <StatusBadge label="Rejected" tone="red" />}
                    {o.isPromotional && <StatusBadge label="Promo Sample" tone="amber" />}
                    {o.upiVerifyStatus === 'verified' && <StatusBadge label={`UTR ${o.upiTransactionUtr}`} tone="green" />}
                  </div>
                  <div className="text-xs text-slate-600">{o.packSummary}</div>
                  <div className="flex flex-wrap gap-3 text-[11px] text-slate-500">
                    <span>{o.createdAt.toLocaleDateString('en-IN')}</span>
                    <span>Unit: {o.unitName} ({o.channelType})</span>
                    {o.trackingId && <span className="font-mono text-slate-700">AWB: {o.trackingId}</span>}
                  </div>
                </div>

                <div className="flex flex-col items-end gap-2">
                  <div className="text-right">
                    <div className="text-sm font-extrabold text-slate-900">₹{o.totalAmount.toFixed(2)}</div>
                    <div className={`text-[11px] font-bold ${due > 0 ? 'text-amber-700' : 'text-emerald-700'}`}>
                      {o.isRto ? `RTO Loss ₹${o.rtoLossCharge}` : due > 0 ? `Due: ₹${due.toFixed(2)}` : `Paid (${o.paymentMode})`}
                    </div>
                  </div>
                  <div className="flex flex-wrap items-center gap-1.5">
                    {o.approvalStatus === 'pending_approval' && ROLE_PERMISSION_MATRIX.canDeleteRecords(effectiveRole) && (
                      <>
                        <button
                          type="button"
                          disabled={isBusy(`app_${o.id}`)}
                          onClick={() => setConfirmApproval({ order: o, approve: true })}
                          className="inline-flex items-center gap-1 rounded-lg bg-emerald-600 px-2.5 py-1 text-[11px] font-bold text-white disabled:opacity-50"
                        >
                          <CheckCircle2 className="h-3 w-3" /> Approve
                        </button>
                        <button
                          type="button"
                          disabled={isBusy(`app_${o.id}`)}
                          onClick={() => setConfirmApproval({ order: o, approve: false })}
                          className="inline-flex items-center gap-1 rounded-lg bg-rose-600 px-2.5 py-1 text-[11px] font-bold text-white disabled:opacity-50"
                        >
                          <XCircle className="h-3 w-3" /> Reject
                        </button>
                      </>
                    )}
                    <button
                      type="button"
                      onClick={() => openEditModal(o)}
                      className="rounded-lg border border-slate-200 bg-white px-2.5 py-1 text-[11px] font-bold text-slate-700 hover:bg-slate-50"
                    >
                      <Truck className="mr-1 inline h-3 w-3" /> Update
                    </button>
                    {due > 0 && !o.isRto && (
                      <button
                        type="button"
                        onClick={() => setUpiOrder(o)}
                        className="rounded-lg border border-teal-200 bg-teal-50 px-2.5 py-1 text-[11px] font-bold text-teal-800"
                      >
                        <QrCode className="mr-1 inline h-3 w-3" /> UPI Verify
                      </button>
                    )}
                    <button
                      type="button"
                      onClick={async () => setPdfPreview(await generateOrderInvoicePdf(o, profile))}
                      className="rounded-lg border border-slate-200 bg-white px-2.5 py-1 text-[11px] font-bold text-slate-700 hover:bg-slate-50"
                    >
                      <FileText className="mr-1 inline h-3 w-3" /> Bill PDF
                    </button>
                    <button
                      type="button"
                      onClick={() => handleShareWhatsApp(o)}
                      className="od-primary-bg rounded-lg px-2.5 py-1 text-[11px] font-bold text-white"
                    >
                      <Send className="mr-1 inline h-3 w-3" /> WA
                    </button>
                    {!o.isRto && (
                      <button
                        type="button"
                        onClick={() => setRtoOrder(o)}
                        className="rounded-lg border border-rose-200 px-2 py-1 text-[11px] font-bold text-rose-700 hover:bg-rose-50"
                      >
                        RTO
                      </button>
                    )}
                    {ROLE_PERMISSION_MATRIX.canDeleteRecords(effectiveRole) && (
                      <button
                        type="button"
                        onClick={() => setDeleteTarget(o)}
                        className="rounded-lg p-1 text-slate-400 hover:bg-rose-50 hover:text-rose-600"
                      >
                        <Trash2 className="h-3.5 w-3.5" />
                      </button>
                    )}
                  </div>
                </div>
              </div>
            );
          })
        )}
      </div>

      {/* Edit Status / Dispatch / Payment Modal */}
      <Modal
        open={Boolean(editOrder)}
        onClose={() => setEditOrder(null)}
        title={`Update Order ${editOrder ? getOrderDisplayInvoiceNumber(editOrder) : ''}`}
        maxWidth="max-w-md"
      >
        {editOrder && (
          <div className="space-y-3 text-xs">
            <div>
              <label className="mb-1 block font-semibold text-slate-700">Order Stage</label>
              <select value={editStatus} onChange={(e) => setEditStatus(e.target.value)} className="od-input">
                {ORDER_STATUS_FLOW.map((st) => (
                  <option key={st} value={st}>
                    {st}
                  </option>
                ))}
              </select>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <div>
                <label className="mb-1 block font-semibold text-slate-700">Payment Status</label>
                <select value={editPayStatus} onChange={(e) => setEditPayStatus(e.target.value)} className="od-input">
                  <option value="Unpaid">Unpaid</option>
                  <option value="Partial">Partial</option>
                  <option value="Paid">Paid</option>
                </select>
              </div>
              <div>
                <label className="mb-1 block font-semibold text-slate-700">Paid Amount (₹)</label>
                <input
                  type="number"
                  value={editPaidAmt}
                  onChange={(e) => setEditPaidAmt(e.target.value)}
                  className="od-input"
                />
              </div>
            </div>
            <div>
              <label className="mb-1 block font-semibold text-slate-700">Payment Mode</label>
              <input value={editPayMode} onChange={(e) => setEditPayMode(e.target.value)} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold text-slate-700">Courier Tracking / AWB ID</label>
              <input
                value={editTracking}
                onChange={(e) => setEditTracking(e.target.value)}
                placeholder="Enter DTDC / India Post AWB"
                className="od-input"
              />
            </div>
            <div className="flex justify-end gap-2 pt-2">
              <button
                type="button"
                onClick={() => setEditOrder(null)}
                className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold text-slate-700"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy(`edit_${editOrder.id}`)}
                onClick={() => setConfirmSaveEdit(true)}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy(`edit_${editOrder.id}`) ? 'Saving...' : 'Save Update'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      {/* RTO Loss Modal */}
      <Modal open={Boolean(rtoOrder)} onClose={() => setRtoOrder(null)} title="Mark Return To Origin (RTO)" maxWidth="max-w-sm">
        <div className="space-y-3 text-xs">
          <p className="text-slate-600">
            Marking an order as RTO restores deducted stock back to the dispatch unit and logs reverse-shipping loss in P&amp;L.
          </p>
          <div>
            <label className="mb-1 block font-semibold text-slate-700">Shipping / Damage Loss Charge (₹)</label>
            <input type="number" value={rtoLoss} onChange={(e) => setRtoLoss(e.target.value)} className="od-input" />
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setRtoOrder(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('rto_save')}
              onClick={() => setConfirmRto(true)}
              className="rounded-lg bg-rose-600 px-3.5 py-1.5 font-bold text-white disabled:opacity-50"
            >
              Confirm RTO
            </button>
          </div>
        </div>
      </Modal>

      <UpiVerificationModal
        open={Boolean(upiOrder)}
        onClose={() => setUpiOrder(null)}
        profile={profile}
        docNumber={upiOrder ? getOrderDisplayInvoiceNumber(upiOrder) : ''}
        amount={upiOrder ? getOrderBalanceDue(upiOrder) || upiOrder.totalAmount : 0}
        initialUtr={upiOrder?.upiTransactionUtr}
        initialRef={upiOrder?.upiRefId}
        onVerified={async (data) => {
          if (!upiOrder) return;
          await updateOrderStatus({
            orderId: upiOrder.id,
            status: upiOrder.status === 'New Inquiry' || upiOrder.status === 'Address Collected' || upiOrder.status === 'Payment Pending' ? 'Paid' : upiOrder.status,
            paymentStatus: 'Paid',
            paidAmount: upiOrder.totalAmount,
            paymentMode: 'UPI',
            upiRefId: data.refId,
            upiTransactionUtr: data.utr,
            upiVerifyStatus: 'verified',
          });
          showToast(`Verified UTR ${data.utr}`);
        }}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Move Order to Recycle Bin?"
        message={`Move order ${deleteTarget ? getOrderDisplayInvoiceNumber(deleteTarget) : ''} to Bin? Stock will be restored if previously deducted.`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (deleteTarget) {
            await softDeleteOrder(deleteTarget.id);
            showToast('Order moved to Recycle Bin');
          }
        }}
        onCancel={() => setDeleteTarget(null)}
      />

      <ConfirmDialog
        open={confirmSaveEdit}
        title="Save Order Changes?"
        message={`Save updated stage (${editStatus}), payment (${editPayStatus}), and tracking for ${editOrder ? getOrderDisplayInvoiceNumber(editOrder) : ''}?`}
        confirmLabel="Save Update"
        onConfirm={handleSaveStatus}
        onCancel={() => setConfirmSaveEdit(false)}
      />

      <ConfirmDialog
        open={confirmRto}
        title="Confirm Return To Origin (RTO)?"
        message={`Mark ${rtoOrder ? getOrderDisplayInvoiceNumber(rtoOrder) : ''} as RTO with ₹${Number(rtoLoss) || 0} loss and restore deducted stock?`}
        confirmLabel="Mark as RTO"
        danger
        onConfirm={async () => {
          if (!rtoOrder) return;
          await runLocked('rto_save', async () => {
            await markOrderRto(rtoOrder.id, Number(rtoLoss) || 0);
            showToast('Order marked as RTO & stock restored');
            setRtoOrder(null);
          });
        }}
        onCancel={() => setConfirmRto(false)}
      />

      <ConfirmDialog
        open={Boolean(confirmApproval)}
        title={confirmApproval?.approve ? 'Approve Outlet Order?' : 'Reject Outlet Order?'}
        message={
          confirmApproval
            ? `${confirmApproval.approve ? 'Approve' : 'Reject'} order ${getOrderDisplayInvoiceNumber(confirmApproval.order)} from ${confirmApproval.order.unitName}?`
            : ''
        }
        confirmLabel={confirmApproval?.approve ? 'Approve' : 'Reject'}
        danger={!confirmApproval?.approve}
        onConfirm={async () => {
          if (!confirmApproval) return;
          await runLocked(`app_${confirmApproval.order.id}`, async () => {
            await approveOutletOrder(confirmApproval.order.id, confirmApproval.approve);
            showToast(confirmApproval.approve ? 'Outlet order approved' : 'Outlet order rejected');
          });
        }}
        onCancel={() => setConfirmApproval(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};
