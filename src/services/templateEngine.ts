import {
  BusinessProfile,
  OrderItem,
  ProductModel,
  TemplateModel,
  getEffectiveDueDate,
  getTemplateBodyForLang,
  orderItemLineSubtotal,
  buildProfileUpiUri,
} from '../types/models';

export function formatMoney(amount: number): string {
  if (amount === Math.round(amount)) {
    return `₹${Math.round(amount)}`;
  }
  return `₹${amount.toFixed(2)}`;
}

export function formatDiscount(discountAmount: number, discountPercent: number = 0): string {
  if (discountAmount <= 0) return '₹0';
  if (discountPercent > 0) {
    const pctText =
      discountPercent === Math.round(discountPercent)
        ? `${Math.round(discountPercent)}%`
        : `${discountPercent.toFixed(1)}%`;
    return `-${formatMoney(discountAmount)} (${pctText})`;
  }
  return `-${formatMoney(discountAmount)}`;
}

export function buildOrderItemsText(items: OrderItem[]): string {
  if (items.length === 0) return '';
  return items
    .map(
      (item, i) =>
        `${i + 1}. ${item.productName} (${item.packLabel}) — ${formatMoney(item.unitPrice)} × ${item.quantity} = *${formatMoney(
          orderItemLineSubtotal(item),
        )}*`,
    )
    .join('\n');
}

export function buildOrderBillBlock(params: {
  items: OrderItem[];
  subtotal: number;
  discountAmount?: number;
  discountPercent?: number;
  taxAmount?: number;
  exclusiveTaxAdded?: number;
  deliveryCharge: number;
  totalAmount: number;
  paidAmount?: number;
  balanceDue?: number;
  paymentStatus?: string;
  paymentMode?: string;
  customerName?: string;
  packSummary?: string;
}): string {
  const lines: string[] = ['*Order Summary*'];
  if (params.customerName?.trim()) {
    lines.push(`• *Customer:* ${params.customerName.trim()}`);
  }
  if (params.items.length > 0) {
    lines.push(buildOrderItemsText(params.items));
  } else if (params.packSummary?.trim()) {
    lines.push(`• ${params.packSummary.trim()}`);
  }
  lines.push('');
  lines.push(`• Product Total: ${formatMoney(params.subtotal)}`);
  if ((params.discountAmount ?? 0) > 0) {
    lines.push(
      `• Discount: ${formatDiscount(params.discountAmount!, params.discountPercent ?? 0)}`,
    );
  }
  if ((params.exclusiveTaxAdded ?? 0) > 0) {
    lines.push(`• GST (Extra): ${formatMoney(params.exclusiveTaxAdded!)}`);
  } else if ((params.taxAmount ?? 0) > 0) {
    lines.push(`• GST (Incl.): ${formatMoney(params.taxAmount!)}`);
  }
  const deliveryLine =
    params.deliveryCharge <= 0 ? '*Free Delivery*' : formatMoney(params.deliveryCharge);
  lines.push(`• Delivery Charge: ${deliveryLine}`);
  lines.push(`• *Grand Total: ${formatMoney(params.totalAmount)}*`);

  const payStatusClean = (params.paymentStatus || '').trim();
  const payModeClean = (params.paymentMode || '').trim();
  if (payStatusClean === 'Paid') {
    lines.push(`• *Payment Status:* Paid${payModeClean ? ` (${payModeClean})` : ''}`);
  } else if (payStatusClean === 'Partial') {
    lines.push(
      `• Paid Amount: ${formatMoney(params.paidAmount ?? 0)}${payModeClean ? ` (${payModeClean})` : ''}`,
    );
    lines.push(`• *Balance Due: ${formatMoney(params.balanceDue ?? 0)}*`);
  } else if (payModeClean === 'COD') {
    const codDue = (params.balanceDue ?? 0) > 0 ? params.balanceDue! : params.totalAmount;
    lines.push('• *Payment Mode:* Cash on Delivery (COD)');
    lines.push(`• *Payable on Delivery: ${formatMoney(codDue)}*`);
  } else if (payModeClean) {
    lines.push(`• Payment Mode: ${payModeClean} (${payStatusClean || 'Pending'})`);
  }
  return lines.join('\n').trim();
}

