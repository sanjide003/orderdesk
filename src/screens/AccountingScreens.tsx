import React, { useMemo, useState } from 'react';
import {
  ArrowLeftRight,
  Download,
  FileCode2,
  FileSpreadsheet,
  FileText,
  Landmark,
  Plus,
  RefreshCw,
  Trash2,
  Upload,
} from 'lucide-react';
import { useDataStore } from '../services/dataStore';
import {
  EXPENSE_CATEGORIES,
  INCOME_CATEGORIES,
  LedgerEntry,
  ORDER_PAYMENT_MODES,
  PayrollRunModel,
  RecurringExpense,
  StaffAdvanceModel,
  StaffModel,
  buildSalesmanCommissions,
} from '../types/models';
import {
  buildAccountSummaries,
  buildBalanceSheetSummary,
  buildCustomerReceivablesAging,
  buildExpiryAndReorderAlerts,
  buildGstr1Csv,
  buildGstr1Json,
  buildGstr1Summary,
  buildGstr3bSummary,
  buildPassbookMovements,
  buildPnlSummary,
  buildPurchaseItcSummary,
  buildSkuProfitability,
  buildStaffSummaries,
  buildSupplierPayablesAging,
  buildYearEndClosingSummary,
} from '../services/accountingService';
import {
  GeneratedPdfResult,
  generateAccountingReportsPdf,
  generatePassbookPdf,
  generatePayslipPdf,
} from '../services/pdfDocumentService';
import { triggerBlobDownload } from '../services/whatsappService';
import { CompactHeader, ConfirmDialog, KpiCard, Modal, PdfPreviewModal, StatusBadge, useActionLock } from '../components/CommonUi';

