import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/delivery_rules.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/services/delivery_calculator.dart';
import 'package:orderdesk/services/pdf_document_service.dart';
import 'package:orderdesk/services/template_engine.dart';

void main() {
  const testProfile = BusinessProfile(
    brandName: 'Malabar Spices',
    legalName: 'Malabar Spices Pvt Ltd',
    tagline: 'Pure Coastal Taste',
    phone: '+91 98765 43210',
    businessAddress: 'MG Road, Kochi, Kerala 682016',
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
      name: 'Tuna Pickle',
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
          productName: 'Tuna Pickle',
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
          productName: 'Tuna Pickle',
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
  });

  group('A4 PDF document generation', () {
    final orders = [
      OrderModel(
        id: 'ord_101',
        invoiceNumber: 'INV-261129-01',
        customerName: 'Amina Kunhi',
        phone: '+91 99887 76655',
        address: 'Calicut Beach Road, Kozhikode 673001',
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'Tuna Pickle',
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
        address: 'Trivandrum 695001',
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'Tuna Pickle',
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

    test('generates valid A4 GST Tax Invoice PDF bytes', () async {
      final bytes = await PdfDocumentService.buildGstTaxInvoicesPdf(
        orders: orders,
        profile: testProfile,
        products: testProducts,
      );
      expect(bytes.length, greaterThan(500));
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    });

    test('generates valid A4 1-up and 2-up Packing Slip PDF bytes', () async {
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

    test('generates valid A4 Consolidated Pick List PDF bytes', () async {
      final pickList = await PdfDocumentService.buildPickListPdf(
        orders: orders,
        profile: testProfile,
      );
      expect(pickList.length, greaterThan(500));
      expect(ascii.decode(pickList.take(5).toList()), '%PDF-');
    });
  });
}
