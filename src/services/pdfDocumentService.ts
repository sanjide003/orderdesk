import { jsPDF } from 'jspdf';
import {
  BusinessProfile,
  CreditDebitNoteModel,
  OrderItem,
  OrderModel,
  PaymentVoucherModel,
  PayrollRunModel,
  ProductModel,
  PurchaseModel,
  PurchaseOrderModel,
  QuotationModel,
  SaleDocumentModel,
  StockTransferModel,
  buildProfileUpiUri,
  getEffectiveDueDate,
  getOrderBalanceDue,
  getOrderDisplayInvoiceNumber,
  getOrderEffectivePaidAmount,
  getParsedInvoiceTerms,
  orderItemLineSubtotal,
} from '../types/models';
import {
  AccountBalanceSummary,
  BalanceSheetSummary,
  Gstr1Summary,
  Gstr3bSummary,
  PassbookRow,
  PnlSummary,
} from './accountingService';
import { flattenImageOnWhiteDataUrl, generateQrDataUrl } from './brandMediaService';

export interface GeneratedPdfResult {
  blob: Blob;
  url: string;
  filename: string;
}

const fmtDate = (d: Date) =>
  `${String(d.getDate()).padStart(2, '0')}/${String(d.getMonth() + 1).padStart(
    2,
    '0',
  )}/${d.getFullYear()}`;

const fmtNum = (n: number, decimals = 0) => {
  const rounded = decimals === 0 && Math.abs(n - Math.round(n)) < 0.005 ? Math.round(n) : Number(n.toFixed(decimals));
  return rounded.toLocaleString('en-IN', {
    minimumFractionDigits: decimals === 0 && Number.isInteger(rounded) ? 0 : 2,
    maximumFractionDigits: 2,
  });
};

export function numberToIndianWords(amount: number): string {
  const ones = [
    '',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
    'Thirteen',
    'Fourteen',
    'Fifteen',
    'Sixteen',
    'Seventeen',
    'Eighteen',
    'Nineteen',
  ];
  const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
  const convertLessThan1000 = (n: number): string => {
    if (n === 0) return '';
    if (n < 20) return ones[n];
    if (n < 100) return `${tens[Math.floor(n / 10)]}${n % 10 ? ` ${ones[n % 10]}` : ''}`;
    return `${ones[Math.floor(n / 100)]} Hundred${n % 100 ? ` ${convertLessThan1000(n % 100)}` : ''}`;
  };
  const intPart = Math.floor(Math.max(0, amount));
  const paise = Math.round((Math.max(0, amount) - intPart) * 100);
  if (intPart === 0 && paise === 0) return 'Zero Rupees Only';

  let n = intPart;
  const parts: string[] = [];
  const crore = Math.floor(n / 10000000);
  n %= 10000000;
  const lakh = Math.floor(n / 100000);
  n %= 100000;
  const thousand = Math.floor(n / 1000);
  n %= 1000;
  if (crore) parts.push(`${convertLessThan1000(crore)} Crore`);
  if (lakh) parts.push(`${convertLessThan1000(lakh)} Lakh`);
  if (thousand) parts.push(`${convertLessThan1000(thousand)} Thousand`);
  if (n) parts.push(convertLessThan1000(n));

  let res = `${parts.join(' ')} Rupees`;
  if (paise > 0) {
    res += ` and ${convertLessThan1000(paise)} Paise`;
  }
  return `${res} Only`;
}

// Cache a crisp vector-rendered ₹ symbol image on white/transparent canvas so jsPDF Helvetica never loses ₹
const rupeeSpriteCache = new Map<string, string>();
function getRupeeSprite(bold: boolean, colorHex: string): string {
  const key = `${bold ? 'B' : 'R'}_${colorHex}`;
  if (rupeeSpriteCache.has(key)) return rupeeSpriteCache.get(key)!;
  const c = document.createElement('canvas');
  c.width = 48;
  c.height = 60;
  const ctx = c.getContext('2d')!;
  ctx.clearRect(0, 0, c.width, c.height);
  ctx.fillStyle = colorHex;
  ctx.font = `${bold ? '700' : '500'} 46px "Noto Sans", Arial, sans-serif`;
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'center';
  ctx.fillText('₹', 24, 32);
  const url = c.toDataURL('image/png');
  rupeeSpriteCache.set(key, url);
  return url;
}

function drawRupeeAmount(
  doc: jsPDF,
  amount: number,
  xRight: number,
  yBaseline: number,
  opts?: { fontSize?: number; bold?: boolean; color?: [number, number, number]; forceDecimals?: boolean },
) {
  const fontSize = opts?.fontSize ?? 9;
  const bold = opts?.bold ?? false;
  const color = opts?.color ?? [17, 24, 39];
  const hex = `#${color.map((v) => v.toString(16).padStart(2, '0')).join('')}`;
  doc.setFont('helvetica', bold ? 'bold' : 'normal');
  doc.setFontSize(fontSize);
  doc.setTextColor(color[0], color[1], color[2]);

  const numStr = fmtNum(amount, opts?.forceDecimals ? 2 : 0);
  const numW = doc.getTextWidth(numStr);
  doc.text(numStr, xRight, yBaseline, { align: 'right' });

  // Draw crisp ₹ glyph right before the number
  const spriteH = fontSize * 0.42;
  const spriteW = spriteH * 0.8;
  const sprite = getRupeeSprite(bold, hex);
  doc.addImage(sprite, 'PNG', xRight - numW - spriteW - 0.8, yBaseline - spriteH * 0.78, spriteW, spriteH);
}

function drawTextSafe(
  doc: jsPDF,
  text: string,
  x: number,
  y: number,
  opts?: { maxWidth?: number; align?: 'left' | 'center' | 'right'; fontSize?: number; bold?: boolean },
) {
  const clean = text.replace(/₹/g, 'Rs. ');
  if (opts?.fontSize) doc.setFontSize(opts.fontSize);
  if (opts?.bold !== undefined) doc.setFont('helvetica', opts.bold ? 'bold' : 'normal');
  if (/[\u0D00-\u0D7F]/.test(clean)) {
    // Rasterize Malayalam text cleanly via high-DPI canvas so conjuncts never scramble
    const fs = opts?.fontSize ?? 9;
    const scale = 4;
    const c = document.createElement('canvas');
    const ctx = c.getContext('2d')!;
    const pxFont = fs * 1.333 * scale;
    ctx.font = `${opts?.bold ? '700' : '400'} ${pxFont}px "Noto Sans Malayalam", "Noto Sans", sans-serif`;
    const mW = ctx.measureText(clean).width;
    c.width = Math.max(16, Math.ceil(mW + 12));
    c.height = Math.ceil(pxFont * 1.45);
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, c.width, c.height);
    ctx.font = `${opts?.bold ? '700' : '400'} ${pxFont}px "Noto Sans Malayalam", "Noto Sans", sans-serif`;
    ctx.fillStyle = '#111827';
    ctx.textBaseline = 'middle';
    ctx.fillText(clean, 4, c.height / 2);
    const mmW = (c.width / scale) * 0.26458;
    const mmH = (c.height / scale) * 0.26458;
    const drawX =
      opts?.align === 'right' ? x - mmW : opts?.align === 'center' ? x - mmW / 2 : x;
    doc.addImage(c.toDataURL('image/png'), 'PNG', drawX, y - mmH * 0.65, mmW, mmH);
    return;
  }
  doc.text(clean, x, y, { maxWidth: opts?.maxWidth, align: opts?.align });
}

/**
 * Draws full-color UPI brand badges (PhonePe, GPay, Paytm, UPI) using crisp vector graphics.
 */
