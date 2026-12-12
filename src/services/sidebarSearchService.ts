const BILINGUAL_ALIASES: Record<string, string[]> = {
  home: ['home', 'dashboard', 'overview', 'kpi', 'ഹോം', 'ഡാഷ്ബോർഡ്'],
  new_order: ['new order', 'take order', 'cart', 'calculator', 'sale', 'create order', 'promo', 'ഓർഡർ', 'പുതിയ ഓർഡർ'],
  orders: ['orders', 'crm', 'dispatch', 'tracking', 'status', 'pending', 'ലിസ്റ്റ്', 'ഓർഡർ', 'ഡിസ്പാച്ച്'],
  bills: ['bills', 'print', 'invoice', 'tax invoice', 'packing slip', 'pick list', 'pdf', 'a4', 'ബിൽ', 'പ്രിന്റ്', 'ഇൻവോയ്സ്'],
  products: ['products', 'packs', 'variants', 'sku', 'barcode', 'scanner', 'hsn', 'price', 'പ്രോഡക്റ്റ്', 'ബാർകോഡ്', 'വില'],
  raw_materials: ['raw materials', 'ingredients', 'spices', 'packaging', 'stock', 'അസംസ്കൃത', 'ചേരുവ'],
  purchases: ['purchases', 'suppliers', 'vendor', 'bills', 'itc', 'payable', 'പർച്ചേസ്', 'സപ്ലയർ'],
  production: ['production', 'batch', 'bom', 'recipe', 'manufacturing', 'cogs', 'ഉൽപ്പാദനം', 'ബാച്ച്'],
  stock_ledger: ['stock ledger', 'inventory', 'valuation', 'finished goods', 'movement', 'സ്റ്റോക്ക്', 'ലെഡ്ജർ'],
  income_expense: ['income', 'expense', 'voucher', 'ledger', 'spending', 'വരവ്', 'ചെലവ്'],
  cash_bank: ['cash', 'bank', 'upi', 'passbook', 'contra', 'transfer', 'balance', 'ക്യാഷ്', 'ബാങ്ക്'],
  staff_payroll: ['staff', 'payroll', 'salary', 'advance', 'payslip', 'overtime', 'employee', 'സ്റ്റാഫ്', 'ശമ്പളം', 'അഡ്വാൻസ്'],
  gst_reports: ['gst', 'gstr1', 'gstr-1', 'gstr3b', 'gstr-3b', 'p&l', 'pnl', 'profit', 'loss', 'balance sheet', 'json', 'tax', 'ജിഎസ്ടി', 'ലാഭനഷ്ടം', 'ബാലൻസ് ഷീറ്റ്'],
  customers: ['customers', 'buyers', 'excel', 'import', 'receivables', 'കസ്റ്റമർ', 'ഉപഭോക്താവ്'],
  templates: ['templates', 'whatsapp', 'wa', 'message', 'manglish', 'ടെംപ്ലേറ്റ്', 'വാട്സാപ്പ്'],
  bulk_whatsapp: ['bulk', 'whatsapp', 'wa', 'broadcast', 'campaign', 'queue', 'ബൾക്ക്', 'വാട്സാപ്പ്'],
  message_logs: ['message logs', 'history', 'whatsapp', 'wa', 'sent', 'ഹിസ്റ്ററി', 'മെസ്സേജ്'],
  erp_plan: ['app guide', 'guide', 'help', 'manual', 'features', 'tabs', 'malayalam', 'erp plan', 'roadmap', 'ഗൈഡ്', 'ആപ്പ് ഗൈഡ്', 'സഹായം', 'ഫീച്ചറുകൾ'],
  settings: ['settings', 'business profile', 'gstin', 'delivery', 'language', 'theme', 'color', 'സെറ്റിംഗ്സ്', 'പ്രൊഫൈൽ', 'ഭാഷ'],
  bin: ['bin', 'recycle bin', 'trash', 'restore', 'deleted', 'ബിൻ', 'ഡിലീറ്റ്'],
  quotations_returns: ['quotations', 'quotes', 'estimate', 'returns', 'credit note', 'debit note', 'rto', 'cod', 'remittance', 'ക്വട്ടേഷൻ', 'റിട്ടേൺ', 'ക്രെഡിറ്റ് നോട്ട്', 'ഡെബിറ്റ് നോട്ട്'],
  governance: ['governance', 'roles', 'rbac', 'permissions', 'staff access', 'audit', 'audit log', 'period lock', 'lock month', 'credit limit', 'business units', 'branches', 'outlets', 'retail', 'wholesale', 'distributor', 'production unit', 'റോൾ', 'ഓഡിറ്റ്', 'ലോക്ക്', 'യൂണിറ്റ്', 'ഷോപ്പ്', 'ബ്രാഞ്ച്'],
  analytics_backup: ['analytics', 'sku margin', 'profitability', 'expiry', 'fefo', 'reorder', 'eway', 'e-way bill', 'gstin', 'backup', 'json export', 'year closing', 'അനലിറ്റിക്സ്', 'എക്സ്പയറി', 'ബാക്കപ്പ്', 'ഇ-വേ ബിൽ'],
  mobile_pos: ['mobile pos', 'pos', 'counter', 'quick bill', 'thermal', 'bluetooth printer', 'barcode scan', '58mm', '80mm', 'cash register', 'upi', 'പൊസ്', 'തെർമൽ', 'ബാർകോഡ്', 'ബില്ലിംഗ്'],
  payment_in: ['payment in', 'payment-in', 'receipt', 'collect', 'customer payment', 'bill settlement', 'പേയ്മെന്റ് ഇൻ', 'രസീത്'],
  sale_return: ['sale return', 'credit note', 'return', 'refund', 'സെയിൽ റിട്ടേൺ', 'ക്രെഡിറ്റ് നോട്ട്'],
  proforma_invoice: ['proforma', 'proforma invoice', 'pi', 'പ്രോഫോമ'],
  sale_order: ['sale order', 'sales order', 'so', 'സെയിൽ ഓർഡർ'],
  delivery_challan: ['delivery challan', 'challan', 'dc', 'dispatch note', 'ചലാൻ', 'ഡെലിവറി ചലാൻ'],
  customer_ledger: ['customer ledger', 'party ledger', 'statement', 'receivable statement', 'കസ്റ്റമർ ലെഡ്ജർ'],
  purchase_order: ['purchase order', 'po', 'vendor order', 'പർച്ചേസ് ഓർഡർ'],
  payment_out: ['payment out', 'payment-out', 'payment advice', 'supplier payment', 'പേയ്മെന്റ് ഔട്ട്'],
  purchase_return: ['purchase return', 'debit note', 'vendor return', 'പർച്ചേസ് റിട്ടേൺ', 'ഡെബിറ്റ് നോട്ട്'],
  supplier_ledger: ['supplier ledger', 'vendor ledger', 'payable statement', 'സപ്ലയർ ലെഡ്ജർ'],
  branch_transfers: ['branch stock', 'branch transfers', 'stock transfer', 'inter branch', 'dispatch', 'production queue', 'replenishment', 'stn', 'prq', 'outlet stock', 'ബ്രാഞ്ച് സ്റ്റോക്ക്', 'സ്റ്റോക്ക് ട്രാൻസ്ഫർ', 'ഔട്ട്‌ലെറ്റ് സ്റ്റോക്ക്'],
  routes_commissions: ['routes', 'delivery route', 'beat', 'salesman', 'commission', 'route collection', 'handover', 'payroll commission', 'റൂട്ട്', 'കമ്മീഷൻ', 'സെയിൽസ്‌മാൻ'],
};

export function sidebarSearchMatches(params: {
  query: string;
  keyId: string;
  label: string;
  categoryTitle?: string;
}): boolean {
  const normalizedQuery = params.query.trim().toLowerCase();
  if (!normalizedQuery) return true;
  const tokens = normalizedQuery.split(/\s+/).filter(Boolean);
  if (tokens.length === 0) return true;
  const aliases = BILINGUAL_ALIASES[params.keyId] ?? [];
  const haystack = [
    params.label.toLowerCase(),
    params.keyId.toLowerCase().replace(/_/g, ' '),
    (params.categoryTitle || '').toLowerCase(),
    ...aliases.map((a) => a.toLowerCase()),
  ].join(' ');
  return tokens.every((tok) => haystack.includes(tok));
}
