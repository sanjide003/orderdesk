# OrderDesk Full Business Suite: സമ്പൂർണ്ണ അക്കൗണ്ടിംഗ്, മാനുഫാക്ചറിംഗ്, സ്റ്റാഫ് പേറോൾ & റെഗുലർ GST ഫയലിംഗ് മാസ്റ്റർ പ്ലാൻ

> **ലക്ഷ്യം (Goal):** മറ്റു പ്രീമിയം അക്കൗണ്ടിംഗ് സോഫ്റ്റ്‌വെയറുകൾ (Tally, Zoho Books മുതലായവ) ഉപയോഗിക്കാതെ തന്നെ OrderDesk ആപ്പിലൂടെ കമ്പനിയുടെ സമ്പൂർണ്ണ വരവ്-ചെലവ് അക്കൗണ്ടിംഗ്, അസംസ്കൃത വസ്തുക്കൾ, ബാച്ച് മാനുഫാക്ചറിംഗ്, സ്റ്റോക്ക്, സ്റ്റാഫ് ഹാജർ & ശമ്പളം, റെഗുലർ GST ഫയലിംഗ് (GSTR-1, GSTR-3B, ITC) എന്നിവയെല്ലാം നിയന്ത്രിക്കുക.

---

## നടപ്പിലാക്കൽ നിലവാരം (Current Rollout Status)

| ഘട്ടം (Phase) | വിഭാഗം (Module) | നില (Status) |
| :--- | :--- | :--- |
| **Phase 1** | Workspace Roadmap & Coming Soon Preview Tiles | ✅ **Completed** |
| **Phase 2** | Income & Expense Ledger, Cash & Bank Accounts, Live P&L & GSTR-1 Sales | ✅ **Completed** |
| **Phase 3** | Suppliers, Purchase Bills, Accounts Payable, GST ITC & ERP Settings | ✅ **Completed** |
| **Phase 4** | Raw Materials, BOM Recipes, Batch Production & Auto-Stock Deduction | ✅ **Completed** |
| **Phase 5** | Staff Management, Advances, Monthly Payroll (No Attendance) & Balance Sheet / GSTR-1 JSON | ✅ **Completed (Live Now)** |

---

## പ്രായോഗിക നിർമ്മാണ ക്രമം (Practical Execution Order)

ഒരു കമ്പനിയുടെ ഫിനാൻഷ്യൽ & മാനുഫാക്ചറിംഗ് ERP കൃത്യമായി പ്രവർത്തിക്കാൻ, പരസ്പര ആശ്രിതത്വം (Dependencies) കണക്കിലെടുത്ത് താഴെ പറയുന്ന 5 ഘട്ടങ്ങളിലായാണ് കോഡ് നിർമ്മിക്കേണ്ടത്:

---

### Phase 1: Workspace Architecture & Coming Soon Roadmap ✅ (Completed)
- **ഉദ്ദേശ്യം:** ഹോം സ്ക്രീനിൽ 4-per-row വർക്ക്‌സ്‌പേസ് ഗ്രിഡിൽ **Purchase, Stock & Manufacturing**, **Accounting, Staff & GST Filing** എന്നീ വിഭാഗങ്ങൾ ക്രമീകരിക്കുക.
- **ഉൾപ്പെടുത്തിയവ:** 8 മോഡ്യൂൾ ടൈലുകൾ, `SOON` ബാഡ്ജുകൾ, ഓരോ ടൈലിലും വരാനിരിക്കുന്ന ഫീച്ചറുകളുടെ പ്രിവ്യൂ ബോട്ട്ം ഷീറ്റ്.

---

### Phase 2: Core Cashbook, Income/Expense Ledger & Sales GST / P&L ✅ (Completed)
എന്തുകൊണ്ട് ആദ്യം? എല്ലാ പണമിടപാടുകളുടെയും അടിസ്ഥാനം **Cash/Bank Accounts** ഉം **Income/Expense Vouchers** ഉം ആണ്. നിലവിലുള്ള **Sales Orders** ഇതിനോട് ബന്ധിപ്പിച്ചാൽ തൽക്ഷണം പണത്തിന്റെ ഒഴുക്കും (Cashflow) ലാഭനഷ്ടവും ജി.എസ്.ടി സെയിൽസ് റിപ്പോർട്ടും ലഭിക്കും.