function drawColorUpiBrandRow(doc: jsPDF, x: number, yTop: number) {
  let cursor = x;
  const pillH = 4.6;

  // 1. PhonePe (#5F259F circle + label)
  doc.setFillColor(95, 37, 159);
  doc.circle(cursor + 2.1, yTop + pillH / 2, 1.9, 'F');
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(5.8);
  doc.setTextColor(255, 255, 255);
  doc.text('Pe', cursor + 2.1, yTop + pillH / 2 + 0.75, { align: 'center' });
  doc.setTextColor(95, 37, 159);
  doc.setFontSize(6.6);
  doc.text('PhonePe', cursor + 4.7, yTop + pillH / 2 + 0.8);
  cursor += 17.5;

  // 2. GPay (Multi-color G + Pay)
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(6.8);
  doc.setTextColor(66, 133, 244); // Google Blue
  doc.text('G', cursor, yTop + pillH / 2 + 0.85);
  doc.setTextColor(95, 99, 104);
  doc.text('Pay', cursor + 2.6, yTop + pillH / 2 + 0.85);
  cursor += 10.5;

  // 3. Paytm (#002970 Pay + #00BAF2 tm)
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(6.8);
  doc.setTextColor(0, 41, 112);
  doc.text('Pay', cursor, yTop + pillH / 2 + 0.85);
  doc.setTextColor(0, 186, 242);
  doc.text('tm', cursor + 4.3, yTop + pillH / 2 + 0.85);
  cursor += 10.5;

  // 4. UPI (#097939 green & #F37921 saffron double chevron + dark UPI text)
  doc.setFont('helvetica', 'bolditalic');
  doc.setFontSize(7);
  doc.setTextColor(55, 65, 81);
  doc.text('UPI', cursor, yTop + pillH / 2 + 0.85);
  // Orange + Green arrow chevrons
  doc.setFillColor(243, 121, 33);
  doc.triangle(cursor + 5.2, yTop + 0.9, cursor + 6.7, yTop + 2.3, cursor + 5.2, yTop + 3.7, 'F');
  doc.setFillColor(9, 121, 57);
  doc.triangle(cursor + 6.4, yTop + 0.9, cursor + 7.9, yTop + 2.3, cursor + 6.4, yTop + 3.7, 'F');
}

interface UnifiedCommercialDocInput {
  docTitle: string; // 'TAX INVOICE' | 'BILL OF SUPPLY' | 'QUOTATION' | 'PROFORMA INVOICE' | 'SALE ORDER' | 'DELIVERY CHALLAN'
  docNumberLabel: string;
  docNumber: string;
  docDateLabel: string;
  docDate: Date;
  dueDateLabel?: string;
  dueDate?: Date | null;
  partyName: string;
  partyPhone: string;
  partyAddress: string;
  partyPincode: string;
  partyPlaceOfSupply: string;
  partyGstin: string;
  isInterState: boolean;
  items: OrderItem[];
  subtotal: number;
  discountAmount: number;
  taxableSubtotal: number;
  totalTax: number;
  deliveryCharge: number;
  totalAmount: number;
  paidAmount: number;
  balanceDue: number;
  showGstColumns: boolean;
  hidePriceOnPdf?: boolean;
  upiRefId?: string;
  notes?: string;
  transporterMeta?: string;
  filename: string;
}

