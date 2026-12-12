import { DeliveryRules, OrderItem, orderItemLineDelivery, orderItemLineSubtotal } from '../types/models';

export interface PriceBreakdown {
  subtotal: number;
  discountPercent: number;
  discountAmount: number;
  discountedSubtotal: number;
  taxableTotal: number;
  taxTotal: number;
  exclusiveTaxAdded: number;
  deliveryCharge: number;
  total: number;
  resolvedItems: OrderItem[];
}

const r2 = (v: number) => Math.round(v * 100) / 100;

export function calculateDeliveryBreakdown(params: {
  items: OrderItem[];
  rules: DeliveryRules;
  manualDeliveryOverride?: number | null;
  discountPercent?: number | null;
  discountFlatAmount?: number | null;
}): PriceBreakdown {
  const { items, rules, manualDeliveryOverride, discountPercent, discountFlatAmount } = params;
  const subtotal = r2(items.reduce((s, it) => s + orderItemLineSubtotal(it), 0));
  if (items.length === 0) {
    return {
      subtotal: 0,
      discountPercent: 0,
      discountAmount: 0,
      discountedSubtotal: 0,
      taxableTotal: 0,
      taxTotal: 0,
      exclusiveTaxAdded: 0,
      deliveryCharge: 0,
      total: 0,
      resolvedItems: [],
    };
  }

  let resolvedPercent = 0;
  let resolvedDiscount = 0;
  if (discountPercent && discountPercent > 0) {
    resolvedPercent = Math.max(0, Math.min(100, discountPercent));
    resolvedDiscount = r2((subtotal * resolvedPercent) / 100);
  } else if (discountFlatAmount && discountFlatAmount > 0) {
    resolvedDiscount = r2(Math.max(0, Math.min(subtotal, discountFlatAmount)));
  }
  resolvedDiscount = Math.max(0, Math.min(subtotal, resolvedDiscount));
  const discountedSubtotal = r2(Math.max(0, Math.min(subtotal, subtotal - resolvedDiscount)));

  const discountFactor = subtotal > 0 ? discountedSubtotal / subtotal : 1;
  let taxableSum = 0;
  let taxSum = 0;
  let exclusiveTaxAdded = 0;

  const resolvedItems: OrderItem[] = items.map((item) => {
    const lineAfterDisc = r2(orderItemLineSubtotal(item) * discountFactor);
    let itemTaxable: number;
    let itemTax: number;
    if (item.gstPercent > 0) {
      if (item.gstInclusive) {
        itemTaxable = r2(lineAfterDisc / (1 + item.gstPercent / 100));
        itemTax = r2(lineAfterDisc - itemTaxable);
      } else {
        itemTaxable = lineAfterDisc;
        itemTax = r2(itemTaxable * (item.gstPercent / 100));
        exclusiveTaxAdded = r2(exclusiveTaxAdded + itemTax);
      }
    } else {
      itemTaxable = lineAfterDisc;
      itemTax = 0;
    }
    taxableSum = r2(taxableSum + itemTaxable);
    taxSum = r2(taxSum + itemTax);
    return { ...item, taxableAmount: itemTaxable, taxAmount: itemTax };
  });

  let delivery = 0;
  if (manualDeliveryOverride !== null && manualDeliveryOverride !== undefined) {
    delivery = r2(Math.max(0, manualDeliveryOverride));
  } else {
    switch (rules.mode) {
      case 'per_pack':
        delivery = items.reduce((s, it) => s + orderItemLineDelivery(it), 0);
        break;
      case 'cart_threshold':
        delivery =
          discountedSubtotal + exclusiveTaxAdded >= rules.freeThresholdAmount
            ? 0
            : rules.belowThresholdCharge;
        break;
      case 'flat_per_order':
        delivery = rules.flatCharge;
        break;
    }
    delivery = r2(Math.max(0, delivery));
  }

  const total = r2(discountedSubtotal + exclusiveTaxAdded + delivery);
  return {
    subtotal,
    discountPercent: resolvedPercent,
    discountAmount: resolvedDiscount,
    discountedSubtotal,
    taxableTotal: taxableSum,
    taxTotal: taxSum,
    exclusiveTaxAdded,
    deliveryCharge: delivery,
    total,
    resolvedItems,
  };
}