export function buildProductListText(
  products: ProductModel[],
  selectedProduct?: ProductModel | null,
): string {
  const list = selectedProduct
    ? [selectedProduct]
    : products.filter((p) => p.active && !p.isDeleted);
  if (list.length === 0) return 'Products will be updated soon.';
  const lines: string[] = [];
  let idx = 1;
  for (const product of list) {
    for (const pack of product.packs) {
      const taxText = pack.taxNote ? ` *(${pack.taxNote})*` : '';
      const deliveryText =
        pack.deliveryCharge <= 0
          ? '• *Free Delivery*'
          : `• Delivery Charge: ${formatMoney(pack.deliveryCharge)}`;
      lines.push(`*${idx}. ${product.name} (${pack.label})*`);
      lines.push(`• Price: ${formatMoney(pack.price)} only${taxText}`);
      lines.push(deliveryText);
      lines.push('');
      idx++;
    }
    if (product.highlights.length > 0) {
      lines.push('✨ *Highlights:*');
      for (const h of product.highlights) lines.push(h);
      lines.push('');
    }
  }
  return lines.join('\n').trim();
}

export function resolveOrderStage(params: {
  orderStatus: string;
  paymentStatus: string;
  paymentMode: string;
  hasItems?: boolean;
  isPromotional?: boolean;
}): string {
  if (params.orderStatus === 'Review Sent') return 'review';
  if (params.orderStatus === 'Dispatched' || params.orderStatus === 'Delivered') return 'dispatched';
  if (params.isPromotional) return 'promotion';
  if (params.paymentStatus === 'Paid') return 'paid';
  if (params.paymentMode === 'COD') return 'cod';
  if (!(params.hasItems ?? true) && params.orderStatus === 'New Inquiry') return 'address';
  return 'payment';
}

export function findTemplateForStage(
  templates: TemplateModel[],
  stage: string,
): TemplateModel | null {
  if (templates.length === 0) return null;
  return (
    templates.find((t) => t.stage === stage && !t.productId) ??
    templates.find((t) => t.stage === stage) ??
    templates[0]
  );
}