async function buildUnifiedCommercialPdf(
  input: UnifiedCommercialDocInput,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const pageW = 210;
  const pageH = 297;
  const margin = 12;
  const contentW = pageW - margin * 2; // 186mm

  // Prepare full-color images composited onto opaque white (#FFFFFF)
  const logoFlat = profile.logoBase64.trim()
    ? await flattenImageOnWhiteDataUrl(profile.logoBase64)
    : null;
  const sigFlat = profile.signatureBase64.trim()
    ? await flattenImageOnWhiteDataUrl(profile.signatureBase64)
    : null;

  const qrAmount = input.balanceDue > 0.01 ? input.balanceDue : input.totalAmount;
  const upiUri = profile.upiId.trim().includes('@')
    ? buildProfileUpiUri(profile, {
        amount: qrAmount > 0 ? qrAmount : null,
        note: `Bill ${input.docNumber}`,
        trRef: input.upiRefId || input.docNumber,
      })
    : '';
  let qrFlat = profile.paymentQrBase64.trim()
    ? await flattenImageOnWhiteDataUrl(profile.paymentQrBase64)
    : null;
  if (!qrFlat && upiUri && profile.showPaymentQrOnBills) {
    const gen = await generateQrDataUrl(upiUri, 320);
    if (gen) qrFlat = await flattenImageOnWhiteDataUrl(gen);
  }

  const businessTitle = profile.brandName.trim() || profile.legalName.trim() || 'OrderDesk';
  const showPrice = !input.hidePriceOnPdf;
  const showGstCols = input.showGstColumns && showPrice;

  // Table column blueprint (exact coordinates for perfect alignment including QTY. in SUBTOTAL bar)
  interface ColDef {
    key: string;
    label: string;
    xLeft: number;
    xRight: number;
    align: 'left' | 'center' | 'right';
  }

  const cols: ColDef[] = !showPrice
    ? [
        { key: 'idx', label: '#', xLeft: margin, xRight: margin + 12, align: 'left' },
        { key: 'items', label: 'ITEMS', xLeft: margin + 12, xRight: pageW - margin - 32, align: 'left' },
        { key: 'qty', label: 'QTY.', xLeft: pageW - margin - 32, xRight: pageW - margin, align: 'center' },
      ]
    : showGstCols
      ? [
          { key: 'idx', label: '#', xLeft: margin, xRight: margin + 8, align: 'left' },
          { key: 'items', label: 'ITEMS', xLeft: margin + 8, xRight: margin + 68, align: 'left' },
          { key: 'hsn', label: 'HSN', xLeft: margin + 68, xRight: margin + 84, align: 'center' },
          { key: 'qty', label: 'QTY.', xLeft: margin + 84, xRight: margin + 104, align: 'center' },
          { key: 'rate', label: 'RATE', xLeft: margin + 104, xRight: margin + 122, align: 'right' },
          { key: 'taxable', label: 'TAXABLE', xLeft: margin + 122, xRight: margin + 143, align: 'right' },
          { key: 'gstPct', label: 'GST%', xLeft: margin + 143, xRight: margin + 157, align: 'center' },
          {
            key: 'taxAmt',
            label: input.isInterState ? 'IGST' : 'CGST/SGST',
            xLeft: margin + 157,
            xRight: margin + 174,
            align: 'right',
          },
          { key: 'amount', label: 'AMOUNT', xLeft: margin + 174, xRight: pageW - margin, align: 'right' },
        ]
      : [
          { key: 'idx', label: '#', xLeft: margin, xRight: margin + 9, align: 'left' },
          { key: 'items', label: 'ITEMS', xLeft: margin + 9, xRight: margin + 108, align: 'left' },
          { key: 'qty', label: 'QTY.', xLeft: margin + 108, xRight: margin + 132, align: 'center' },
          { key: 'rate', label: 'RATE', xLeft: margin + 132, xRight: margin + 159, align: 'right' },
          { key: 'amount', label: 'AMOUNT', xLeft: margin + 159, xRight: pageW - margin, align: 'right' },
        ];

  const itemsCol = cols.find((c) => c.key === 'items')!;
  const qtyCol = cols.find((c) => c.key === 'qty')!;

  const drawHeaderAndParty = (): number => {
    let y = 13;

    // Top-right uppercase document title (NO ORIGINAL badge!)
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(12);
    doc.setTextColor(17, 24, 39);
    doc.text(input.docTitle.toUpperCase(), pageW - margin, y + 2, { align: 'right' });

    // Top-left Full Color Logo (composited on white) + Business Identity
    let textStartX = margin;
    let logoBottomY = y;
    if (logoFlat) {
      const maxW = 28;
      const maxH = 22;
      const ratio = Math.min(maxW / logoFlat.width, maxH / logoFlat.height);
      const dw = logoFlat.width * ratio;
      const dh = logoFlat.height * ratio;
      doc.addImage(logoFlat.dataUrl, 'PNG', margin, y - 2, dw, dh);
      textStartX = margin + dw + 4.5;
      logoBottomY = y - 2 + dh;
    }

    const titleAvailW = pageW - margin - textStartX - 36;
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(15.5);
    doc.setTextColor(17, 24, 39);
    drawTextSafe(doc, businessTitle, textStartX, y + 3.5, { maxWidth: Math.max(70, titleAvailW), fontSize: 15.5, bold: true });

    let infoY = y + 8.5;
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(8.2);
    doc.setTextColor(55, 65, 81);
    const addrLine = profile.businessAddress.replace(/\n+/g, ', ').trim();
    if (addrLine) {
      const wrappedAddr = doc.splitTextToSize(addrLine, Math.max(80, pageW - margin - textStartX - 24));
      for (const line of wrappedAddr.slice(0, 2)) {
        drawTextSafe(doc, line, textStartX, infoY, { fontSize: 8.2 });
        infoY += 3.8;
      }
    }
    const contactParts: string[] = [];
    if (profile.phone.trim()) contactParts.push(`Mobile: ${profile.phone.trim()}`);
    if (profile.panNumber.trim()) contactParts.push(`PAN Number: ${profile.panNumber.trim().toUpperCase()}`);
    if (contactParts.length > 0) {
      doc.text(contactParts.join('    '), textStartX, infoY);
      infoY += 3.8;
    }
    const taxEmailParts: string[] = [];
    if (profile.businessEmail.trim()) taxEmailParts.push(`Email: ${profile.businessEmail.trim()}`);
    if (profile.gstin.trim()) taxEmailParts.push(`GSTIN: ${profile.gstin.trim().toUpperCase()}`);
    if (taxEmailParts.length > 0) {
      doc.text(taxEmailParts.join('    '), textStartX, infoY);
      infoY += 3.8;
    }

    y = Math.max(logoBottomY + 3, infoY + 2);

    // Bold black rule
    doc.setDrawColor(17, 24, 39);
    doc.setLineWidth(1.0);
    doc.line(margin, y, pageW - margin, y);
    y += 1.5;

    // Metadata shaded band (Doc No | Doc Date | Due Date)
    doc.setFillColor(245, 247, 249);
    doc.rect(margin, y, contentW, 8.5, 'F');
    doc.setFontSize(8.5);
    doc.setTextColor(17, 24, 39);
    doc.setFont('helvetica', 'bold');
    doc.text(`${input.docNumberLabel}:`, margin + 2.5, y + 5.5);
    const lbl1W = doc.getTextWidth(`${input.docNumberLabel}: `);
    doc.setFont('helvetica', 'normal');
    doc.text(input.docNumber, margin + 2.5 + lbl1W, y + 5.5);

    const midX = margin + contentW * 0.42;
    doc.setFont('helvetica', 'bold');
    doc.text(`${input.docDateLabel}:`, midX, y + 5.5);
    const lbl2W = doc.getTextWidth(`${input.docDateLabel}: `);
    doc.setFont('helvetica', 'normal');
    doc.text(fmtDate(input.docDate), midX + lbl2W, y + 5.5);

    if (input.dueDate && input.dueDateLabel) {
      const dueStr = fmtDate(input.dueDate);
      doc.setFont('helvetica', 'normal');
      const dValW = doc.getTextWidth(dueStr);
      doc.text(dueStr, pageW - margin - 2.5, y + 5.5, { align: 'right' });
      doc.setFont('helvetica', 'bold');
      doc.text(`${input.dueDateLabel}:`, pageW - margin - 2.5 - dValW - 1.5, y + 5.5, {
        align: 'right',
      });
    }

    y += 13;

    // BILL TO section
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(8);
    doc.setTextColor(71, 85, 105);
    doc.text('BILL TO', margin, y);
    y += 4.5;

    doc.setFont('helvetica', 'bold');
    doc.setFontSize(9.8);
    doc.setTextColor(17, 24, 39);
    drawTextSafe(doc, input.partyName || 'Walk-in Customer', margin, y, { fontSize: 9.8, bold: true });
    y += 4.2;

    doc.setFont('helvetica', 'normal');
    doc.setFontSize(8.3);
    doc.setTextColor(55, 65, 81);
    if (input.partyPhone.trim()) {
      doc.text(`Mobile: ${input.partyPhone.trim()}`, margin, y);
      y += 3.8;
    }
    const fullPartyAddr = [input.partyAddress.replace(/\n+/g, ', ').trim(), input.partyPincode.trim()]
      .filter(Boolean)
      .join(' - ');
    if (fullPartyAddr) {
      const wrapped = doc.splitTextToSize(fullPartyAddr, 115);
      for (const ln of wrapped.slice(0, 2)) {
        drawTextSafe(doc, ln, margin, y, { fontSize: 8.3 });
        y += 3.8;
      }
    }
    const posGstin: string[] = [];
    if (input.partyPlaceOfSupply.trim()) posGstin.push(`Place of Supply: ${input.partyPlaceOfSupply.trim()}`);
    if (input.partyGstin.trim()) posGstin.push(`GSTIN: ${input.partyGstin.trim().toUpperCase()}`);
    if (posGstin.length > 0) {
      doc.text(posGstin.join('  ·  '), margin, y);
      y += 4;
    }
    if (input.transporterMeta) {
      doc.text(input.transporterMeta, margin, y);
      y += 4;
    }

    return y + 3;
  };

  const drawTableHeader = (y: number): number => {
    doc.setDrawColor(17, 24, 39);
    doc.setLineWidth(0.75);
    doc.line(margin, y, pageW - margin, y);
    y += 5;
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(7.8);
    doc.setTextColor(17, 24, 39);
    for (const c of cols) {
      const tx =
        c.align === 'center' ? (c.xLeft + c.xRight) / 2 : c.align === 'right' ? c.xRight - 1 : c.xLeft + 1;
      doc.text(c.label, tx, y, { align: c.align });
    }
    y += 2.5;
    doc.setLineWidth(0.55);
    doc.line(margin, y, pageW - margin, y);
    return y;
  };

  // Explicit footer height reserved strictly at the very bottom of the final page
  const termsLines = getParsedInvoiceTerms(profile);
  const termsRowCount = Math.min(termsLines.length, 6);
  const footerHeight = Math.max(76, 56 + termsRowCount * 4.2);
  const footerTopY = pageH - margin - footerHeight;
  const maxRowYWithFooter = footerTopY - 12; // Room for SUBTOTAL bar before anchored footer
  const maxRowYIntermediate = pageH - margin - 14;

  let curY = drawHeaderAndParty();
  curY = drawTableHeader(curY);

  const rowH = 8.2;
  let totalQty = 0;

  for (let i = 0; i < input.items.length; i++) {
    const it = input.items[i];
    totalQty += it.quantity;

    const itemTitle = `${it.productName}${it.packLabel ? ` - ${it.packLabel}` : ''}`.toUpperCase();
    const titleLines = doc.splitTextToSize(itemTitle, itemsCol.xRight - itemsCol.xLeft - 2);
    const neededH = Math.max(rowH, titleLines.length * 3.8 + 4.4);

    if (curY + neededH > maxRowYIntermediate) {
      doc.setFont('helvetica', 'italic');
      doc.setFontSize(7.8);
      doc.setTextColor(100, 116, 139);
      doc.text('Continued on next page...', pageW - margin, pageH - margin - 2, { align: 'right' });
      doc.addPage();
      curY = drawTableHeader(14);
    }

    const rowTop = curY;
    const textY = rowTop + 5.2;
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(8.2);
    doc.setTextColor(17, 24, 39);

    for (const c of cols) {
      const tx =
        c.align === 'center' ? (c.xLeft + c.xRight) / 2 : c.align === 'right' ? c.xRight - 1 : c.xLeft + 1;
      if (c.key === 'idx') {
        doc.text(String(i + 1), tx, textY);
      } else if (c.key === 'items') {
        titleLines.forEach((ln: string, li: number) => {
          drawTextSafe(doc, ln, tx, textY + li * 3.8, { fontSize: 8.2 });
        });
      } else if (c.key === 'hsn') {
        doc.text(it.hsnCode || '-', tx, textY, { align: 'center' });
      } else if (c.key === 'qty') {
        const qText = `${it.quantity}${it.packLabel ? ' PACK' : ''}`;
        doc.text(qText, tx, textY, { align: 'center' });
      } else if (c.key === 'rate') {
        doc.text(fmtNum(it.unitPrice), tx, textY, { align: 'right' });
      } else if (c.key === 'taxable') {
        const taxBase = it.taxableAmount > 0 ? it.taxableAmount : orderItemLineSubtotal(it);
        doc.text(fmtNum(taxBase), tx, textY, { align: 'right' });
      } else if (c.key === 'gstPct') {
        doc.text(`${it.gstPercent.toFixed(0)}%`, tx, textY, { align: 'center' });
      } else if (c.key === 'taxAmt') {
        doc.text(fmtNum(it.taxAmount), tx, textY, { align: 'right' });
      } else if (c.key === 'amount') {
        doc.text(fmtNum(orderItemLineSubtotal(it)), tx, textY, { align: 'right' });
      }
    }

    curY += neededH;
    doc.setDrawColor(226, 232, 240);
    doc.setLineWidth(0.25);
    doc.line(margin, curY, pageW - margin, curY);
  }

  // If items ran below maxRowYWithFooter, put Subtotal + Final Footer cleanly on a new final page
  if (curY > maxRowYWithFooter) {
    doc.setFont('helvetica', 'italic');
    doc.setFontSize(7.8);
    doc.setTextColor(100, 116, 139);
    doc.text('Continued on next page...', pageW - margin, pageH - margin - 2, { align: 'right' });
    doc.addPage();
    curY = 18;
  }

  // Shaded SUBTOTAL Bar directly anchored above the footer
  const subBarY = Math.min(curY + 3, footerTopY - 12);
  const subBarH = 8.2;
  doc.setDrawColor(17, 24, 39);
  doc.setLineWidth(0.7);
  doc.line(margin, subBarY, pageW - margin, subBarY);
  doc.setFillColor(245, 247, 249);
  doc.rect(margin, subBarY + 0.3, contentW, subBarH - 0.6, 'F');
  doc.line(margin, subBarY + subBarH, pageW - margin, subBarY + subBarH);

  const subTextY = subBarY + 5.6;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(8.5);
  doc.setTextColor(17, 24, 39);
  doc.text('SUBTOTAL', itemsCol.xLeft + 1, subTextY);

  // Align totalQty directly underneath the QTY. column!
  const qtyCenterX = (qtyCol.xLeft + qtyCol.xRight) / 2;
  doc.text(String(totalQty), qtyCenterX, subTextY, { align: 'center' });

  if (showPrice) {
    drawRupeeAmount(doc, input.subtotal, pageW - margin - 1, subTextY, {
      fontSize: 8.8,
      bold: true,
    });
  }

  // ---------------- ANCHORED LAST-PAGE-ONLY LOWER FOOTER ----------------
  let leftY = footerTopY;
  const leftColW = 104;
  const rightColX = margin + 114;
  const rightColEndX = pageW - margin;

  // LEFT SIDE: BANK DETAILS + PAYMENT QR CODE + TERMS AND CONDITIONS
  const hasStructuredBank = Boolean(
    profile.bankAccountName.trim() ||
      profile.bankIfscCode.trim() ||
      profile.bankAccountNumber.trim() ||
      profile.bankNameBranch.trim(),
  );

  if (hasStructuredBank || profile.paymentBankLabel.trim()) {
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(8);
    doc.setTextColor(17, 24, 39);
    doc.text('BANK DETAILS', margin, leftY);
    leftY += 4.3;
    doc.setFontSize(7.8);
    const bankRows: Array<[string, string]> = [];
    if (profile.bankAccountName.trim()) bankRows.push(['Name:', profile.bankAccountName.trim()]);
    if (profile.bankIfscCode.trim()) bankRows.push(['IFSC Code:', profile.bankIfscCode.trim().toUpperCase()]);
    if (profile.bankAccountNumber.trim()) bankRows.push(['Account No:', profile.bankAccountNumber.trim()]);
    if (profile.bankNameBranch.trim()) bankRows.push(['Bank:', profile.bankNameBranch.trim()]);
    if (bankRows.length === 0 && profile.paymentBankLabel.trim()) {
      bankRows.push(['Bank:', profile.paymentBankLabel.trim()]);
    }
    for (const [k, v] of bankRows) {
      doc.setFont('helvetica', 'normal');
      doc.setTextColor(71, 85, 105);
      doc.text(k, margin, leftY);
      doc.setTextColor(17, 24, 39);
      const vLines = doc.splitTextToSize(v, 72);
      vLines.forEach((vl: string, idx: number) => {
        doc.text(vl, margin + 26, leftY + idx * 3.6);
      });
      leftY += Math.max(3.8, vLines.length * 3.6 + 0.4);
    }
    leftY += 2.5;
  }

  // PAYMENT QR CODE + UPI ID + Full-Color Payment App Badges
  if (showPrice && (qrFlat || profile.upiId.trim())) {
    const qrBlockTop = leftY;
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(8);
    doc.setTextColor(17, 24, 39);
    doc.text('PAYMENT QR CODE', margin, leftY);
    leftY += 4.2;

    if (profile.upiId.trim()) {
      doc.setFont('helvetica', 'normal');
      doc.setFontSize(7.6);
      doc.setTextColor(71, 85, 105);
      doc.text('UPI ID:', margin, leftY);
      leftY += 3.6;
      doc.setTextColor(17, 24, 39);
      const upiWrapped = doc.splitTextToSize(profile.upiId.trim(), 56);
      for (const ul of upiWrapped.slice(0, 2)) {
        doc.text(ul, margin, leftY);
        leftY += 3.5;
      }
      leftY += 1.5;
    }

    drawColorUpiBrandRow(doc, margin, leftY);
    leftY += 6.5;

    if (qrFlat) {
      const qrSize = 23;
      doc.addImage(qrFlat.dataUrl, 'PNG', margin + 62, qrBlockTop - 1, qrSize, qrSize);
      leftY = Math.max(leftY, qrBlockTop + qrSize + 2);
    }
    leftY += 1.5;
  }

  // TERMS AND CONDITIONS (anchored cleanly at bottom left)
  const termsStartY = Math.max(leftY + 1, pageH - margin - termsRowCount * 3.8 - 6);
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(7.8);
  doc.setTextColor(17, 24, 39);
  doc.text('TERMS AND CONDITIONS', margin, termsStartY);
  let ty = termsStartY + 3.8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(7.3);
  doc.setTextColor(55, 65, 81);
  for (const line of termsLines.slice(0, 6)) {
    const wrapped = doc.splitTextToSize(line, leftColW);
    for (const wl of wrapped.slice(0, 2)) {
      drawTextSafe(doc, wl, margin, ty, { fontSize: 7.3 });
      ty += 3.5;
    }
  }

  // RIGHT SIDE OF FOOTER: Charges / Totals / Words / Color Authorised Signature
  let rightY = footerTopY;
  if (showPrice) {
    const drawSummaryRow = (label: string, amt: number, opts?: { bold?: boolean }) => {
      doc.setFont('helvetica', opts?.bold ? 'bold' : 'normal');
      doc.setFontSize(opts?.bold ? 8.8 : 8.1);
      doc.setTextColor(17, 24, 39);
      doc.text(label, rightColX, rightY);
      drawRupeeAmount(doc, amt, rightColEndX, rightY, {
        fontSize: opts?.bold ? 8.8 : 8.1,
        bold: opts?.bold,
      });
      rightY += 4.8;
    };

    if (input.discountAmount > 0.01) {
      drawSummaryRow('Discount (-)', input.discountAmount);
    }
    if (input.showGstColumns && input.totalTax > 0.01) {
      if (input.isInterState) {
        drawSummaryRow('IGST', input.totalTax);
      } else {
        const half = Math.round((input.totalTax / 2) * 100) / 100;
        drawSummaryRow('CGST', half);
        drawSummaryRow('SGST', Math.round((input.totalTax - half) * 100) / 100);
      }
    }
    if (input.deliveryCharge > 0.01) {
      const delLabel = profile.courierName.trim()
        ? `${profile.courierName.trim()} Charges`
        : 'Delivery Charges';
      drawSummaryRow(delLabel, input.deliveryCharge);
    }

    doc.setDrawColor(203, 213, 225);
    doc.setLineWidth(0.35);
    doc.line(rightColX, rightY - 2, rightColEndX, rightY - 2);
    rightY += 1.5;

    drawSummaryRow('Total Amount', input.totalAmount, { bold: true });

    doc.line(rightColX, rightY - 2.2, rightColEndX, rightY - 2.2);
    rightY += 1.2;

    drawSummaryRow('Received Amount', input.paidAmount);
    if (input.balanceDue > 0.01) {
      drawSummaryRow('Balance Due', input.balanceDue, { bold: true });
    }

    rightY += 1.5;
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(7.6);
    doc.setTextColor(17, 24, 39);
    doc.text('Total Amount (in words)', rightColEndX, rightY, { align: 'right' });
    rightY += 3.6;
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(7.5);
    doc.setTextColor(55, 65, 81);
    const wordsLines = doc.splitTextToSize(numberToIndianWords(input.totalAmount), rightColEndX - rightColX + 6);
    for (const wl of wordsLines.slice(0, 2)) {
      doc.text(wl, rightColEndX, rightY, { align: 'right' });
      rightY += 3.5;
    }
  }

  // Authorised Signatory anchored at bottom-right (Color signature image on white!)
  const sigLabelBottomY = pageH - margin - 2;
  const sigBoxH = 15;
  if (sigFlat) {
    const maxSigW = 42;
    const ratio = Math.min(maxSigW / sigFlat.width, sigBoxH / sigFlat.height);
    const sw = sigFlat.width * ratio;
    const sh = sigFlat.height * ratio;
    doc.addImage(
      sigFlat.dataUrl,
      'PNG',
      rightColEndX - sw,
      sigLabelBottomY - sh - 8.5,
      sw,
      sh,
    );
  }
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(7.5);
  doc.setTextColor(17, 24, 39);
  doc.text('AUTHORISED SIGNATORY FOR', rightColEndX, sigLabelBottomY - 4, { align: 'right' });
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(7.8);
  drawTextSafe(doc, businessTitle, rightColEndX, sigLabelBottomY, {
    align: 'right',
    fontSize: 7.8,
  });

  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: input.filename };
}

