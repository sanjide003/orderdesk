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
| **Phase 5** | Staff Management, Advances, Monthly Payroll (No Attendance) & Balance Sheet / GSTR-1 JSON | ✅ **Completed** |
| **Phase 6** | **Desktop Quick Search (`Ctrl+K`) + Quotations, Sales/Purchase Returns (CDNR) & Courier RTO** | ✅ **Completed** |
| **Phase 7** | **B2B Wholesale Price Tiers, Customer Credit Limits & Aging Statements** | ✅ **Completed** |
| **Phase 8** | **Staff Role Permissions (RBAC), Immutable Audit Logs & GST Month Lock** | ✅ **Completed** |
| **Phase 9** | **SKU Margin Analytics, Batch Expiry / Reorder Alerts, E-Way Bill JSON & Full Backup** | ✅ **Completed** |
| **Phase 10** | **Universal `.pdf` / `.xlsx` Exports, Barcode Labels, COD Matching, Recurring Bills & RBAC Rules** | ✅ **Completed** |

---

## പ്രായോഗിക നിർമ്മാണ ക്രമം (Practical Execution Order)

ഒരു കമ്പനിയുടെ ഫിനാൻഷ്യൽ & മാനുഫാക്ചറിംഗ് ERP കൃത്യമായി പ്രവർത്തിക്കാൻ, പരസ്പര ആശ്രിതത്വം (Dependencies) കണക്കിലെടുത്ത് ആദ്യം Phases 1–5 നിർമ്മിച്ചു. ഇനി ആപ്പിനെ സമ്പൂർണ്ണ എന്റർപ്രൈസ് ലെവലിലേക്ക് (OrderDesk Enterprise Suite) ഉയർത്താൻ Phases 6 മുതൽ 9 വരെയുള്ള ഘട്ടങ്ങളാണ് അടുത്തതായി നിർമ്മിക്കേണ്ടത്:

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

### Phase 4: Raw Materials, BOM Recipes, Manufacturing Batches & Auto-Stock ✅ (Completed)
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

### Phase 5: Staff Management, Advances, Monthly Payroll & Balance Sheet / GSTR-1 JSON ✅ (Completed)
എന്തുകൊണ്ട് അഞ്ചാമത്? കമ്പനിയുടെ മുഴുവൻ സ്റ്റാഫ് ശമ്പളവും (Payroll) + സെയിൽസ് Output GST (Phase 2) + പർച്ചേസ് Input ITC (Phase 3) + നിർമ്മാണ ചെലവ് COGS (Phase 4) എന്നിവയും ഒത്തുചേരുന്നതോടെ സമ്പൂർണ്ണ **Profit & Loss**, **Balance Sheet**, **GSTR-1 JSON**, **GSTR-3B Net Tax Filing Pack** എന്നിവ 100% കൃത്യതയോടെ ലഭിക്കും. *(ഉപയോക്താവിന്റെ നിർദ്ദേശപ്രകാരം ദൈനംദിന ഹാജർ ഒഴിവാക്കി ഫിക്സ്ഡ് പ്രതിമാസ ശമ്പള + ഓവർടൈം/ബോണസ്/കിഴിവ് രീതിയാണ് നടപ്പിലാക്കിയത്.)*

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

## പൂർണ്ണമായ അഡ്വാൻസ്ഡ് കൺസെപ്റ്റ്: "OrderDesk Enterprise Suite" (Phases 6–9)

Phases 1–5 പൂർത്തിയായതോടെ OrderDesk ഇപ്പോൾ മികച്ചൊരു അക്കൗണ്ടിംഗ്-മാനുഫാക്ചറിംഗ്-GST പ്ലാറ്റ്‌ഫോമായി മാറിക്കഴിഞ്ഞു. ആപ്പിനെ ഒരു **100% എന്റർപ്രൈസ് D2C + B2B + മാനുഫാക്ചറിംഗ് ERP** ആക്കി മാറ്റാൻ ബാക്കിയുള്ള 4 പ്രധാന ഘട്ടങ്ങൾ താഴെ നൽകുന്നു:

---