// ============================================================================
// 1. Income, Expense & Recurring Vouchers Screen
// ============================================================================
export const IncomeExpenseScreen: React.FC = () => {
  const {
    cashAccounts,
    ledgerEntries,
    recurringExpenses,
    saveLedgerEntry,
    softDeleteLedgerEntry,
    saveRecurringExpense,
    postRecurringExpense,
    softDeleteRecurringExpense,
    showToast,
  } = useDataStore();

  const activeEntries = useMemo(
    () => ledgerEntries.filter((e) => !e.isDeleted && e.type !== 'contra'),
    [ledgerEntries],
  );
  const activeRecurring = useMemo(
    () => recurringExpenses.filter((r) => !r.isDeleted),
    [recurringExpenses],
  );
  const activeAccounts = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);

  const [tab, setTab] = useState<'entries' | 'recurring'>('entries');
  const [modalOpen, setModalOpen] = useState(false);
  const [recOpen, setRecOpen] = useState(false);

  const [vType, setVType] = useState<'expense' | 'income'>('expense');
  const [title, setTitle] = useState('');
  const [category, setCategory] = useState(EXPENSE_CATEGORIES[0]);
  const [amount, setAmount] = useState('');
  const [accountId, setAccountId] = useState(activeAccounts[0]?.id || 'acc_cash');
  const [payMode, setPayMode] = useState('Cash');
  const [hasGst, setHasGst] = useState(false);
  const [gstAmt, setGstAmt] = useState('0');
  const [refNo, setRefNo] = useState('');

  const [recTitle, setRecTitle] = useState('');
  const [recAmt, setRecAmt] = useState('');
  const [recDay, setRecDay] = useState('1');
  const [deleteEntryTarget, setDeleteEntryTarget] = useState<LedgerEntry | null>(null);
  const [deleteRuleTarget, setDeleteRuleTarget] = useState<RecurringExpense | null>(null);
  const [postRuleTarget, setPostRuleTarget] = useState<RecurringExpense | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const handleSaveEntry = async () => {
    const amt = Number(amount) || 0;
    if (!title.trim() || amt <= 0) {
      showToast('Enter description and positive amount', true);
      return;
    }
    await runLocked('save_entry', async () => {
      const now = new Date();
      const entry: LedgerEntry = {
        id: '',
        type: vType,
        category,
        title: title.trim(),
        amount: amt,
        accountId,
        toAccountId: '',
        paymentMode: payMode,
        partyName: '',
        partyGstin: '',
        hasGstInput: hasGst,
        gstAmount: hasGst ? Number(gstAmt) || 0 : 0,
        referenceNo: refNo.trim(),
        notes: '',
        date: now,
        recurringId: '',
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      };
      await saveLedgerEntry(entry);
      showToast(`${vType === 'income' ? 'Income' : 'Expense'} voucher saved`);
      setModalOpen(false);
      setTitle('');
      setAmount('');
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Income, Expense & Recurring Vouchers"
        subtitle="Track shipping, ads, rent, utilities, GST input expenses & one-click monthly recurring bills"
        actions={
          <>
            <button
              type="button"
              onClick={() => setRecOpen(true)}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + Recurring Rule
            </button>
            <button
              type="button"
              onClick={() => setModalOpen(true)}
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              + New Voucher
            </button>
          </>
        }
      />

      <div className="flex gap-2">
        <button
          type="button"
          onClick={() => setTab('entries')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'entries' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Vouchers ({activeEntries.length})
        </button>
        <button
          type="button"
          onClick={() => setTab('recurring')}
          className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
            tab === 'recurring' ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
          }`}
        >
          Recurring Rules ({activeRecurring.length})
        </button>
      </div>

      {tab === 'entries' ? (
        <div className="space-y-2">
          {activeEntries.length === 0 ? (
            <div className="rounded-xl border border-slate-200 bg-white py-12 text-center text-xs text-slate-400">
              No income or expense vouchers recorded yet.
            </div>
          ) : (
            activeEntries.map((e) => (
              <div key={e.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-3.5">
                <div>
                  <div className="flex items-center gap-2">
                    <StatusBadge label={e.type.toUpperCase()} tone={e.type === 'income' ? 'green' : 'amber'} />
                    <span className="text-xs font-bold text-slate-900">{e.title}</span>
                  </div>
                  <div className="text-[11px] text-slate-500">
                    {e.date.toLocaleDateString('en-IN')} · {e.category} · {e.paymentMode}
                    {e.hasGstInput ? ` · GST Input ₹${e.gstAmount}` : ''}
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <span className={`text-sm font-extrabold ${e.type === 'income' ? 'text-emerald-700' : 'text-rose-700'}`}>
                    {e.type === 'income' ? '+' : '-'}₹{e.amount.toFixed(2)}
                  </span>
                  <button
                    type="button"
                    onClick={() => setDeleteEntryTarget(e)}
                    className="rounded p-1 text-slate-400 hover:text-rose-600"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                  </button>
                </div>
              </div>
            ))
          )}
        </div>
      ) : (
        <div className="space-y-2">
          {activeRecurring.map((r) => (
            <div key={r.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="text-xs font-bold text-slate-900">{r.title}</div>
                <div className="text-[11px] text-slate-500">
                  {r.category} · Day {r.dayOfMonth} of month · ₹{r.amount.toFixed(2)}
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={() => setPostRuleTarget(r)}
                  className="od-primary-bg rounded-lg px-3 py-1 text-xs font-bold text-white"
                >
                  Post Now
                </button>
                <button
                  type="button"
                  onClick={() => setDeleteRuleTarget(r)}
                  className="rounded-lg border border-rose-200 px-2.5 py-1 text-xs font-bold text-rose-700"
                >
                  Delete
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      <Modal open={modalOpen} onClose={() => setModalOpen(false)} title="Record Income / Expense" maxWidth="max-w-md">
        <div className="space-y-3 text-xs">
          <div className="grid grid-cols-2 gap-2">
            {(['expense', 'income'] as const).map((tp) => (
              <button
                key={tp}
                type="button"
                onClick={() => {
                  setVType(tp);
                  setCategory(tp === 'expense' ? EXPENSE_CATEGORIES[0] : INCOME_CATEGORIES[0]);
                }}
                className={`rounded-lg border py-1.5 font-bold capitalize ${
                  vType === tp ? 'od-primary-bg border-transparent text-white' : 'border-slate-200'
                }`}
              >
                {tp}
              </button>
            ))}
          </div>
          <input placeholder="Particulars / Title *" value={title} onChange={(e) => setTitle(e.target.value)} className="od-input" />
          <select value={category} onChange={(e) => setCategory(e.target.value)} className="od-input">
            {(vType === 'expense' ? EXPENSE_CATEGORIES : INCOME_CATEGORIES).map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
          <div className="grid grid-cols-2 gap-2">
            <input type="number" placeholder="Amount ₹ *" value={amount} onChange={(e) => setAmount(e.target.value)} className="od-input" />
            <select value={accountId} onChange={(e) => setAccountId(e.target.value)} className="od-input">
              {activeAccounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
            <select value={payMode} onChange={(e) => setPayMode(e.target.value)} className="od-input">
              {ORDER_PAYMENT_MODES.filter((m) => m !== 'Split').map((m) => (
                <option key={m} value={m}>
                  {m}
                </option>
              ))}
            </select>
            <input placeholder="Ref No." value={refNo} onChange={(e) => setRefNo(e.target.value)} className="od-input" />
          </div>
          <label className="flex items-center gap-2 font-semibold">
            <input type="checkbox" checked={hasGst} onChange={(e) => setHasGst(e.target.checked)} />
            Includes GST Input Tax Credit (₹)
          </label>
          {hasGst && (
            <input type="number" placeholder="GST Amount ₹" value={gstAmt} onChange={(e) => setGstAmt(e.target.value)} className="od-input" />
          )}
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setModalOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_entry')}
              onClick={handleSaveEntry}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_entry') ? 'Saving...' : 'Save Voucher'}
            </button>
          </div>
        </div>
      </Modal>

      <Modal open={recOpen} onClose={() => setRecOpen(false)} title="Add Recurring Expense Rule" maxWidth="max-w-md">
        <div className="space-y-3 text-xs">
          <input placeholder="Title (e.g. Kitchen Rent) *" value={recTitle} onChange={(e) => setRecTitle(e.target.value)} className="od-input" />
          <div className="grid grid-cols-2 gap-2">
            <input type="number" placeholder="Monthly Amount ₹ *" value={recAmt} onChange={(e) => setRecAmt(e.target.value)} className="od-input" />
            <input type="number" placeholder="Day of Month (1-28)" value={recDay} onChange={(e) => setRecDay(e.target.value)} className="od-input" />
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setRecOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_rule')}
              onClick={async () => {
                if (!recTitle.trim() || (Number(recAmt) || 0) <= 0) {
                  showToast('Enter rule title and monthly amount', true);
                  return;
                }
                await runLocked('save_rule', async () => {
                  const rule: RecurringExpense = {
                    id: '',
                    title: recTitle.trim(),
                    category: EXPENSE_CATEGORIES[4],
                    amount: Number(recAmt) || 0,
                    accountId: activeAccounts[1]?.id || 'acc_bank',
                    paymentMode: 'Bank Transfer',
                    dayOfMonth: Number(recDay) || 1,
                    hasGstInput: false,
                    gstAmount: 0,
                    notes: '',
                    active: true,
                    lastPostedAt: null,
                    isDeleted: false,
                    deletedAt: null,
                    createdAt: new Date(),
                  };
                  await saveRecurringExpense(rule);
                  showToast('Recurring rule created');
                  setRecOpen(false);
                });
              }}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_rule') ? 'Saving...' : 'Save Rule'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={Boolean(postRuleTarget)}
        title="Post Recurring Expense Now?"
        message={`Record "${postRuleTarget?.title}" for ₹${postRuleTarget?.amount.toFixed(2)} into Expenses today?`}
        confirmLabel="Post Expense"
        onConfirm={async () => {
          if (!postRuleTarget) return;
          await postRecurringExpense(postRuleTarget);
          showToast(`Posted "${postRuleTarget.title}" to Expenses`);
        }}
        onCancel={() => setPostRuleTarget(null)}
      />

      <ConfirmDialog
        open={Boolean(deleteEntryTarget)}
        title="Delete Ledger Voucher?"
        message={`Move "${deleteEntryTarget?.title}" (₹${deleteEntryTarget?.amount.toFixed(2)}) to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteEntryTarget) return;
          await softDeleteLedgerEntry(deleteEntryTarget.id);
          showToast('Voucher moved to Bin');
        }}
        onCancel={() => setDeleteEntryTarget(null)}
      />

      <ConfirmDialog
        open={Boolean(deleteRuleTarget)}
        title="Delete Recurring Rule?"
        message={`Move recurring rule "${deleteRuleTarget?.title}" to Recycle Bin?`}
        confirmLabel="Move to Bin"
        danger
        onConfirm={async () => {
          if (!deleteRuleTarget) return;
          await softDeleteRecurringExpense(deleteRuleTarget.id);
          showToast('Recurring rule moved to Bin');
        }}
        onCancel={() => setDeleteRuleTarget(null)}
      />
    </div>
  );
};