export async function generateOrderInvoicePdf(
  order: OrderModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const isTaxInvoice =
    profile.gstRegime === 'regular' && (order.totalTax > 0 || Boolean(order.customerGstin.trim()));
  const title = isTaxInvoice ? 'TAX INVOICE' : 'BILL OF SUPPLY';
  const docNo = getOrderDisplayInvoiceNumber(order);
  const due = order.dueDate ?? getEffectiveDueDate(profile, order.createdAt);
  const items: OrderItem[] =
    order.items.length > 0
      ? order.items
      : [
          {
            productId: '',
            productName: order.packSummary || 'Order Items',
            packLabel: '',
            quantity: 1,
            unitPrice: order.subtotal || order.totalAmount,
            deliveryPerUnit: 0,
            hsnCode: '2103',
            gstPercent: 0,
            gstInclusive: true,
            taxableAmount: order.taxableSubtotal || order.totalAmount,
            taxAmount: order.totalTax,
          },
        ];

  return buildUnifiedCommercialPdf(
    {
      docTitle: title,
      docNumberLabel: 'Invoice No.',
      docNumber: docNo,
      docDateLabel: 'Invoice Date',
      docDate: order.createdAt,
      dueDateLabel: 'Due Date',
      dueDate: due,
      partyName: order.customerName,
      partyPhone: order.phone,
      partyAddress: order.address,
      partyPincode: order.pincode,
      partyPlaceOfSupply: order.placeOfSupply,
      partyGstin: order.customerGstin,
      isInterState: order.isInterState,
      items,
      subtotal: order.subtotal || order.totalAmount,
      discountAmount: order.discountAmount,
      taxableSubtotal: order.taxableSubtotal,
      totalTax: order.totalTax,
      deliveryCharge: order.deliveryCharge,
      totalAmount: order.totalAmount,
      paidAmount: getOrderEffectivePaidAmount(order),
      balanceDue: getOrderBalanceDue(order),
      showGstColumns: isTaxInvoice,
      upiRefId: order.upiRefId || docNo,
      filename: `${docNo.replace(/[^A-Za-z0-9_-]/g, '_')}.pdf`,
    },
    profile,
  );
}

