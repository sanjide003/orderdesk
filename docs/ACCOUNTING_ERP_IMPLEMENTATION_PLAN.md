# OrderDesk Full Business Suite: സമ്പൂർണ്ണ അക്കൗണ്ടിംഗ്, മാനുഫാക്ചറിംഗ്, സ്റ്റാഫ് പേറോൾ & റെഗുലർ GST ഫയലിംഗ് മാസ്റ്റർ പ്ലാൻ

> **ലക്ഷ്യം (Goal):** മറ്റു പ്രീമിയം അക്കൗണ്ടിംഗ് സോഫ്റ്റ്‌വെയറുകൾ (Tally, Zoho Books മുതലായവ) ഉപയോഗിക്കാതെ തന്നെ OrderDesk ആപ്പിലൂടെ കമ്പനിയുടെ സമ്പൂർണ്ണ വരവ്-ചെലവ് അക്കൗണ്ടിംഗ്, അസംസ്കൃത വസ്തുക്കൾ, ബാച്ച് മാനുഫാക്ചറിംഗ്, സ്റ്റോക്ക്, സ്റ്റാഫ് ഹാജർ & ശമ്പളം, റെഗുലർ GST ഫയലിംഗ് (GSTR-1, GSTR-3B, ITC) എന്നിവയെല്ലാം നിയന്ത്രിക്കുക.

---

## നടപ്പിലാക്കൽ നിലവാരം (Current Rollout Status)

| ഘട്ടം (Phase) | വിഭാഗം (Module) | നില (Status) |
| :--- | :--- | :--- |
| **Phase 1** | Workspace Roadmap & Coming Soon Preview Tiles | ✅ **Completed** |
| **Phase 2** | Income & Expense Ledger, Cash & Bank Accounts, Live P&L & GSTR-1 Sales | ✅ **Completed** |
| **Phase 3** | Suppliers, Purchase Bills, Accounts Payable, GST ITC & ERP Settings | ✅ **Completed (Live Now)** |
| **Phase 4** | Raw Materials, BOM Recipes, Batch Production & Auto-Stock Deduction | ⏳ **Next Step** |
| **Phase 5** | Staff Attendance, Advances, Payroll & Complete GSTR-3B / Balance Sheet | ⏳ **Planned** |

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

### Phase 3: Suppliers, Purchase Bills, GST ITC & ERP Settings ✅ (Completed — Live Now)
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

### Phase 4: Raw Materials, BOM Recipes, Manufacturing Batches & Auto-Stock ⏳ (Next Step)
എന്തുകൊണ്ട് മൂന്നാമത്? Phase 3 വഴി പർച്ചേസ് ബില്ലുകൾ വരുന്നതോടെ റോ മെറ്റീരിയൽ സ്റ്റോക്കും വിലയും തനിയെ അപ്ഡേറ്റ് ആകും. അതിന് മുകളിൽ മാനുഫാക്ചറിംഗ് ബാച്ചുകളും ഓട്ടോ-സ്റ്റോക്ക് കുറയ്ക്കലും കെട്ടിപ്പടുക്കാം.

#### 4.1 Data Models & Firestore Collections
- **`raw_materials`**:
  - `id`, `name`, `sku`, `unit` (`kg`, `g`, `litre`, `ml`, `pcs`), `currentStock`, `minStockAlert`, `weightedAvgCost`, `hsnCode`, `gstPercent`
- **`product_boms` (Bill of Materials / Recipe per Pack)**:
  - `productId`, `packLabel`, `yieldQty` (സാധാരണ `1` pack)
  - `ingredients`: `[ { rawMaterialId, name, qtyRequired, unit } ]` (ഉദാ: 500g അച്ചാർ പാക്കിന്: Fish 400g + Oil 100ml + Chilli 40g + 1 Jar + 1 Label)
  - `overheadCostPerPack` (ഗ്യാസ്/ലേബർ/പവർ എസ്റ്റിമേറ്റ്)
- **`production_batches`**:
  - `id`, `batchNumber`, `date`, `productId`, `productName`, `packLabel`, `plannedQty`, `producedQty`, `wastageQty`, `rawCostTotal`, `overheadCostTotal`, `unitCogs`, `notes`
- **`stock_movements`**:
  - `id`, `itemType` (`raw` | `finished`), `itemId`, `packLabel`, `direction` (`IN` | `OUT`), `qty`, `unitCost`, `sourceType` (`purchase` | `batch` | `order_sale` | `promo_sample` | `adjustment`), `sourceId`, `date`

