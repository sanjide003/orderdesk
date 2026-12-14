import React, { useMemo, useState } from 'react';
import {
  ArchiveRestore,
  Bluetooth,
  BookOpen,
  Download,
  History,
  MessageSquare,
  Plus,
  Send,
  ShieldCheck,
  Trash2,
  Upload,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  BusinessProfile,
  BusinessUnitModel,
  CustomerModel,
  DeliveryMode,
  ROLE_PERMISSION_MATRIX,
  StaffRoleAccess,
  TemplateModel,
  VOUCHER_TYPE_LABELS,
  VoucherTypeKey,
  getParsedInvoiceTerms,
  normalizePhoneDigits,
  phonesMatch,
  resolveApkDownloadUrl,
  toImageDataUrl,
} from '../types/models';
import { exportCustomersExcel, parseExcelFile } from '../services/excelService';
import { allAvailableTemplateVariables, filterTemplateVariables, renderTemplate } from '../services/templateEngine';
import { shareOrderWithMediaOnWeb } from '../services/whatsappService';
import { connectBluetoothThermalPrinter, isWebBluetoothAvailable, sendEscPosViaBluetooth } from '../services/thermalPrintService';
import { buildEscPosTestPage } from '../services/escPosBuilder';
import { AppVersionUpdateCard, CompactHeader, ConfirmDialog, Modal, StatusBadge, useActionLock } from '../components/CommonUi';