#### 2.1 Data Models & Firestore Collections
- **`cash_accounts`** (`CashAccount`):
  - `id`, `name` (Cash-in-Hand, Main Bank, UPI / Merchant), `accountType` (`cash` | `bank` | `upi`)
  - `openingBalance` (`double`), `linkedPaymentModes` (`List<String>` — ഉദാ: `['Cash', 'COD']`, `['UPI']`, `['Bank Transfer', 'Card/Swipe']`)
  - `isDefault`, `isDeleted`, `deletedAt`, `createdAt`
- **`ledger_entries`** (`LedgerEntry`):
  - `id`, `type` (`income` | `expense` | `contra`)
  - `category` (`Courier & Shipping`, `Packaging Material`, `Raw Materials`, `Rent & Utilities`, `Electricity & Fuel`, `Marketing & Ads`, `Staff & Wages`, `Other Expense`, `Other Income`, `Account Transfer`)
  - `title`, `amount`, `gstAmount`, `gstRate`, `invoiceOrBillNo`, `partyName`
  - `accountId`, `toAccountId` (Contra ട്രാൻസ്ഫറിന്), `paymentMode`, `date`, `notes`
  - `isDeleted`, `deletedAt`, `createdAt`

#### 2.2 പ്രധാന കണക്കുകൂട്ടലുകൾ (Formulas)
- **Account Current Balance** = `Opening Balance + Paid/Partial Order Receipts (excluding Promotional ₹0) + Other Income - Expenses + Contra In - Contra Out`
- **Preliminary P&L (Date Range):**
  - `Total Sales Revenue (Taxable)` + `Other Income` − `Total Operating Expenses` = `Estimated Net Surplus`
- **GSTR-1 Sales Report (Orders-based):**
  - `isPromotional == true` ആയ ₹0 ഓർഡറുകൾ ഒഴിവാക്കുന്നു.
  - **B2B Invoices:** `customerGstin` ഉള്ള എല്ലാ ഓർഡറുകളും (Invoice No, Date, GSTIN, Place of Supply, Taxable, CGST, SGST, IGST, Total).
  - **B2C Invoices:** `customerGstin` ഇല്ലാത്ത ഓർഡറുകൾ (State-wise & Rate-wise summary).
  - **HSN Summary:** ഓരോ HSN കോഡിനും ആകെ അളവ്, Taxable Value, CGST, SGST, IGST.

---

### Phase 3: Suppliers, Purchase Bills, GST ITC & ERP Settings ✅ (Completed)
എന്തുകൊണ്ട് രണ്ടാമത്? അസംസ്കൃത വസ്തുക്കൾ വാങ്ങുന്നതിന്റെയും (Purchases) നികുതി ഇളവിന്റെയും (ITC) കണക്ക് കൃത്യമായാലേ നിർമ്മാണച്ചെലവും GSTR-3B നെറ്റ് ടാക്സും കണക്കാക്കാൻ പറ്റൂ.

#### 3.1 നടപ്പിലാക്കിയ സൗകര്യങ്ങൾ (Implemented Modules)
- **Settings (`ERP, Purchase & GST Settings`):**
  - `gstRegime` (`Regular GST` vs `Composition`), `defaultPurchaseGstMode` (`Item-wise`, `Bill-level`, `Non-GST`), `defaultPurchaseTaxInclusive`, `autoLinkPurchaseToCashBank`, `autoIncludePurchaseItcInGstr3b`, `defaultPurchaseAccountId`, `defaultPurchasePaymentMode` എന്നിവ സെറ്റിംഗ്സിൽ നിന്ന് നിയന്ത്രിക്കാം.
- **`suppliers` (`SupplierModel`):**
  - `id`, `name`, `phone`, `gstin`, `pincode`, `state`, `stateCode`, `address`, `openingPayable`, `notes`, `isDeleted`.
- **`purchases` (`PurchaseModel`):**
  - `id`, `supplierId`, `supplierName`, `supplierGstin`, `billNumber`, `billDate`, `placeOfSupply`, `isInterState`, `gstMode` (`item_wise` | `bill_level` | `non_gst`), `billGstPercent`, `billGstInclusive`
  - `items` (`List<PurchaseItem>`), `subtotalTaxable`, `cgstTotal`, `sgstTotal`, `igstTotal`, `totalTax`, `otherCharges`, `grandTotal`
  - `paymentStatus` (`Paid` | `Partial` | `Unpaid`), `paidAmount`, `accountId`, `paymentMode`, `payments` (`List<PurchasePayment>`)