export function renderTemplate(params: {
  templateBody: string;
  profile: BusinessProfile;
  products: ProductModel[];
  selectedProduct?: ProductModel | null;
  orderItems?: OrderItem[];
  subtotal?: number;
  discountAmount?: number;
  discountPercent?: number;
  taxAmount?: number;
  exclusiveTaxAdded?: number;
  deliveryCharge?: number;
  totalAmount?: number;
  paidAmount?: number;
  balanceDue?: number;
  paymentStatus?: string;
  paymentMode?: string;
  customerName?: string;
  customerPhone?: string;
  customerAddress?: string;
  invoiceNumber?: string;
  packSummary?: string;
  trackingId?: string;
  dueDate?: Date | null;
  includeOrderBillHeader?: boolean;
  includeCustomerNameIfMissing?: boolean;
}): string {
  const { profile, products } = params;
  const orderItems = params.orderItems ?? [];
  const activeProd = params.selectedProduct ?? (products.length > 0 ? products[0] : null);
  const deliveryCharge = params.deliveryCharge ?? 0;
  const deliveryLine = deliveryCharge <= 0 ? '*Free Delivery*' : formatMoney(deliveryCharge);
  const itemsText =
    orderItems.length > 0
      ? buildOrderItemsText(orderItems)
      : params.packSummary
        ? `• ${params.packSummary}`
        : activeProd?.name ?? 'Order';
  const cleanCustomerName = (params.customerName || '').trim();
  const billBlock = buildOrderBillBlock({
    items: orderItems,
    subtotal: params.subtotal ?? 0,
    discountAmount: params.discountAmount ?? 0,
    discountPercent: params.discountPercent ?? 0,
    taxAmount: params.taxAmount ?? 0,
    exclusiveTaxAdded: params.exclusiveTaxAdded ?? 0,
    deliveryCharge,
    totalAmount: params.totalAmount ?? 0,
    paidAmount: params.paidAmount ?? 0,
    balanceDue: params.balanceDue ?? 0,
    paymentStatus: params.paymentStatus ?? '',
    paymentMode: params.paymentMode ?? '',
    customerName: cleanCustomerName,
    packSummary: params.packSummary ?? '',
  });
  const discountLine = formatDiscount(params.discountAmount ?? 0, params.discountPercent ?? 0);
  const bal = params.balanceDue ?? 0;
  const tot = params.totalAmount ?? 0;
  const invNo = (params.invoiceNumber || '').trim();
  const upiPayUri = buildProfileUpiUri(profile, {
    amount: bal > 0.01 ? bal : tot > 0.01 ? tot : null,
    note: invNo ? `Bill ${invNo}` : profile.brandName,
    trRef: invNo,
  });
  const hasValidUpi = profile.upiId.trim().includes('@');
  const qrTokenReplacement =
    hasValidUpi && !params.templateBody.includes('{{upi_pay_link}}') && upiPayUri
      ? `UPI: ${profile.upiId.trim()} · ${upiPayUri}`
      : '';
  const resolvedDue = params.dueDate ?? getEffectiveDueDate(profile, new Date());
  const dueDateText = `${String(resolvedDue.getDate()).padStart(2, '0')}/${String(
    resolvedDue.getMonth() + 1,
  ).padStart(2, '0')}/${resolvedDue.getFullYear()}`;
  const structuredBankLines: string[] = [];
  if (profile.bankAccountName.trim()) structuredBankLines.push(`Name: ${profile.bankAccountName.trim()}`);
  if (profile.bankIfscCode.trim()) structuredBankLines.push(`IFSC: ${profile.bankIfscCode.trim().toUpperCase()}`);
  if (profile.bankAccountNumber.trim()) structuredBankLines.push(`A/C No: ${profile.bankAccountNumber.trim()}`);
  if (profile.bankNameBranch.trim()) structuredBankLines.push(`Bank: ${profile.bankNameBranch.trim()}`);
  const bankDetailsText =
    structuredBankLines.length > 0 ? structuredBankLines.join('\n') : profile.paymentBankLabel;

  const replacements: Record<string, string> = {
    '{{brand_logo}}': '',
    '{{payment_qr}}': qrTokenReplacement,
    '{{brand_name}}': profile.brandName,
    '{{tagline}}': profile.tagline,
    '{{phone}}': profile.phone,
    '{{business_email}}': profile.businessEmail.trim(),
    '{{gstin}}': profile.gstin,
    '{{pan_number}}': profile.panNumber.trim().toUpperCase(),
    '{{business_address}}': profile.businessAddress,
    '{{website}}': profile.website,
    '{{instagram_handle}}': profile.instagramHandle,
    '{{instagram_url}}': profile.instagramUrl,
    '{{review_url}}': profile.reviewUrl,
    '{{courier_name}}': profile.courierName,
    '{{tracking_url}}': profile.trackingUrl,
    '{{payment_bank}}': profile.paymentBankLabel,
    '{{bank_details}}': bankDetailsText,
    '{{upi_id}}': profile.upiId.trim(),
    '{{upi_pay_link}}': upiPayUri,
    '{{customer_name}}': cleanCustomerName || 'Customer',
    '{{customer_phone}}': (params.customerPhone || '').trim(),
    '{{customer_address}}': (params.customerAddress || '').trim(),
    '{{invoice_number}}': invNo,
    '{{due_date}}': dueDateText,
    '{{tax_amount}}': formatMoney(params.taxAmount ?? 0),
    '{{payment_status}}': (params.paymentStatus || '').trim(),
    '{{payment_mode}}': (params.paymentMode || '').trim(),
    '{{product_name}}': activeProd?.name ?? profile.brandName,
    '{{product_origin}}': activeProd?.origin ?? '',
    '{{product_highlights}}': activeProd?.highlights.join('\n') ?? '',
    '{{product_list}}': buildProductListText(products, params.selectedProduct),
    '{{order_items}}': itemsText,
    '{{order_bill}}': billBlock,
    '{{discount}}': discountLine,
    '{{subtotal}}': formatMoney(params.subtotal ?? 0),
    '{{delivery_charge}}': deliveryLine,
    '{{total_amount}}': formatMoney(tot),
    '{{paid_amount}}': formatMoney(params.paidAmount ?? 0),
    '{{balance_due}}': formatMoney(bal),
    '{{pack_summary}}': params.packSummary || activeProd?.name || 'Order',
    '{{tracking_id}}': (params.trackingId || '').trim() || 'RXXXXXXXXXX',
  };
  for (const cf of profile.customFields) {
    if (cf.key) replacements[`{{${cf.key}}}`] = cf.value;
  }

  const hasBillPlaceholder =
    params.templateBody.includes('{{order_bill}}') || params.templateBody.includes('{{order_items}}');
  let output = params.templateBody;
  for (const [k, v] of Object.entries(replacements)) {
    output = output.split(k).join(v);
  }
  output = output.replace(/\n{3,}/g, '\n\n').trim();

  if (params.includeOrderBillHeader && orderItems.length > 0 && !hasBillPlaceholder) {
    output = `${billBlock}\n\n${output}`;
  } else if (
    (params.includeOrderBillHeader || params.includeCustomerNameIfMissing) &&
    cleanCustomerName &&
    !output.toLowerCase().includes(cleanCustomerName.toLowerCase())
  ) {
    output = `*Customer:* ${cleanCustomerName}\n\n${output}`;
  }
  return output;
}