export async function generateQuotationPdf(
  quote: QuotationModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const showGst = profile.gstRegime === 'regular' && quote.totalTax > 0;
  return buildUnifiedCommercialPdf(
    {
      docTitle: 'QUOTATION',
      docNumberLabel: 'Quote No.',
      docNumber: quote.quoteNumber,
      docDateLabel: 'Quote Date',
      docDate: quote.createdAt,
      dueDateLabel: 'Valid Until',
      dueDate: quote.validUntil,
      partyName: quote.customerName,
      partyPhone: quote.phone,
      partyAddress: quote.address,
      partyPincode: quote.pincode,
      partyPlaceOfSupply: quote.placeOfSupply,
      partyGstin: quote.customerGstin,
      isInterState: quote.isInterState,
      items: quote.items,
      subtotal: quote.subtotal || quote.totalAmount,
      discountAmount: quote.discountAmount,
      taxableSubtotal: quote.taxableSubtotal,
      totalTax: quote.totalTax,
      deliveryCharge: quote.deliveryCharge,
      totalAmount: quote.totalAmount,
      paidAmount: 0,
      balanceDue: quote.totalAmount,
      showGstColumns: showGst,
      filename: `${quote.quoteNumber.replace(/[^A-Za-z0-9_-]/g, '_')}.pdf`,
    },
    profile,
  );
}

