import '../models/delivery_rules.dart';
import '../models/order_model.dart';

class PriceBreakdown {
  final double subtotal;
  final double discountPercent;
  final double discountAmount;
  final double discountedSubtotal;
  final double taxableTotal;
  final double taxTotal;
  final double exclusiveTaxAdded;
  final double deliveryCharge;
  final double total;
  final List<OrderItem> resolvedItems;

  const PriceBreakdown({
    required this.subtotal,
    this.discountPercent = 0,
    this.discountAmount = 0,
    double? discountedSubtotal,
    this.taxableTotal = 0,
    this.taxTotal = 0,
    this.exclusiveTaxAdded = 0,
    required this.deliveryCharge,
    required this.total,
    this.resolvedItems = const [],
  }) : discountedSubtotal = discountedSubtotal ?? subtotal;
}

class DeliveryCalculator {
  static double _round2(double v) => (v * 100).round() / 100.0;

  static PriceBreakdown calculate({
    required List<OrderItem> items,
    required DeliveryRules rules,
    double? manualDeliveryOverride,
    double? discountPercent,
    double? discountFlatAmount,
  }) {
    final subtotal =
        _round2(items.fold<double>(0, (sum, item) => sum + item.lineSubtotal));
    if (items.isEmpty) {
      return const PriceBreakdown(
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
      );
    }

    double resolvedPercent = 0;
    double resolvedDiscount = 0;
    if (discountPercent != null && discountPercent > 0) {
      resolvedPercent = discountPercent.clamp(0.0, 100.0).toDouble();
      resolvedDiscount = _round2(subtotal * resolvedPercent / 100.0);
    } else if (discountFlatAmount != null && discountFlatAmount > 0) {
      resolvedDiscount = _round2(discountFlatAmount.clamp(0.0, subtotal));
    }
    resolvedDiscount = resolvedDiscount.clamp(0.0, subtotal).toDouble();
    final discountedSubtotal =
        _round2((subtotal - resolvedDiscount).clamp(0.0, subtotal));

    final discountFactor = subtotal > 0 ? (discountedSubtotal / subtotal) : 1.0;
    double taxableSum = 0;
    double taxSum = 0;
    double exclusiveTaxAdded = 0;
    final resolvedItems = <OrderItem>[];

    for (final item in items) {
      final lineAfterDisc = _round2(item.lineSubtotal * discountFactor);
      double itemTaxable;
      double itemTax;
      if (item.gstPercent > 0) {
        if (item.gstInclusive) {
          itemTaxable = _round2(lineAfterDisc / (1 + item.gstPercent / 100.0));
          itemTax = _round2(lineAfterDisc - itemTaxable);
        } else {
          itemTaxable = lineAfterDisc;
          itemTax = _round2(itemTaxable * (item.gstPercent / 100.0));
          exclusiveTaxAdded = _round2(exclusiveTaxAdded + itemTax);
        }
      } else {
        itemTaxable = lineAfterDisc;
        itemTax = 0;
      }
      taxableSum = _round2(taxableSum + itemTaxable);
      taxSum = _round2(taxSum + itemTax);
      resolvedItems.add(
        item.copyWith(
          taxableAmount: itemTaxable,
          taxAmount: itemTax,
        ),
      );
    }

    double delivery = 0;
    if (manualDeliveryOverride != null) {
      delivery = _round2(manualDeliveryOverride < 0 ? 0 : manualDeliveryOverride);
    } else {
      switch (rules.mode) {
        case DeliveryMode.perPack:
          delivery =
              items.fold<double>(0, (sum, item) => sum + item.lineDelivery);
          break;
        case DeliveryMode.cartThreshold:
          delivery = (discountedSubtotal + exclusiveTaxAdded) >=
                  rules.freeThresholdAmount
              ? 0
              : rules.belowThresholdCharge;
          break;
        case DeliveryMode.flatPerOrder:
          delivery = rules.flatCharge;
          break;
      }
      delivery = _round2(delivery < 0 ? 0 : delivery);
    }

    final total = _round2(discountedSubtotal + exclusiveTaxAdded + delivery);
    return PriceBreakdown(
      subtotal: subtotal,
      discountPercent: resolvedPercent,
      discountAmount: resolvedDiscount,
      discountedSubtotal: discountedSubtotal,
      taxableTotal: taxableSum,
      taxTotal: taxSum,
      exclusiveTaxAdded: exclusiveTaxAdded,
      deliveryCharge: delivery,
      total: total,
      resolvedItems: resolvedItems,
    );
  }
}