### Phase 6: Desktop Quick Search, Quotations, Sales/Purchase Returns (CDNR) & RTO Logistics ✅ (Completed)
*(6A Desktop Search & 6B Commercial Corrections, Quotations & RTO Logistics ലൈവാണ്)*
എന്തുകൊണ്ട്? നിലവിൽ ഓർഡർ എടുക്കാനും ബിൽ നൽകാനും മാത്രമേ സൗകര്യമുള്ളൂ; എന്നാൽ യഥാർത്ഥ ബിസിനസ്സിൽ **ക്വട്ടേഷനുകൾ (Estimates)**, കസ്റ്റമർ തിരിച്ചയക്കുന്ന സാധനങ്ങളുടെ **സെയിൽസ് റിട്ടേൺ / ക്രെഡിറ്റ് നോട്ട് (Credit Note)**, സപ്ലയർമാർക്ക് തിരിച്ചയക്കുന്ന **ഡെബിറ്റ് നോട്ട് (Debit Note)**, കൊറിയർ **RTO (Return to Origin)** നഷ്ടവും COD സെറ്റിൽമെന്റും കൃത്യമായി ട്രാക്ക് ചെയ്താലേ ടാക്സും സ്റ്റോക്കും 100% ശരിയാകൂ.

- **6A ✅ Live Now — Desktop Sidebar Search (`Ctrl+K`):**
  - ഡെസ്ക്ടോപ്പ് സൈഡ് മെനു ബാറിൽ മുകളിൽ ഇംഗ്ലീഷ് + മലയാളം + കീവേഡ് സെർച്ച് ബാർ, `Ctrl+K` / `Cmd+K` ഷോർട്ട്കട്ട്, `Enter` വഴി ആദ്യ ടാബിലേക്കുള്ള ജമ്പ്.
- **6B ✅ Live Now — Quotations, Returns (CDNR) & RTO Reconciliation:**
  - **`quotations` (`QuotationModel`):** വാലിഡിറ്റി തീയതിയുള്ള Proforma / Estimate PDF തയ്യാറാക്കാം, വാട്സാപ്പിൽ അയക്കാം, കസ്റ്റമർ സമ്മതിക്കുമ്പോൾ **1 ക്ലിക്കിൽ Confirmed Order + Tax Invoice** ആക്കി മാറ്റാം.
  - **`credit_debit_notes` (`CreditDebitNoteModel`):**
    - **Sales Return (Credit Note):** തിരിച്ചുവന്ന നല്ല സാധനങ്ങൾ തിരികെ ഫിനിഷ്ഡ് സ്റ്റോക്കിലേക്ക് ചേർക്കുകയോ ഡാമേജ്ഡ് ആണെങ്കിൽ ഒഴിവാക്കുകയോ ചെയ്യാം; Cash/Bank റിഫണ്ട് + GSTR-1 `CDNR` സെക്ഷനിൽ ടാക്സ് കുറവ് സ്വയം രേഖപ്പെടുത്തും.
    - **Purchase Return (Debit Note):** സപ്ലയർക്ക് തിരിച്ചയക്കുന്ന റോ മെറ്റീരിയലുകൾ സ്റ്റോക്കിൽ നിന്ന് കുറയ്ക്കുകയും, സപ്ലയർ ബാക്കി തുകയും GSTR-3B ITC ക്രെഡിറ്റും കുറയ്ക്കുകയും ചെയ്യും.
  - **Courier RTO & COD Settlement:** തിരിച്ചുവന്ന RTO പാർസലുകൾക്ക് വെവ്വേറെ സ്റ്റാറ്റസ്, നഷ്ടമായ കൊറിയർ ചാർജ് ചെലവിലേക്ക് മാറ്റൽ, കൊറിയർ കമ്പനി അയക്കുന്ന COD പണം `Cash & Bank` അക്കൗണ്ടുമായി മാച്ച് ചെയ്യൽ.

---

### Phase 7: B2B Wholesale Engine, Credit Control & Receivables/Payables Aging ✅ (Completed)
എന്തുകൊണ്ട്? റീട്ടെയിൽ D2C-യ്‌ക്കൊപ്പം കടകൾക്കും ഡിസ്ട്രിബ്യൂട്ടർമാർക്കും ഹോൾസെയിലായി സാധനങ്ങൾ നൽകുമ്പോൾ വ്യത്യസ്ത വിലകളും കടം നൽകുന്ന പരിധിയും (Credit Limit) ബിൽ കുടിശ്ശിക റിമൈൻഡറുകളും അനിവാര്യമാണ്.