#### 3.2 കണക്കുകൂട്ടലുകളും ഓട്ടോമേഷനും
- **Accounts Payable:** `Supplier Opening Payable + Credit Purchases - Paid Amounts` (+ ബിൽ തിരിച്ചും സപ്ലയർ തിരിച്ചും `Pay Due` / `Settle Due`).
- **GST ITC Register & GSTR-3B:** പർച്ചേസ് ബില്ലുകളിലെ `CGST ITC`, `SGST ITC`, `IGST ITC` എന്നിവ ശേഖരിച്ച് **GSTR-3B** ടാബിലും A4 PDF-ലും Output GST-യിൽ നിന്ന് ഓട്ടോമാറ്റിക്കായി കുറയ്ക്കുന്നു.
- **Cash & Bank Link:** പർച്ചേസ് ബില്ലുകളിൽ പണം നൽകുമ്പോൾ തിരഞ്ഞെടുത്ത `cash_accounts` ബാലൻസിൽ നിന്ന് കുറയുകയും പാസ്‌ബുക്കിൽ രേഖപ്പെടുത്തുകയും ചെയ്യും.

---

### Phase 4: Raw Materials, BOM Recipes, Manufacturing Batches & Auto-Stock ✅ (Completed — Live Now)
എന്തുകൊണ്ട് മൂന്നാമത്? Phase 3 വഴി പർച്ചേസ് ബില്ലുകൾ വരുന്നതോടെ റോ മെറ്റീരിയൽ സ്റ്റോക്കും വിലയും തനിയെ അപ്ഡേറ്റ് ആകും. അതിന് മുകളിൽ മാനുഫാക്ചറിംഗ് ബാച്ചുകളും ഓട്ടോ-സ്റ്റോക്ക് കുറയ്ക്കലും കെട്ടിപ്പടുത്തു.

#### 4.1 നടപ്പിലാക്കിയ മോഡലുകളും സ്ക്രീനുകളും (`Implemented Modules`)
- **`raw_materials` (`RawMaterialModel` + `RawMaterialsScreen`):**
  - `id`, `name`, `sku`, `unit` (`kg`, `g`, `litre`, `ml`, `pcs`), `currentStock`, `minStockAlert`, `weightedAvgCost`, `hsnCode`, `gstPercent`.
  - ലോ-സ്റ്റോക്ക് അലേർട്ട് ബാഡ്ജുകൾ, തിരയൽ/ഫിൽട്ടർ, നേരിട്ടുള്ള `+IN / -OUT` സ്റ്റോക്ക് അഡ്ജസ്റ്റ്മെന്റ്.
- **`product_boms` (`ProductBomModel` + `ProductionScreen` BOM ടാബ്):**
  - ഓരോ Product + Pack വകഭേദത്തിനും (`productId__packLabel`) ചേരുവകളുടെ അളവും യൂണിറ്റും (`kg↔g`, `litre↔ml` ഓട്ടോ കൺവേർഷൻ), `yieldQty`, `overheadCostPerPack` എന്നിവ സേവ് ചെയ്യാം.
- **`production_batches` (`ProductionBatchModel` + `ProductionScreen` Batches ടാബ്):**
  - `batchNumber`, `productionDate`, `expiryDate`, `plannedQty`, `producedQty`, `wastageQty`, `rawCostTotal`, `overheadCostTotal`, `unitCogs`.
  - ബാച്ച് സേവ് ചെയ്യുമ്പോൾ റോ മെറ്റീരിയൽ സ്റ്റോക്ക് കുറയുകയും ഫിനിഷ്ഡ് പായ്ക്ക് സ്റ്റോക്കും ഏറ്റവും പുതിയ `unitCogs`-ഉം Product Pack-ൽ അപ്ഡേറ്റ് ആകുകയും ചെയ്യും. ബാച്ച് ഡിലീറ്റ് ചെയ്താൽ സ്റ്റോക്ക് ഓട്ടോമാറ്റിക്കായി പഴയപടിയാകും.