// ============================================================================
// 1. Customers Screen (CRUD + Phone-Only Quick Add + Auto-Match + Excel)
// ============================================================================
export const CustomersScreen: React.FC = () => {
  const { customers, saveCustomer, softDeleteCustomer, showToast } = useDataStore();
  const active = useMemo(() => customers.filter((c) => !c.isDeleted), [customers]);
  const [search, setSearch] = useState('');
  const [editCust, setEditCust] = useState<CustomerModel | null>(null);
  const [deleteTarget, setDeleteTarget] = useState<CustomerModel | null>(null);
  const [saveEditConfirm, setSaveEditConfirm] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    const qDigits = q.replace(/[^0-9]/g, '');
    if (!q) return active;
    return active.filter((c) => {
      const cDigits = c.phone.replace(/[^0-9]/g, '');
      return (
        c.name.toLowerCase().includes(q) ||
        c.phone.toLowerCase().includes(q) ||
        (qDigits.length >= 3 && cDigits.includes(qDigits)) ||
        c.pincode.includes(q)
      );
    });
  }, [active, search]);

  const phoneMatchesInModal = useMemo(() => {
    if (!editCust) return [];
    const digits = editCust.phone.replace(/[^0-9]/g, '');
    if (digits.length < 4) return [];
    return active
      .filter((c) => {
        if (c.id === editCust.id) return false;
        const cDigits = c.phone.replace(/[^0-9]/g, '');
        return phonesMatch(c.phone, editCust.phone) || cDigits.includes(digits);
      })
      .slice(0, 4);
  }, [active, editCust]);

  const handleImport = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = '';
    if (!f) return;
    await runLocked('import_cust', async () => {
      const res = await parseExcelFile(f);
      for (const c of res.customers) {
        const phone = (c.phone || '').trim();
        const name = (c.name || '').trim() || phone;
        if (!name && !phone) continue;
        await saveCustomer({
          id: '',
          name,
          phone,
          address: c.address,
          pincode: c.pincode,
          state: '',
          gstin: '',
          creditLimit: 0,
          paymentTermDays: 0,
          notes: c.notes,
          isDeleted: false,
          deletedAt: null,
          totalOrders: 0,
          totalSpent: 0,
          lastOrderAt: null,
          createdAt: new Date(),
        });
      }
      showToast(`Imported ${res.customers.length} customer(s) from Excel`);
    });
  };

  const commitSaveCustomer = async () => {
    if (!editCust) return;
    const cleanPhone = editCust.phone.trim();
    const cleanName = editCust.name.trim() || cleanPhone;
    if (!cleanName && !cleanPhone) {
      showToast('Enter at least a phone number or customer name', true);
      return;
    }
    await runLocked('save_cust', async () => {
      await saveCustomer({
        ...editCust,
        name: cleanName,
        phone: cleanPhone,
      });
      showToast(editCust.id ? 'Customer updated' : 'Customer saved');
      setEditCust(null);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Customers Directory"
        subtitle={`${active.length} active customers · Phone-only quick add, live match, Excel Import & Export`}
        actions={
          <>
            <label
              className={`inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700 ${
                isBusy('import_cust') ? 'pointer-events-none opacity-50' : 'cursor-pointer'
              }`}
            >
              <Upload className="h-3.5 w-3.5" /> {isBusy('import_cust') ? 'Importing...' : 'Import Excel'}
              <input
                type="file"
                accept=".xlsx,.xls,.csv"
                disabled={isBusy('import_cust')}
                className="hidden"
                onChange={handleImport}
              />
            </label>
            <button
              type="button"
              onClick={() => exportCustomersExcel(filtered)}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <Download className="h-3.5 w-3.5" /> Export Excel
            </button>
            <button
              type="button"
              onClick={() =>
                setEditCust({
                  id: '',
                  name: '',
                  phone: '',
                  address: '',
                  pincode: '',
                  state: 'Kerala',
                  gstin: '',
                  creditLimit: 0,
                  paymentTermDays: 7,
                  notes: '',
                  isDeleted: false,
                  deletedAt: null,
                  totalOrders: 0,
                  totalSpent: 0,
                  lastOrderAt: null,
                  createdAt: new Date(),
                })
              }
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <Plus className="h-3.5 w-3.5" /> Add Customer
            </button>
          </>
        }
      />

      <div className="rounded-xl border border-slate-200 bg-white p-3">
        <input
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search customer name, phone or pincode..."
          className="od-input max-w-md"
        />
      </div>

      <div className="grid grid-cols-1 gap-2.5 md:grid-cols-2">
        {filtered.map((c) => (
          <div key={c.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3.5">
            <div>
              <div className="text-xs font-bold text-slate-900">
                {c.name || c.phone} <span className="font-normal text-slate-500">· {c.phone}</span>
              </div>
              <div className="text-[11px] text-slate-500">
                {c.address || 'No address'} {c.pincode && `· PIN ${c.pincode}`} {c.gstin && `· GSTIN ${c.gstin}`}
              </div>
              <div className="mt-0.5 text-[10px] font-semibold text-teal-700">
                Orders: {c.totalOrders} · Lifetime: ₹{c.totalSpent.toFixed(0)}
              </div>
            </div>
            <div className="flex gap-1.5">
              <button
                type="button"
                onClick={() => setEditCust(c)}
                className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
              >
                Edit
              </button>
              <button
                type="button"
                onClick={() => setDeleteTarget(c)}
                className="rounded p-1 text-slate-400 hover:text-rose-600"
              >
                <Trash2 className="h-3.5 w-3.5" />
              </button>
            </div>
          </div>
        ))}
      </div>

      <Modal open={Boolean(editCust)} onClose={() => setEditCust(null)} title="Customer Details" maxWidth="max-w-md">
        {editCust && (
          <div className="space-y-3 text-xs">
            <div>
              <label className="mb-1 block font-semibold text-slate-700">Phone / WhatsApp Number *</label>
              <input
                type="tel"
                placeholder="10-digit mobile (required if no name)"
                value={editCust.phone}
                onChange={(e) => setEditCust({ ...editCust, phone: e.target.value })}
                className="od-input"
              />
              {phoneMatchesInModal.length > 0 && (
                <div className="mt-1.5 space-y-1 rounded-lg border border-amber-200 bg-amber-50 p-2 text-[11px] text-amber-900">
                  <div className="font-bold">Already saved customer match:</div>
                  {phoneMatchesInModal.map((m) => (
                    <div key={m.id} className="flex items-center justify-between gap-2">
                      <span className="truncate">
                        {m.name} ({m.phone})
                      </span>
                      <button
                        type="button"
                        onClick={() => setEditCust(m)}
                        className="whitespace-nowrap rounded bg-amber-800 px-2 py-0.5 text-[10px] font-bold text-white"
                      >
                        {normalizePhoneDigits(m.phone) === normalizePhoneDigits(editCust.phone)
                          ? 'Open Existing'
                          : 'Select'}
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>
            <div>
              <label className="mb-1 block font-semibold text-slate-700">Customer Name (Optional)</label>
              <input
                placeholder="Leave blank to use phone number as display name"
                value={editCust.name}
                onChange={(e) => setEditCust({ ...editCust, name: e.target.value })}
                className="od-input"
              />
            </div>
            <textarea rows={2} placeholder="Address" value={editCust.address} onChange={(e) => setEditCust({ ...editCust, address: e.target.value })} className="od-input" />
            <div className="grid grid-cols-2 gap-2">
              <input placeholder="Pincode" value={editCust.pincode} onChange={(e) => setEditCust({ ...editCust, pincode: e.target.value })} className="od-input" />
              <input placeholder="State" value={editCust.state} onChange={(e) => setEditCust({ ...editCust, state: e.target.value })} className="od-input" />
              <input placeholder="GSTIN" value={editCust.gstin} onChange={(e) => setEditCust({ ...editCust, gstin: e.target.value.toUpperCase() })} className="od-input" />
              <input type="number" placeholder="Credit Limit ₹" value={editCust.creditLimit} onChange={(e) => setEditCust({ ...editCust, creditLimit: Number(e.target.value) || 0 })} className="od-input" />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setEditCust(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_cust') || (!editCust.name.trim() && !editCust.phone.trim())}
                onClick={() => {
                  if (editCust.id) {
                    setSaveEditConfirm(true);
                  } else {
                    void commitSaveCustomer();
                  }
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_cust') ? 'Saving...' : editCust.id ? 'Save Changes' : 'Save Customer'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={saveEditConfirm}
        title="Save Customer Changes?"
        message={`Update saved details for ${editCust?.name || editCust?.phone}?`}
        confirmLabel="Save Changes"
        onConfirm={commitSaveCustomer}
        onCancel={() => setSaveEditConfirm(false)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Customer?"
        message={`Move ${deleteTarget?.name || deleteTarget?.phone} to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteTarget) return;
          await softDeleteCustomer(deleteTarget.id);
          showToast('Customer moved to Recycle Bin');
        }}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
};

// ============================================================================
// 2. WhatsApp Templates Screen
// ============================================================================
export const TemplatesScreen: React.FC = () => {
  const { profile, templates, saveTemplate, deleteTemplate, showToast } = useDataStore();
  const [editTpl, setEditTpl] = useState<TemplateModel | null>(null);
  const [isExistingTpl, setIsExistingTpl] = useState(false);
  const [confirmSaveTpl, setConfirmSaveTpl] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState<TemplateModel | null>(null);
  const [varSearch, setVarSearch] = useState('');
  const { isBusy, runLocked } = useActionLock();

  const allVars = useMemo(() => allAvailableTemplateVariables(profile), [profile]);
  const filteredVars = useMemo(() => filterTemplateVariables(allVars, varSearch), [allVars, varSearch]);

  const commitSaveTpl = async () => {
    if (!editTpl || !editTpl.title.trim()) return;
    await runLocked('save_tpl', async () => {
      await saveTemplate(editTpl);
      showToast('Template saved');
      setEditTpl(null);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="WhatsApp Reply Templates (ML / EN / Manglish)"
        subtitle="Customize bilingual stage templates with dynamic {{variables}} and custom profile fields"
        actions={
          <button
            type="button"
            onClick={() => {
              setIsExistingTpl(false);
              setEditTpl({
                id: `tpl_${Date.now()}`,
                order: templates.length + 1,
                title: '',
                stage: 'custom',
                productId: '',
                bodyMl: '',
                bodyEn: '',
                bodyManglish: '',
              });
            }}
            className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
          >
            + New Template
          </button>
        }
      />

      <div className="grid grid-cols-1 gap-3 lg:grid-cols-2">
        {templates.map((t) => (
          <div key={t.id} className="rounded-xl border border-slate-200 bg-white p-4">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2">
                <MessageSquare className="h-4 w-4 text-teal-700" />
                <span className="text-sm font-bold text-slate-900">{t.title}</span>
                <StatusBadge label={t.stage} tone="blue" />
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={() => {
                    setIsExistingTpl(true);
                    setEditTpl(t);
                  }}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  Edit
                </button>
                <button
                  type="button"
                  onClick={() => setDeleteTarget(t)}
                  className="rounded p-1 text-slate-400 hover:text-rose-600"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
            <p className="mt-2 line-clamp-3 whitespace-pre-wrap text-[11px] text-slate-600">
              {t.bodyEn || t.bodyMl}
            </p>
          </div>
        ))}
      </div>

      <Modal open={Boolean(editTpl)} onClose={() => setEditTpl(null)} title={isExistingTpl ? 'Edit WhatsApp Template' : 'New WhatsApp Template'} maxWidth="max-w-2xl">
        {editTpl && (
          <div className="space-y-3 text-xs">
            <div className="grid grid-cols-2 gap-2">
              <input placeholder="Template Title *" value={editTpl.title} onChange={(e) => setEditTpl({ ...editTpl, title: e.target.value })} className="od-input" />
              <input placeholder="Stage key (e.g. paid, dispatched)" value={editTpl.stage} onChange={(e) => setEditTpl({ ...editTpl, stage: e.target.value })} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Available Variables (click to inspect)</label>
              <input placeholder="Search variable..." value={varSearch} onChange={(e) => setVarSearch(e.target.value)} className="od-input mb-1.5" />
              <div className="flex max-h-20 flex-wrap gap-1 overflow-y-auto">
                {filteredVars.map((v) => (
                  <span key={v} className="rounded bg-slate-100 px-1.5 py-0.5 font-mono text-[10px] text-slate-700">
                    {`{{${v}}}`}
                  </span>
                ))}
              </div>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Malayalam Body</label>
              <textarea rows={3} value={editTpl.bodyMl} onChange={(e) => setEditTpl({ ...editTpl, bodyMl: e.target.value })} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">English Body</label>
              <textarea rows={3} value={editTpl.bodyEn} onChange={(e) => setEditTpl({ ...editTpl, bodyEn: e.target.value })} className="od-input" />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Manglish Body</label>
              <textarea rows={2} value={editTpl.bodyManglish} onChange={(e) => setEditTpl({ ...editTpl, bodyManglish: e.target.value })} className="od-input" />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setEditTpl(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_tpl') || !editTpl.title.trim()}
                onClick={() => {
                  if (isExistingTpl) setConfirmSaveTpl(true);
                  else void commitSaveTpl();
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_tpl') ? 'Saving...' : 'Save Template'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={confirmSaveTpl}
        title="Save Template Changes?"
        message={`Update WhatsApp template "${editTpl?.title}"?`}
        confirmLabel="Save Changes"
        onConfirm={commitSaveTpl}
        onCancel={() => setConfirmSaveTpl(false)}
      />

      <ConfirmDialog
        open={Boolean(deleteTarget)}
        title="Delete Template?"
        message={`Delete WhatsApp template "${deleteTarget?.title}"?`}
        confirmLabel="Delete"
        danger
        onConfirm={async () => {
          if (!deleteTarget) return;
          await deleteTemplate(deleteTarget.id);
          showToast('Template deleted');
        }}
        onCancel={() => setDeleteTarget(null)}
      />
    </div>
  );
};

// ============================================================================
// 3. Bulk WhatsApp Broadcast & Message Logs Screens
// ============================================================================
export const BulkWhatsAppScreen: React.FC = () => {
  const { profile, customers, templates, products, logMessage, showToast } = useDataStore();
  const activeCustomers = useMemo(() => customers.filter((c) => !c.isDeleted && c.phone.trim()), [customers]);
  const [tplId, setTplId] = useState(templates[0]?.id || '');
  const [customText, setCustomText] = useState('');
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const { isBusy, runLocked } = useActionLock();

  const selectedTpl = templates.find((t) => t.id === tplId) || templates[0];

  const handleSendOne = async (c: CustomerModel) => {
    await runLocked(`wa_${c.id}`, async () => {
      const rawBody = customText.trim() || selectedTpl?.bodyEn || selectedTpl?.bodyMl || 'Hello {{customer_name}}';
      const msg = renderTemplate({
        templateBody: rawBody,
        profile,
        products,
        customerName: c.name,
        customerPhone: c.phone,
        customerAddress: c.address,
      });
      await shareOrderWithMediaOnWeb({
        phone: c.phone,
        message: msg,
        profile,
        includeBrandLogo: true,
        includePaymentQr: false,
      });
      await logMessage({
        customerName: c.name,
        phone: c.phone,
        templateTitle: selectedTpl?.title || 'Bulk Broadcast',
        language: profile.appLanguage,
        messagePreview: msg.slice(0, 120),
        fullMessage: msg,
        orderId: '',
      });
      showToast(`Opened WhatsApp for ${c.name}`);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Bulk WhatsApp Campaigns"
        subtitle="Select customers, personalize template message with variables, and dispatch WhatsApp messages with brand card"
      />

      <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-3 text-xs">
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          <div>
            <label className="mb-1 block font-semibold">Choose Template</label>
            <select value={tplId} onChange={(e) => setTplId(e.target.value)} className="od-input">
              {templates.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.title}
                </option>
              ))}
            </select>
          </div>
          <div className="flex items-end">
            <button
              type="button"
              onClick={() =>
                setSelectedIds((prev) =>
                  prev.length === activeCustomers.length ? [] : activeCustomers.map((c) => c.id),
                )
              }
              className="rounded-lg border border-slate-300 px-3 py-1.5 font-bold"
            >
              Toggle All ({activeCustomers.length})
            </button>
          </div>
        </div>
        <textarea
          rows={3}
          value={customText}
          onChange={(e) => setCustomText(e.target.value)}
          placeholder="Optional custom campaign message (leave blank to use template)..."
          className="od-input"
        />
      </div>

      <div className="space-y-2">
        {activeCustomers.map((c) => (
          <div key={c.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
            <label className="flex items-center gap-2 font-bold">
              <input
                type="checkbox"
                checked={selectedIds.includes(c.id)}
                onChange={() =>
                  setSelectedIds((prev) =>
                    prev.includes(c.id) ? prev.filter((x) => x !== c.id) : [...prev, c.id],
                  )
                }
              />
              {c.name} <span className="font-normal text-slate-500">({c.phone})</span>
            </label>
            <button
              type="button"
              disabled={isBusy(`wa_${c.id}`)}
              onClick={() => handleSendOne(c)}
              className="od-primary-bg inline-flex items-center gap-1 rounded-lg px-3 py-1 font-bold text-white disabled:opacity-50"
            >
              <Send className="h-3 w-3" /> {isBusy(`wa_${c.id}`) ? 'Opening...' : 'Send WA'}
            </button>
          </div>
        ))}
      </div>
    </div>
  );
};

export const MessageHistoryScreen: React.FC = () => {
  const { messageLogs } = useDataStore();
  return (
    <div className="space-y-4">
      <CompactHeader
        title="WhatsApp Message History"
        subtitle={`${messageLogs.length} dispatched messages logged`}
      />
      <div className="space-y-2">
        {messageLogs.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            No WhatsApp messages logged yet.
          </div>
        ) : (
          messageLogs.map((m) => (
            <div key={m.id} className="rounded-xl border border-slate-200 bg-white p-3.5 text-xs">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <History className="h-3.5 w-3.5 text-teal-700" />
                  <span className="font-bold">{m.customerName}</span>
                  <span className="text-slate-500">{m.phone}</span>
                  <StatusBadge label={m.templateTitle} tone="blue" />
                </div>
                <span className="text-[11px] text-slate-400">{m.sentAt.toLocaleString('en-IN')}</span>
              </div>
              <p className="mt-1.5 text-[11px] text-slate-600">{m.messagePreview}</p>
            </div>
          ))
        )}
      </div>
    </div>
  );
};

// ============================================================================
// 4. Governance: Roles, Business Units, Period Lock & Audit Logs
// ============================================================================
export const GovernanceSecurityScreen: React.FC = () => {
  const {
    profile,
    businessUnits,
    staffRoles,
    auditLogs,
    saveBusinessProfile,
    saveBusinessUnit,
    createStaffAuthLogin,
    deleteStaffRoleAccess,
    showToast,
  } = useDataStore();

  const [tab, setTab] = useState<'roles' | 'units' | 'audit'>('roles');
  const [unitModal, setUnitModal] = useState<BusinessUnitModel | null>(null);
  const [roleModal, setRoleModal] = useState(false);
  const [removeRoleTarget, setRemoveRoleTarget] = useState<StaffRoleAccess | null>(null);
  const [confirmSaveUnit, setConfirmSaveUnit] = useState(false);
  const [confirmApplyLock, setConfirmApplyLock] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const [rEmail, setREmail] = useState('');
  const [rPassword, setRPassword] = useState('');
  const [rName, setRName] = useState('');
  const [rRole, setRRole] = useState<StaffRoleAccess['role']>('sales');
  const [rUnitId, setRUnitId] = useState(businessUnits[0]?.id || 'unit_main');

  const [lockDate, setLockDate] = useState(
    profile.lockedUntilDate ? profile.lockedUntilDate.toISOString().slice(0, 10) : '',
  );

  const commitSaveUnit = async () => {
    if (!unitModal || !unitModal.name.trim()) return;
    await runLocked('save_unit', async () => {
      await saveBusinessUnit(unitModal);
      showToast('Business Unit saved');
      setUnitModal(null);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Governance: RBAC Roles, Business Units, Period Lock & Audit Trail"
        subtitle="Manage multi-unit franchises/outlets, provision Firebase user logins, lock closed accounting periods & inspect audit logs"
        actions={
          <>
            <button
              type="button"
              onClick={() =>
                setUnitModal({
                  id: '',
                  name: '',
                  code: 'BR-01',
                  unitType: 'retail',
                  phone: '',
                  address: '',
                  pincode: '',
                  state: profile.businessState || 'Kerala',
                  gstin: '',
                  managerName: '',
                  managerEmail: '',
                  creditLimit: 0,
                  paymentTermDays: 7,
                  commissionPercent: 0,
                  active: true,
                  isDeleted: false,
                  deletedAt: null,
                  createdAt: new Date(),
                })
              }
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + New Unit / Branch
            </button>
            <button
              type="button"
              onClick={() => setRoleModal(true)}
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              + Provision Staff Login
            </button>
          </>
        }
      />

      <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-3 text-xs">
        <div className="flex gap-2">
          {(['roles', 'units', 'audit'] as const).map((t) => (
            <button
              key={t}
              type="button"
              onClick={() => setTab(t)}
              className={`rounded-lg px-3 py-1.5 font-bold capitalize ${
                tab === t ? 'od-primary-bg text-white' : 'border border-slate-200'
              }`}
            >
              {t === 'roles' ? `Staff Roles (${staffRoles.length})` : t === 'units' ? `Units (${businessUnits.length})` : `Audit Logs (${auditLogs.length})`}
            </button>
          ))}
        </div>
        <div className="flex items-center gap-2">
          <span className="font-semibold text-slate-600">Accounting Period Lock Until:</span>
          <input
            type="date"
            value={lockDate}
            onChange={(e) => setLockDate(e.target.value)}
            className="od-input w-40"
          />
          <button
            type="button"
            disabled={isBusy('apply_lock')}
            onClick={() => setConfirmApplyLock(true)}
            className="rounded-lg border border-teal-700 px-2.5 py-1 font-bold text-teal-800 disabled:opacity-50"
          >
            Apply Lock
          </button>
        </div>
      </div>

      {tab === 'roles' && (
        <div className="space-y-2">
          {staffRoles.map((sr) => (
            <div key={sr.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-3.5 text-xs">
              <div>
                <div className="flex items-center gap-2">
                  <ShieldCheck className="h-4 w-4 text-teal-700" />
                  <span className="font-bold text-slate-900">{sr.displayName || sr.email}</span>
                  <StatusBadge label={ROLE_PERMISSION_MATRIX.roleLabel(sr.role)} tone="blue" />
                </div>
                <div className="text-[11px] text-slate-500">
                  {sr.email} · Unit: {sr.unitName || sr.unitId}
                </div>
              </div>
              <button
                type="button"
                onClick={() => setRemoveRoleTarget(sr)}
                className="rounded-lg border border-rose-200 px-2.5 py-1 font-bold text-rose-700 hover:bg-rose-50"
              >
                Remove
              </button>
            </div>
          ))}
        </div>
      )}

      {tab === 'units' && (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {businessUnits.filter((u) => !u.isDeleted).map((u) => (
            <div key={u.id} className="rounded-xl border border-slate-200 bg-white p-4 text-xs">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <span className="font-bold text-slate-900">{u.name}</span>
                  <StatusBadge label={u.unitType.toUpperCase()} tone="green" />
                </div>
                <button type="button" onClick={() => setUnitModal(u)} className="font-bold text-teal-700">
                  Edit
                </button>
              </div>
              <div className="mt-1 text-[11px] text-slate-500">
                Code: {u.code} · State: {u.state} · Manager: {u.managerName || '-'}
              </div>
            </div>
          ))}
        </div>
      )}

      {tab === 'audit' && (
        <div className="space-y-2">
          {auditLogs.map((a) => (
            <div key={a.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
              <div>
                <span className="font-mono font-bold text-teal-800">{a.action}</span> · {a.summary}
                <div className="text-[10px] text-slate-400">{a.userEmail}</div>
              </div>
              <span className="text-[11px] text-slate-400">{a.timestamp.toLocaleString('en-IN')}</span>
            </div>
          ))}
        </div>
      )}

      <Modal open={roleModal} onClose={() => setRoleModal(false)} title="Provision Staff Login & Role" maxWidth="max-w-md">
        <div className="space-y-3 text-xs">
          <input placeholder="Display Name *" value={rName} onChange={(e) => setRName(e.target.value)} className="od-input" />
          <input type="email" placeholder="Staff Email *" value={rEmail} onChange={(e) => setREmail(e.target.value)} className="od-input" />
          <input type="password" placeholder="Initial Password (min 6 chars) *" value={rPassword} onChange={(e) => setRPassword(e.target.value)} className="od-input" />
          <select value={rRole} onChange={(e) => setRRole(e.target.value as StaffRoleAccess['role'])} className="od-input">
            {ROLE_PERMISSION_MATRIX.allRoles.map((r) => (
              <option key={r} value={r}>
                {ROLE_PERMISSION_MATRIX.roleLabel(r)}
              </option>
            ))}
          </select>
          <select value={rUnitId} onChange={(e) => setRUnitId(e.target.value)} className="od-input">
            {businessUnits.filter((u) => !u.isDeleted).map((u) => (
              <option key={u.id} value={u.id}>
                {u.name}
              </option>
            ))}
          </select>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setRoleModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('create_login') || !rEmail.trim() || rPassword.length < 6}
              onClick={async () => {
                await runLocked('create_login', async () => {
                  const u = businessUnits.find((x) => x.id === rUnitId);
                  await createStaffAuthLogin({
                    email: rEmail,
                    password: rPassword,
                    displayName: rName || rEmail,
                    role: rRole,
                    unitId: rUnitId,
                    unitName: u?.name || 'Main Unit',
                  });
                  showToast(`Created login for ${rEmail}`);
                  setRoleModal(false);
                });
              }}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('create_login') ? 'Creating...' : 'Create Login'}
            </button>
          </div>
        </div>
      </Modal>

      <Modal open={Boolean(unitModal)} onClose={() => setUnitModal(null)} title="Business Unit / Outlet" maxWidth="max-w-md">
        {unitModal && (
          <div className="space-y-3 text-xs">
            <input placeholder="Unit Name *" value={unitModal.name} onChange={(e) => setUnitModal({ ...unitModal, name: e.target.value })} className="od-input" />
            <div className="grid grid-cols-2 gap-2">
              <input placeholder="Code (e.g. KOC)" value={unitModal.code} onChange={(e) => setUnitModal({ ...unitModal, code: e.target.value })} className="od-input" />
              <select value={unitModal.unitType} onChange={(e) => setUnitModal({ ...unitModal, unitType: e.target.value as BusinessUnitModel['unitType'] })} className="od-input">
                <option value="production">Production HQ</option>
                <option value="retail">Retail Outlet</option>
                <option value="wholesale">Wholesale</option>
                <option value="distributor">Distributor</option>
              </select>
              <input placeholder="State" value={unitModal.state} onChange={(e) => setUnitModal({ ...unitModal, state: e.target.value })} className="od-input" />
              <input placeholder="Manager Name" value={unitModal.managerName} onChange={(e) => setUnitModal({ ...unitModal, managerName: e.target.value })} className="od-input" />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setUnitModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_unit') || !unitModal.name.trim()}
                onClick={() => {
                  if (unitModal.id) setConfirmSaveUnit(true);
                  else void commitSaveUnit();
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_unit') ? 'Saving...' : 'Save Unit'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <ConfirmDialog
        open={Boolean(removeRoleTarget)}
        title="Remove Staff Role Access?"
        message={`Remove ERP role access for ${removeRoleTarget?.displayName || removeRoleTarget?.email}? They will no longer be able to sign into this role.`}
        confirmLabel="Remove Access"
        danger
        onConfirm={async () => {
          if (!removeRoleTarget) return;
          await deleteStaffRoleAccess(removeRoleTarget.id);
          showToast(`Removed role access for ${removeRoleTarget.email}`);
        }}
        onCancel={() => setRemoveRoleTarget(null)}
      />

      <ConfirmDialog
        open={confirmSaveUnit}
        title="Save Business Unit Changes?"
        message={`Update branch/unit details for "${unitModal?.name}"?`}
        confirmLabel="Save Changes"
        onConfirm={commitSaveUnit}
        onCancel={() => setConfirmSaveUnit(false)}
      />

      <ConfirmDialog
        open={confirmApplyLock}
        title={lockDate ? 'Lock Accounting Period?' : 'Clear Accounting Period Lock?'}
        message={
          lockDate
            ? `Entries dated on or before ${lockDate} will be locked from modification.`
            : 'Allow modifying historical accounting entries again?'
        }
        confirmLabel={lockDate ? 'Apply Lock' : 'Clear Lock'}
        onConfirm={async () => {
          await runLocked('apply_lock', async () => {
            await saveBusinessProfile({
              ...profile,
              lockedUntilDate: lockDate ? new Date(lockDate) : null,
            });
            showToast(lockDate ? `Period locked through ${lockDate}` : 'Period lock cleared');
          });
        }}
        onCancel={() => setConfirmApplyLock(false)}
      />
    </div>
  );
};

// ============================================================================
// 5. Business Settings & Profile Screen (PAN, Email, Bank, PNG Logo/Sig, Thermal, Series)
// ============================================================================
export const SettingsScreen: React.FC = () => {
  const {
    profile,
    deliveryRules,
    saveBusinessProfile,
    saveDeliveryRules,
    showToast,
  } = useDataStore();

  const [draft, setDraft] = useState<BusinessProfile>(() => ({
    ...profile,
    invoiceTerms: profile.invoiceTerms || getParsedInvoiceTerms(profile).join('\n'),
  }));
  const [rules, setRules] = useState(deliveryRules);
  const [confirmSaveSettings, setConfirmSaveSettings] = useState(false);
  const { isBusy, runLocked } = useActionLock();

  const handleImageUpload = (field: 'logoBase64' | 'signatureBase64' | 'paymentQrBase64') =>
    async (e: React.ChangeEvent<HTMLInputElement>) => {
      const f = e.target.files?.[0];
      if (!f) return;
      const reader = new FileReader();
      reader.onload = () => {
        const result = String(reader.result || '');
        setDraft((prev) => ({ ...prev, [field]: result }));
        showToast('Image loaded cleanly (PNG transparency preserved)');
      };
      reader.readAsDataURL(f);
    };

  const handleConnectPrinter = async () => {
    try {
      const info = await connectBluetoothThermalPrinter();
      if (!info) {
        showToast('No Bluetooth thermal printer selected', true);
        return;
      }
      setDraft((prev) => ({
        ...prev,
        thermalPrinterName: info.name,
        thermalPrinterAddress: info.id,
      }));
      showToast(`Connected Bluetooth printer: ${info.name}`);
    } catch (err) {
      showToast(err instanceof Error ? err.message : 'Bluetooth connection failed', true);
    }
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Business Profile, Commercial Invoice, Bank, Hardware & Voucher Settings"
        subtitle="Configure Color PNG Logo & Signature, Structured Bank Details, Terms, Thermal Printer, UPI & Document Numbering"
        actions={
          <button
            type="button"
            disabled={isBusy('save_settings')}
            onClick={() => setConfirmSaveSettings(true)}
            className="od-primary-bg rounded-lg px-4 py-1.5 text-xs font-bold text-white disabled:opacity-50"
          >
            {isBusy('save_settings') ? 'Saving...' : 'Save All Settings'}
          </button>
        }
      />

      <ConfirmDialog
        open={confirmSaveSettings}
        title="Save Business & Invoice Settings?"
        message="Apply your updated Business Profile, Bank, GST, Printer, and Shipping settings across all devices?"
        confirmLabel="Save Settings"
        onConfirm={async () => {
          await runLocked('save_settings', async () => {
            await saveBusinessProfile(draft);
            await saveDeliveryRules(rules);
            showToast('All Business Settings saved');
          });
        }}
        onCancel={() => setConfirmSaveSettings(false)}
      />

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        {/* Identity & Tax */}
        <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-3 text-xs">
          <h3 className="text-sm font-bold text-slate-900">1. Business Identity &amp; Tax Profile</h3>
          <div className="grid grid-cols-2 gap-2">
            <input placeholder="Brand Name" value={draft.brandName} onChange={(e) => setDraft({ ...draft, brandName: e.target.value })} className="od-input" />
            <input placeholder="Legal Name" value={draft.legalName} onChange={(e) => setDraft({ ...draft, legalName: e.target.value })} className="od-input" />
            <input placeholder="Phone" value={draft.phone} onChange={(e) => setDraft({ ...draft, phone: e.target.value })} className="od-input" />
            <input placeholder="Business Email" value={draft.businessEmail} onChange={(e) => setDraft({ ...draft, businessEmail: e.target.value })} className="od-input" />
            <input placeholder="GSTIN" value={draft.gstin} onChange={(e) => setDraft({ ...draft, gstin: e.target.value.toUpperCase() })} className="od-input font-mono" />
            <input placeholder="PAN Number" value={draft.panNumber} onChange={(e) => setDraft({ ...draft, panNumber: e.target.value.toUpperCase() })} className="od-input font-mono" />
            <input placeholder="State" value={draft.businessState} onChange={(e) => setDraft({ ...draft, businessState: e.target.value })} className="od-input" />
            <input placeholder="Pincode" value={draft.businessPincode} onChange={(e) => setDraft({ ...draft, businessPincode: e.target.value })} className="od-input" />
            <select value={draft.gstRegime} onChange={(e) => setDraft({ ...draft, gstRegime: e.target.value as 'regular' | 'composition' })} className="od-input">
              <option value="regular">Regular GST Regime</option>
              <option value="composition">Composition / Bill of Supply</option>
            </select>
            <input type="number" placeholder="Default Due Days" value={draft.defaultDueDays} onChange={(e) => setDraft({ ...draft, defaultDueDays: Number(e.target.value) || 0 })} className="od-input" />
          </div>
          <textarea rows={2} placeholder="Business Full Address" value={draft.businessAddress} onChange={(e) => setDraft({ ...draft, businessAddress: e.target.value })} className="od-input" />
          <div>
            <label className="mb-1 block font-semibold">Invoice Numbered Terms &amp; Conditions (one per line)</label>
            <textarea rows={3} value={draft.invoiceTerms} onChange={(e) => setDraft({ ...draft, invoiceTerms: e.target.value })} className="od-input" />
          </div>
        </div>

        {/* Structured Bank & UPI */}
        <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-3 text-xs">
          <h3 className="text-sm font-bold text-slate-900">2. Structured Bank Details &amp; Dynamic UPI</h3>
          <div className="grid grid-cols-2 gap-2">
            <input placeholder="Account Holder Name" value={draft.bankAccountName} onChange={(e) => setDraft({ ...draft, bankAccountName: e.target.value })} className="od-input" />
            <input placeholder="IFSC Code" value={draft.bankIfscCode} onChange={(e) => setDraft({ ...draft, bankIfscCode: e.target.value.toUpperCase() })} className="od-input font-mono" />
            <input placeholder="Account Number" value={draft.bankAccountNumber} onChange={(e) => setDraft({ ...draft, bankAccountNumber: e.target.value })} className="od-input font-mono" />
            <input placeholder="Bank & Branch Name" value={draft.bankNameBranch} onChange={(e) => setDraft({ ...draft, bankNameBranch: e.target.value })} className="od-input" />
            <input placeholder="Merchant UPI ID (e.g. biz@okaxis)" value={draft.upiId} onChange={(e) => setDraft({ ...draft, upiId: e.target.value })} className="od-input" />
            <input placeholder="UPI Payee Name" value={draft.upiPayeeName} onChange={(e) => setDraft({ ...draft, upiPayeeName: e.target.value })} className="od-input" />
            <input placeholder="UPI Gateway Verify URL (Optional)" value={draft.upiGatewayUrl} onChange={(e) => setDraft({ ...draft, upiGatewayUrl: e.target.value })} className="od-input" />
            <input placeholder="Courier Name" value={draft.courierName} onChange={(e) => setDraft({ ...draft, courierName: e.target.value })} className="od-input" />
          </div>
          <label className="flex items-center gap-2 font-semibold">
            <input type="checkbox" checked={draft.showPaymentQrOnBills} onChange={(e) => setDraft({ ...draft, showPaymentQrOnBills: e.target.checked })} />
            Print Dynamic Payment QR &amp; Color UPI Badges on Invoices
          </label>
          <div className="pt-1">
            <label className="mb-1 block font-semibold">Android APK Download URL (GitHub Releases override)</label>
            <div className="flex gap-2">
              <input
                placeholder="https://github.com/sanjide003/orderdesk/releases/download/latest/OrderDesk-latest.apk"
                value={draft.apkDownloadUrl}
                onChange={(e) => setDraft({ ...draft, apkDownloadUrl: e.target.value })}
                className="od-input flex-1"
              />
              {resolveApkDownloadUrl(draft) && (
                <a
                  href={resolveApkDownloadUrl(draft)}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="whitespace-nowrap rounded-lg border border-teal-300 bg-teal-50 px-3 py-1.5 font-bold text-teal-800 hover:bg-teal-100"
                >
                  Open APK
                </a>
              )}
            </div>
          </div>
        </div>

        {/* Color Brand Images (Logo, Signature, Static QR) */}
        <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-3 text-xs">
          <h3 className="text-sm font-bold text-slate-900">3. Brand Assets (Full Color &amp; Transparent PNG Preserved)</h3>
          <div className="grid grid-cols-3 gap-3">
            {(
              [
                ['logoBase64', 'Brand Logo'],
                ['signatureBase64', 'Authorised Signature'],
                ['paymentQrBase64', 'Static QR Backup'],
              ] as const
            ).map(([field, label]) => {
              const src = toImageDataUrl(draft[field]);
              return (
                <div key={field} className="rounded-lg border border-slate-200 p-2.5 text-center">
                  <div className="mb-1.5 font-bold text-slate-700">{label}</div>
                  {src ? (
                    <img src={src} alt={label} className="mx-auto mb-2 h-16 w-full object-contain bg-white" />
                  ) : (
                    <div className="mb-2 flex h-16 items-center justify-center rounded bg-slate-50 text-[10px] text-slate-400">
                      Not uploaded
                    </div>
                  )}
                  <label className="inline-block cursor-pointer rounded border border-slate-300 px-2 py-1 text-[11px] font-bold hover:bg-slate-50">
                    Upload PNG/JPG
                    <input type="file" accept="image/*" className="hidden" onChange={handleImageUpload(field)} />
                  </label>
                </div>
              );
            })}
          </div>
        </div>

        {/* Thermal Printer & Delivery Rules */}
        <div className="rounded-xl border border-slate-200 bg-white p-4 space-y-3 text-xs">
          <h3 className="text-sm font-bold text-slate-900">4. Bluetooth Thermal Printer &amp; Shipping Rules</h3>
          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              disabled={!isWebBluetoothAvailable()}
              onClick={handleConnectPrinter}
              className="inline-flex items-center gap-1.5 rounded-lg border border-teal-700 px-3 py-1.5 font-bold text-teal-800 disabled:opacity-40"
            >
              <Bluetooth className="h-3.5 w-3.5" />
              {draft.thermalPrinterName ? `Paired: ${draft.thermalPrinterName}` : 'Connect Bluetooth Printer'}
            </button>
            <button
              type="button"
              onClick={async () => {
                const ok = await sendEscPosViaBluetooth(buildEscPosTestPage(draft, draft.thermalPaperWidthMm));
                showToast(ok ? 'Test receipt printed' : 'Connect Bluetooth printer first', !ok);
              }}
              className="rounded-lg border border-slate-300 px-3 py-1.5 font-bold"
            >
              Test Print
            </button>
            <select
              value={draft.thermalPaperWidthMm}
              onChange={(e) => setDraft({ ...draft, thermalPaperWidthMm: Number(e.target.value) })}
              className="od-input w-28"
            >
              <option value={58}>58mm Roll</option>
              <option value={80}>80mm Roll</option>
            </select>
          </div>
          <div className="grid grid-cols-3 gap-2 pt-2">
            <div>
              <label className="mb-1 block font-semibold">Shipping Mode</label>
              <select
                value={rules.mode}
                onChange={(e) => setRules({ ...rules, mode: e.target.value as DeliveryMode })}
                className="od-input"
              >
                <option value="cart_threshold">Free Above Threshold</option>
                <option value="per_pack">Per Pack Charge</option>
                <option value="flat_per_order">Flat Per Order</option>
              </select>
            </div>
            <div>
              <label className="mb-1 block font-semibold">Free Threshold ₹</label>
              <input
                type="number"
                value={rules.freeThresholdAmount}
                onChange={(e) => setRules({ ...rules, freeThresholdAmount: Number(e.target.value) || 0 })}
                className="od-input"
              />
            </div>
            <div>
              <label className="mb-1 block font-semibold">Below Threshold ₹</label>
              <input
                type="number"
                value={rules.belowThresholdCharge}
                onChange={(e) => setRules({ ...rules, belowThresholdCharge: Number(e.target.value) || 0 })}
                className="od-input"
              />
            </div>
          </div>
        </div>
      </div>

      {/* Voucher Numbering Series */}
      <div className="rounded-xl border border-slate-200 bg-white p-4 text-xs">
        <h3 className="mb-2 text-sm font-bold text-slate-900">5. Document &amp; Voucher Numbering Series</h3>
        <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3">
          {(Object.keys(VOUCHER_TYPE_LABELS) as VoucherTypeKey[]).map((key) => {
            const cfg = draft.documentSeries[key];
            return (
              <div key={key} className="rounded-lg border border-slate-200 bg-slate-50 p-2.5">
                <div className="mb-1.5 font-bold text-slate-800">{VOUCHER_TYPE_LABELS[key]}</div>
                <div className="grid grid-cols-2 gap-1.5">
                  <input
                    value={cfg.prefix}
                    onChange={(e) =>
                      setDraft({
                        ...draft,
                        documentSeries: { ...draft.documentSeries, [key]: { ...cfg, prefix: e.target.value } },
                      })
                    }
                    className="od-input"
                    placeholder="Prefix"
                  />
                  <input
                    type="number"
                    value={cfg.nextNumber}
                    onChange={(e) =>
                      setDraft({
                        ...draft,
                        documentSeries: {
                          ...draft.documentSeries,
                          [key]: { ...cfg, nextNumber: Number(e.target.value) || 1 },
                        },
                      })
                    }
                    className="od-input"
                    placeholder="Next #"
                  />
                </div>
              </div>
            );
          })}
        </div>
      </div>

      <AppVersionUpdateCard profile={draft} onNotify={showToast} />
    </div>
  );
};

// ============================================================================
// 6. Recycle Bin Screen
// ============================================================================
export const BinScreen: React.FC = () => {
  const {
    orders,
    products,
    customers,
    restoreOrder,
    permanentlyDeleteOrder,
    restoreProduct,
    permanentlyDeleteProduct,
    restoreCustomer,
    permanentlyDeleteCustomer,
    showToast,
  } = useDataStore();

  const delOrders = useMemo(() => orders.filter((o) => o.isDeleted), [orders]);
  const delProducts = useMemo(() => products.filter((p) => p.isDeleted), [products]);
  const delCustomers = useMemo(() => customers.filter((c) => c.isDeleted), [customers]);
  const [purgeTarget, setPurgeTarget] = useState<{ type: 'order' | 'product' | 'customer'; id: string; label: string } | null>(null);

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Recycle Bin"
        subtitle="Restore soft-deleted orders, products, or customers—or permanently purge them"
      />

      <div className="space-y-2">
        {delOrders.length + delProducts.length + delCustomers.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
            Recycle Bin is empty.
          </div>
        ) : (
          <>
            {delOrders.map((o) => (
              <div key={o.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
                <div>
                  <StatusBadge label="Order" tone="amber" /> <strong className="ml-2">{o.invoiceNumber || o.orderNumber}</strong> · {o.customerName}
                </div>
                <div className="flex gap-2">
                  <button type="button" onClick={() => restoreOrder(o.id)} className="font-bold text-teal-700">
                    <ArchiveRestore className="mr-1 inline h-3.5 w-3.5" /> Restore
                  </button>
                  <button
                    type="button"
                    onClick={() => setPurgeTarget({ type: 'order', id: o.id, label: o.invoiceNumber || o.orderNumber })}
                    className="font-bold text-rose-600"
                  >
                    Purge
                  </button>
                </div>
              </div>
            ))}
            {delProducts.map((p) => (
              <div key={p.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
                <div>
                  <StatusBadge label="Product" tone="blue" /> <strong className="ml-2">{p.name}</strong>
                </div>
                <div className="flex gap-2">
                  <button type="button" onClick={() => restoreProduct(p.id)} className="font-bold text-teal-700">
                    Restore
                  </button>
                  <button
                    type="button"
                    onClick={() => setPurgeTarget({ type: 'product', id: p.id, label: p.name })}
                    className="font-bold text-rose-600"
                  >
                    Purge
                  </button>
                </div>
              </div>
            ))}
            {delCustomers.map((c) => (
              <div key={c.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
                <div>
                  <StatusBadge label="Customer" tone="slate" /> <strong className="ml-2">{c.name}</strong>
                </div>
                <div className="flex gap-2">
                  <button type="button" onClick={() => restoreCustomer(c.id)} className="font-bold text-teal-700">
                    Restore
                  </button>
                  <button
                    type="button"
                    onClick={() => setPurgeTarget({ type: 'customer', id: c.id, label: c.name })}
                    className="font-bold text-rose-600"
                  >
                    Purge
                  </button>
                </div>
              </div>
            ))}
          </>
        )}
      </div>

      <ConfirmDialog
        open={Boolean(purgeTarget)}
        title="Permanently Delete Record?"
        message={`This permanently removes ${purgeTarget?.label} and cannot be undone.`}
        confirmLabel="Delete Forever"
        danger
        onConfirm={async () => {
          if (!purgeTarget) return;
          if (purgeTarget.type === 'order') await permanentlyDeleteOrder(purgeTarget.id);
          if (purgeTarget.type === 'product') await permanentlyDeleteProduct(purgeTarget.id);
          if (purgeTarget.type === 'customer') await permanentlyDeleteCustomer(purgeTarget.id);
          showToast('Record permanently deleted');
        }}
        onCancel={() => setPurgeTarget(null)}
      />
    </div>
  );
};

// ============================================================================
// 7. Bilingual App Guide & Modules Directory Screen
// ============================================================================
export const ErpPlanScreen: React.FC<{
  onNavigateTab?: (keyId: string) => void;
}> = ({ onNavigateTab }) => {
  const { profile } = useDataStore();
  const isMl = profile.appLanguage === 'ml';

  const modules = [
    { keyId: 'mobile_pos', title: 'Mobile POS', desc: isMl ? 'കൗണ്ടർ ബില്ലിംഗ്, ബാർകോഡ് സ്കാൻ & തെർമൽ പ്രിന്റ്' : 'Rapid counter billing, barcode scan & thermal receipt print' },
    { keyId: 'new_order', title: 'New Order & WhatsApp', desc: isMl ? 'ഓട്ടോ ജി.എസ്.ടി, ചാനൽ വില & വാട്സ്ആപ്പ് ബിൽ' : 'Auto-GST state detection, pricing tiers & WhatsApp reply' },
    { keyId: 'bills', title: 'Commercial A4 Invoices', desc: isMl ? 'കളർ ലോഗോ, ഒപ്പ്, ബാങ്ക് & ക്യു.ആർ ഫുട്ടർ' : 'Color PNG logo & signature, structured bank details & UPI QR' },
    { keyId: 'production', title: 'BOM & Production', desc: isMl ? 'അസംസ്കൃത വസ്തുക്കൾ കുറച്ച് ബാച്ച് കോസ്റ്റ് കണക്കാക്കുന്നു' : 'Recipe BOM ingredient deduction, COGS & batch expiry' },
    { keyId: 'branch_transfers', title: 'Branch Transfers & Requests', desc: isMl ? 'യൂണിറ്റുകൾ തമ്മിലുള്ള സ്റ്റോക്ക് മാറ്റം & റിക്വസ്റ്റ്' : 'Inter-unit stock transfers & outlet production requests' },
    { keyId: 'gst_reports', title: 'P&L, GSTR-1, 3B & Balance', desc: isMl ? 'ജി.എസ്.ടി റിട്ടേൺ, പ്രോഫിറ്റ് & ബാലൻസ് ഷീറ്റ്' : 'GSTR-1 JSON/CSV, GSTR-3B ITC, P&L & Balance Sheet' },
  ];

  return (
    <div className="space-y-4">
      <CompactHeader
        title={isMl ? 'ഓർഡർഡെസ്ക് ERP ഗൈഡും മൊഡ്യൂളുകളും' : 'OrderDesk ERP Guide & Modules'}
        subtitle={isMl ? 'എല്ലാ വിഭാഗങ്ങളിലേക്കും പെട്ടെന്ന് പോകുക' : 'Quick overview and direct navigation across all OrderDesk ERP modules'}
      />
      <div className="grid grid-cols-1 gap-3 md:grid-cols-2 lg:grid-cols-3">
        {modules.map((m) => (
          <button
            key={m.keyId}
            type="button"
            onClick={() => onNavigateTab?.(m.keyId)}
            className="rounded-xl border border-slate-200 bg-white p-4 text-left hover:border-teal-600"
          >
            <div className="flex items-center gap-2 text-sm font-bold text-slate-900">
              <BookOpen className="h-4 w-4 text-teal-700" />
              {m.title}
            </div>
            <p className="mt-1 text-xs text-slate-500">{m.desc}</p>
          </button>
        ))}
      </div>
    </div>
  );
};