- **Multi-Tier Pricing (`Retail` / `Wholesale` / `Distributor` + MOQ Slabs):**
  - പ്രോഡക്റ്റ് പാക്കുകളിൽ ഹോൾസെയിൽ നിരക്കും മിനിമം അളവും സെറ്റ് ചെയ്യാം; `CustomerModel`-ലെ ടയർ അനുസരിച്ച് `New Order`-ൽ വില സ്വയം വരും.
- **Customer Credit Limits & Net Payment Terms:**
  - ഓരോ B2B കസ്റ്റമറിനും പരമാവധി ക്രെഡിറ്റ് പരിധി (ഉദാ: ₹25,000), `Net 15 / Net 30 Days` എന്നിവ നിശ്ചയിക്കാം; പരിധി കവിഞ്ഞാൽ മുന്നറിയിപ്പോ ബ്ലോക്കോ കാണിക്കും.
- **Bill-Wise Aging & Statement PDF (`0–30`, `31–60`, `61–90+` Days):**
  - ആരിൽ നിന്നൊക്കെ എത്ര ദിവസമായി പണം വരാനുണ്ടെന്നും, സപ്ലയർമാർക്ക് നൽകാനുള്ള പഴയ ബില്ലുകളും കൃത്യമായി കാണാം.
  - **Customer / Supplier Ledger Statement A4 PDF + One-Tap WhatsApp Due Reminder** (UPI വിവരങ്ങളോടെ).

---

### Phase 8: Team Governance, Role-Based Staff Logins (RBAC) & Audit Security ✅ (Completed)
എന്തുകൊണ്ട്? ബിസിനസ്സ് വലുതാകുമ്പോൾ ഒന്നിലധികം സ്റ്റാഫുകൾ ആപ്പ് ഉപയോഗിക്കും. അപ്പോൾ എല്ലാവർക്കും ലാഭ-നഷ്ടക്കണക്കും ശമ്പള വിവരങ്ങളും ഡിലീറ്റ് അധികാരവും നൽകുന്നത് സുരക്ഷിതമല്ല.

- **Role-Based Access Control (`staff_roles`):**
  - **Owner / Super Admin:** സമ്പൂർണ്ണ അധികാരം, Settings, Bin Permanent Delete, ലാഭം & ശമ്പളം.
  - **Accountant:** Cash & Bank, Purchases, GST Reports, Balance Sheet, Payroll (പ്രോഡക്റ്റ്/ടെംപ്ലേറ്റ് ഡിലീറ്റ് പരിമിതി).
  - **Sales & CRM Staff:** New Order, Quotations, Orders CRM, Customers, WhatsApp (P&L, Bank Balance, Payroll എന്നിവ മറയ്ക്കും).
  - **Warehouse & Production Staff:** Raw Materials, BOM & Production Batches, Packing Slips, Pick Lists (സാമ്പത്തിക വിവരങ്ങൾ കാണില്ല).
- **Immutable Action Audit Logs (`audit_logs`):**
  - ഓർഡർ മാറ്റിയത്, ബിൽ ഡിലീറ്റ് ചെയ്തത്, ശമ്പളം Paid ആക്കിയത്, സ്റ്റോക്ക്/ക്വട്ടേഷൻ തിരുത്തിയത് തുടങ്ങിയവ **ആര്, എപ്പോൾ, സമ്മറി** സഹിതം ഓഡിറ്റ് ലോഗായി സൂക്ഷിക്കും.
- **GST Financial Period Lock:**
  - GSTR-1/3B ഫയൽ ചെയ്തു കഴിഞ്ഞ മാസങ്ങൾ **Lock** ചെയ്താൽ പിന്നീട് ആ മാസത്തെ പഴയ ബില്ലുകളിൽ അബദ്ധത്തിൽ മാറ്റം വരുത്തുന്നത് തടയും.

---

### Phase 9: Executive Analytics, Batch Expiry / Reorder Alerts, E-Way Bill & Backup ✅ (Completed)
എന്തുകൊണ്ട് അവസാനം? മുഴുവൻ ഡാറ്റയും കൃത്യമായ ശേഷം, ബിസിനസ്സ് വളർത്താനുള്ള സ്മാർട്ട് തീരുമാനങ്ങൾക്കും (Decision Intelligence) ദീർഘകാല ഡാറ്റാ സുരക്ഷയ്ക്കും വേണ്ടിയാണ് അവസാന ഘട്ടം.