- **`stock_movements` (`StockMovementModel` + `StockLedgerScreen`):**
  - Raw & Finished സ്റ്റോക്കുകളുടെ എല്ലാ `IN` / `OUT` നീക്കങ്ങളും (Purchase, Batch, Order Sale, Promo Sample, Adjustment) ചരിത്രമായി കാണാം.
  - **Closing Stock Valuation (`Raw + Finished Value`)**, **Promotional Sample Cost (COGS)** എന്നിവ **P&L ടാബിലും A4 PDF-ലും** ഉൾപ്പെടുത്തിയിട്ടുണ്ട്.

#### 4.2 പ്രധാന ഓട്ടോമേഷനുകളും സെറ്റിംഗ്സ് നിയന്ത്രണങ്ങളും
- **Purchase-to-Raw-Stock & Weighted Average Cost (`PurchasesScreen`):** പർച്ചേസ് ബിൽ ഐറ്റം `RawMaterialModel`-ഉമായി ബന്ധിപ്പിച്ചാൽ ബിൽ സേവ് ചെയ്യുമ്പോൾ `currentStock` കൂടുകയും ശരാശരി വില (`((Old Stock * Old Avg) + (New Qty * Rate)) / Total`) അപ്ഡേറ്റ് ആകുകയും ചെയ്യും (Settings-ൽ ഓൺ/ഓഫ് ചെയ്യാം).
- **Order & Promo Auto-Stock Deduction (`NewOrderScreen`, `OrdersScreen`, `BinScreen`):** ഓർഡർ `Confirmed` / `Dispatched` / `Delivered` / `Review Sent` ആകുമ്പോൾ idempotent ആയി ഫിനിഷ്ഡ് സ്റ്റോക്കിൽ നിന്ന് കുറയുകയും, ഡിലീറ്റ് ചെയ്യുകയോ Inquiry ഘട്ടത്തിലേക്ക് മാറ്റുകയോ ചെയ്താൽ തിരികെ സ്റ്റോക്കിൽ ചേർക്കുകയും ചെയ്യും.
- **Insufficient Stock Policy (`Settings`):** ആവശ്യത്തിന് സ്റ്റോക്ക് ഇല്ലെങ്കിൽ മുന്നറിയിപ്പ് നൽകി സേവ് ചെയ്യാൻ അനുവദിക്കണോ (`Warn`), അതോ കർശനമായി തടയണോ (`Block`) എന്ന് `ERP Manufacturing Settings`-ൽ സെറ്റ് ചെയ്യാം.

---

### Phase 5: Staff Management, Advances, Monthly Payroll & Balance Sheet / GSTR-1 JSON ✅ (Completed — Live Now)
എന്തുകൊണ്ട് അവസാനം? കമ്പനിയുടെ മുഴുവൻ സ്റ്റാഫ് ശമ്പളവും (Payroll) + സെയിൽസ് Output GST (Phase 2) + പർച്ചേസ് Input ITC (Phase 3) + നിർമ്മാണ ചെലവ് COGS (Phase 4) എന്നിവയും ഒത്തുചേരുന്നതോടെ സമ്പൂർണ്ണ **Profit & Loss**, **Balance Sheet**, **GSTR-1 JSON**, **GSTR-3B Net Tax Filing Pack** എന്നിവ 100% കൃത്യതയോടെ ലഭിക്കും. *(ഉപയോക്താവിന്റെ നിർദ്ദേശപ്രകാരം ദൈനംദിന ഹാജർ ഒഴിവാക്കി ഫിക്സ്ഡ് പ്രതിമാസ ശമ്പള + ഓവർടൈം/ബോണസ്/കിഴിവ് രീതിയാണ് നടപ്പിലാക്കിയത്.)*