#### 4.2 പ്രധാന കണക്കുകൂട്ടലുകളും ഓട്ടോമേഷനും
- **Weighted Average Raw Cost:** `((Old Stock * Old Avg Cost) + (New Purchase Qty * New Rate)) / (Old Stock + New Purchase Qty)`
- **Batch Completion Action:** ബാച്ച് സേവ് ചെയ്യുമ്പോൾ:
  1. BOM അനുസരിച്ച് ഓരോ റോ മെറ്റീരിയലിന്റെയും `currentStock` കുറയ്ക്കുന്നു (`stock_movements` OUT).
  2. പൂർത്തിയായ പായ്ക്കുകൾ Product Pack-ന്റെ `finishedStock` ലേക്ക് കൂട്ടുന്നു (`stock_movements` IN).
  3. ആ ബാച്ചിന്റെ `unitCogs` = `(Raw Material Cost + Overhead) / Produced Qty` ആയി സേവ് ചെയ്യുന്നു.
- **Auto-Stock Deduction on Orders & Promotions:**
  - `NewOrderScreen` / `OrdersScreen`-ൽ ഓർഡർ കൺഫേം/ഡിസ്പാച്ച് ചെയ്യുമ്പോൾ ഫിനിഷ്ഡ് സ്റ്റോക്കിൽ നിന്ന് എണ്ണം ഓട്ടോമാറ്റിക്കായി കുറയുന്നു.
  - `isPromotional == true` ഓർഡറുകൾക്ക് സ്റ്റോക്ക് കുറയുകയും, `Qty * unitCogs` തുക P&L-ൽ **"Promotional Sample Cost"** ആയി കാണിക്കുകയും ചെയ്യും.

---

### Phase 5: Staff Attendance, Advances, Payroll & Complete Regular GST Filing ⏳
എന്തുകൊണ്ട് അവസാനം? കമ്പനിയുടെ മുഴുവൻ സ്റ്റാഫ് ശമ്പളവും (Payroll) + സെയിൽസ് Output GST (Phase 2) + പർച്ചേസ് Input ITC (Phase 3) + നിർമ്മാണ ചെലവ് COGS (Phase 4) എന്നിവയും ഒത്തുചേരുന്നതോടെ സമ്പൂർണ്ണ **Profit & Loss**, **Balance Sheet**, **GSTR-3B Net Tax Filing Pack** എന്നിവ 100% കൃത്യതയോടെ ലഭിക്കും.

#### 5.1 Staff & Payroll Collections
- **`staff`**: `id`, `name`, `phone`, `role`, `salaryType` (`monthly` | `daily`), `baseSalary`, `joiningDate`, `upiOrBank`, `active`
- **`attendance`**: `id` (`YYYY-MM-DD_staffId`), `date`, `staffId`, `status` (`present` | `half_day` | `absent` | `paid_leave`), `overtimeHours`, `overtimePay`
- **`staff_advances`**: `id`, `staffId`, `date`, `amount`, `type` (`given` | `recovered`), `accountId`, `notes`
- **`payroll_runs`**: `id` (`YYYY-MM_staffId`), `monthKey`, `staffId`, `presentDays`, `halfDays`, `payableDays`, `grossSalary`, `overtimePay`, `advanceDeducted`, `netPayable`, `status` (`draft` | `paid`), `paidAt`, `accountId`

#### 5.2 Complete GST Filing & Financial Statements
- **GSTR-3B Monthly Computation:**
  - Table 3.1: Outward Taxable Supplies & Output Tax (`CGST`, `SGST`, `IGST`)
  - Table 4: Eligible Input Tax Credit (`ITC` from Phase 3 Purchases & GST Expenses)
  - Net Tax Payable = `Output GST - Eligible ITC` (IGST/CGST/SGST set-off rules പ്രകാരം)
- **Exports:** GSTR-1 JSON, HSN Summary CSV, GSTR-3B Worksheet PDF, Profit & Loss A4 PDF, Balance Sheet Summary PDF, Salary Payslip PDF (WhatsApp-ൽ ഷെയർ ചെയ്യാം).

---

## ചെക്ക്‌ലിസ്റ്റ് (Developer Implementation Checklist)
- [x] **Phase 1:** Workspace Coming Soon sections + roadmap preview sheet
- [x] **Phase 2:** `CashAccount` & `LedgerEntry` models + `AccountingService` + `GstReportService` + `IncomeExpenseScreen` + `CashBankScreen` + `GstReportsScreen` + In-App `.md` Plan Viewer
- [x] **Phase 3:** `SupplierModel` & `PurchaseModel` + Configurable GST Modes + `PurchasesScreen` (Bills, Suppliers & Payables, ITC Register CSV) + Cash/Bank & GSTR-3B Link + `ERP, Purchase & GST Settings`
- [ ] **Phase 4:** `RawMaterialModel`, `ProductBom`, `ProductionBatch` + Auto-Stock Deduction inside Order Create/Edit/Delete
- [ ] **Phase 5:** `StaffModel`, `Attendance`, `PayrollRun` + Accounts Expense Link + Full Balance Sheet & JSON/Excel Export