- **SKU Profitability & Customer Intelligence:**
  - ഓരോ ഉൽപ്പന്നത്തിനും പാക്കിനും എത്ര ലാഭം ലഭിച്ചു (`Net Sales - BOM COGS`), UPI vs COD vs Cash vs Bank വിഭജനം എന്നിവയുടെ കണക്കുകൾ.
- **FEFO Batch Expiry & Smart Reorder Suggestions:**
  - കാലാവധി അടുക്കുന്ന പ്രൊഡക്ഷൻ ബാച്ചുകളുടെ മുന്നറിയിപ്പ്; കഴിഞ്ഞ 30 ദിവസത്തെ ഉപയോഗവേഗം കണക്കാക്കി ഇനി എത്ര കിലോ റോ മെറ്റീരിയൽ വാങ്ങണം എന്ന ഓട്ടോ-സജഷൻ.
- **E-Way Bill JSON & Compliance Check:**
  - ₹50,000-ന് മുകളിലുള്ള അന്തർസംസ്ഥാന (Inter-state) ബില്ലുകൾക്ക് പോർട്ടലിൽ അപ്‌ലോഡ് ചെയ്യാവുന്ന **E-Way Bill JSON** + GSTIN/HSN വാലിഡേഷൻ.
- **Full Cloud Backup & Fiscal Year Closing Utility:**
  - ആപ്പിലെ മുഴുവൻ കളക്ഷനുകളും ഒറ്റ ക്ലിക്കിൽ **JSON Backup** ആയി ഡൗൺലോഡ്/കോപ്പി ചെയ്യാനും, സാമ്പത്തിക വർഷം (April–March) ക്ലോസിംഗ് ബാലൻസുകൾ കാണാനും സൗകര്യം.

### Phase 10: Universal Exports (.pdf/.xlsx), Barcode Labels, COD Matching, Recurring Bills & Security ✅ (Completed)
എന്തുകൊണ്ട്? ആപ്പിലെ ഓരോ വിഭാഗത്തിലെയും ഡാറ്റ **പ്രൊഫഷണൽ A4 PDF**, **Excel (.xlsx)**, **CSV**, **JSON** ഫയലുകളായി നേരിട്ട് സേവ്/ഡൗൺലോഡ് ചെയ്യാനും വാട്സാപ്പ്/ഇമെയിൽ വഴി ഷെയർ ചെയ്യാനും, കൂടാതെ ഫാക്ടറി/കൊറിയർ/അഡ്മിൻ പ്രവൃത്തികൾ ഓട്ടോമേറ്റ് ചെയ്യാനുമാണ് Phase 10.

- **Universal File Save / Download & Share Sheet (`FileExportBridge`):**
  - വെബ് ബ്രൗസറിൽ Blob download + Web Share API, ആൻഡ്രോയിഡിൽ OS ഫയൽ സേവ് ഡയലോഗ് & Share Sheet വഴി `.xlsx`, `.pdf`, `.csv`, `.json` ഫയലുകൾ നേരിട്ട് നൽകുന്നു.
  - **എല്ലാ 12 മോഡ്യൂളുകളിലും PDF & Excel:** Orders, Products, Customers & Aging, Quotations/Notes/RTO, Purchases, Raw Materials/BOM/Production, Stock Ledger, Cash & Bank Passbook, Income & Expenses, Staff Payroll, 8-Sheet CA GST Monthly Workbook, SKU Analytics & Audit Trail.
- **Product Code128 Barcode & Price Tag Stickers PDF:**
  - `ProductsScreen`-ലും `ProductionScreen`-ലും പ്രോഡക്റ്റ്/ബാച്ച് വിവരങ്ങളും MRP-യും HSN-ഉം അടങ്ങിയ **24-up (3x8)** അല്ലെങ്കിൽ **12-up (2x6)** A4 ബാർകോഡ് സ്റ്റിക്കർ PDF.
- **Product & Raw Material Bulk Excel Import + JSON Backup Restore:**
  - `.xlsx` ടെംപ്ലേറ്റ് ഡൗൺലോഡ് ചെയ്ത് എഡിറ്റ് ചെയ്ത് തിരികെ അപ്‌ലോഡ് ചെയ്യാം (`Products` & `Raw Materials`).
  - `Analytics & Backup`-ൽ **JSON Backup File** അപ്‌ലോഡ് ചെയ്ത് **Preview -> Smart Merge / Full Overwrite Restore**.