export function buildOrderStatusMessage(params: {
  profile: BusinessProfile;
  products: ProductModel[];
  templates: TemplateModel[];
  lang: string;
  orderStatus: string;
  paymentStatus: string;
  paymentMode: string;
  orderItems: OrderItem[];
  subtotal: number;
  discountAmount?: number;
  discountPercent?: number;
  taxAmount?: number;
  exclusiveTaxAdded?: number;
  deliveryCharge: number;
  totalAmount: number;
  paidAmount?: number;
  balanceDue?: number;
  customerName: string;
  customerPhone: string;
  customerAddress: string;
  invoiceNumber: string;
  packSummary: string;
  trackingId?: string;
  dueDate?: Date | null;
  stageOverride?: string;
  isPromotional?: boolean;
}): {
  stage: string;
  template: TemplateModel | null;
  message: string;
  includePaymentQr: boolean;
  includeBrandLogo: boolean;
} {
  const stage =
    params.stageOverride ??
    resolveOrderStage({
      orderStatus: params.orderStatus,
      paymentStatus: params.paymentStatus,
      paymentMode: params.paymentMode,
      hasItems: params.orderItems.length > 0,
      isPromotional: params.isPromotional,
    });
  const brand = params.profile.brandName.trim();
  const tagline = params.profile.tagline.trim();
  const footer = brand ? (tagline ? `*${brand}*\n\`${tagline}\`` : `*${brand}*`) : '';
  const cleanName = params.customerName.trim() || 'Customer';

  if (stage === 'promotion') {
    const itemLines =
      params.orderItems.length > 0
        ? params.orderItems
            .map((it, i) => `${i + 1}. ${it.productName} (${it.packLabel}) × ${it.quantity}`)
            .join('\n')
        : params.packSummary.trim()
          ? `• ${params.packSummary.trim()}`
          : '';
    const block = itemLines ? `\n${itemLines}\n` : '';
    let message = '';
    if (params.lang === 'en') {
      message =
        `👋 Hello *${cleanName}*,\n\n*Promotional / Complimentary Parcel Confirmed* 🎁\n${block}\n` +
        `• *Type:* Promotional Sample (No Payment Required)\nWe will share your ${params.profile.courierName} tracking details once dispatched.` +
        (footer ? `\n\n${footer}` : '');
    } else if (params.lang === 'manglish') {
      message =
        `👋 Namaskaram *${cleanName}*,\n\n*Promotional / Free Sample Parcel Confirmed* 🎁\n${block}\n` +
        `• *Type:* Promotion Sample (Payment venda)\nDispatch cheytha udan ${params.profile.courierName} Tracking ID share cheyyam.` +
        (footer ? `\n\n${footer}` : '');
    } else {
      message =
        `👋 നമസ്കാരം *${cleanName}*,\n\n*പ്രൊമോഷൻ / സൗജന്യ സാംപിൾ പാർസൽ തയ്യാറാണ്* 🎁\n${block}\n` +
        `• *വിഭാഗം:* പ്രൊമോഷൻ സാംപിൾ (പേയ്മെന്റ് ആവശ്യമില്ല)\n${params.profile.courierName} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.` +
        (footer ? `\n\n${footer}` : '');
    }
    return {
      stage: 'promotion',
      template: null,
      message,
      includePaymentQr: false,
      includeBrandLogo: Boolean(params.profile.logoBase64.trim()),
    };
  }

  if (stage === 'cod') {
    const billBlock = buildOrderBillBlock({
      items: params.orderItems,
      subtotal: params.subtotal,
      discountAmount: params.discountAmount,
      discountPercent: params.discountPercent,
      taxAmount: params.taxAmount,
      exclusiveTaxAdded: params.exclusiveTaxAdded,
      deliveryCharge: params.deliveryCharge,
      totalAmount: params.totalAmount,
      paidAmount: params.paidAmount,
      balanceDue: params.balanceDue,
      paymentStatus: params.paymentStatus,
      paymentMode: params.paymentMode,
      customerName: params.customerName,
      packSummary: params.packSummary,
    });
    let message = '';
    if (params.lang === 'en') {
      message =
        `👋 Hello *${cleanName}*,\n\n*Order Confirmed (Cash on Delivery)* ✅\n\n${billBlock}\n\n` +
        `Please keep the total amount ready in cash at the time of delivery.\nWe will share your ${params.profile.courierName} tracking details once dispatched.` +
        (footer ? `\n\n${footer}` : '');
    } else if (params.lang === 'manglish') {
      message =
        `👋 Namaskaram *${cleanName}*,\n\n*Order Confirmed (Cash on Delivery)* ✅\n\n${billBlock}\n\n` +
        `Parcel delivery samayathu thuka cash aayi kayyil karuthuka.\nDispatch cheytha udan ${params.profile.courierName} Tracking ID share cheyyam.` +
        (footer ? `\n\n${footer}` : '');
    } else {
      message =
        `👋 നമസ്കാരം *${cleanName}*,\n\n*Cash on Delivery ഓർഡർ സ്ഥിരീകരിച്ചു* ✅\n\n${billBlock}\n\n` +
        `ഓർഡർ ഡെലിവറി ലഭിക്കുമ്പോൾ തുക ക്യാഷ് ആയി നൽകാവുന്നതാണ്.\n${params.profile.courierName} വഴി ഡിസ്പാച്ച് ചെയ്ത ഉടൻ Tracking ID പങ്കുവെക്കുന്നതാണ്.` +
        (footer ? `\n\n${footer}` : '');
    }
    return {
      stage: 'cod',
      template: null,
      message,
      includePaymentQr: false,
      includeBrandLogo: false,
    };
  }

  const tpl = findTemplateForStage(params.templates, stage);
  let body = tpl ? getTemplateBodyForLang(tpl, params.lang) : 'Order Update';
  const wantsLogo = body.includes('{{brand_logo}}');
  const hasAnyQr =
    Boolean(params.profile.paymentQrBase64.trim()) || params.profile.upiId.trim().includes('@');
  const wantsQr = body.includes('{{payment_qr}}') || (stage === 'payment' && hasAnyQr);

  const paidAmount = params.paidAmount ?? 0;
  const balanceDue = params.balanceDue ?? 0;
  if (stage === 'payment' && params.paymentStatus === 'Partial' && balanceDue > 0 && !body.includes('{{balance_due}}')) {
    const dueNote =
      params.lang === 'en' || params.lang === 'manglish'
        ? `\n\n*Paid:* ${formatMoney(paidAmount)}  ·  *Balance Due:* ${formatMoney(balanceDue)}`
        : `\n\n*ലഭിച്ച തുക:* ${formatMoney(paidAmount)}  ·  *ബാക്കി അടയ്ക്കേണ്ടത്:* ${formatMoney(balanceDue)}`;
    body = `${body}${dueNote}`;
  }

  if (
    stage === 'payment' &&
    params.profile.upiId.trim().includes('@') &&
    !body.includes('{{upi_pay_link}}') &&
    !body.includes('{{payment_qr}}')
  ) {
    const upiAmt = balanceDue > 0.01 ? balanceDue : params.totalAmount;
    const upiUri = buildProfileUpiUri(params.profile, {
      amount: upiAmt > 0 ? upiAmt : null,
      note: params.invoiceNumber.trim() ? `Bill ${params.invoiceNumber.trim()}` : params.profile.brandName,
      trRef: params.invoiceNumber.trim(),
    });
    if (upiUri) {
      const upiNote =
        params.lang === 'en'
          ? `\n\n*UPI ID:* ${params.profile.upiId.trim()}\n*Pay directly via UPI:* ${upiUri}`
          : params.lang === 'manglish'
            ? `\n\n*UPI ID:* ${params.profile.upiId.trim()}\n*Direct UPI Pay Link:* ${upiUri}`
            : `\n\n*UPI ഐഡി:* ${params.profile.upiId.trim()}\n*UPI വഴി നേരിട്ട് പണമടയ്ക്കാൻ:* ${upiUri}`;
      body = `${body}${upiNote}`;
    }
  }

  const message = renderTemplate({
    templateBody: body,
    profile: params.profile,
    products: params.products,
    orderItems: params.orderItems,
    subtotal: params.subtotal,
    discountAmount: params.discountAmount,
    discountPercent: params.discountPercent,
    taxAmount: params.taxAmount,
    exclusiveTaxAdded: params.exclusiveTaxAdded,
    deliveryCharge: params.deliveryCharge,
    totalAmount: params.totalAmount,
    paidAmount: params.paidAmount,
    balanceDue: params.balanceDue,
    paymentStatus: params.paymentStatus,
    paymentMode: params.paymentMode,
    customerName: params.customerName,
    customerPhone: params.customerPhone,
    customerAddress: params.customerAddress,
    invoiceNumber: params.invoiceNumber,
    packSummary: params.packSummary,
    trackingId: params.trackingId,
    dueDate: params.dueDate,
    includeOrderBillHeader: stage === 'payment' || stage === 'paid',
    includeCustomerNameIfMissing: true,
  });

  return {
    stage,
    template: tpl,
    message,
    includePaymentQr: wantsQr,
    includeBrandLogo: wantsLogo,
  };
}