export async function generateSaleDocumentPdf(
  sdoc: SaleDocumentModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const titleMap: Record<SaleDocumentModel['docType'], string> = {
    proforma: 'PROFORMA INVOICE',
    sale_order: 'SALE ORDER',
    delivery_challan: 'DELIVERY CHALLAN',
  };
  const labelMap: Record<SaleDocumentModel['docType'], string> = {
    proforma: 'Proforma No.',
    sale_order: 'Order No.',
    delivery_challan: 'Challan No.',
  };
  const showGst =
    sdoc.docType !== 'delivery_challan' &&
    profile.gstRegime === 'regular' &&
    sdoc.totalTax > 0;
  const transporterMeta =
    sdoc.vehicleNumber || sdoc.transporterName
      ? `Transport: ${[sdoc.transporterName, sdoc.vehicleNumber].filter(Boolean).join(' · ')}`
      : undefined;

  return buildUnifiedCommercialPdf(
    {
      docTitle: titleMap[sdoc.docType],
      docNumberLabel: labelMap[sdoc.docType],
      docNumber: sdoc.docNumber,
      docDateLabel: 'Date',
      docDate: sdoc.docDate,
      dueDateLabel: sdoc.dueDate ? 'Due Date' : undefined,
      dueDate: sdoc.dueDate,
      partyName: sdoc.customerName,
      partyPhone: sdoc.phone,
      partyAddress: sdoc.address,
      partyPincode: sdoc.pincode,
      partyPlaceOfSupply: sdoc.placeOfSupply,
      partyGstin: sdoc.customerGstin,
      isInterState: sdoc.isInterState,
      items: sdoc.items,
      subtotal: sdoc.subtotal || sdoc.totalAmount,
      discountAmount: sdoc.discountAmount,
      taxableSubtotal: sdoc.taxableSubtotal,
      totalTax: sdoc.totalTax,
      deliveryCharge: sdoc.deliveryCharge,
      totalAmount: sdoc.totalAmount,
      paidAmount: 0,
      balanceDue: sdoc.totalAmount,
      showGstColumns: showGst,
      hidePriceOnPdf: sdoc.docType === 'delivery_challan' && sdoc.hidePriceOnPdf,
      transporterMeta,
      filename: `${sdoc.docNumber.replace(/[^A-Za-z0-9_-]/g, '_')}.pdf`,
    },
    profile,
  );
}

export async function generateThermalReceiptPdf(
  order: OrderModel,
  profile: BusinessProfile,
  paperWidthMm: number = 80,
): Promise<GeneratedPdfResult> {
  const w = paperWidthMm <= 60 ? 58 : 80;
  const h = Math.max(120, 95 + order.items.length * 10);
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: [w, h] });
  const m = 4;
  let y = 7;

  doc.setFont('helvetica', 'bold');
  doc.setFontSize(10);
  doc.text((profile.brandName || 'ORDERDESK').toUpperCase(), w / 2, y, { align: 'center' });
  y += 4;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(7);
  if (profile.phone) {
    doc.text(`Ph: ${profile.phone}`, w / 2, y, { align: 'center' });
    y += 3.5;
  }
  doc.line(m, y, w - m, y);
  y += 4;
  doc.text(`Bill: ${getOrderDisplayInvoiceNumber(order)}`, m, y);
  doc.text(fmtDate(order.createdAt), w - m, y, { align: 'right' });
  y += 3.5;
  doc.text(`Cust: ${order.customerName}`, m, y);
  y += 3.5;
  doc.line(m, y, w - m, y);
  y += 4;

  for (const it of order.items) {
    doc.setFont('helvetica', 'bold');
    doc.text(`${it.productName} (${it.packLabel})`, m, y);
    y += 3.5;
    doc.setFont('helvetica', 'normal');
    doc.text(`${it.quantity} x Rs.${it.unitPrice.toFixed(2)}`, m + 2, y);
    doc.text(`Rs.${orderItemLineSubtotal(it).toFixed(2)}`, w - m, y, { align: 'right' });
    y += 4;
  }
  doc.line(m, y, w - m, y);
  y += 4.5;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(9);
  doc.text('TOTAL', m, y);
  doc.text(`Rs.${order.totalAmount.toFixed(2)}`, w - m, y, { align: 'right' });
  y += 5;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(7);
  doc.text(`Paid (${order.paymentMode}): Rs.${getOrderEffectivePaidAmount(order).toFixed(2)}`, m, y);
  y += 6;
  doc.text('Thank you for your business!', w / 2, y, { align: 'center' });

  const blob = doc.output('blob');
  return {
    blob,
    url: URL.createObjectURL(blob),
    filename: `Receipt_${getOrderDisplayInvoiceNumber(order).replace(/[^A-Za-z0-9_-]/g, '_')}.pdf`,
  };
}

export async function generatePackingSlipsPdf(
  orders: OrderModel[],
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const margin = 12;
  orders.forEach((o, idx) => {
    if (idx > 0) doc.addPage();
    let y = 16;
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(13);
    doc.text(`PACKING SLIP · ${getOrderDisplayInvoiceNumber(o)}`, margin, y);
    y += 6;
    doc.setFont('helvetica', 'normal');
    doc.setFontSize(9);
    doc.text(`From: ${profile.brandName} (${profile.phone})`, margin, y);
    y += 6;
    doc.line(margin, y, 198, y);
    y += 7;
    doc.setFont('helvetica', 'bold');
    doc.text('DELIVER TO:', margin, y);
    y += 5;
    doc.setFont('helvetica', 'normal');
    doc.text(o.customerName, margin, y);
    y += 4.5;
    doc.text(`Phone: ${o.phone}`, margin, y);
    y += 4.5;
    const addr = doc.splitTextToSize(`${o.address} - ${o.pincode} (${o.placeOfSupply})`, 170);
    doc.text(addr, margin, y);
    y += addr.length * 4.5 + 4;
    if (o.paymentMode === 'COD') {
      doc.setFont('helvetica', 'bold');
      doc.text(`COD COLLECTIBLE: Rs. ${getOrderBalanceDue(o).toFixed(2)}`, margin, y);
      y += 6;
    }
    doc.line(margin, y, 198, y);
    y += 6;
    doc.setFont('helvetica', 'bold');
    doc.text('ITEMS TO PACK:', margin, y);
    y += 5;
    doc.setFont('helvetica', 'normal');
    for (const it of o.items) {
      doc.text(`[ ]  ${it.productName} (${it.packLabel})   x ${it.quantity}`, margin, y);
      y += 5;
    }
  });
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: 'OrderDesk_Packing_Slips.pdf' };
}

export async function generatePickListPdf(
  orders: OrderModel[],
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const agg = new Map<string, { name: string; pack: string; qty: number }>();
  for (const o of orders) {
    for (const it of o.items) {
      const k = `${it.productName}__${it.packLabel}`;
      const cur = agg.get(k);
      agg.set(k, { name: it.productName, pack: it.packLabel, qty: (cur?.qty ?? 0) + it.quantity });
    }
  }
  let y = 16;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(13);
  doc.text(`WAREHOUSE PICK LIST (${orders.length} Orders) — ${profile.brandName}`, 14, y);
  y += 8;
  doc.setFontSize(9.5);
  doc.text('Product / Variant', 14, y);
  doc.text('Total Qty to Pick', 180, y, { align: 'right' });
  y += 2.5;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'normal');
  for (const row of agg.values()) {
    doc.text(`${row.name} (${row.pack})`, 14, y);
    doc.text(String(row.qty), 180, y, { align: 'right' });
    y += 6;
  }
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: 'OrderDesk_Pick_List.pdf' };
}

