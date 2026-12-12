# OrderDesk — Smart WhatsApp Reply, GST Billing & Operations ERP

React 19 + TypeScript + Vite + Tailwind CSS v4 rewrite of the OrderDesk ERP/CRM platform.

## Key Capabilities
- **Multi-Unit ERP & Outlet Portal**: Separate unit stock (Production HQ, Retail Outlets, Wholesale, Distributors) with branch transfers, replenishment requests, and centralized accounts.
- **Billing, POS & Commercial PDFs**: Counter POS with USB/camera barcode scan, Bluetooth ESC/POS thermal receipt printing, dynamic UPI QR & UTR verification, and commercial A4 PDF invoices (color logo/signature with PNG transparency preservation, right-aligned document header, aligned subtotal quantity, color UPI payment badges, and last-page bank/QR/terms footer).
- **Manufacturing & Inventory**: Raw materials inventory with weighted average cost, BOM recipes, batch production costing, expiry alerts, and complete IN/OUT stock valuation ledger.
- **GST & Financial Accounting**: Income/Expense/Recurring vouchers, Cash & Bank passbooks, Staff Payroll with salesman commissions, P&L, GSTR-1 (CSV & Portal JSON), GSTR-3B ITC, Balance Sheet, Party Ledgers, and full JSON backup/restore.
- **Bilingual CRM**: English & Malayalam (`EN / ML`) UI and customizable WhatsApp stage reply templates.

## Scripts
- `npm run dev` — Run Vite dev server on port `3000`
- `npm run lint` — TypeScript check (`tsc --noEmit`)
- `npm run build` — Production build to `dist/`