export function allAvailableTemplateVariables(profile: BusinessProfile): string[] {
  const base = [
    '{{brand_logo}}',
    '{{payment_qr}}',
    '{{customer_name}}',
    '{{brand_name}}',
    '{{tagline}}',
    '{{business_email}}',
    '{{gstin}}',
    '{{pan_number}}',
    '{{business_address}}',
    '{{invoice_number}}',
    '{{due_date}}',
    '{{product_name}}',
    '{{product_list}}',
    '{{product_origin}}',
    '{{product_highlights}}',
    '{{order_bill}}',
    '{{order_items}}',
    '{{subtotal}}',
    '{{discount}}',
    '{{tax_amount}}',
    '{{delivery_charge}}',
    '{{total_amount}}',
    '{{paid_amount}}',
    '{{balance_due}}',
    '{{payment_status}}',
    '{{payment_mode}}',
    '{{pack_summary}}',
    '{{tracking_id}}',
    '{{tracking_url}}',
    '{{courier_name}}',
    '{{payment_bank}}',
    '{{bank_details}}',
    '{{upi_id}}',
    '{{upi_pay_link}}',
    '{{review_url}}',
    '{{website}}',
    '{{instagram_handle}}',
    '{{instagram_url}}',
    '{{customer_phone}}',
    '{{customer_address}}',
  ];
  for (const cf of profile.customFields) {
    if (cf.key) base.push(`{{${cf.key}}}`);
  }
  return base;
}

