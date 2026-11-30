import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/delivery_rules.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/services/delivery_calculator.dart';
import 'package:orderdesk/services/lakfa_seed_data.dart';
import 'package:orderdesk/services/pdf_document_service.dart';
import 'package:orderdesk/services/pincode_service.dart';
import 'package:orderdesk/services/template_engine.dart';

void main() {
  const testProfile = BusinessProfile(
    brandName: 'Malabar Spices',
    legalName: 'Malabar Spices Pvt Ltd',
    tagline: 'Pure Coastal Taste',
    phone: '+91 98765 43210',
    businessAddress: 'MG Road, Kochi, Kerala 682016',
    businessPincode: '682016',
    businessState: 'Kerala',
    businessStateCode: '32',
    gstin: '32AABCU9603R1ZM',
    invoicePrefix: 'INV-',
    website: 'www.malabarspices.in',
    instagramHandle: '@malabar',
    instagramUrl: 'https://instagram.com/malabar',
    reviewUrl: 'https://g.page/malabar',
    courierName: 'DTDC',
    trackingUrl: 'https://dtdc.com',
    paymentBankLabel: 'UPI QR Code',
  );

  const testProducts = [
    ProductModel(
      id: 'p_incl',
      name: 'ട്യൂണ അച്ചാർ',
      hsnCode: '2103',
      gstPercent: 5,
      gstInclusive: true,
      packs: [ProductPack(label: '500g', price: 525, deliveryCharge: 40)],
    ),
    ProductModel(
      id: 'p_excl',
      name: 'Gift Box',
      hsnCode: '2008',
      gstPercent: 12,
      gstInclusive: false,
      packs: [ProductPack(label: '1kg', price: 1000, deliveryCharge: 0)],
    ),
  ];

  group('GST calculation & customer name WhatsApp payment message', () {
    test('calculates tax-inclusive GST breakup without inflating total', () {
      const items = [
        OrderItem(
          productId: 'p_incl',
          productName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          unitPrice: 525,
          packDeliveryCharge: 40,
          quantity: 1,
          hsnCode: '2103',
          gstPercent: 5,
          gstInclusive: true,
        ),
      ];
      final calc = DeliveryCalculator.calculate(
        items: items,
        rules: const DeliveryRules(mode: DeliveryMode.perPack),
      );
      expect(calc.taxableTotal, 500.0);
      expect(calc.taxTotal, 25.0);
      expect(calc.exclusiveTaxAdded, 0.0);
      expect(calc.total, 565.0); // 525 + 40 delivery
    });

    test('calculates tax-exclusive GST and adds it to grand total', () {
      const items = [
        OrderItem(
          productId: 'p_excl',
          productName: 'Gift Box',
          packLabel: '1kg',
          unitPrice: 1000,
          packDeliveryCharge: 0,
          quantity: 1,
          hsnCode: '2008',
          gstPercent: 12,
          gstInclusive: false,
        ),
      ];
      final calc = DeliveryCalculator.calculate(
        items: items,
        rules: const DeliveryRules(mode: DeliveryMode.perPack),
      );
      expect(calc.taxableTotal, 1000.0);
      expect(calc.taxTotal, 120.0);
      expect(calc.exclusiveTaxAdded, 120.0);
      expect(calc.total, 1120.0);
    });

    test('always includes customer name in payment bill WhatsApp message', () {
      const items = [
        OrderItem(
          productId: 'p_incl',
          productName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          unitPrice: 525,
          packDeliveryCharge: 40,
          quantity: 1,
        ),
      ];
      final msg = TemplateEngine.render(
        templateBody: '{{order_bill}}\n\nPlease pay via {{payment_bank}}',
        profile: testProfile,
        products: testProducts,
        orderItems: items,
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        customerName: 'Fathima Beevi',
        includeOrderBillHeader: true,
      );
      expect(msg.contains('Fathima Beevi'), isTrue);

      final customNoPlaceholderMsg = TemplateEngine.render(
        templateBody: 'Please scan {{payment_bank}} to pay {{total_amount}}.',
        profile: testProfile,
        products: testProducts,
        orderItems: const [],
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        customerName: 'Rashid Ali',
        includeOrderBillHeader: true,
      );
      expect(customNoPlaceholderMsg.contains('Rashid Ali'), isTrue);
    });

    test('resolves exact WhatsApp stage from Order Status, Payment Status, and Payment Mode', () {
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Confirmed',
          paymentStatus: 'Paid',
          paymentMode: 'UPI',
          hasItems: true,
        ),
        'paid',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Address Received',
          paymentStatus: 'Pending',
          paymentMode: 'COD',
          hasItems: true,
        ),
        'cod',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Dispatched',
          paymentStatus: 'Paid',
          paymentMode: 'UPI',
          hasItems: true,
        ),
        'dispatched',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Review Sent',
          paymentStatus: 'Paid',
          paymentMode: 'UPI',
          hasItems: true,
        ),
        'review',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Address Received',
          paymentStatus: 'Partial',
          paymentMode: 'UPI',
          hasItems: true,
        ),
        'payment',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'New Inquiry',
          paymentStatus: 'Pending',
          paymentMode: 'UPI',
          hasItems: false,
        ),
        'address',
      );
    });

    test('builds distinct COD, Paid, and Partial status messages with customer name', () {
      const items = [
        OrderItem(
          productId: 'p_incl',
          productName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          unitPrice: 525,
          packDeliveryCharge: 40,
          quantity: 1,
        ),
      ];
      final codBuilt = TemplateEngine.buildOrderStatusMessage(
        profile: testProfile,
        products: testProducts,
        templates: LakfaSeedData.templates,
        lang: 'en',
        orderStatus: 'Address Received',
        paymentStatus: 'Pending',
        paymentMode: 'COD',
        orderItems: items,
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        customerName: 'Niyas',
        customerPhone: '9876543210',
        customerAddress: 'Kochi',
        invoiceNumber: 'INV-1',
        packSummary: 'ട്യൂണ അച്ചാർ (500g) x1',
      );
      expect(codBuilt.stage, 'cod');
      expect(codBuilt.message.contains('Cash on Delivery'), isTrue);
      expect(codBuilt.message.contains('Niyas'), isTrue);
      expect(codBuilt.message.contains('scan the'), isFalse);

      final paidBuilt = TemplateEngine.buildOrderStatusMessage(
        profile: testProfile,
        products: testProducts,
        templates: LakfaSeedData.templates,
        lang: 'en',
        orderStatus: 'Confirmed',
        paymentStatus: 'Paid',
        paymentMode: 'UPI',
        orderItems: items,
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        paidAmount: 565,
        customerName: 'Shabna',
        customerPhone: '9876543210',
        customerAddress: 'Kochi',
        invoiceNumber: 'INV-2',
        packSummary: 'ട്യൂണ അച്ചാർ (500g) x1',
      );
      expect(paidBuilt.stage, 'paid');
      expect(paidBuilt.message.contains('Payment Received'), isTrue);
      expect(paidBuilt.message.contains('Shabna'), isTrue);

      final partialBuilt = TemplateEngine.buildOrderStatusMessage(
        profile: testProfile,
        products: testProducts,
        templates: LakfaSeedData.templates,
        lang: 'en',
        orderStatus: 'Address Received',
        paymentStatus: 'Partial',
        paymentMode: 'UPI',
        orderItems: items,
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        paidAmount: 200,
        balanceDue: 365,
        customerName: 'Haris',
        customerPhone: '9876543210',
        customerAddress: 'Kochi',
        invoiceNumber: 'INV-3',
        packSummary: 'ട്യൂണ അച്ചാർ (500g) x1',
      );
      expect(partialBuilt.stage, 'payment');
      expect(partialBuilt.message.contains('Haris'), isTrue);
      expect(partialBuilt.message.contains('₹365'), isTrue);
    });
  });

  group('Pincode supply verification & OrderModel paymentMode', () {
    test('detects intra-state vs inter-state and returns null when customer pincode/state omitted', () {
      expect(
        PincodeService.verifyInterStateSupply(
          businessState: 'Kerala',
          businessStateCode: '32',
          businessPincode: '682016',
          customerState: '',
          customerPincode: '',
        ),
        isNull,
      );
      expect(
        PincodeService.verifyInterStateSupply(
          businessState: 'Kerala',
          businessStateCode: '32',
          businessPincode: '682016',
          customerState: '',
          customerPincode: '673001',
        ),
        isFalse,
      );
      expect(
        PincodeService.verifyInterStateSupply(
          businessState: 'Kerala',
          businessStateCode: '32',
          businessPincode: '682016',
          customerState: 'Tamil Nadu',
          customerPincode: '600001',
        ),
        isTrue,
      );
      expect(PincodeService.stateCodeForState('Maharashtra'), '27');
    });

    test('serializes and restores paymentMode, pincode, and district', () {
      final order = OrderModel(
        id: 'ord_pm',
        customerName: 'അമീന',
        phone: '+91 99887 76655',
        address: 'ബീച്ച് റോഡ്',
        pincode: '673001',
        district: 'Kozhikode',
        placeOfSupply: 'Kerala',
        paymentMode: 'Card/Swipe',
        paymentStatus: 'Paid',
        paidAmount: 500,
        items: const [],
        subtotal: 500,
        deliveryCharge: 0,
        totalAmount: 500,
        createdAt: DateTime(2026, 11, 29),
      );
      final restored = OrderModel.fromMap('ord_pm', order.toMap());
      expect(restored.paymentMode, 'Card/Swipe');
      expect(restored.pincode, '673001');
      expect(restored.district, 'Kozhikode');
      expect(OrderModel.paymentModes,
          containsAll(['Cash', 'UPI', 'Card/Swipe', 'Bank Transfer', 'COD']));
    });
  });

  group('A4 B&W PDF document generation with Malayalam text', () {
    final orders = [
      OrderModel(
        id: 'ord_101',
        invoiceNumber: 'INV-261129-01',
        customerName: 'അമീന കുഞ്ഞി',
        phone: '+91 99887 76655',
        address: 'കോഴിക്കോട് ബീച്ച് റോഡ്',
        pincode: '673001',
        district: 'Kozhikode',
        placeOfSupply: 'Kerala',
        paymentMode: 'UPI',
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'ട്യൂണ അച്ചാർ',
            packLabel: '500g',
            unitPrice: 525,
            packDeliveryCharge: 40,
            quantity: 2,
            hsnCode: '2103',
            gstPercent: 5,
            gstInclusive: true,
            taxableAmount: 1000,
            taxAmount: 50,
          ),
        ],
        subtotal: 1050,
        taxableSubtotal: 1000,
        totalTax: 50,
        deliveryCharge: 80,
        totalAmount: 1130,
        paymentStatus: 'Paid',
        paidAmount: 1130,
        status: 'Confirmed',
        createdAt: DateTime(2026, 11, 29),
      ),
      OrderModel(
        id: 'ord_102',
        invoiceNumber: 'INV-261129-02',
        customerName: 'Babu Menon',
        phone: '+91 91234 56789',
        address: 'Trivandrum',
        pincode: '695001',
        district: 'Thiruvananthapuram',
        placeOfSupply: 'Kerala',
        paymentMode: 'COD',
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'മാങ്ങാ അച്ചാർ',
            packLabel: '500g',
            unitPrice: 525,
            packDeliveryCharge: 40,
            quantity: 1,
          ),
        ],
        subtotal: 525,
        deliveryCharge: 40,
        totalAmount: 565,
        paymentStatus: 'Pending',
        status: 'Address Received',
        createdAt: DateTime(2026, 11, 29),
      ),
    ];

    test('generates valid A4 GST Tax Invoice PDF bytes with Malayalam', () async {
      final bytes = await PdfDocumentService.buildGstTaxInvoicesPdf(
        orders: orders,
        profile: testProfile,
        products: testProducts,
      );
      expect(bytes.length, greaterThan(500));
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(PdfDocumentService.containsMalayalam('ട്യൂണ അച്ചാർ'), isTrue);
    });

    test('generates valid A4 1-up and 2-up Packing Slip PDF bytes with Malayalam', () async {
      final singleSlip = await PdfDocumentService.buildPackingSlipsPdf(
        orders: orders,
        profile: testProfile,
        twoPerPage: false,
      );
      final doubleSlip = await PdfDocumentService.buildPackingSlipsPdf(
        orders: orders,
        profile: testProfile,
        twoPerPage: true,
      );
      expect(ascii.decode(singleSlip.take(5).toList()), '%PDF-');
      expect(ascii.decode(doubleSlip.take(5).toList()), '%PDF-');
    });

    test('generates valid A4 Consolidated Pick List PDF bytes with Malayalam', () async {
      final pickList = await PdfDocumentService.buildPickListPdf(
        orders: orders,
        profile: testProfile,
      );
      expect(pickList.length, greaterThan(500));
      expect(ascii.decode(pickList.take(5).toList()), '%PDF-');
    });
  });

  group('Promotional / Free Sample Shipments', () {
    final promoOrder = OrderModel(
      id: 'ord_promo_1',
      invoiceNumber: 'INV-261130-01',
      customerName: 'Riyas Influencer',
      phone: '+91 98950 11223',
      address: 'Marine Drive, Kochi',
      pincode: '682011',
      district: 'Ernakulam',
      placeOfSupply: 'Kerala',
      paymentStatus: 'Paid',
      paymentMode: 'Promotion',
      isPromotional: true,
      items: const [
        OrderItem(
          productId: 'p_incl',
          productName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          unitPrice: 525,
          packDeliveryCharge: 40,
          quantity: 2,
        ),
      ],
      subtotal: 0,
      taxableSubtotal: 0,
      totalTax: 0,
      deliveryCharge: 0,
      totalAmount: 0,
      paidAmount: 0,
      status: 'Confirmed',
      createdAt: DateTime(2026, 11, 30),
    );

    test('OrderModel excludes promotional order from payment pending, revenue, and GST bill', () {
      expect(promoOrder.isPromotional, isTrue);
      expect(promoOrder.isPaymentPending, isFalse);
      expect(promoOrder.effectivePaidAmount, 0.0);
      expect(promoOrder.balanceDue, 0.0);
      expect(promoOrder.needsGstBill, isFalse);

      final restored = OrderModel.fromMap('ord_promo_1', promoOrder.toMap());
      expect(restored.isPromotional, isTrue);
      expect(restored.paymentMode, 'Promotion');
      expect(restored.totalAmount, 0.0);
      expect(restored.items.length, 1);
      expect(restored.items.first.quantity, 2);
    });

    test('TemplateEngine resolves promotion stage and omits payment/QR prompts', () {
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Confirmed',
          paymentStatus: 'Paid',
          paymentMode: 'Promotion',
          hasItems: true,
          isPromotional: true,
        ),
        'promotion',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Dispatched',
          paymentStatus: 'Paid',
          paymentMode: 'Promotion',
          hasItems: true,
          isPromotional: true,
        ),
        'dispatched',
      );
      expect(
        TemplateEngine.resolveOrderStage(
          orderStatus: 'Review Sent',
          paymentStatus: 'Paid',
          paymentMode: 'Promotion',
          hasItems: true,
          isPromotional: true,
        ),
        'review',
      );

      final built = TemplateEngine.buildOrderStatusMessage(
        profile: testProfile,
        products: testProducts,
        templates: LakfaSeedData.templates,
        lang: 'en',
        orderStatus: promoOrder.status,
        paymentStatus: promoOrder.paymentStatus,
        paymentMode: promoOrder.paymentMode,
        orderItems: promoOrder.items,
        subtotal: 0,
        deliveryCharge: 0,
        totalAmount: 0,
        customerName: promoOrder.customerName,
        customerPhone: promoOrder.phone,
        customerAddress: promoOrder.address,
        invoiceNumber: promoOrder.displayInvoiceNumber,
        packSummary: promoOrder.itemsSummary,
        isPromotional: true,
      );
      expect(built.stage, 'promotion');
      expect(built.message.contains('Riyas Influencer'), isTrue);
      expect(built.message.contains('ട്യൂണ അച്ചാർ'), isTrue);
      expect(built.message.contains('No Payment Required'), isTrue);
      expect(built.message.contains('scan the'), isFalse);
    });

    test('PdfDocumentService generates valid 1-up and 2-up Packing Slip PDF for promotional order', () async {
      final singleSlip = await PdfDocumentService.buildPackingSlipsPdf(
        orders: [promoOrder],
        profile: testProfile,
        twoPerPage: false,
      );
      final doubleSlip = await PdfDocumentService.buildPackingSlipsPdf(
        orders: [promoOrder],
        profile: testProfile,
        twoPerPage: true,
      );
      expect(singleSlip.length, greaterThan(500));
      expect(doubleSlip.length, greaterThan(500));
      expect(ascii.decode(singleSlip.take(5).toList()), '%PDF-');
      expect(ascii.decode(doubleSlip.take(5).toList()), '%PDF-');
    });
  });
}
