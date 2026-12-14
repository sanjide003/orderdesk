export interface CustomProfileField {
  key: string;
  label: string;
  value: string;
}

export type VoucherTypeKey =
  | 'sale_invoice'
  | 'mobile_pos'
  | 'quotation'
  | 'proforma'
  | 'sale_order'
  | 'delivery_challan'
  | 'payment_in'
  | 'credit_note'
  | 'purchase_order'
  | 'purchase_bill'
  | 'payment_out'
  | 'debit_note'
  | 'stock_transfer'
  | 'production_request';

export interface DocumentSeriesConfig {
  prefix: string;
  nextNumber: number;
  padding: number;
  includeFy: boolean;
  includeDate: boolean;
}

export const DEFAULT_INVOICE_TERMS = [
  '1. Goods once sold will not be taken back or exchanged.',
  '2. All disputes are subject to local jurisdiction only.',
];

export const VOUCHER_TYPE_LABELS: Record<VoucherTypeKey, string> = {
  sale_invoice: 'Tax Invoice / Sale Bill',
  mobile_pos: 'Mobile POS Receipt',
  quotation: 'Quotation / Estimate',
  proforma: 'Proforma Invoice',
  sale_order: 'Sale Order',
  delivery_challan: 'Delivery Challan',
  payment_in: 'Payment-In Receipt',
  credit_note: 'Credit Note (Sale Return)',
  purchase_order: 'Purchase Order',
  purchase_bill: 'Purchase Bill',
  payment_out: 'Payment-Out Voucher',
  debit_note: 'Debit Note (Purchase Return)',
  stock_transfer: 'Stock Transfer Note',
  production_request: 'Production Request',
};