export function filterTemplateVariables(vars: string[], rawQuery: string): string[] {
  const q = rawQuery.trim().toLowerCase();
  if (!q) return vars;
  const keywordAliases: Record<string, string[]> = {
    '{{brand_logo}}': ['logo', 'brand', 'image', 'photo', 'pic'],
    '{{payment_qr}}': ['qr', 'upi', 'pay', 'scan', 'gpay', 'phonepe'],
    '{{upi_pay_link}}': ['qr', 'upi', 'pay', 'link', 'gpay'],
    '{{upi_id}}': ['qr', 'upi', 'vpa', 'pay'],
    '{{payment_bank}}': ['bank', 'account', 'ifsc', 'pay'],
    '{{bank_details}}': ['bank', 'account', 'ifsc', 'pay'],
    '{{order_bill}}': ['bill', 'invoice', 'summary', 'items'],
    '{{invoice_number}}': ['bill', 'inv', 'number', 'no'],
    '{{due_date}}': ['due', 'date', 'validity', 'days'],
    '{{tracking_url}}': ['track', 'courier', 'dispatch', 'link'],
    '{{tracking_id}}': ['track', 'awb', 'courier', 'dispatch'],
    '{{gstin}}': ['gst', 'tax', 'gstin'],
    '{{pan_number}}': ['pan', 'tax', 'gst'],
    '{{business_email}}': ['email', 'mail', 'contact'],
    '{{tax_amount}}': ['gst', 'tax'],
    '{{balance_due}}': ['due', 'pending', 'balance'],
  };
  return vars.filter((token) => {
    const lower = token.toLowerCase();
    const stripped = lower.replace(/[{}_]/g, ' ');
    if (lower.includes(q) || stripped.includes(q)) return true;
    const aliases = keywordAliases[token];
    return Boolean(aliases && aliases.some((a) => a.includes(q) || q.includes(a)));
  });
}