export async function generatePaymentVoucherPdf(
  voucher: PaymentVoucherModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const isPayIn = voucher.voucherType === 'payment_in';
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(profile.brandName || 'OrderDesk', 14, y);
  doc.text(isPayIn ? 'PAYMENT-IN RECEIPT' : 'PAYMENT-OUT VOUCHER', 196, y, { align: 'right' });
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(10);
  doc.text(`Voucher No: ${voucher.voucherNumber}`, 14, y);
  doc.text(`Date: ${fmtDate(voucher.date)}`, 196, y, { align: 'right' });
  y += 6;
  doc.text(`Party: ${voucher.partyName} (${voucher.partyPhone || '-'})`, 14, y);
  y += 6;
  doc.text(`Payment Mode: ${voucher.paymentMode}   Ref: ${voucher.referenceNo || '-'}`, 14, y);
  y += 10;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(12);
  doc.text(`${isPayIn ? 'Amount Received' : 'Amount Paid'}: Rs. ${voucher.totalAmount.toFixed(2)}`, 14, y);
  y += 6;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  doc.text(`In words: ${numberToIndianWords(voucher.totalAmount)}`, 14, y);
  y += 10;
  if (voucher.allocations.length > 0) {
    doc.setFont('helvetica', 'bold');
    doc.text('Bill Allocations:', 14, y);
    y += 5;
    doc.setFont('helvetica', 'normal');
    for (const al of voucher.allocations) {
      doc.text(`${al.targetNumber}: Rs. ${al.allocatedAmount.toFixed(2)}`, 18, y);
      y += 5;
    }
  }
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `${voucher.voucherNumber}.pdf` };
}

export async function generateCreditDebitNotePdf(
  note: CreditDebitNoteModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const isCn = note.noteType === 'credit_note';
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(profile.brandName || 'OrderDesk', 14, y);
  doc.text(isCn ? 'CREDIT NOTE (SALE RETURN)' : 'DEBIT NOTE (PURCHASE RETURN)', 196, y, { align: 'right' });
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9.5);
  doc.text(`Note No: ${note.noteNumber}  |  Ref Bill: ${note.linkedDocNumber || '-'}`, 14, y);
  doc.text(`Date: ${fmtDate(note.date)}`, 196, y, { align: 'right' });
  y += 6;
  doc.text(`Party: ${note.partyName} (${note.partyGstin || 'Unregistered'})`, 14, y);
  y += 6;
  doc.text(`Reason: ${note.reason}`, 14, y);
  y += 8;
  doc.setFont('helvetica', 'bold');
  doc.text('Item', 14, y);
  doc.text('Qty', 120, y, { align: 'right' });
  doc.text('Total', 196, y, { align: 'right' });
  y += 2;
  doc.line(14, y, 196, y);
  y += 5;
  doc.setFont('helvetica', 'normal');
  for (const it of note.items) {
    doc.text(`${it.name} ${it.packLabel ? `(${it.packLabel})` : ''}`, 14, y);
    doc.text(String(it.qty), 120, y, { align: 'right' });
    doc.text(`Rs.${it.lineTotal.toFixed(2)}`, 196, y, { align: 'right' });
    y += 5.5;
  }
  y += 4;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'bold');
  doc.text(`Total Value: Rs. ${note.totalAmount.toFixed(2)}`, 196, y, { align: 'right' });
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `${note.noteNumber}.pdf` };
}

export async function generatePurchaseOrderPdf(
  po: PurchaseOrderModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(profile.brandName || 'OrderDesk', 14, y);
  doc.text('PURCHASE ORDER', 196, y, { align: 'right' });
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9.5);
  doc.text(`PO No: ${po.poNumber}`, 14, y);
  doc.text(`Date: ${fmtDate(po.poDate)}`, 196, y, { align: 'right' });
  y += 6;
  doc.text(`Supplier: ${po.supplierName} (${po.supplierPhone || '-'})`, 14, y);
  y += 8;
  doc.setFont('helvetica', 'bold');
  doc.text('Material / Item', 14, y);
  doc.text('Qty', 120, y, { align: 'right' });
  doc.text('Rate', 155, y, { align: 'right' });
  doc.text('Total', 196, y, { align: 'right' });
  y += 2;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'normal');
  for (const it of po.items) {
    doc.text(it.name, 14, y);
    doc.text(`${it.qty} ${it.unit}`, 120, y, { align: 'right' });
    doc.text(it.unitRate.toFixed(2), 155, y, { align: 'right' });
    doc.text(it.lineTotal.toFixed(2), 196, y, { align: 'right' });
    y += 5.5;
  }
  y += 4;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'bold');
  doc.text(`Grand Total: Rs. ${po.grandTotal.toFixed(2)}`, 196, y, { align: 'right' });
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `${po.poNumber}.pdf` };
}

export async function generatePurchaseBillPdf(
  pur: PurchaseModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(profile.brandName || 'OrderDesk', 14, y);
  doc.text('PURCHASE BILL', 196, y, { align: 'right' });
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9.5);
  doc.text(`Bill No: ${pur.billNumber}`, 14, y);
  doc.text(`Date: ${fmtDate(pur.billDate)}`, 196, y, { align: 'right' });
  y += 6;
  doc.text(`Supplier: ${pur.supplierName} ${pur.supplierGstin ? `(${pur.supplierGstin})` : ''}`, 14, y);
  y += 8;
  for (const it of pur.items) {
    doc.text(`${it.name} — ${it.qty} ${it.unit} x Rs.${it.unitRate.toFixed(2)}`, 14, y);
    doc.text(`Rs.${it.lineTotal.toFixed(2)}`, 196, y, { align: 'right' });
    y += 5.5;
  }
  y += 4;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'bold');
  doc.text(`Grand Total: Rs. ${pur.grandTotal.toFixed(2)} (Paid: Rs. ${pur.paidAmount.toFixed(2)})`, 196, y, { align: 'right' });
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `Purchase_${pur.billNumber}.pdf` };
}

export async function generateStockTransferPdf(
  tr: StockTransferModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(profile.brandName || 'OrderDesk', 14, y);
  doc.text('STOCK TRANSFER NOTE', 196, y, { align: 'right' });
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9.5);
  doc.text(`Transfer No: ${tr.transferNumber}  (${tr.status.toUpperCase()})`, 14, y);
  doc.text(`Date: ${fmtDate(tr.transferDate)}`, 196, y, { align: 'right' });
  y += 6;
  doc.text(`From Unit: ${tr.fromUnitName}  →  To Unit: ${tr.toUnitName}`, 14, y);
  y += 6;
  if (tr.vehicleOrCourier) {
    doc.text(`Vehicle / Courier: ${tr.vehicleOrCourier}`, 14, y);
    y += 6;
  }
  y += 4;
  for (const it of tr.items) {
    doc.text(`${it.productName} (${it.packLabel}) — Qty: ${it.qty}`, 14, y);
    doc.text(`Rs.${(it.qty * it.unitRate).toFixed(2)}`, 196, y, { align: 'right' });
    y += 5.5;
  }
  y += 4;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'bold');
  doc.text(`Total Qty: ${tr.totalQty}   |   Value: Rs. ${tr.totalValue.toFixed(2)}`, 196, y, { align: 'right' });
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `${tr.transferNumber}.pdf` };
}