#### 5.1 നടപ്പിലാക്കിയ സ്റ്റാഫ് & പേറോൾ മോഡ്യൂളുകൾ (`StaffPayrollScreen`)
- **`staff` (`StaffModel`):** `id`, `name`, `phone`, `role`, `baseSalary` (Monthly Fixed Salary), `joiningDate`, `upiOrBank`, `active`, `notes`.
- **`staff_advances` (`StaffAdvanceModel`):** `id`, `staffId`, `staffName`, `date`, `amount`, `type` (`given` | `recovered`), `linkToAccounts` (ഓരോ എൻട്രിയിലും ഓൺ/ഓഫ് ചെയ്യാം), `accountId`, `paymentMode`, `notes`.
- **`payroll_runs` (`PayrollRunModel`):** `id` (`YYYY-MM_staffId`), `monthKey`, `staffId`, `baseSalary`, `overtimeBonus`, `deductions` (Leave cuts/other), `advanceDeducted`, `netPayable` (`baseSalary + overtimeBonus - deductions - advanceDeducted`), `status` (`draft` | `paid`), `paidAt`, `linkToAccounts`, `accountId`, `paymentMode`.
- **ഫ്ലെക്സിബിൾ അക്കൗണ്ട്സ് ലിങ്കിംഗ് & സെറ്റിംഗ്സ് (`Settings` + Per-entry Override):**
  - `ERP Settings`-ൽ `autoLinkPayrollToCashBank`, `defaultPayrollAccountId`, `defaultPayrollPaymentMode` എന്നിവ ക്രമീകരിക്കാം. ഓരോ അഡ്വാൻസിലും മാസശമ്പളത്തിലും അത് ആവശ്യാനുസരണം ഓൺ/ഓഫ് ചെയ്യാനും സാധിക്കും.
  - ശമ്പളം `Paid` ആക്കുമ്പോൾ (`linkToAccounts: true`), `netPayable` ക്യാഷ്/ബാങ്ക് ബാലൻസിൽ നിന്ന് കുറയുകയും `earnedSalary` (`baseSalary + overtimeBonus - deductions`) P&L-ലെ `Staff Salaries & Payroll` ചെലവിൽ രേഖപ്പെടുത്തുകയും ചെയ്യും (അഡ്വാൻസ് തുക ഇരട്ടിക്കാതെ).
- **Salary Payslip A4 PDF & WhatsApp:** ഓരോ സ്റ്റാഫിനും B&W A4 **Salary Payslip PDF** ഡൗൺലോഡ് ചെയ്യാനും വാട്സാപ്പിൽ അയക്കാനും സൗകര്യം.

#### 5.2 Complete GST Filing & Financial Statements (`GstReportsScreen`)
- **Balance Sheet ടാബ് & A4 PDF സെക്ഷൻ:**
  - **Assets:** Cash & Bank Balances, Customer Receivables Due, Raw & Finished Stock Valuation, Staff Advances Recoverable, Excess GST ITC Credit.
  - **Liabilities & Equity:** Supplier Payables Due, Unpaid Staff Payroll, Net GST Payable, Owner Equity / Net Worth (`Total Assets - Total Liabilities`).
- **Portal-Compatible GSTR-1 JSON Export:** GSTN പോർട്ടലുമായി യോജിക്കുന്ന `b2b`, `b2cs`, `hsn.data`, `doc_issue` ഘടനയിലുള്ള JSON ഫയൽ ഒറ്റ ക്ലിക്കിൽ കോപ്പി ചെയ്യാനും ഷെയർ ചെയ്യാനും സാധിക്കും.

---

## ചെക്ക്‌ലിസ്റ്റ് (Developer Implementation Checklist)
- [x] **Phase 1:** Workspace Coming Soon sections + roadmap preview sheet
- [x] **Phase 2:** `CashAccount` & `LedgerEntry` models + `AccountingService` + `GstReportService` + `IncomeExpenseScreen` + `CashBankScreen` + `GstReportsScreen` + In-App `.md` Plan Viewer
- [x] **Phase 3:** `SupplierModel` & `PurchaseModel` + Configurable GST Modes + `PurchasesScreen` (Bills, Suppliers & Payables, ITC Register CSV) + Cash/Bank & GSTR-3B Link + `ERP, Purchase & GST Settings`
- [x] **Phase 4:** `RawMaterialModel`, `ProductBomModel`, `ProductionBatchModel`, `StockMovementModel` + `RawMaterialsScreen`, `ProductionScreen`, `StockLedgerScreen` + Purchase-to-Raw-Stock & Auto-Stock Deduction inside Order Create/Edit/Delete/Restore
- [x] **Phase 5:** `StaffModel`, `StaffAdvanceModel`, `PayrollRunModel` + `StaffPayrollScreen` + Salary Payslip PDF + Flexible Cash/Bank & P&L Link + Live Balance Sheet Tab/PDF + GSTR-1 JSON Export
