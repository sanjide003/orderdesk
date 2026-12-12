import {
  BusinessProfile,
  OrderModel,
  PaymentVoucherModel,
  buildProfileUpiUri,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
  getOrderEffectivePaidAmount,
} from '../types/models';

const CMD_INIT = [0x1b, 0x40];
const CMD_ALIGN_LEFT = [0x1b, 0x61, 0x00];
const CMD_ALIGN_CENTER = [0x1b, 0x61, 0x01];
const CMD_BOLD_ON = [0x1b, 0x45, 0x01];
const CMD_BOLD_OFF = [0x1b, 0x45, 0x00];
const CMD_SIZE_NORMAL = [0x1d, 0x21, 0x00];
const CMD_SIZE_DOUBLE_H = [0x1d, 0x21, 0x01];
const CMD_CUT = [0x1d, 0x56, 0x42, 0x00];

function asciiSafe(raw: string): string {
  return raw
    .replace(/₹/g, 'Rs.')
    .replace(/[—–]/g, '-')
    .replace(/•/g, '*')
    .replace(/·/g, '|')
    .replace(/\r/g, '')
    .split('')
    .map((ch) => {
      const c = ch.charCodeAt(0);
      return c === 10 || (c >= 32 && c <= 126) ? ch : ' ';
    })
    .join('');
}

function writeLine(out: number[], text: string) {
  const safe = `${asciiSafe(text)}\n`;
  for (let i = 0; i < safe.length; i++) out.push(safe.charCodeAt(i) & 0x7f);
}

function writeTwoCol(out: number[], left: string, right: string, cols: number) {
  const l = asciiSafe(left).trim();
  const r = asciiSafe(right).trim();
  const maxLeft = cols - r.length - 1;
  if (maxLeft <= 2) {
    writeLine(out, `${l} ${r}`);
    return;
  }
  const clippedLeft = l.length > maxLeft ? l.slice(0, maxLeft) : l.padEnd(maxLeft, ' ');
  writeLine(out, `${clippedLeft} ${r}`);
}

function wrapText(text: string, width: number): string[] {
  const safe = asciiSafe(text).trim();
  if (!safe) return [];
  const words = safe.split(/\s+/);
  const lines: string[] = [];
  let current = '';
  for (const w of words) {
    if (w.length > width) {
      if (current) {
        lines.push(current);
        current = '';
      }
      for (let i = 0; i < w.length; i += width) lines.push(w.slice(i, i + width));
      continue;
    }
    if (!current) current = w;
    else if (current.length + 1 + w.length <= width) current = `${current} ${w}`;
    else {
      lines.push(current);
      current = w;
    }
  }
  if (current) lines.push(current);
  return lines;
}

function appendQrCode(out: number[], payload: string, moduleSize: number = 5) {
  const encoder = new TextEncoder();
  const data = encoder.encode(payload);
  if (data.length === 0 || data.length > 700) return;
  const len = data.length + 3;
  const pL = len & 0xff;
  const pH = (len >> 8) & 0xff;
  out.push(...CMD_ALIGN_CENTER);
  out.push(0x1d, 0x28, 0x6b, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00);
  out.push(0x1d, 0x28, 0x6b, 0x03, 0x00, 0x31, 0x43, Math.max(3, Math.min(8, moduleSize)));
  out.push(0x1d, 0x28, 0x6b, 0x03, 0x00, 0x31, 0x45, 0x31);
  out.push(0x1d, 0x28, 0x6b, pL, pH, 0x31, 0x50, 0x30);
  out.push(...data);
  out.push(0x1d, 0x28, 0x6b, 0x03, 0x00, 0x31, 0x51, 0x30);
  out.push(...CMD_ALIGN_LEFT);
}