export async function generateAccountingReportsPdf(params: {
  profile: BusinessProfile;
  pnl: PnlSummary;
  gstr1: Gstr1Summary;
  gstr3b: Gstr3bSummary;
  balanceSheet: BalanceSheetSummary;
  accounts: AccountBalanceSummary[];
}): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 16;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(`${params.profile.brandName} — Financial & GST Reports`, 14, y);
  y += 8;
  doc.setFontSize(10);
  doc.text('1. Profit & Loss Summary', 14, y);
  y += 5;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  const pnlLines = [
    `Net Sales (Taxable): Rs. ${params.pnl.netSalesTaxable.toFixed(2)}`,
    `Other Income: Rs. ${params.pnl.otherIncome.toFixed(2)}`,
    `Net Purchases: Rs. ${params.pnl.netPurchasesTaxable.toFixed(2)}`,
    `Operating Expenses: Rs. ${params.pnl.totalExpenses.toFixed(2)}`,
    `Staff Payroll: Rs. ${params.pnl.staffPayrollExpense.toFixed(2)}`,
    `Estimated Net Profit: Rs. ${params.pnl.estimatedNetProfit.toFixed(2)}`,
  ];
  for (const l of pnlLines) {
    doc.text(l, 18, y);
    y += 5;
  }
  y += 4;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(10);
  doc.text('2. GSTR-3B Summary', 14, y);
  y += 5;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  doc.text(`Output Tax: Rs. ${params.gstr3b.outputTotal.toFixed(2)}  |  Eligible ITC: Rs. ${params.gstr3b.totalEligibleItc.toFixed(2)}`, 18, y);
  y += 5;
  doc.text(`Net GST Payable: Rs. ${params.gstr3b.netTaxPayable.toFixed(2)}  |  ITC Carry Forward: Rs. ${params.gstr3b.itcCarryForward.toFixed(2)}`, 18, y);
  y += 8;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(10);
  doc.text('3. Balance Sheet Snapshot', 14, y);
  y += 5;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(9);
  doc.text(`Total Assets: Rs. ${params.balanceSheet.totalAssets.toFixed(2)}  |  Total Liabilities: Rs. ${params.balanceSheet.totalLiabilities.toFixed(2)}`, 18, y);
  y += 5;
  doc.text(`Net Equity & Surplus: Rs. ${params.balanceSheet.netEquitySurplus.toFixed(2)}`, 18, y);
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: 'OrderDesk_Financial_GST_Report.pdf' };
}

export async function generatePartyStatementPdf(params: {
  title: string;
  partyName: string;
  rows: Array<{ date: Date; refNo: string; description: string; debit: number; credit: number; runningBalance: number }>;
  profile: BusinessProfile;
}): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 16;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(13);
  doc.text(`${params.profile.brandName} — ${params.title}`, 14, y);
  y += 6;
  doc.setFontSize(10);
  doc.text(`Party: ${params.partyName}`, 14, y);
  y += 6;
  doc.line(14, y, 196, y);
  y += 5;
  doc.setFontSize(8.5);
  doc.text('Date', 14, y);
  doc.text('Ref No', 38, y);
  doc.text('Particulars', 68, y);
  doc.text('Debit', 145, y, { align: 'right' });
  doc.text('Credit', 170, y, { align: 'right' });
  doc.text('Balance', 196, y, { align: 'right' });
  y += 3;
  doc.line(14, y, 196, y);
  y += 5;
  doc.setFont('helvetica', 'normal');
  for (const r of params.rows) {
    if (y > 275) {
      doc.addPage();
      y = 18;
    }
    doc.text(fmtDate(r.date), 14, y);
    doc.text(r.refNo.slice(0, 14), 38, y);
    doc.text(r.description.slice(0, 32), 68, y);
    doc.text(r.debit > 0 ? r.debit.toFixed(2) : '-', 145, y, { align: 'right' });
    doc.text(r.credit > 0 ? r.credit.toFixed(2) : '-', 170, y, { align: 'right' });
    doc.text(r.runningBalance.toFixed(2), 196, y, { align: 'right' });
    y += 5;
  }
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `Statement_${params.partyName.replace(/\s+/g, '_')}.pdf` };
}

export async function generatePassbookPdf(
  accountName: string,
  rows: PassbookRow[],
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 16;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(13);
  doc.text(`${profile.brandName} — Passbook: ${accountName}`, 14, y);
  y += 7;
  doc.line(14, y, 196, y);
  y += 6;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(8.5);
  for (const r of rows) {
    if (y > 275) {
      doc.addPage();
      y = 18;
    }
    doc.text(fmtDate(r.date), 14, y);
    doc.text(r.title.slice(0, 38), 38, y);
    doc.text(`${r.delta >= 0 ? '+' : ''}${r.delta.toFixed(2)}`, 165, y, { align: 'right' });
    doc.text(r.runningBalance.toFixed(2), 196, y, { align: 'right' });
    y += 5;
  }
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `Passbook_${accountName.replace(/\s+/g, '_')}.pdf` };
}

export async function generatePayslipPdf(
  run: PayrollRunModel,
  profile: BusinessProfile,
): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  let y = 18;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(14);
  doc.text(`${profile.brandName} — SALARY PAYSLIP`, 14, y);
  y += 7;
  doc.line(14, y, 196, y);
  y += 8;
  doc.setFont('helvetica', 'normal');
  doc.setFontSize(10);
  doc.text(`Employee: ${run.staffName} (${run.staffRole})`, 14, y);
  doc.text(`Month: ${run.monthKey}`, 196, y, { align: 'right' });
  y += 7;
  doc.text(`Earned Salary: Rs. ${run.earnedSalary.toFixed(2)}`, 14, y);
  y += 6;
  doc.text(`Overtime Bonus: Rs. ${run.overtimeBonus.toFixed(2)}   |   Commission: Rs. ${run.commissionBonus.toFixed(2)}`, 14, y);
  y += 6;
  doc.text(`Advance Deducted: -Rs. ${run.advanceDeducted.toFixed(2)}   |   Other Deductions: -Rs. ${run.otherDeductions.toFixed(2)}`, 14, y);
  y += 8;
  doc.setFont('helvetica', 'bold');
  doc.setFontSize(12);
  doc.text(`NET PAYABLE: Rs. ${run.netPayable.toFixed(2)} (${run.status})`, 14, y);
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `Payslip_${run.staffName}_${run.monthKey}.pdf` };
}

export async function generateBarcodeLabelsPdf(params: {
  products: ProductModel[];
  profile: BusinessProfile;
  grid: '2x6' | '3x8';
  copiesPerPack?: number;
}): Promise<GeneratedPdfResult> {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' });
  const cols = params.grid === '2x6' ? 2 : 3;
  const rows = params.grid === '2x6' ? 6 : 8;
  const margin = 10;
  const gap = 4;
  const cellW = (210 - margin * 2 - gap * (cols - 1)) / cols;
  const cellH = (297 - margin * 2 - gap * (rows - 1)) / rows;
  const copies = params.copiesPerPack ?? 1;

  const labels: Array<{ title: string; price: number; code: string }> = [];
  for (const p of params.products) {
    if (p.isDeleted || !p.active) continue;
    for (const pk of p.packs) {
      const code = pk.barcode || `${p.id.slice(0, 6)}-${pk.label}`.toUpperCase();
      for (let c = 0; c < copies; c++) {
        labels.push({ title: `${p.name} (${pk.label})`, price: pk.price, code });
      }
    }
  }

  let idx = 0;
  for (const lbl of labels) {
    const pos = idx % (cols * rows);
    if (idx > 0 && pos === 0) doc.addPage();
    const r = Math.floor(pos / cols);
    const c = pos % cols;
    const x = margin + c * (cellW + gap);
    const y = margin + r * (cellH + gap);
    doc.setDrawColor(203, 213, 225);
    doc.rect(x, y, cellW, cellH);
    doc.setFont('helvetica', 'bold');
    doc.setFontSize(8);
    doc.text(params.profile.brandName, x + cellW / 2, y + 5, { align: 'center' });
    doc.setFontSize(7.5);
    doc.text(lbl.title.slice(0, 28), x + cellW / 2, y + 10, { align: 'center' });
    doc.setFont('helvetica', 'normal');
    doc.text(`MRP: Rs.${lbl.price.toFixed(0)}`, x + cellW / 2, y + 15, { align: 'center' });
    const qrData = await generateQrDataUrl(lbl.code, 120);
    if (qrData) {
      doc.addImage(qrData, 'PNG', x + cellW / 2 - 6, y + 16.5, 12, 12);
    }
    doc.setFontSize(6.5);
    doc.text(lbl.code, x + cellW / 2, y + cellH - 2.5, { align: 'center' });
    idx++;
  }
  const blob = doc.output('blob');
  return { blob, url: URL.createObjectURL(blob), filename: `OrderDesk_Labels_${params.grid}.pdf` };
}