- **Courier COD Settlement CSV/XLSX Reconciliation (`OrdersScreen`):**
  - കൊറിയർ കമ്പനിയുടെ COD റെമിറ്റൻസ് CSV/Excel ഫയൽ അപ്‌ലോഡ് ചെയ്ത് AWB / Invoice / Phone വഴി മാച്ച് ചെയ്ത് പെയ്മെന്റ് `Paid (COD)` ആക്കി **1-ക്ലിക്ക് Bulk Settle** ചെയ്യാം.
- **Recurring Expense Reminders (`recurring_expenses`):**
  - വാടക, EMI, കറന്റ് ബിൽ, സബ്സ്ക്രിപ്ഷൻ എന്നിവയ്ക്ക് Monthly/Quarterly/Yearly റിമൈൻഡർ; `Dashboard`-ൽ Overdue/Due Soon ബാനർ + **1-ക്ലിക്ക് Pay & Post Voucher** (Cash/Bank & P&L-ലേക്ക് ഓട്ടോമാറ്റിക് എൻട്രി + അടുത്ത മാസത്തേക്ക് തീയതി മാറ്റൽ).
- **Firestore Role Security Rules & Staff Invite (`firestore.rules`, `firebase-blueprint.json`):**
  - `Owner`, `Accountant`, `Sales`, `Warehouse` റോളുകൾക്ക് Firestore സെർവർ-സൈഡ് ആക്സസ് നിയന്ത്രണവും (Owner-only Permanent Delete + Append-only Audit Logs), `Governance`-ൽ സ്റ്റാഫ് ഇൻവൈറ്റ് ഗൈഡും.

---

## ചെക്ക്‌ലിസ്റ്റ് (Developer Implementation Checklist)
- [x] **Phase 1:** Workspace Coming Soon sections + roadmap preview sheet
- [x] **Phase 2:** `CashAccount` & `LedgerEntry` models + `AccountingService` + `GstReportService` + `IncomeExpenseScreen` + `CashBankScreen` + `GstReportsScreen` + In-App `.md` Plan Viewer
- [x] **Phase 3:** `SupplierModel` & `PurchaseModel` + Configurable GST Modes + `PurchasesScreen` (Bills, Suppliers & Payables, ITC Register CSV) + Cash/Bank & GSTR-3B Link + `ERP, Purchase & GST Settings`
- [x] **Phase 4:** `RawMaterialModel`, `ProductBomModel`, `ProductionBatchModel`, `StockMovementModel` + `RawMaterialsScreen`, `ProductionScreen`, `StockLedgerScreen` + Purchase-to-Raw-Stock & Auto-Stock Deduction inside Order Create/Edit/Delete/Restore
- [x] **Phase 5:** `StaffModel`, `StaffAdvanceModel`, `PayrollRunModel` + `StaffPayrollScreen` + Salary Payslip PDF + Flexible Cash/Bank & P&L Link + Live Balance Sheet Tab/PDF + GSTR-1 JSON Export
- [x] **Phase 6A:** Desktop Sidebar Quick Search Bar (`Ctrl+K`, Bilingual EN/ML + Aliases, Collapsed Icon Trigger)
- [x] **Phase 6B:** Quotations/Estimates -> 1-Click Invoice + Sales/Purchase Returns (GST Credit/Debit Notes `CDNR`) + Courier RTO & COD Reconciliation
- [x] **Phase 7:** B2B Wholesale Price Tiers + Customer Credit Limits & Terms + Bill-wise Aging (`0-30/31-60/61-90+`) + Ledger Statement PDF & WhatsApp Reminders
- [x] **Phase 8:** Role-Based Permissions (RBAC Matrix UI) + Immutable Audit Trail + Closed GST Month Lock
- [x] **Phase 9:** SKU Margin & Profitability Analytics + FEFO Batch Expiry / Smart Reorder Alerts + E-Way Bill JSON + Full JSON Backup & Year-End Closing
- [x] **Phase 10:** Universal `.pdf`/`.xlsx` Exports via `FileExportBridge` + Code128 Barcode Sticker PDF + Bulk Excel Import & JSON Restore + Courier COD CSV Reconciliation + Recurring Expenses (`recurring_expenses`) + Role-Based `firestore.rules` & `firebase-blueprint.json`


