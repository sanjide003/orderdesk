import * as XLSX from 'xlsx';
import { CustomerModel, OrderModel, ProductModel } from '../types/models';

export interface ImportedOrderRow {
  customerName: string;
  phone: string;
  address: string;
  pincode: string;
  packSummary: string;
  totalAmount: number;
  status: string;
  trackingId: string;
  createdAt: Date;
}

export interface ImportedCustomerRow {
  name: string;
  phone: string;
  address: string;
  pincode: string;
  notes: string;
}

export interface ExcelImportResult {
  orders: ImportedOrderRow[];
  customers: ImportedCustomerRow[];
  skippedRows: number;
}

const normHeader = (s: string) => s.trim().toLowerCase().replace(/[\s_]+/g, '');

function extractPhone(raw: unknown): string {
  const digits = String(raw ?? '').replace(/[^0-9]/g, '');
  if (digits.length === 12 && digits.startsWith('91')) return digits.slice(2);
  if (digits.length > 10) return digits.slice(digits.length - 10);
  return digits;
}

function extractPincode(raw: unknown, fallbackAddress: string): string {
  const clean = String(raw ?? '').trim().replace(/[^0-9]/g, '');
  if (clean.length === 6) return clean;
  const m = fallbackAddress.match(/\b[1-9][0-9]{5}\b/);
  return m ? m[0] : '';
}

function parseDateValue(raw: unknown): Date {
  if (raw instanceof Date && !Number.isNaN(raw.getTime())) return raw;
  if (typeof raw === 'number' && raw > 25000) {
    const utcDays = Math.floor(raw - 25569);
    return new Date(utcDays * 86400 * 1000);
  }
  const s = String(raw ?? '').trim();
  if (!s) return new Date();
  const parsed = new Date(s);
  if (!Number.isNaN(parsed.getTime())) return parsed;
  const m = s.match(/^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})$/);
  if (m) {
    const day = Number(m[1]);
    const month = Number(m[2]) - 1;
    let yr = Number(m[3]);
    if (yr < 100) yr += 2000;
    return new Date(yr, month, day);
  }
  return new Date();
}

export async function parseExcelFile(file: File): Promise<ExcelImportResult> {
  const buf = await file.arrayBuffer();
  const wb = XLSX.read(buf, { type: 'array', cellDates: true });
  const sheetName = wb.SheetNames[0];
  if (!sheetName) return { orders: [], customers: [], skippedRows: 0 };
  const sheet = wb.Sheets[sheetName];
  const rows = XLSX.utils.sheet_to_json<Record<string, unknown>>(sheet, { defval: '' });

  const orders: ImportedOrderRow[] = [];
  const customers: ImportedCustomerRow[] = [];
  let skippedRows = 0;

  for (const row of rows) {
    const normalized: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(row)) {
      normalized[normHeader(k)] = v;
    }
    const get = (aliases: string[]) => {
      for (const a of aliases) {
        if (normalized[a] !== undefined && String(normalized[a]).trim() !== '') {
          return normalized[a];
        }
      }
      return '';
    };

    const name = String(get(['name', 'customername', 'customer', 'fullname', 'buyer'])).trim();
    const phone = extractPhone(get(['phone', 'phonenumber', 'mobile', 'mobilenumber', 'contact', 'whatsapp']));
    const address = String(get(['address', 'deliveryaddress', 'fulladdress', 'location'])).trim();
    const pincode = extractPincode(get(['pincode', 'pin', 'postalcode', 'zip']), address);
    const pack = String(get(['pack', 'packsummary', 'item', 'items', 'product', 'order'])).trim();
    const amtRaw = String(get(['amount', 'total', 'totalamount', 'price'])).replace(/[^0-9.]/g, '');
    const amount = Number(amtRaw) || 0;
    const statusRaw = String(get(['status', 'orderstatus'])).trim();
    const tracking = String(get(['tracking', 'trackingid', 'awb'])).trim();
    const notes = String(get(['notes', 'remark', 'remarks'])).trim();
    const dateVal = parseDateValue(get(['date', 'orderdate', 'createdat']));

    if (!name && !phone) {
      skippedRows++;
      continue;
    }

    customers.push({ name: name || phone, phone, address, pincode, notes });
    if (pack || amount > 0 || tracking || statusRaw) {
      orders.push({
        customerName: name || phone,
        phone,
        address,
        pincode,
        packSummary: pack || 'Lakfa Tuna Pickle',
        totalAmount: amount,
        status: statusRaw || (tracking ? 'Dispatched' : 'New Inquiry'),
        trackingId: tracking,
        createdAt: dateVal,
      });
    }
  }
  return { orders, customers, skippedRows };
}

export function exportOrdersExcel(orders: OrderModel[], filename = 'OrderDesk_Orders.xlsx') {
  const rows = orders.map((o) => ({
    Date: o.createdAt.toLocaleDateString('en-IN'),
    'Invoice No': o.invoiceNumber || o.orderNumber,
    Customer: o.customerName,
    Phone: o.phone,
    Pincode: o.pincode,
    State: o.placeOfSupply,
    Items: o.packSummary,
    'Taxable (Rs)': o.taxableSubtotal,
    'GST (Rs)': o.totalTax,
    'Delivery (Rs)': o.deliveryCharge,
    'Total (Rs)': o.totalAmount,
    Paid: o.paidAmount,
    'Payment Status': o.paymentStatus,
    'Payment Mode': o.paymentMode,
    Status: o.status,
    Tracking: o.trackingId,
    Unit: o.unitName,
    Channel: o.channelType,
  }));
  const ws = XLSX.utils.json_to_sheet(rows);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, 'Orders');
  XLSX.writeFile(wb, filename);
}

export function exportCustomersExcel(customers: CustomerModel[], filename = 'OrderDesk_Customers.xlsx') {
  const rows = customers.map((c) => ({
    Name: c.name,
    Phone: c.phone,
    Address: c.address,
    Pincode: c.pincode,
    State: c.state,
    GSTIN: c.gstin,
    'Total Orders': c.totalOrders,
    'Total Spent (Rs)': c.totalSpent,
    Notes: c.notes,
  }));
  const ws = XLSX.utils.json_to_sheet(rows);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, 'Customers');
  XLSX.writeFile(wb, filename);
}

export function exportProductsExcel(products: ProductModel[], filename = 'OrderDesk_Catalog.xlsx') {
  const rows: Record<string, unknown>[] = [];
  for (const p of products) {
    for (const pk of p.packs) {
      rows.push({
        Product: p.name,
        HSN: p.hsnCode,
        'GST %': p.gstPercent,
        Pack: pk.label,
        Barcode: pk.barcode,
        'Retail Price (Rs)': pk.price,
        'Wholesale Price (Rs)': pk.wholesalePrice,
        'Distributor Price (Rs)': pk.distributorPrice,
        'Unit COGS (Rs)': pk.unitCogs,
        'Total Stock': pk.finishedStock,
        Active: p.active ? 'Yes' : 'No',
      });
    }
  }
  const ws = XLSX.utils.json_to_sheet(rows);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, 'Products');
  XLSX.writeFile(wb, filename);
}