// ============================================================================
// 2. Cash, Bank & Passbook Screen
// ============================================================================
export const CashBankScreen: React.FC = () => {
  const {
    profile,
    cashAccounts,
    orders,
    ledgerEntries,
    purchases,
    staffAdvances,
    payrollRuns,
    creditDebitNotes,
    paymentVouchers,
    saveLedgerEntry,
    showToast,
  } = useDataStore();

  const activeAccounts = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);
  const [selectedAccId, setSelectedAccId] = useState(activeAccounts[0]?.id || 'acc_cash');
  const [contraOpen, setContraOpen] = useState(false);
  const [fromAcc, setFromAcc] = useState(activeAccounts[0]?.id || 'acc_cash');
  const [toAcc, setToAcc] = useState(activeAccounts[1]?.id || 'acc_bank');
  const [contraAmt, setContraAmt] = useState('');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const summaries = useMemo(
    () =>
      buildAccountSummaries({
        accounts: cashAccounts,
        orders,
        entries: ledgerEntries,
        purchases,
        linkPurchasePayments: profile.autoLinkPurchaseToCashBank,
        staffAdvances,
        payrollRuns,
        creditDebitNotes,
        paymentVouchers,
      }),
    [cashAccounts, orders, ledgerEntries, purchases, profile.autoLinkPurchaseToCashBank, staffAdvances, payrollRuns, creditDebitNotes, paymentVouchers],
  );

  const selectedAccount = activeAccounts.find((a) => a.id === selectedAccId) || activeAccounts[0];
  const passbook = useMemo(() => {
    if (!selectedAccount) return [];
    return buildPassbookMovements({
      account: selectedAccount,
      allAccounts: cashAccounts,
      orders,
      entries: ledgerEntries,
      purchases,
      linkPurchasePayments: profile.autoLinkPurchaseToCashBank,
      staffAdvances,
      payrollRuns,
      creditDebitNotes,
      paymentVouchers,
    });
  }, [selectedAccount, cashAccounts, orders, ledgerEntries, purchases, profile.autoLinkPurchaseToCashBank, staffAdvances, payrollRuns, creditDebitNotes, paymentVouchers]);

  const handleContra = async () => {
    const amt = Number(contraAmt) || 0;
    if (fromAcc === toAcc || amt <= 0) {
      showToast('Select two different accounts and enter amount > 0', true);
      return;
    }
    await runLocked('save_contra', async () => {
      const now = new Date();
      await saveLedgerEntry({
        id: '',
        type: 'contra',
        category: 'Contra Transfer',
        title: `Transfer ${fromAcc} → ${toAcc}`,
        amount: amt,
        accountId: fromAcc,
        toAccountId: toAcc,
        paymentMode: 'Bank Transfer',
        partyName: '',
        partyGstin: '',
        hasGstInput: false,
        gstAmount: 0,
        referenceNo: '',
        notes: 'Internal account transfer',
        date: now,
        recurringId: '',
        isDeleted: false,
        deletedAt: null,
        createdAt: now,
      });
      showToast(`Transferred ₹${amt.toFixed(2)}`);
      setContraOpen(false);
      setContraAmt('');
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Cash, Bank & UPI Account Passbook"
        subtitle="Live balances synced from Orders, Vouchers, Purchases, Payroll, Expenses & Contra Transfers"
        actions={
          <>
            <button
              type="button"
              onClick={() => setContraOpen(true)}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <ArrowLeftRight className="mr-1 inline h-3.5 w-3.5" /> Contra Transfer
            </button>
            <button
              type="button"
              disabled={!selectedAccount}
              onClick={async () => {
                if (selectedAccount) {
                  setPdfPreview(await generatePassbookPdf(selectedAccount.name, passbook, profile));
                }
              }}
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <FileText className="mr-1 inline h-3.5 w-3.5" /> Passbook PDF
            </button>
          </>
        }
      />

      <div className="grid grid-cols-1 gap-3 md:grid-cols-3">
        {summaries.map((s) => (
          <button
            key={s.account.id}
            type="button"
            onClick={() => setSelectedAccId(s.account.id)}
            className={`rounded-xl border p-4 text-left transition ${
              selectedAccount?.id === s.account.id
                ? 'border-teal-600 bg-teal-50/40 ring-1 ring-teal-600'
                : 'border-slate-200 bg-white hover:border-slate-300'
            }`}
          >
            <div className="flex items-center justify-between">
              <span className="text-xs font-bold text-slate-700">{s.account.name}</span>
              <Landmark className="h-4 w-4 text-teal-700" />
            </div>
            <div className="mt-1 text-xl font-extrabold text-slate-900">₹{s.currentBalance.toFixed(2)}</div>
            <div className="mt-1 text-[10px] text-slate-500">
              Inflows: ₹{(s.orderReceipts + s.otherIncome + s.contraIn).toFixed(0)} · Outflows: ₹
              {(s.expenses + s.purchasePayments + s.payrollOutflows + s.contraOut).toFixed(0)}
            </div>
          </button>
        ))}
      </div>

      <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <table className="w-full text-left text-xs">
          <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
            <tr>
              <th className="px-3 py-2.5">Date</th>
              <th className="px-3 py-2.5">Transaction</th>
              <th className="px-3 py-2.5 text-right">Amount</th>
              <th className="px-3 py-2.5 text-right">Balance</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {passbook.length === 0 ? (
              <tr>
                <td colSpan={4} className="py-10 text-center text-slate-400">
                  No passbook entries yet for {selectedAccount?.name}.
                </td>
              </tr>
            ) : (
              passbook.slice(0, 100).map((row, idx) => (
                <tr key={idx}>
                  <td className="px-3 py-2 text-slate-500">{row.date.toLocaleDateString('en-IN')}</td>
                  <td className="px-3 py-2">
                    <div className="font-semibold text-slate-900">{row.title}</div>
                    <div className="text-[10px] text-slate-400">{row.subtitle}</div>
                  </td>
                  <td
                    className={`px-3 py-2 text-right font-bold ${
                      row.delta >= 0 ? 'text-emerald-700' : 'text-rose-700'
                    }`}
                  >
                    {row.delta >= 0 ? '+' : ''}₹{row.delta.toFixed(2)}
                  </td>
                  <td className="px-3 py-2 text-right font-bold">₹{row.runningBalance.toFixed(2)}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>

      <Modal open={contraOpen} onClose={() => setContraOpen(false)} title="Contra Account Transfer" maxWidth="max-w-sm">
        <div className="space-y-3 text-xs">
          <div>
            <label className="mb-1 block font-semibold">From Account</label>
            <select value={fromAcc} onChange={(e) => setFromAcc(e.target.value)} className="od-input">
              {activeAccounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label className="mb-1 block font-semibold">To Account</label>
            <select value={toAcc} onChange={(e) => setToAcc(e.target.value)} className="od-input">
              {activeAccounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label className="mb-1 block font-semibold">Amount (₹)</label>
            <input type="number" value={contraAmt} onChange={(e) => setContraAmt(e.target.value)} className="od-input" />
          </div>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setContraOpen(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_contra')}
              onClick={handleContra}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_contra') ? 'Transferring...' : 'Transfer'}
            </button>
          </div>
        </div>
      </Modal>

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 3. Staff, Advances & Payroll Screen
// ============================================================================
export const StaffPayrollScreen: React.FC = () => {
  const {
    profile,
    staff,
    staffAdvances,
    payrollRuns,
    orders,
    routeCollections,
    cashAccounts,
    saveStaff,
    saveStaffAdvance,
    savePayrollRun,
    markPayrollPaid,
    showToast,
  } = useDataStore();

  const [tab, setTab] = useState<'directory' | 'payroll' | 'advances'>('directory');
  const [monthKey, setMonthKey] = useState(() => new Date().toISOString().slice(0, 7));
  const [staffModal, setStaffModal] = useState<StaffModel | null>(null);
  const [advModal, setAdvModal] = useState(false);
  const [advStaffId, setAdvStaffId] = useState('');
  const [advType, setAdvType] = useState<'given' | 'recovered'>('given');
  const [advAmt, setAdvAmt] = useState('');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);
  const [saveConfirmStaff, setSaveConfirmStaff] = useState(false);
  const [markPaidTarget, setMarkPaidTarget] = useState<PayrollRunModel | null>(null);
  const { isBusy, runLocked } = useActionLock();

  const staffSums = useMemo(
    () => buildStaffSummaries({ staff, advances: staffAdvances, payrollRuns }),
    [staff, staffAdvances, payrollRuns],
  );
  const activeStaff = useMemo(() => staff.filter((s) => !s.isDeleted), [staff]);
  const activeRuns = useMemo(() => payrollRuns.filter((r) => !r.isDeleted), [payrollRuns]);
  const activeAdv = useMemo(() => staffAdvances.filter((a) => !a.isDeleted), [staffAdvances]);
  const activeAccs = useMemo(() => cashAccounts.filter((a) => !a.isDeleted), [cashAccounts]);

  const commissions = useMemo(
    () => buildSalesmanCommissions({ staff, orders, routeCollections, monthKey }),
    [staff, orders, routeCollections, monthKey],
  );

  const handleGeneratePayroll = async (st: StaffModel) => {
    const commRow = commissions.find((c) => c.salesman.id === st.id);
    const sumRow = staffSums.find((s) => s.staff.id === st.id);
    const earned = st.baseSalary;
    const commBonus = commRow?.earnedCommission || 0;
    const advDeduct = Math.min(sumRow?.pendingAdvanceBalance || 0, earned);
    const netPay = Math.max(0, Math.round((earned + commBonus - advDeduct) * 100) / 100);

    const run: PayrollRunModel = {
      id: '',
      staffId: st.id,
      staffName: st.name,
      staffRole: st.role,
      monthKey,
      salaryType: st.salaryType,
      baseSalary: st.baseSalary,
      workingDays: 26,
      daysPresent: 26,
      earnedSalary: earned,
      overtimeBonus: 0,
      commissionBonus: commBonus,
      advanceDeducted: advDeduct,
      otherDeductions: 0,
      netPayable: netPay,
      status: 'Pending',
      accountId: activeAccs[1]?.id || 'acc_bank',
      paymentMode: 'Bank Transfer',
      linkToAccounts: true,
      paidAt: null,
      notes: `Generated for ${monthKey}`,
      isDeleted: false,
      deletedAt: null,
      createdAt: new Date(),
    };
    await runLocked(`run_${st.id}`, async () => {
      await savePayrollRun(run);
      showToast(`Generated payroll for ${st.name} (${monthKey})`);
    });
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="Staff Directory, Advances & Monthly Payroll"
        subtitle="Manage employee salaries, salesman commission bonuses, cash advances & PDF payslips"
        actions={
          <>
            <button
              type="button"
              onClick={() => {
                setAdvStaffId(activeStaff[0]?.id || '');
                setAdvModal(true);
              }}
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              + Staff Advance
            </button>
            <button
              type="button"
              onClick={() =>
                setStaffModal({
                  id: '',
                  name: '',
                  role: 'Kitchen / Production',
                  phone: '',
                  email: '',
                  salaryType: 'monthly',
                  baseSalary: 15000,
                  commissionPercent: 0,
                  assignedUnitId: 'unit_main',
                  assignedUnitName: 'Main Unit',
                  bankAccountOrUpi: '',
                  joinedAt: new Date(),
                  active: true,
                  notes: '',
                  isDeleted: false,
                  deletedAt: null,
                  createdAt: new Date(),
                })
              }
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              + Add Staff
            </button>
          </>
        }
      />

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex gap-2">
          {(
            [
              ['directory', `Staff (${activeStaff.length})`],
              ['payroll', `Payroll Runs (${activeRuns.length})`],
              ['advances', `Advances (${activeAdv.length})`],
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
        <input type="month" value={monthKey} onChange={(e) => setMonthKey(e.target.value)} className="od-input w-40" />
      </div>

      {tab === 'directory' && (
        <div className="grid grid-cols-1 gap-3 md:grid-cols-2">
          {staffSums.map((sRow) => (
            <div key={sRow.staff.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 bg-white p-4">
              <div>
                <div className="text-sm font-bold text-slate-900">
                  {sRow.staff.name} <span className="text-xs font-normal text-slate-500">({sRow.staff.role})</span>
                </div>
                <div className="text-[11px] text-slate-500">
                  Base: ₹{sRow.staff.baseSalary} ({sRow.staff.salaryType}) · Comm: {sRow.staff.commissionPercent}% · Pending Adv: ₹
                  {sRow.pendingAdvanceBalance.toFixed(0)}
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={() => setStaffModal(sRow.staff)}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  Edit
                </button>
                <button
                  type="button"
                  disabled={isBusy(`run_${sRow.staff.id}`)}
                  onClick={() => handleGeneratePayroll(sRow.staff)}
                  className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white disabled:opacity-50"
                >
                  {isBusy(`run_${sRow.staff.id}`) ? 'Running...' : `Run ${monthKey}`}
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {tab === 'payroll' && (
        <div className="space-y-2.5">
          {activeRuns.map((run) => (
            <div key={run.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white p-3.5">
              <div>
                <div className="flex items-center gap-2">
                  <span className="text-xs font-bold text-slate-900">{run.staffName}</span>
                  <StatusBadge label={run.monthKey} tone="blue" />
                  <StatusBadge label={run.status} tone={run.status === 'Paid' ? 'green' : 'amber'} />
                </div>
                <div className="text-[11px] text-slate-500">
                  Earned ₹{run.earnedSalary} + Comm ₹{run.commissionBonus} - Adv ₹{run.advanceDeducted} = Net ₹
                  {run.netPayable.toFixed(2)}
                </div>
              </div>
              <div className="flex gap-1.5">
                <button
                  type="button"
                  onClick={async () => setPdfPreview(await generatePayslipPdf(run, profile))}
                  className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-bold"
                >
                  Payslip PDF
                </button>
                {run.status === 'Pending' && (
                  <button
                    type="button"
                    onClick={() => setMarkPaidTarget(run)}
                    className="od-primary-bg rounded-lg px-2.5 py-1 text-xs font-bold text-white"
                  >
                    Mark Paid
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {tab === 'advances' && (
        <div className="space-y-2">
          {activeAdv.map((a) => (
            <div key={a.id} className="flex items-center justify-between rounded-xl border border-slate-200 bg-white p-3 text-xs">
              <div>
                <span className="font-bold">{a.staffName}</span> · {a.type === 'given' ? 'Advance Given' : 'Recovered'} ·{' '}
                {a.date.toLocaleDateString('en-IN')}
              </div>
              <span className="font-bold">₹{a.amount.toFixed(2)}</span>
            </div>
          ))}
        </div>
      )}

      <Modal open={Boolean(staffModal)} onClose={() => setStaffModal(null)} title="Employee Profile" maxWidth="max-w-md">
        {staffModal && (
          <div className="space-y-3 text-xs">
            <input placeholder="Staff Name *" value={staffModal.name} onChange={(e) => setStaffModal({ ...staffModal, name: e.target.value })} className="od-input" />
            <div className="grid grid-cols-2 gap-2">
              <input placeholder="Role / Dept" value={staffModal.role} onChange={(e) => setStaffModal({ ...staffModal, role: e.target.value })} className="od-input" />
              <input placeholder="Phone" value={staffModal.phone} onChange={(e) => setStaffModal({ ...staffModal, phone: e.target.value })} className="od-input" />
              <select value={staffModal.salaryType} onChange={(e) => setStaffModal({ ...staffModal, salaryType: e.target.value as 'monthly' | 'daily' })} className="od-input">
                <option value="monthly">Monthly Salary</option>
                <option value="daily">Daily Wage</option>
              </select>
              <input type="number" placeholder="Base Salary ₹" value={staffModal.baseSalary} onChange={(e) => setStaffModal({ ...staffModal, baseSalary: Number(e.target.value) || 0 })} className="od-input" />
              <input type="number" placeholder="Commission %" value={staffModal.commissionPercent} onChange={(e) => setStaffModal({ ...staffModal, commissionPercent: Number(e.target.value) || 0 })} className="od-input" />
              <input placeholder="UPI / Bank" value={staffModal.bankAccountOrUpi} onChange={(e) => setStaffModal({ ...staffModal, bankAccountOrUpi: e.target.value })} className="od-input" />
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setStaffModal(null)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
                Cancel
              </button>
              <button
                type="button"
                disabled={isBusy('save_staff')}
                onClick={async () => {
                  if (!staffModal.name.trim()) {
                    showToast('Enter staff name', true);
                    return;
                  }
                  if (staffModal.id) {
                    setSaveConfirmStaff(true);
                    return;
                  }
                  await runLocked('save_staff', async () => {
                    await saveStaff(staffModal);
                    showToast('Staff member saved');
                    setStaffModal(null);
                  });
                }}
                className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
              >
                {isBusy('save_staff') ? 'Saving...' : 'Save Staff'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={advModal} onClose={() => setAdvModal(false)} title="Record Staff Advance" maxWidth="max-w-sm">
        <div className="space-y-3 text-xs">
          <select value={advStaffId} onChange={(e) => setAdvStaffId(e.target.value)} className="od-input">
            {activeStaff.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
          <select value={advType} onChange={(e) => setAdvType(e.target.value as 'given' | 'recovered')} className="od-input">
            <option value="given">Advance Given</option>
            <option value="recovered">Advance Recovered</option>
          </select>
          <input type="number" placeholder="Amount ₹" value={advAmt} onChange={(e) => setAdvAmt(e.target.value)} className="od-input" />
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setAdvModal(false)} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold">
              Cancel
            </button>
            <button
              type="button"
              disabled={isBusy('save_adv')}
              onClick={async () => {
                const st = activeStaff.find((x) => x.id === advStaffId);
                if (!st || (Number(advAmt) || 0) <= 0) {
                  showToast('Select staff and enter positive amount', true);
                  return;
                }
                await runLocked('save_adv', async () => {
                  const adv: StaffAdvanceModel = {
                    id: '',
                    staffId: st.id,
                    staffName: st.name,
                    type: advType,
                    amount: Number(advAmt) || 0,
                    accountId: 'acc_cash',
                    paymentMode: 'Cash',
                    linkToAccounts: true,
                    notes: '',
                    date: new Date(),
                    isDeleted: false,
                    deletedAt: null,
                    createdAt: new Date(),
                  };
                  await saveStaffAdvance(adv);
                  showToast('Advance saved');
                  setAdvModal(false);
                });
              }}
              className="od-primary-bg rounded-lg px-4 py-1.5 font-bold text-white disabled:opacity-50"
            >
              {isBusy('save_adv') ? 'Saving...' : 'Save'}
            </button>
          </div>
        </div>
      </Modal>

      <ConfirmDialog
        open={saveConfirmStaff && Boolean(staffModal)}
        title="Save Staff Profile Changes?"
        message={`Update salary & profile details for ${staffModal?.name || 'this employee'}?`}
        confirmLabel="Save Changes"
        onConfirm={async () => {
          if (!staffModal) return;
          await saveStaff(staffModal);
          showToast('Staff profile updated');
          setStaffModal(null);
        }}
        onCancel={() => setSaveConfirmStaff(false)}
      />

      <ConfirmDialog
        open={Boolean(markPaidTarget)}
        title="Confirm Salary Payment?"
        message={`Mark ${markPaidTarget?.staffName}'s ${markPaidTarget?.monthKey} payroll (₹${markPaidTarget?.netPayable.toFixed(2)}) as Paid?`}
        confirmLabel="Mark Paid"
        onConfirm={async () => {
          if (!markPaidTarget) return;
          await markPayrollPaid(markPaidTarget.id, markPaidTarget.accountId || 'acc_bank', 'Bank Transfer');
          showToast(`Marked ${markPaidTarget.staffName} salary paid`);
        }}
        onCancel={() => setMarkPaidTarget(null)}
      />

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 4. P&L, GSTR-1, GSTR-3B, Purchase ITC & Balance Sheet Screen
// ============================================================================
export const GstReportsScreen: React.FC = () => {
  const {
    profile,
    orders,
    ledgerEntries,
    purchases,
    products,
    rawMaterials,
    stockMovements,
    payrollRuns,
    creditDebitNotes,
    cashAccounts,
    suppliers,
    staff,
    staffAdvances,
    paymentVouchers,
  } = useDataStore();

  const [tab, setTab] = useState<'pnl' | 'gstr1' | 'gstr3b' | 'balance'>('pnl');
  const [pdfPreview, setPdfPreview] = useState<GeneratedPdfResult | null>(null);

  const pnl = useMemo(
    () =>
      buildPnlSummary({
        orders,
        entries: ledgerEntries,
        purchases,
        products,
        rawMaterials,
        stockMovements,
        payrollRuns,
        creditDebitNotes,
      }),
    [orders, ledgerEntries, purchases, products, rawMaterials, stockMovements, payrollRuns, creditDebitNotes],
  );
  const itc = useMemo(() => buildPurchaseItcSummary({ purchases }), [purchases]);
  const gstr1 = useMemo(
    () => buildGstr1Summary({ orders, products, profile, creditDebitNotes }),
    [orders, products, profile, creditDebitNotes],
  );
  const gstr3b = useMemo(
    () =>
      buildGstr3bSummary({
        gstr1,
        pnl,
        itc,
        creditDebitNotes,
        includePurchaseItc: profile.autoIncludePurchaseItcInGstr3b,
        isRegularGst: profile.gstRegime !== 'composition',
      }),
    [gstr1, pnl, itc, creditDebitNotes, profile.autoIncludePurchaseItcInGstr3b, profile.gstRegime],
  );
  const balanceSheet = useMemo(
    () =>
      buildBalanceSheetSummary({
        accounts: cashAccounts,
        orders,
        entries: ledgerEntries,
        suppliers,
        purchases,
        products,
        rawMaterials,
        stockMovements,
        staff,
        staffAdvances,
        payrollRuns,
        profile,
        creditDebitNotes,
        paymentVouchers,
        gstr3b,
      }),
    [
      cashAccounts,
      orders,
      ledgerEntries,
      suppliers,
      purchases,
      products,
      rawMaterials,
      stockMovements,
      staff,
      staffAdvances,
      payrollRuns,
      profile,
      creditDebitNotes,
      paymentVouchers,
      gstr3b,
    ],
  );
  const accounts = useMemo(
    () =>
      buildAccountSummaries({
        accounts: cashAccounts,
        orders,
        entries: ledgerEntries,
        purchases,
        staffAdvances,
        payrollRuns,
        creditDebitNotes,
        paymentVouchers,
      }),
    [cashAccounts, orders, ledgerEntries, purchases, staffAdvances, payrollRuns, creditDebitNotes, paymentVouchers],
  );

  return (
    <div className="space-y-4">
      <CompactHeader
        title="P&L, GSTR-1, GSTR-3B, Purchase ITC & Balance Sheet"
        subtitle="Audit-ready financial statements with NIC GSTR-1 JSON & CSV export for CA / GST Portal filing"
        actions={
          <>
            <button
              type="button"
              onClick={() =>
                triggerBlobDownload(new Blob([buildGstr1Csv(gstr1)], { type: 'text/csv' }), 'GSTR1_Report.csv')
              }
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <FileSpreadsheet className="mr-1 inline h-3.5 w-3.5" /> GSTR-1 CSV
            </button>
            <button
              type="button"
              onClick={() =>
                triggerBlobDownload(
                  new Blob([buildGstr1Json({ summary: gstr1, profile })], { type: 'application/json' }),
                  'GSTR1_Portal.json',
                )
              }
              className="rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700"
            >
              <FileCode2 className="mr-1 inline h-3.5 w-3.5" /> GSTR-1 JSON
            </button>
            <button
              type="button"
              onClick={async () =>
                setPdfPreview(await generateAccountingReportsPdf({ profile, pnl, gstr1, gstr3b, balanceSheet, accounts }))
              }
              className="od-primary-bg rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <FileText className="mr-1 inline h-3.5 w-3.5" /> Financial PDF
            </button>
          </>
        }
      />

      <div className="flex flex-wrap gap-2">
        {(
          [
            ['pnl', 'Profit & Loss'],
            ['gstr1', 'GSTR-1 (Sales & HSN)'],
            ['gstr3b', 'GSTR-3B & Purchase ITC'],
            ['balance', 'Balance Sheet'],
          ] as const
        ).map(([k, lbl]) => (
          <button
            key={k}
            type="button"
            onClick={() => setTab(k)}
            className={`rounded-lg px-3.5 py-1.5 text-xs font-bold ${
              tab === k ? 'od-primary-bg text-white' : 'border border-slate-200 bg-white text-slate-700'
            }`}
          >
            {lbl}
          </button>
        ))}
      </div>

      {tab === 'pnl' && (
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <KpiCard label="Net Operating Revenue" value={`₹${pnl.totalOperatingRevenue.toFixed(2)}`} tone="teal" />
          <KpiCard label="Net Purchases" value={`₹${pnl.netPurchasesTaxable.toFixed(2)}`} tone="amber" />
          <KpiCard label="Operating Expenses" value={`₹${(pnl.totalExpenses + pnl.staffPayrollExpense).toFixed(2)}`} tone="rose" />
          <KpiCard label="Estimated Net Profit" value={`₹${pnl.estimatedNetProfit.toFixed(2)}`} tone="emerald" />
        </div>
      )}

      {tab === 'gstr1' && (
        <div className="space-y-3">
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <KpiCard label="B2B Invoices" value={String(gstr1.b2bInvoices.length)} tone="blue" />
            <KpiCard label="B2C Invoices" value={String(gstr1.b2cInvoices.length)} tone="teal" />
            <KpiCard label="Net Taxable Sales" value={`₹${gstr1.netTaxableValue.toFixed(2)}`} tone="slate" />
            <KpiCard label="Net Output GST" value={`₹${gstr1.totalOutputTax.toFixed(2)}`} tone="amber" />
          </div>
          <div className="overflow-hidden rounded-xl border border-slate-200 bg-white">
            <table className="w-full text-left text-xs">
              <thead className="border-b border-slate-200 bg-slate-50 text-[11px] uppercase text-slate-500">
                <tr>
                  <th className="px-3 py-2">HSN</th>
                  <th className="px-3 py-2 text-right">GST %</th>
                  <th className="px-3 py-2 text-right">Qty</th>
                  <th className="px-3 py-2 text-right">Taxable</th>
                  <th className="px-3 py-2 text-right">CGST</th>
                  <th className="px-3 py-2 text-right">SGST</th>
                  <th className="px-3 py-2 text-right">IGST</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {gstr1.hsnSummary.map((h, i) => (
                  <tr key={i}>
                    <td className="px-3 py-2 font-mono font-bold">{h.hsnCode}</td>
                    <td className="px-3 py-2 text-right">{h.gstRate}%</td>
                    <td className="px-3 py-2 text-right">{h.totalQty}</td>
                    <td className="px-3 py-2 text-right">₹{h.taxableValue.toFixed(2)}</td>
                    <td className="px-3 py-2 text-right">₹{h.cgst.toFixed(2)}</td>
                    <td className="px-3 py-2 text-right">₹{h.sgst.toFixed(2)}</td>
                    <td className="px-3 py-2 text-right">₹{h.igst.toFixed(2)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {tab === 'gstr3b' && (
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <KpiCard label="Output GST Liability" value={`₹${gstr3b.outputTotal.toFixed(2)}`} tone="amber" />
          <KpiCard label="Purchase & Exp ITC" value={`₹${gstr3b.totalEligibleItc.toFixed(2)}`} tone="blue" />
          <KpiCard label="Net GST Payable" value={`₹${gstr3b.netTaxPayable.toFixed(2)}`} tone="rose" />
          <KpiCard label="ITC Carry Forward" value={`₹${gstr3b.itcCarryForward.toFixed(2)}`} tone="emerald" />
        </div>
      )}

      {tab === 'balance' && (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
          <div className="rounded-xl border border-slate-200 bg-white p-4 text-xs space-y-2">
            <h3 className="text-sm font-bold text-slate-900">Assets</h3>
            <div className="flex justify-between"><span>Cash &amp; Bank Balances</span><strong>₹{balanceSheet.cashAndBankTotal.toFixed(2)}</strong></div>
            <div className="flex justify-between"><span>Customer Receivables</span><strong>₹{balanceSheet.customerReceivables.toFixed(2)}</strong></div>
            <div className="flex justify-between"><span>Total Inventory (Raw + Finished)</span><strong>₹{balanceSheet.totalInventoryValue.toFixed(2)}</strong></div>
            <div className="flex justify-between"><span>Staff Advances Receivable</span><strong>₹{balanceSheet.staffAdvancesReceivable.toFixed(2)}</strong></div>
            <div className="flex justify-between border-t pt-2 text-sm font-extrabold"><span>Total Assets</span><span>₹{balanceSheet.totalAssets.toFixed(2)}</span></div>
          </div>
          <div className="rounded-xl border border-slate-200 bg-white p-4 text-xs space-y-2">
            <h3 className="text-sm font-bold text-slate-900">Liabilities &amp; Equity</h3>
            <div className="flex justify-between"><span>Supplier Payables</span><strong>₹{balanceSheet.supplierPayables.toFixed(2)}</strong></div>
            <div className="flex justify-between"><span>Unpaid Payroll</span><strong>₹{balanceSheet.unpaidPayrollLiability.toFixed(2)}</strong></div>
            <div className="flex justify-between"><span>GST Payable Liability</span><strong>₹{balanceSheet.gstPayableLiability.toFixed(2)}</strong></div>
            <div className="flex justify-between border-t pt-2 text-sm font-extrabold text-teal-800"><span>Net Equity &amp; Surplus</span><span>₹{balanceSheet.netEquitySurplus.toFixed(2)}</span></div>
          </div>
        </div>
      )}

      <PdfPreviewModal pdf={pdfPreview} onClose={() => setPdfPreview(null)} />
    </div>
  );
};

// ============================================================================
// 5. Analytics, Aging, Year-End Closing & Full Backup Screen
// ============================================================================
export const AnalyticsBackupScreen: React.FC = () => {
  const {
    profile,
    orders,
    products,
    customers,
    suppliers,
    purchases,
    creditDebitNotes,
    productionBatches,
    rawMaterials,
    stockMovements,
    ledgerEntries,
    payrollRuns,
    cashAccounts,
    staff,
    staffAdvances,
    paymentVouchers,
    exportFullBackupJson,
    importFullBackupJson,
    factoryResetErp,
    showToast,
  } = useDataStore();

  const [resetConfirm, setResetConfirm] = useState(false);
  const [restoreJsonText, setRestoreJsonText] = useState<string | null>(null);

  const skuProfit = useMemo(() => buildSkuProfitability({ orders, products }), [orders, products]);
  const alerts = useMemo(
    () => buildExpiryAndReorderAlerts({ batches: productionBatches, rawMaterials, stockMovements }),
    [productionBatches, rawMaterials, stockMovements],
  );
  const custAging = useMemo(
    () => buildCustomerReceivablesAging({ customers, orders, creditNotes: creditDebitNotes }),
    [customers, orders, creditDebitNotes],
  );
  const supAging = useMemo(
    () => buildSupplierPayablesAging({ suppliers, purchases, debitNotes: creditDebitNotes }),
    [suppliers, purchases, creditDebitNotes],
  );
  const yearEnd = useMemo(() => {
    const pnl = buildPnlSummary({ orders, entries: ledgerEntries, purchases, products, rawMaterials, stockMovements, payrollRuns, creditDebitNotes });
    const gstr1 = buildGstr1Summary({ orders, products, profile, creditDebitNotes });
    const itc = buildPurchaseItcSummary({ purchases });
    const gstr3b = buildGstr3bSummary({ gstr1, pnl, itc, creditDebitNotes });
    const balanceSheet = buildBalanceSheetSummary({
      accounts: cashAccounts,
      orders,
      entries: ledgerEntries,
      suppliers,
      purchases,
      products,
      rawMaterials,
      stockMovements,
      staff,
      staffAdvances,
      payrollRuns,
      profile,
      creditDebitNotes,
      paymentVouchers,
      gstr3b,
    });
    return buildYearEndClosingSummary({ pnl, balanceSheet, gstr3b });
  }, [orders, ledgerEntries, purchases, products, rawMaterials, stockMovements, payrollRuns, creditDebitNotes, profile, cashAccounts, suppliers, staff, staffAdvances, paymentVouchers]);

  const handleImportJson = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const text = await file.text();
    e.target.value = '';
    setRestoreJsonText(text);
  };

  return (
    <div className="space-y-4">
      <CompactHeader
        title="SKU Profitability, Aging, Year-End & Full JSON Backup"
        subtitle="Inspect per-SKU gross margin, overdue receivables/payables, expiry radar, and download/restore complete ERP snapshots"
        actions={
          <>
            <button
              type="button"
              onClick={() =>
                triggerBlobDownload(
                  new Blob([exportFullBackupJson()], { type: 'application/json' }),
                  `OrderDesk_Backup_${new Date().toISOString().slice(0, 10)}.json`,
                )
              }
              className="od-primary-bg inline-flex items-center gap-1.5 rounded-lg px-3.5 py-1.5 text-xs font-bold text-white"
            >
              <Download className="h-3.5 w-3.5" /> Export Backup JSON
            </button>
            <label className="inline-flex cursor-pointer items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-bold text-slate-700">
              <Upload className="h-3.5 w-3.5" /> Restore JSON
              <input type="file" accept=".json" className="hidden" onChange={handleImportJson} />
            </label>
            <button
              type="button"
              onClick={() => setResetConfirm(true)}
              className="inline-flex items-center gap-1 rounded-lg border border-rose-300 bg-rose-50 px-3 py-1.5 text-xs font-bold text-rose-700"
            >
              <RefreshCw className="h-3.5 w-3.5" /> Reset ERP
            </button>
          </>
        }
      />

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <KpiCard label={`${yearEnd.fiscalLabel} Revenue`} value={`₹${yearEnd.netRevenue.toFixed(0)}`} tone="teal" />
        <KpiCard label="Net Profit" value={`₹${yearEnd.netProfit.toFixed(0)}`} tone="emerald" />
        <KpiCard label="Receivables Due" value={`₹${yearEnd.closingReceivables.toFixed(0)}`} tone="amber" />
        <KpiCard label="Payables Due" value={`₹${yearEnd.closingPayables.toFixed(0)}`} tone="rose" />
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <div className="rounded-xl border border-slate-200 bg-white p-4">
          <h3 className="mb-2 text-sm font-bold text-slate-900">SKU Margin Profitability</h3>
          {skuProfit.length === 0 ? (
            <p className="text-xs text-slate-400">No billable SKU sales yet.</p>
          ) : (
            <div className="space-y-2 text-xs">
              {skuProfit.slice(0, 8).map((row, idx) => (
                <div key={idx} className="flex items-center justify-between border-b border-slate-100 pb-1.5">
                  <div>
                    <div className="font-bold text-slate-800">{row.productName} ({row.packLabel})</div>
                    <div className="text-[10px] text-slate-500">Sold: {row.unitsSold} · Sales ₹{row.grossSales.toFixed(0)}</div>
                  </div>
                  <div className="text-right">
                    <div className="font-bold text-emerald-700">₹{row.grossProfit.toFixed(0)}</div>
                    <div className="text-[10px] text-slate-500">{row.marginPercent.toFixed(1)}% margin</div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="rounded-xl border border-slate-200 bg-white p-4">
          <h3 className="mb-2 text-sm font-bold text-slate-900">Receivables &amp; Payables Aging Alerts</h3>
          <div className="space-y-2 text-xs">
            {custAging.filter((c) => c.totalDue > 0).slice(0, 5).map((c) => (
              <div key={c.customer.id} className="flex items-center justify-between border-b border-slate-100 pb-1.5">
                <span className="font-semibold text-slate-800">{c.customer.name} ({c.maxOverdueDays}d)</span>
                <span className="font-bold text-amber-700">Due ₹{c.totalDue.toFixed(0)}</span>
              </div>
            ))}
            {supAging.filter((s) => s.totalDue > 0).slice(0, 4).map((s) => (
              <div key={s.supplier.id} className="flex items-center justify-between border-b border-slate-100 pb-1.5">
                <span className="font-semibold text-slate-800">Supplier: {s.supplier.name}</span>
                <span className="font-bold text-rose-700">Pay ₹{s.totalDue.toFixed(0)}</span>
              </div>
            ))}
            {alerts.expiryAlerts.length > 0 && (
              <div className="rounded-lg bg-amber-50 p-2 text-[11px] text-amber-800">
                {alerts.expiryAlerts.length} batch(es) nearing expiry within 30 days.
              </div>
            )}
          </div>
        </div>
      </div>

      <ConfirmDialog
        open={Boolean(restoreJsonText)}
        title="Restore Full JSON Backup?"
        message="This will import and overwrite ERP records from the selected JSON snapshot. Export a current backup first if needed."
        confirmLabel="Restore Backup"
        danger
        onConfirm={async () => {
          if (!restoreJsonText) return;
          await importFullBackupJson(restoreJsonText);
          showToast('Backup JSON restored cleanly');
        }}
        onCancel={() => setRestoreJsonText(null)}
      />

      <ConfirmDialog
        open={resetConfirm}
        title="Factory Reset ERP Data?"
        message="This clears transactional records (orders, purchases, batches, vouchers) while keeping seed defaults. Export a JSON backup first!"
        confirmLabel="Reset Everything"
        danger
        onConfirm={async () => {
          await factoryResetErp();
          showToast('ERP workspace reset to clean seed');
        }}
        onCancel={() => setResetConfirm(false)}
      />
    </div>
  );
};