const money = (v: number) => `Rs.${v.toFixed(2)}`;
const fmtDateTime = (d: Date) =>
  `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(2, '0')}/${String(
    d.getFullYear() % 100,
  ).padStart(2, '0')} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;

export function buildEscPosOrderReceipt(
  order: OrderModel,
  profile: BusinessProfile,
  paperWidthMm: number = 80,
): Uint8Array {
  const cols = paperWidthMm <= 60 ? 32 : 48;
  const sep = '-'.repeat(cols);
  const out: number[] = [...CMD_INIT];
  const sellerTitle = profile.brandName.trim() || profile.legalName.trim() || 'ORDERDESK';

  out.push(...CMD_ALIGN_CENTER, ...CMD_BOLD_ON, ...CMD_SIZE_DOUBLE_H);
  writeLine(out, sellerTitle.toUpperCase());
  out.push(...CMD_SIZE_NORMAL, ...CMD_BOLD_OFF);

  if (profile.businessAddress.trim()) {
    for (const line of wrapText(profile.businessAddress.replace(/\n/g, ', '), cols)) writeLine(out, line);
  }
  if (profile.phone.trim()) writeLine(out, `Ph: ${profile.phone.trim()}`);
  if (profile.gstin.trim()) writeLine(out, `GSTIN: ${profile.gstin.trim().toUpperCase()}`);

  out.push(...CMD_ALIGN_LEFT);
  writeLine(out, sep);
  writeTwoCol(out, `Bill: ${getOrderDisplayInvoiceNumber(order)}`, fmtDateTime(order.createdAt), cols);
  writeLine(out, `Cust: ${order.customerName}${order.phone ? ` (${order.phone})` : ''}`);
  writeLine(out, sep);
  out.push(...CMD_BOLD_ON);
  writeTwoCol(out, 'Item / Qty x Rate', 'Amount', cols);
  out.push(...CMD_BOLD_OFF);
  writeLine(out, sep);

  for (const it of order.items) {
    for (const line of wrapText(`${it.productName} (${it.packLabel})`, cols)) writeLine(out, line);
    const ratePart = `  ${it.quantity} x ${money(it.unitPrice)}${
      it.gstPercent > 0 ? ` (GST ${it.gstPercent.toFixed(0)}%)` : ''
    }`;
    writeTwoCol(out, ratePart, money(it.unitPrice * it.quantity), cols);
  }

  writeLine(out, sep);
  if (order.taxableSubtotal > 0) writeTwoCol(out, 'Taxable Subtotal', money(order.taxableSubtotal), cols);
  if (order.totalTax > 0) writeTwoCol(out, 'GST Total', money(order.totalTax), cols);
  if (order.discountAmount > 0) writeTwoCol(out, 'Discount', `-${money(order.discountAmount)}`, cols);
  if (order.deliveryCharge > 0) writeTwoCol(out, 'Delivery', money(order.deliveryCharge), cols);

  writeLine(out, sep);
  out.push(...CMD_BOLD_ON, ...CMD_SIZE_DOUBLE_H);
  writeTwoCol(out, 'GRAND TOTAL', money(order.totalAmount), cols);
  out.push(...CMD_SIZE_NORMAL, ...CMD_BOLD_OFF);

  const paid = getOrderEffectivePaidAmount(order);
  const bal = getOrderBalanceDue(order);
  writeTwoCol(out, `Paid (${order.paymentMode})`, money(paid), cols);
  for (const [k, v] of Object.entries(order.paymentBreakdown)) {
    writeTwoCol(out, `  ${k}`, money(v), cols);
  }
  if (order.upiTransactionUtr.trim()) writeLine(out, `UTR: ${order.upiTransactionUtr.trim()}`);
  if (bal > 0.01) {
    out.push(...CMD_BOLD_ON);
    writeTwoCol(out, 'BALANCE DUE', money(bal), cols);
    out.push(...CMD_BOLD_OFF);
  }

  if (profile.showPaymentQrOnBills && profile.upiId.trim().includes('@')) {
    const qrAmt = bal > 0.01 ? bal : order.totalAmount;
    const upiUri = buildProfileUpiUri(profile, {
      amount: qrAmt,
      note: `Bill ${getOrderDisplayInvoiceNumber(order)}`,
      trRef: order.upiRefId || getOrderDisplayInvoiceNumber(order),
    });
    if (upiUri) {
      writeLine(out, sep);
      out.push(...CMD_ALIGN_CENTER);
      writeLine(out, 'SCAN TO PAY UPI');
      appendQrCode(out, upiUri, paperWidthMm <= 60 ? 4 : 5);
      writeLine(out, profile.upiId.trim());
    }
  }

  writeLine(out, sep);
  out.push(...CMD_ALIGN_CENTER, ...CMD_BOLD_ON);
  writeLine(out, 'Thank you for your business!');
  out.push(...CMD_BOLD_OFF);
  writeLine(out, '');
  writeLine(out, '');
  out.push(...CMD_CUT);
  return new Uint8Array(out);
}

export function buildEscPosPaymentReceipt(
  voucher: PaymentVoucherModel,
  profile: BusinessProfile,
  paperWidthMm: number = 80,
): Uint8Array {
  const cols = paperWidthMm <= 60 ? 32 : 48;
  const sep = '-'.repeat(cols);
  const out: number[] = [...CMD_INIT];
  const sellerTitle = profile.brandName.trim() || profile.legalName.trim() || 'ORDERDESK';
  out.push(...CMD_ALIGN_CENTER, ...CMD_BOLD_ON, ...CMD_SIZE_DOUBLE_H);
  writeLine(out, sellerTitle.toUpperCase());
  out.push(...CMD_SIZE_NORMAL);
  writeLine(out, voucher.voucherType === 'payment_in' ? 'PAYMENT RECEIPT' : 'PAYMENT VOUCHER');
  out.push(...CMD_BOLD_OFF, ...CMD_ALIGN_LEFT);
  writeLine(out, sep);
  writeTwoCol(out, 'Voucher:', voucher.voucherNumber, cols);
  writeTwoCol(out, 'Date:', voucher.date.toLocaleDateString('en-IN'), cols);
  writeTwoCol(out, 'Party:', voucher.partyName, cols);
  writeTwoCol(out, 'Mode:', voucher.paymentMode, cols);
  if (voucher.referenceNo) writeTwoCol(out, 'Ref:', voucher.referenceNo, cols);
  writeLine(out, sep);
  out.push(...CMD_BOLD_ON);
  writeTwoCol(
    out,
    voucher.voucherType === 'payment_in' ? 'RECEIVED' : 'PAID',
    money(voucher.totalAmount),
    cols,
  );
  out.push(...CMD_BOLD_OFF);
  writeLine(out, sep);
  out.push(...CMD_ALIGN_CENTER);
  writeLine(out, 'Thank you');
  writeLine(out, '');
  writeLine(out, '');
  out.push(...CMD_CUT);
  return new Uint8Array(out);
}

export function buildEscPosTestPage(profile: BusinessProfile, paperWidthMm: number = 80): Uint8Array {
  const cols = paperWidthMm <= 60 ? 32 : 48;
  const sep = '-'.repeat(cols);
  const out: number[] = [...CMD_INIT];
  out.push(...CMD_ALIGN_CENTER, ...CMD_BOLD_ON, ...CMD_SIZE_DOUBLE_H);
  writeLine(out, profile.brandName.trim() || 'ORDERDESK');
  out.push(...CMD_SIZE_NORMAL);
  writeLine(out, `THERMAL PRINTER TEST (${paperWidthMm}mm)`);
  out.push(...CMD_BOLD_OFF, ...CMD_ALIGN_LEFT);
  writeLine(out, sep);
  writeTwoCol(out, 'Paper Columns:', `${cols} chars`, cols);
  writeTwoCol(out, 'Printer:', profile.thermalPrinterName || 'Web Bluetooth ESC/POS', cols);
  writeLine(out, 'Status: READY FOR RECEIPT PRINTING');
  writeLine(out, sep);
  out.push(...CMD_ALIGN_CENTER);
  writeLine(out, 'Thank you!');
  writeLine(out, '');
  writeLine(out, '');
  out.push(...CMD_CUT);
  return new Uint8Array(out);
}