export const VOUCHER_SERIES_DEFAULTS: Record<VoucherTypeKey, DocumentSeriesConfig> = {
  sale_invoice: { prefix: 'INV', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  mobile_pos: { prefix: 'POS', nextNumber: 1, padding: 3, includeFy: false, includeDate: false },
  quotation: { prefix: 'QT', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  proforma: { prefix: 'PI', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  sale_order: { prefix: 'SO', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  delivery_challan: { prefix: 'DC', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  payment_in: { prefix: 'PAY-IN', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  credit_note: { prefix: 'CN', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  purchase_order: { prefix: 'PO', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  purchase_bill: { prefix: 'PB', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  payment_out: { prefix: 'PAY-OUT', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  debit_note: { prefix: 'DN', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  stock_transfer: { prefix: 'STN', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
  production_request: { prefix: 'PRQ', nextNumber: 1, padding: 3, includeFy: true, includeDate: false },
};

export function indianFyCode(date: Date = new Date()): string {
  const startYear = date.getMonth() >= 3 ? date.getFullYear() : date.getFullYear() - 1;
  const endYear = startYear + 1;
  return `${String(startYear % 100).padStart(2, '0')}-${String(endYear % 100).padStart(2, '0')}`;
}

export function formatDocumentSeriesNumber(
  cfg: DocumentSeriesConfig,
  date: Date = new Date(),
  overrideNumber?: number,
): string {
  const num = overrideNumber ?? cfg.nextNumber;
  const pad = Math.max(1, Math.min(6, cfg.padding || 3));
  const padded = String(num).padStart(pad, '0');
  const p = (cfg.prefix || 'DOC').trim();
  const datePart = `${date.getFullYear()}${String(date.getMonth() + 1).padStart(2, '0')}${String(
    date.getDate(),
  ).padStart(2, '0')}`;
  if (cfg.includeFy && cfg.includeDate) {
    return `${p}/${indianFyCode(date)}/${datePart}/${padded}`;
  }
  if (cfg.includeFy) {
    return `${p}/${indianFyCode(date)}/${padded}`;
  }
  if (cfg.includeDate) {
    return `${p}-${datePart}-${padded}`;
  }
  return `${p}-${padded}`;
}

export interface BusinessProfile {
  brandName: string;
  tagline: string;
  phone: string;
  businessEmail: string;
  website: string;
  instagramHandle: string;
  instagramUrl: string;
  reviewUrl: string;
  apkDownloadUrl: string;
  courierName: string;
  trackingUrl: string;
  paymentBankLabel: string;
  bankAccountName: string;
  bankIfscCode: string;
  bankAccountNumber: string;
  bankNameBranch: string;
  defaultDueDays: number;
  invoiceTerms: string;
  signatureBase64: string;
  logoBase64: string;
  paymentQrBase64: string;
  whatsappMediaUrls: Record<string, string>;
  upiId: string;
  upiPayeeName: string;
  showPaymentQrOnBills: boolean;
  upiGatewayUrl: string;
  upiMerchantId: string;
  upiVerifyMode: 'manual_utr' | 'webhook';
  thermalPrinterName: string;
  thermalPrinterAddress: string;
  thermalPaperWidthMm: number;
  autoPrintThermalAfterPos: boolean;
  legalName: string;
  gstin: string;
  panNumber: string;
  businessState: string;
  businessStateCode: string;
  businessAddress: string;
  businessPincode: string;
  invoicePrefix: string;
  nextInvoiceNumber: number;
  gstRegime: 'regular' | 'composition';
  appLanguage: 'en' | 'ml';
  primaryColorHex: number;
  autoDeductStockOnConfirm: boolean;
  autoLinkPurchaseToCashBank: boolean;
  autoIncludePurchaseItcInGstr3b: boolean;
  lockedUntilDate: Date | null;
  pinnedTabs: string[];
  documentSeries: Record<VoucherTypeKey, DocumentSeriesConfig>;
  customFields: CustomProfileField[];
}

export function createDefaultBusinessProfile(
  overrides: Partial<BusinessProfile> = {},
): BusinessProfile {
  const seriesCopy: Record<VoucherTypeKey, DocumentSeriesConfig> = {
    sale_invoice: { ...VOUCHER_SERIES_DEFAULTS.sale_invoice },
    mobile_pos: { ...VOUCHER_SERIES_DEFAULTS.mobile_pos },
    quotation: { ...VOUCHER_SERIES_DEFAULTS.quotation },
    proforma: { ...VOUCHER_SERIES_DEFAULTS.proforma },
    sale_order: { ...VOUCHER_SERIES_DEFAULTS.sale_order },
    delivery_challan: { ...VOUCHER_SERIES_DEFAULTS.delivery_challan },
    payment_in: { ...VOUCHER_SERIES_DEFAULTS.payment_in },
    credit_note: { ...VOUCHER_SERIES_DEFAULTS.credit_note },
    purchase_order: { ...VOUCHER_SERIES_DEFAULTS.purchase_order },
    purchase_bill: { ...VOUCHER_SERIES_DEFAULTS.purchase_bill },
    payment_out: { ...VOUCHER_SERIES_DEFAULTS.payment_out },
    debit_note: { ...VOUCHER_SERIES_DEFAULTS.debit_note },
    stock_transfer: { ...VOUCHER_SERIES_DEFAULTS.stock_transfer },
    production_request: { ...VOUCHER_SERIES_DEFAULTS.production_request },
  };
  return {
    brandName: 'Lakfa Foods',
    tagline: 'The Tasty Secrets of Lakshadweep',
    phone: '+91 79073 45458',
    businessEmail: '',
    website: 'www.lakfafoods.com',
    instagramHandle: '@lakfaofficial',
    instagramUrl: 'https://instagram.com/lakfaofficial',
    reviewUrl: 'https://share.google/DgU5VLlj9bS9n8DCb',
    apkDownloadUrl: '',
    courierName: 'DTDC Courier',
    trackingUrl: 'https://www.dtdc.com/track-your-shipment/',
    paymentBankLabel: 'HDFC Bank QR Code',
    bankAccountName: '',
    bankIfscCode: '',
    bankAccountNumber: '',
    bankNameBranch: '',
    defaultDueDays: 7,
    invoiceTerms: '',
    signatureBase64: '',
    logoBase64: '',
    paymentQrBase64: '',
    whatsappMediaUrls: {},
    upiId: '',
    upiPayeeName: '',
    showPaymentQrOnBills: true,
    upiGatewayUrl: '',
    upiMerchantId: '',
    upiVerifyMode: 'manual_utr',
    thermalPrinterName: '',
    thermalPrinterAddress: '',
    thermalPaperWidthMm: 80,
    autoPrintThermalAfterPos: false,
    legalName: '',
    gstin: '',
    panNumber: '',
    businessState: 'Kerala',
    businessStateCode: '32',
    businessAddress: '',
    businessPincode: '',
    invoicePrefix: 'INV',
    nextInvoiceNumber: 1,
    gstRegime: 'regular',
    appLanguage: 'en',
    primaryColorHex: 0xff0f766e,
    autoDeductStockOnConfirm: true,
    autoLinkPurchaseToCashBank: true,
    autoIncludePurchaseItcInGstr3b: true,
    lockedUntilDate: null,
    pinnedTabs: ['mobile_pos', 'new_order', 'orders', 'bills', 'cash_bank'],
    documentSeries: seriesCopy,
    customFields: [
      { key: 'origin_island', label: 'Origin Island', value: 'Chetlat Island, Lakshadweep' },
    ],
    ...overrides,
  };
}

export function isNativeCapacitorApp(): boolean {
  if (typeof window === 'undefined') return false;
  const cap = (window as unknown as { Capacitor?: { isNativePlatform?: () => boolean } }).Capacitor;
  return Boolean(cap?.isNativePlatform?.());
}

export function resolveApkDownloadUrl(
  profile?: Pick<BusinessProfile, 'apkDownloadUrl'> | null,
): string {
  const custom = profile?.apkDownloadUrl?.trim();
  if (custom) return custom;
  const envUrl = import.meta.env.VITE_APK_DOWNLOAD_URL?.trim();
  if (envUrl) return envUrl;
  const repo = import.meta.env.VITE_GITHUB_REPO?.trim();
  if (repo) {
    return `https://github.com/${repo}/releases/download/latest/OrderDesk-latest.apk`;
  }
  if (typeof window !== 'undefined' && window.location.hostname.endsWith('.github.io')) {
    const owner = window.location.hostname.split('.')[0];
    const repoSeg = window.location.pathname.split('/').filter(Boolean)[0];
    if (owner && repoSeg) {
      return `https://github.com/${owner}/${repoSeg}/releases/download/latest/OrderDesk-latest.apk`;
    }
    if (owner) {
      return `https://github.com/${owner}/${owner}.github.io/releases/download/latest/OrderDesk-latest.apk`;
    }
  }
  return 'https://github.com/sanjide003/orderdesk/releases/download/latest/OrderDesk-latest.apk';
}

export const APP_VERSION = (import.meta.env.VITE_APP_VERSION || '').trim() || '4.1.0';
export const APP_BUILD_NUMBER = Number(import.meta.env.VITE_APP_BUILD_NUMBER) || 1100;

export function resolveGithubRepoSlug(
  profile?: Pick<BusinessProfile, 'apkDownloadUrl'> | null,
): string {
  const custom = profile?.apkDownloadUrl?.trim() || '';
  const customMatch = custom.match(/github\.com\/([^/]+\/[^/]+)/i);
  if (customMatch?.[1]) return customMatch[1];
  const envRepo = import.meta.env.VITE_GITHUB_REPO?.trim();
  if (envRepo && envRepo.includes('/')) return envRepo;
  return 'sanjide003/orderdesk';
}

function compareSemver(a: string, b: string): number {
  const pa = a.replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  const pb = b.replace(/^v/i, '').split('.').map((n) => parseInt(n, 10) || 0);
  const len = Math.max(pa.length, pb.length);
  for (let i = 0; i < len; i++) {
    const diff = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (diff !== 0) return diff;
  }
  return 0;
}

export interface AppUpdateCheckResult {
  currentVersion: string;
  currentBuild: number;
  latestVersion: string;
  latestBuild: number;
  apkUrl: string;
  hasUpdate: boolean;
  publishedAt?: string;
}

export async function checkLatestAppRelease(
  profile?: Pick<BusinessProfile, 'apkDownloadUrl'> | null,
): Promise<AppUpdateCheckResult> {
  const repoSlug = resolveGithubRepoSlug(profile);
  const apiUrl = `https://api.github.com/repos/${repoSlug}/releases/tags/latest`;
  const res = await fetch(apiUrl, { cache: 'no-store' });
  if (!res.ok) {
    throw new Error(`Release check failed (${res.status})`);
  }
  const data = (await res.json()) as {
    name?: string;
    body?: string;
    published_at?: string;
    assets?: Array<{ name?: string; browser_download_url?: string }>;
  };

  const haystack = `${data.name || ''}\n${data.body || ''}`;
  const verMatch = haystack.match(/(?:v|version[:\s]+)(\d+\.\d+\.\d+)/i);
  const buildMatch = haystack.match(/(?:Build\s*|buildNumber[:\s]+)(\d+)/i);

  const apkAsset =
    data.assets?.find((a) => (a.name || '').toLowerCase() === 'orderdesk-latest.apk') ||
    data.assets?.find((a) => (a.name || '').toLowerCase().endsWith('.apk'));

  const latestVersion = verMatch?.[1] || APP_VERSION;
  const latestBuild = buildMatch?.[1] ? parseInt(buildMatch[1], 10) : APP_BUILD_NUMBER;
  const apkUrl = apkAsset?.browser_download_url || resolveApkDownloadUrl(profile);

  const hasUpdate =
    latestBuild > APP_BUILD_NUMBER || compareSemver(latestVersion, APP_VERSION) > 0;

  return {
    currentVersion: APP_VERSION,
    currentBuild: APP_BUILD_NUMBER,
    latestVersion,
    latestBuild,
    apkUrl,
    hasUpdate,
    publishedAt: data.published_at,
  };
}

export function buildProfileUpiUri(
  profile: BusinessProfile,
  opts?: { amount?: number | null; note?: string; trRef?: string },
): string {
  const vpa = profile.upiId.trim();
  if (!vpa || !vpa.includes('@')) return '';
  const pn = (
    profile.upiPayeeName.trim() ||
    profile.brandName.trim() ||
    profile.legalName.trim() ||
    'Merchant'
  ).trim();
  const params = new URLSearchParams();
  params.set('pa', vpa);
  params.set('pn', pn);
  params.set('cu', 'INR');
  if (opts?.amount && opts.amount > 0) {
    params.set('am', opts.amount.toFixed(2));
  }
  if (opts?.note && opts.note.trim()) {
    params.set('tn', opts.note.trim());
  }
  if (opts?.trRef && opts.trRef.trim()) {
    const clean = opts.trRef.trim().replace(/[^A-Za-z0-9]/g, '');
    if (clean) params.set('tr', clean);
  }
  return `upi://pay?${params.toString()}`;
}

export function getEffectiveDueDate(profile: BusinessProfile, invoiceDate: Date): Date {
  const days = profile.defaultDueDays < 0 ? 0 : profile.defaultDueDays;
  const d = new Date(invoiceDate.getTime());
  d.setDate(d.getDate() + days);
  return d;
}

export function getParsedInvoiceTerms(profile: BusinessProfile): string[] {
  const lines = profile.invoiceTerms
    .split('\n')
    .map((e) => e.trim())
    .filter(Boolean);
  return lines.length > 0 ? lines : [...DEFAULT_INVOICE_TERMS];
}

export function toImageDataUrl(rawBase64: string): string {
  const clean = rawBase64.trim();
  if (!clean) return '';
  if (clean.startsWith('data:image/')) return clean;
  // Detect PNG vs JPEG magic base64 prefix
  const mime = clean.startsWith('iVBORw0') ? 'image/png' : 'image/jpeg';
  return `data:${mime};base64,${clean}`;
}

export function colorIntToHexCss(colorHex: number): string {
  const rgb = colorHex & 0x00ffffff;
  return `#${rgb.toString(16).padStart(6, '0')}`;
}

export function normalizePhoneDigits(phone: string): string {
  const digits = (phone || '').replace(/[^0-9]/g, '');
  return digits.length >= 10 ? digits.slice(-10) : digits;
}

export function phonesMatch(a: string, b: string): boolean {
  const da = (a || '').replace(/[^0-9]/g, '');
  const db = (b || '').replace(/[^0-9]/g, '');
  if (!da || !db) return false;
  if (da.length >= 10 && db.length >= 10) {
    return da.slice(-10) === db.slice(-10);
  }
  return da === db;
}

export interface ProductPack {
  label: string;
  price: number;
  wholesalePrice: number;
  distributorPrice: number;
  wholesaleMinQty: number;
  barcode: string;
  taxNote: string;
  deliveryCharge: number;
  unitCogs: number;
  finishedStock: number;
  branchStocks: Record<string, number>;
}

export function packStockForUnit(pack: ProductPack, unitId?: string): number {
  const clean = (unitId || '').trim();
  if (!clean) return pack.finishedStock;
  if (pack.branchStocks && Object.keys(pack.branchStocks).length > 0) {
    if (Object.prototype.hasOwnProperty.call(pack.branchStocks, clean)) {
      return pack.branchStocks[clean] ?? 0;
    }
    if (clean === 'unit_main') return pack.finishedStock;
    return 0;
  }
  if (clean === 'unit_main') return pack.finishedStock;
  return 0;
}

export function packPriceForChannel(
  pack: ProductPack,
  channelType: string,
  qty: number = 1,
): number {
  const c = channelType.trim().toLowerCase();
  if (c === 'distributor' && pack.distributorPrice > 0) {
    return pack.distributorPrice;
  }
  if ((c === 'wholesale' || qty >= pack.wholesaleMinQty) && pack.wholesalePrice > 0) {
    return pack.wholesalePrice;
  }
  return pack.price;
}

export interface ProductModel {
  id: string;
  name: string;
  origin: string;
  active: boolean;
  isDeleted: boolean;
  deletedAt: Date | null;
  hsnCode: string;
  gstPercent: number;
  gstInclusive: boolean;
  packs: ProductPack[];
  highlights: string[];
}

export interface CustomerModel {
  id: string;
  name: string;
  phone: string;
  address: string;
  pincode: string;
  state: string;
  gstin: string;
  creditLimit: number;
  paymentTermDays: number;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  totalOrders: number;
  totalSpent: number;
  lastOrderAt: Date | null;
  createdAt: Date;
}

export interface OrderItem {
  productId: string;
  productName: string;
  packLabel: string;
  quantity: number;
  unitPrice: number;
  deliveryPerUnit: number;
  hsnCode: string;
  gstPercent: number;
  gstInclusive: boolean;
  taxableAmount: number;
  taxAmount: number;
}

export function orderItemLineSubtotal(item: OrderItem): number {
  return item.unitPrice * item.quantity;
}

export function orderItemLineDelivery(item: OrderItem): number {
  return item.deliveryPerUnit * item.quantity;
}

export type OrderChannelType = 'direct' | 'retail' | 'wholesale' | 'distributor';
export type OrderApprovalStatus = 'approved' | 'pending_approval' | 'rejected';

export interface OrderModel {
  id: string;
  customerId: string;
  customerName: string;
  phone: string;
  address: string;
  pincode: string;
  placeOfSupply: string;
  customerGstin: string;
  isInterState: boolean;
  isPromotional: boolean;
  isRto: boolean;
  rtoLossCharge: number;
  rtoAt: Date | null;
  invoiceNumber: string;
  orderNumber: string;
  items: OrderItem[];
  packSummary: string;
  subtotal: number;
  discountPercent: number;
  discountAmount: number;
  taxableSubtotal: number;
  totalTax: number;
  exclusiveTaxAdded: number;
  deliveryCharge: number;
  totalAmount: number;
  paidAmount: number;
  paymentBreakdown: Record<string, number>;
  paymentStatus: string; // 'Unpaid' | 'Partial' | 'Paid'
  paymentMode: string; // 'UPI' | 'Bank Transfer' | 'Cash' | 'COD' | 'Split'
  upiRefId: string;
  upiTransactionUtr: string;
  upiVerifyStatus: string; // 'none' | 'pending' | 'verified' | 'failed'
  upiVerifiedAt: Date | null;
  codRemitted: boolean;
  codRemittedAt: Date | null;
  voucherAllocatedAmount: number;
  sourceDocType: string;
  sourceDocId: string;
  sourceDocNumber: string;
  unitId: string;
  unitName: string;
  channelType: OrderChannelType;
  approvalStatus: OrderApprovalStatus;
  requestedByEmail: string;
  approvedByEmail: string;
  approvedAt: Date | null;
  dueDate: Date | null;
  routeId: string;
  routeName: string;
  salesmanId: string;
  salesmanName: string;
  status: string;
  trackingId: string;
  notes: string;
  stockDeducted: boolean;
  stockDeductedUnitId: string;
  stockDeductedItems: OrderItem[];
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
  paidAt: Date | null;
  dispatchedAt: Date | null;
}

export const ORDER_STATUS_FLOW = [
  'New Inquiry',
  'Address Collected',
  'Payment Pending',
  'Paid',
  'Dispatched',
  'Delivered',
  'Review Sent',
] as const;

export const ORDER_PAYMENT_STATUS_FLOW = ['Unpaid', 'Partial', 'Paid'] as const;
export const ORDER_PAYMENT_MODES = ['UPI', 'Bank Transfer', 'Cash', 'COD', 'Split'] as const;
export const ORDER_CHANNEL_TYPES: OrderChannelType[] = [
  'direct',
  'retail',
  'wholesale',
  'distributor',
];
export const ORDER_APPROVAL_STATUSES: OrderApprovalStatus[] = [
  'approved',
  'pending_approval',
  'rejected',
];

export function isStockTriggerStatus(status: string): boolean {
  return status === 'Paid' || status === 'Dispatched' || status === 'Delivered' || status === 'Review Sent';
}

export function getOrderDisplayInvoiceNumber(o: OrderModel): string {
  return o.invoiceNumber.trim() || o.orderNumber;
}

export function getOrderEffectivePaidAmount(o: OrderModel): number {
  if (o.paymentStatus === 'Paid' && o.paidAmount <= 0) return o.totalAmount;
  if (o.paymentStatus === 'Unpaid') return 0;
  return Math.max(0, Math.min(o.totalAmount, o.paidAmount));
}

export function getOrderBalanceDue(o: OrderModel): number {
  if (o.isPromotional || o.isRto) return 0;
  const bal = o.totalAmount - getOrderEffectivePaidAmount(o);
  return bal <= 0.01 ? 0 : Math.round(bal * 100) / 100;
}

export function resolveLegacyOrderStatuses(
  rawStatus: string,
  rawPaymentStatus: string,
  rawPaidAmount: number,
  totalAmount: number,
): { status: string; paymentStatus: string; paidAmount: number } {
  const status = rawStatus.trim() || 'New Inquiry';
  let payStatus = rawPaymentStatus.trim();
  let paid = rawPaidAmount;

  if (!payStatus) {
    if (status === 'Paid' || status === 'Dispatched' || status === 'Delivered' || status === 'Review Sent') {
      payStatus = 'Paid';
    } else if (paid > 0 && totalAmount > 0 && paid < totalAmount) {
      payStatus = 'Partial';
    } else {
      payStatus = 'Unpaid';
    }
  }
  if (payStatus === 'Paid' && paid <= 0 && totalAmount > 0) {
    paid = totalAmount;
  } else if (payStatus === 'Unpaid') {
    paid = 0;
  }
  return { status, paymentStatus: payStatus, paidAmount: paid };
}

export function buildOrderPackSummary(items: OrderItem[]): string {
  return items
    .map((i) => `${i.productName} ${i.packLabel} × ${i.quantity}`)
    .join(', ');
}

export type DeliveryMode = 'per_pack' | 'cart_threshold' | 'flat_per_order';

export interface DeliveryRules {
  mode: DeliveryMode;
  flatCharge: number;
  freeThresholdAmount: number;
  belowThresholdCharge: number;
}

export interface TemplateModel {
  id: string;
  order: number;
  title: string;
  stage: string;
  productId: string;
  bodyMl: string;
  bodyEn: string;
  bodyManglish: string;
}

export function getTemplateBodyForLang(tpl: TemplateModel, lang: string): string {
  switch (lang) {
    case 'en':
      return tpl.bodyEn || tpl.bodyMl;
    case 'manglish':
      return tpl.bodyManglish || tpl.bodyEn || tpl.bodyMl;
    default:
      return tpl.bodyMl || tpl.bodyEn;
  }
}

export interface MessageLogEntry {
  id: string;
  customerName: string;
  phone: string;
  templateTitle: string;
  language: string;
  messagePreview: string;
  fullMessage: string;
  orderId: string;
  sentAt: Date;
}

export interface CashAccount {
  id: string;
  name: string;
  accountType: 'cash' | 'bank' | 'upi';
  bankName: string;
  accountNumberMasked: string;
  upiId: string;
  openingBalance: number;
  linkedPaymentModes: string[];
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export function createDefaultCashAccounts(): CashAccount[] {
  const now = new Date();
  return [
    {
      id: 'acc_cash',
      name: 'Cash Drawer (Petty Cash)',
      accountType: 'cash',
      bankName: '',
      accountNumberMasked: '',
      upiId: '',
      openingBalance: 0,
      linkedPaymentModes: ['Cash', 'COD'],
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    },
    {
      id: 'acc_bank',
      name: 'Primary Bank Account',
      accountType: 'bank',
      bankName: 'Primary Bank',
      accountNumberMasked: '',
      upiId: '',
      openingBalance: 0,
      linkedPaymentModes: ['Bank Transfer'],
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    },
    {
      id: 'acc_upi',
      name: 'Merchant UPI Wallet',
      accountType: 'upi',
      bankName: 'UPI Merchant',
      accountNumberMasked: '',
      upiId: '',
      openingBalance: 0,
      linkedPaymentModes: ['UPI'],
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    },
  ];
}

export const INCOME_CATEGORIES = [
  'Sales Extra / Shipping Recovered',
  'Commission / Referral',
  'Scrap / By-product Sale',
  'Bank Interest',
  'Owner Capital Added',
  'Other Income',
];

export const EXPENSE_CATEGORIES = [
  'Courier & Shipping (DTDC/Post)',
  'Raw Materials & Fish / Spices',
  'Glass Jars, Lids & Labels',
  'Marketing & Meta / Instagram Ads',
  'Shop / Kitchen Rent & Electricity',
  'Salary & Wages',
  'Office Supplies & Misc',
  'Tax / Bank Charges',
];

export interface LedgerEntry {
  id: string;
  type: 'income' | 'expense' | 'contra';
  category: string;
  title: string;
  amount: number;
  accountId: string;
  toAccountId: string;
  paymentMode: string;
  partyName: string;
  partyGstin: string;
  hasGstInput: boolean;
  gstAmount: number;
  referenceNo: string;
  notes: string;
  date: Date;
  recurringId: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface RecurringExpense {
  id: string;
  title: string;
  category: string;
  amount: number;
  accountId: string;
  paymentMode: string;
  dayOfMonth: number;
  hasGstInput: boolean;
  gstAmount: number;
  notes: string;
  active: boolean;
  lastPostedAt: Date | null;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export type BusinessUnitType = 'production' | 'retail' | 'wholesale' | 'distributor';

export interface BusinessUnitModel {
  id: string;
  name: string;
  code: string;
  unitType: BusinessUnitType;
  phone: string;
  address: string;
  pincode: string;
  state: string;
  gstin: string;
  managerName: string;
  managerEmail: string;
  creditLimit: number;
  paymentTermDays: number;
  commissionPercent: number;
  active: boolean;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export function channelForUnitType(unitType: string): OrderChannelType {
  switch (unitType.trim().toLowerCase()) {
    case 'retail':
      return 'retail';
    case 'wholesale':
      return 'wholesale';
    case 'distributor':
      return 'distributor';
    default:
      return 'direct';
  }
}

export function createDefaultBusinessUnits(): BusinessUnitModel[] {
  const now = new Date();
  return [
    {
      id: 'unit_main',
      name: 'Main Production & Head Office',
      code: 'HQ',
      unitType: 'production',
      phone: '',
      address: '',
      pincode: '',
      state: 'Kerala',
      gstin: '',
      managerName: '',
      managerEmail: '',
      creditLimit: 0,
      paymentTermDays: 0,
      commissionPercent: 0,
      active: true,
      isDeleted: false,
      deletedAt: null,
      createdAt: now,
    },
  ];
}

export const RAW_UNITS = ['kg', 'g', 'litre', 'ml', 'pcs', 'pack', 'box'] as const;

export interface RawMaterialModel {
  id: string;
  name: string;
  sku: string;
  unit: string;
  category: string;
  hsnCode: string;
  gstPercent: number;
  currentStock: number;
  weightedAvgCost: number;
  reorderLevel: number;
  preferredSupplierId: string;
  preferredSupplierName: string;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface BomIngredient {
  rawMaterialId: string;
  rawMaterialName: string;
  qtyRequired: number;
  unit: string;
}

export interface ProductBomModel {
  id: string;
  productId: string;
  productName: string;
  packLabel: string;
  yieldQty: number;
  overheadCostPerPack: number;
  ingredients: BomIngredient[];
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  updatedAt: Date;
}

export interface ConsumedIngredientSnapshot {
  rawMaterialId: string;
  rawMaterialName: string;
  qtyConsumedInBaseUnit: number;
  rawUnit: string;
  bomQtyEntered: number;
  bomUnit: string;
  unitCostAtBatch: number;
  totalCost: number;
}

export interface ProductionBatchModel {
  id: string;
  batchCode: string;
  productId: string;
  productName: string;
  packLabel: string;
  plannedQty: number;
  producedQty: number;
  wastageQty: number;
  rawCostTotal: number;
  overheadCostTotal: number;
  totalBatchCost: number;
  unitCogs: number;
  consumedIngredients: ConsumedIngredientSnapshot[];
  status: string; // 'Completed'
  notes: string;
  stockSynced: boolean;
  isDeleted: boolean;
  deletedAt: Date | null;
  mfgDate: Date;
  expiryDate: Date | null;
  createdAt: Date;
}

export interface StockMovementModel {
  id: string;
  itemType: 'raw' | 'finished';
  itemId: string;
  itemName: string;
  packLabel: string;
  unit: string;
  unitId: string;
  unitName: string;
  direction: 'IN' | 'OUT';
  qty: number;
  unitCost: number;
  totalValue: number;
  sourceType: string;
  sourceId: string;
  notes: string;
  date: Date;
  createdAt: Date;
}

export interface SupplierModel {
  id: string;
  name: string;
  phone: string;
  gstin: string;
  state: string;
  address: string;
  category: string;
  openingPayable: number;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface PurchaseItem {
  rawMaterialId: string;
  name: string;
  hsnCode: string;
  qty: number;
  unit: string;
  unitRate: number;
  gstPercent: number;
  taxableAmount: number;
  taxAmount: number;
  lineTotal: number;
}

export interface PurchasePayment {
  id: string;
  amount: number;
  date: Date;
  accountId: string;
  paymentMode: string;
  referenceNo: string;
  notes: string;
  voucherId: string;
}

export interface PurchaseModel {
  id: string;
  supplierId: string;
  supplierName: string;
  supplierGstin: string;
  supplierState: string;
  billNumber: string;
  billDate: Date;
  isInterState: boolean;
  isEligibleItc: boolean;
  items: PurchaseItem[];
  subtotalTaxable: number;
  cgstTotal: number;
  sgstTotal: number;
  igstTotal: number;
  otherCharges: number;
  grandTotal: number;
  paidAmount: number;
  paymentStatus: 'Unpaid' | 'Partial' | 'Paid';
  accountId: string;
  paymentMode: string;
  payments: PurchasePayment[];
  voucherAllocatedAmount: number;
  stockSynced: boolean;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export function buildPurchaseModel(p: Partial<PurchaseModel> & { items: PurchaseItem[] }): PurchaseModel {
  const r2 = (v: number) => Math.round(v * 100) / 100;
  let taxableSum = 0;
  let taxSum = 0;
  const resolvedItems: PurchaseItem[] = p.items.map((it) => {
    const t = r2(it.qty * it.unitRate);
    const tx = r2(t * (it.gstPercent / 100));
    const lt = r2(t + tx);
    taxableSum = r2(taxableSum + t);
    taxSum = r2(taxSum + tx);
    return { ...it, taxableAmount: t, taxAmount: tx, lineTotal: lt };
  });
  const isInter = Boolean(p.isInterState);
  const cgst = isInter ? 0 : r2(taxSum / 2);
  const sgst = isInter ? 0 : r2(taxSum - cgst);
  const igst = isInter ? taxSum : 0;
  const other = p.otherCharges ?? 0;
  const grand = r2(taxableSum + taxSum + other);

  const payments = p.payments ?? [];
  const voucherAlloc = p.voucherAllocatedAmount ?? 0;
  const directPaid = payments.reduce((s, pay) => s + pay.amount, 0);
  let paid = payments.length > 0 ? r2(directPaid + voucherAlloc) : p.paidAmount ?? 0;
  if (paid > grand) paid = grand;
  if (paid < 0) paid = 0;
  const payStatus: 'Unpaid' | 'Partial' | 'Paid' =
    grand > 0 && paid >= grand - 0.01 ? 'Paid' : paid > 0 ? 'Partial' : 'Unpaid';

  return {
    id: p.id ?? '',
    supplierId: p.supplierId ?? '',
    supplierName: p.supplierName ?? '',
    supplierGstin: p.supplierGstin ?? '',
    supplierState: p.supplierState ?? '',
    billNumber: p.billNumber ?? '',
    billDate: p.billDate ?? new Date(),
    isInterState: isInter,
    isEligibleItc: p.isEligibleItc ?? true,
    items: resolvedItems,
    subtotalTaxable: taxableSum,
    cgstTotal: cgst,
    sgstTotal: sgst,
    igstTotal: igst,
    otherCharges: other,
    grandTotal: grand,
    paidAmount: paid,
    paymentStatus: payStatus,
    accountId: p.accountId ?? 'acc_bank',
    paymentMode: p.paymentMode ?? 'Bank Transfer',
    payments,
    voucherAllocatedAmount: voucherAlloc,
    stockSynced: p.stockSynced ?? false,
    notes: p.notes ?? '',
    isDeleted: p.isDeleted ?? false,
    deletedAt: p.deletedAt ?? null,
    createdAt: p.createdAt ?? new Date(),
  };
}

export interface StaffModel {
  id: string;
  name: string;
  role: string;
  phone: string;
  email: string;
  salaryType: 'monthly' | 'daily';
  baseSalary: number;
  commissionPercent: number;
  assignedUnitId: string;
  assignedUnitName: string;
  bankAccountOrUpi: string;
  joinedAt: Date;
  active: boolean;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface StaffAdvanceModel {
  id: string;
  staffId: string;
  staffName: string;
  type: 'given' | 'recovered';
  amount: number;
  accountId: string;
  paymentMode: string;
  linkToAccounts: boolean;
  notes: string;
  date: Date;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface PayrollRunModel {
  id: string;
  staffId: string;
  staffName: string;
  staffRole: string;
  monthKey: string; // YYYY-MM
  salaryType: string;
  baseSalary: number;
  workingDays: number;
  daysPresent: number;
  earnedSalary: number;
  overtimeBonus: number;
  commissionBonus: number;
  advanceDeducted: number;
  otherDeductions: number;
  netPayable: number;
  status: 'Pending' | 'Paid';
  accountId: string;
  paymentMode: string;
  linkToAccounts: boolean;
  paidAt: Date | null;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface QuotationModel {
  id: string;
  quoteNumber: string;
  customerId: string;
  customerName: string;
  phone: string;
  address: string;
  pincode: string;
  placeOfSupply: string;
  customerGstin: string;
  isInterState: boolean;
  items: OrderItem[];
  subtotal: number;
  discountPercent: number;
  discountAmount: number;
  taxableSubtotal: number;
  totalTax: number;
  exclusiveTaxAdded: number;
  deliveryCharge: number;
  totalAmount: number;
  status: string; // 'Draft' | 'Sent' | 'Accepted' | 'Converted' | 'Expired'
  validUntil: Date;
  convertedOrderId: string;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface CreditDebitNoteItem {
  itemType: 'finished' | 'raw' | 'other';
  itemId: string;
  name: string;
  packLabel: string;
  hsnCode: string;
  qty: number;
  unitRate: number;
  gstPercent: number;
  taxableAmount: number;
  taxAmount: number;
  lineTotal: number;
}

export interface CreditDebitNoteModel {
  id: string;
  noteType: 'credit_note' | 'debit_note';
  noteNumber: string;
  linkedDocId: string;
  linkedDocNumber: string;
  partyName: string;
  partyPhone: string;
  partyGstin: string;
  partyState: string;
  isInterState: boolean;
  reason: string;
  items: CreditDebitNoteItem[];
  subtotalTaxable: number;
  cgstTotal: number;
  sgstTotal: number;
  igstTotal: number;
  totalAmount: number;
  restockItems: boolean;
  stockAdjusted: boolean;
  settledViaCash: boolean;
  accountId: string;
  paymentMode: string;
  notes: string;
  date: Date;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface StaffRoleAccess {
  id: string;
  email: string;
  displayName: string;
  role: 'owner' | 'accountant' | 'production' | 'outlet_partner' | 'sales' | 'warehouse';
  unitId: string;
  unitName: string;
  active: boolean;
  notes: string;
  updatedAt: Date;
}

export interface AuditLogEntry {
  id: string;
  action: string;
  entityType: string;
  entityId: string;
  summary: string;
  userEmail: string;
  timestamp: Date;
}

export const ROLE_PERMISSION_MATRIX = {
  allRoles: ['owner', 'accountant', 'production', 'outlet_partner', 'sales', 'warehouse'] as const,
  roleLabel(role: string): string {
    switch (role) {
      case 'owner':
        return 'Owner / Admin';
      case 'accountant':
        return 'Accountant';
      case 'production':
        return 'Production Manager';
      case 'outlet_partner':
        return 'Outlet / Partner';
      case 'sales':
        return 'Sales / CRM';
      case 'warehouse':
        return 'Warehouse / Dispatch';
      default:
        return role;
    }
  },
  isOutletPartner(role: string): boolean {
    return role.trim().toLowerCase() === 'outlet_partner';
  },
  canAccessTab(role: string, keyId: string): boolean {
    switch (role) {
      case 'owner':
        return true;
      case 'outlet_partner':
        return false;
      case 'accountant':
        return [
          'home',
          'orders',
          'bills',
          'quotations_returns',
          'proforma_invoice',
          'sale_order',
          'delivery_challan',
          'payment_in',
          'sale_return',
          'customer_ledger',
          'purchases',
          'purchase_order',
          'payment_out',
          'purchase_return',
          'supplier_ledger',
          'income_expense',
          'cash_bank',
          'staff_payroll',
          'gst_reports',
          'analytics_backup',
          'stock_ledger',
          'branch_transfers',
          'routes_commissions',
          'erp_plan',
        ].includes(keyId);
      case 'production':
        return [
          'home',
          'products',
          'raw_materials',
          'production',
          'stock_ledger',
          'branch_transfers',
          'purchases',
          'purchase_order',
          'orders',
          'bills',
          'delivery_challan',
          'erp_plan',
        ].includes(keyId);
      case 'sales':
        return [
          'home',
          'mobile_pos',
          'new_order',
          'orders',
          'bills',
          'quotations_returns',
          'proforma_invoice',
          'sale_order',
          'delivery_challan',
          'payment_in',
          'sale_return',
          'customer_ledger',
          'routes_commissions',
          'customers',
          'templates',
          'bulk_whatsapp',
          'message_logs',
          'products',
          'branch_transfers',
          'erp_plan',
        ].includes(keyId);
      case 'warehouse':
        return [
          'home',
          'orders',
          'bills',
          'delivery_challan',
          'sale_order',
          'products',
          'raw_materials',
          'stock_ledger',
          'branch_transfers',
          'routes_commissions',
          'purchases',
          'purchase_order',
          'erp_plan',
        ].includes(keyId);
      default:
        return false;
    }
  },
  canEditFinancialSettings(role: string): boolean {
    return role === 'owner';
  },
  canDeleteRecords(role: string): boolean {
    return role === 'owner' || role === 'accountant';
  },
};

export type SaleDocType = 'proforma' | 'sale_order' | 'delivery_challan';

export interface SaleDocumentModel {
  id: string;
  docType: SaleDocType;
  docNumber: string;
  docDate: Date;
  dueDate: Date | null;
  customerId: string;
  customerName: string;
  phone: string;
  address: string;
  pincode: string;
  placeOfSupply: string;
  customerGstin: string;
  isInterState: boolean;
  items: OrderItem[];
  subtotal: number;
  discountPercent: number;
  discountAmount: number;
  taxableSubtotal: number;
  totalTax: number;
  exclusiveTaxAdded: number;
  deliveryCharge: number;
  totalAmount: number;
  status: string;
  vehicleNumber: string;
  transporterName: string;
  hidePriceOnPdf: boolean;
  linkedOrderId: string;
  linkedOrderNumber: string;
  stockDeducted: boolean;
  stockDeductedItems: OrderItem[];
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface PurchaseOrderItem {
  rawMaterialId: string;
  name: string;
  hsnCode: string;
  qty: number;
  unit: string;
  unitRate: number;
  gstPercent: number;
  taxableAmount: number;
  taxAmount: number;
  lineTotal: number;
}

export interface PurchaseOrderModel {
  id: string;
  poNumber: string;
  poDate: Date;
  expectedDate: Date | null;
  supplierId: string;
  supplierName: string;
  supplierPhone: string;
  supplierGstin: string;
  supplierState: string;
  isInterState: boolean;
  items: PurchaseOrderItem[];
  subtotalTaxable: number;
  cgstTotal: number;
  sgstTotal: number;
  igstTotal: number;
  otherCharges: number;
  grandTotal: number;
  status: 'Draft' | 'Sent' | 'Partial' | 'Converted' | 'Cancelled';
  convertedPurchaseId: string;
  convertedBillNumber: string;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface PaymentAllocation {
  targetId: string;
  targetNumber: string;
  allocatedAmount: number;
}

export interface PaymentVoucherModel {
  id: string;
  voucherType: 'payment_in' | 'payment_out';
  voucherNumber: string;
  date: Date;
  partyId: string;
  partyName: string;
  partyPhone: string;
  partyGstin: string;
  accountId: string;
  paymentMode: string;
  referenceNo: string;
  totalAmount: number;
  allocations: PaymentAllocation[];
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface StockTransferItem {
  productId: string;
  productName: string;
  packLabel: string;
  qty: number;
  unitRate: number;
  unitCogs: number;
  hsnCode: string;
}

export interface StockTransferModel {
  id: string;
  transferNumber: string;
  transferDate: Date;
  fromUnitId: string;
  fromUnitName: string;
  toUnitId: string;
  toUnitName: string;
  items: StockTransferItem[];
  totalQty: number;
  totalValue: number;
  status: 'draft' | 'dispatched' | 'received' | 'cancelled';
  vehicleOrCourier: string;
  linkedRequestId: string;
  linkedRequestNumber: string;
  notes: string;
  sourceDeducted: boolean;
  destinationCredited: boolean;
  dispatchedAt: Date | null;
  receivedAt: Date | null;
  createdByEmail: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface ProductionRequestItem {
  productId: string;
  productName: string;
  packLabel: string;
  requestedQty: number;
  fulfilledQty: number;
  notes: string;
}

export interface ProductionRequestModel {
  id: string;
  requestNumber: string;
  requestDate: Date;
  neededByDate: Date | null;
  unitId: string;
  unitName: string;
  unitType: string;
  items: ProductionRequestItem[];
  priority: 'normal' | 'urgent';
  status: 'requested' | 'in_production' | 'dispatched' | 'received' | 'cancelled';
  linkedTransferId: string;
  linkedBatchIds: string[];
  notes: string;
  requestedByEmail: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface DeliveryRouteModel {
  id: string;
  name: string;
  code: string;
  dayLabel: string;
  unitId: string;
  unitName: string;
  salesmanId: string;
  salesmanName: string;
  customerIds: string[];
  customerNames: string[];
  active: boolean;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface RouteCollectionModel {
  id: string;
  collectionNumber: string;
  date: Date;
  routeId: string;
  routeName: string;
  salesmanId: string;
  salesmanName: string;
  orderId: string;
  invoiceNumber: string;
  customerName: string;
  amount: number;
  paymentMode: string;
  accountId: string;
  referenceNo: string;
  settledToAccount: boolean;
  settledAt: Date | null;
  notes: string;
  isDeleted: boolean;
  deletedAt: Date | null;
  createdAt: Date;
}

export interface SalesmanCommissionRow {
  salesman: StaffModel;
  orderCount: number;
  eligibleSalesTotal: number;
  collectedAmount: number;
  routeCollectedAmount: number;
  commissionPercent: number;
  earnedCommission: number;
}

export function buildSalesmanCommissions(params: {
  staff: StaffModel[];
  orders: OrderModel[];
  routeCollections: RouteCollectionModel[];
  monthKey: string; // YYYY-MM
}): SalesmanCommissionRow[] {
  const r2 = (v: number) => Math.round(v * 100) / 100;
  const activeStaff = params.staff.filter((s) => !s.isDeleted && s.active);
  const parts = params.monthKey.split('-');
  const yr = parts.length === 2 ? Number(parts[0]) || new Date().getFullYear() : new Date().getFullYear();
  const mo = parts.length === 2 ? Number(parts[1]) || new Date().getMonth() + 1 : new Date().getMonth() + 1;
  const start = new Date(yr, mo - 1, 1, 0, 0, 0);
  const end = new Date(yr, mo, 0, 23, 59, 59, 999);

  const monthOrders = params.orders.filter(
    (o) =>
      !o.isDeleted &&
      !o.isPromotional &&
      !o.isRto &&
      o.approvalStatus === 'approved' &&
      o.createdAt >= start &&
      o.createdAt <= end &&
      o.salesmanId.trim().length > 0,
  );
  const monthCols = params.routeCollections.filter(
    (c) =>
      !c.isDeleted &&
      c.date >= start &&
      c.date <= end &&
      c.salesmanId.trim().length > 0,
  );

  return activeStaff
    .filter((s) => s.commissionPercent > 0 || monthOrders.some((o) => o.salesmanId === s.id))
    .map((member) => {
      const mOrders = monthOrders.filter((o) => o.salesmanId === member.id);
      const mCols = monthCols.filter((c) => c.salesmanId === member.id);
      const salesSum = r2(mOrders.reduce((s, o) => s + o.totalAmount, 0));
      const collectedSum = r2(mOrders.reduce((s, o) => s + getOrderEffectivePaidAmount(o), 0));
      const routeColSum = r2(mCols.reduce((s, c) => s + c.amount, 0));
      const comm = r2(salesSum * (member.commissionPercent / 100));
      return {
        salesman: member,
        orderCount: mOrders.length,
        eligibleSalesTotal: salesSum,
        collectedAmount: collectedSum,
        routeCollectedAmount: routeColSum,
        commissionPercent: member.commissionPercent,
        earnedCommission: comm,
      };
    });
}
