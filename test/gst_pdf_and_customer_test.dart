import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/accounting_models.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/customer_model.dart';
import 'package:orderdesk/models/delivery_rules.dart';
import 'package:orderdesk/models/enterprise_models.dart';
import 'package:orderdesk/models/manufacturing_models.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/models/purchase_models.dart';
import 'package:orderdesk/models/staff_models.dart';
import 'package:orderdesk/services/accounting_service.dart';
import 'package:orderdesk/services/delivery_calculator.dart';
import 'package:orderdesk/services/excel_export_service.dart';
import 'package:orderdesk/services/excel_import_service.dart';
import 'package:orderdesk/services/firestore_service.dart';
import 'package:orderdesk/services/inventory_service.dart';
import 'package:orderdesk/services/lakfa_seed_data.dart';
import 'package:orderdesk/services/pdf_document_service.dart';
import 'package:orderdesk/services/pincode_service.dart';
import 'package:orderdesk/services/sidebar_search_service.dart';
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

  group('Phase 2 Accounting, Cash & Bank, P&L, and GSTR-1 Reports', () {
    final accounts = CashAccount.defaultAccounts()
        .map((a) => a.id == 'acc_cash'
            ? a.copyWith(openingBalance: 1000)
            : a)
        .toList();

    final accountingOrders = [
      // Paid UPI Intra-state B2C order
      OrderModel(
        id: 'ord_a1',
        invoiceNumber: 'INV-261130-10',
        customerName: 'Asha Nair',
        phone: '+91 98470 00001',
        address: 'Kochi',
        pincode: '682016',
        placeOfSupply: 'Kerala',
        paymentStatus: 'Paid',
        paymentMode: 'UPI',
        paidAmount: 525,
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'ട്യൂണ അച്ചാർ',
            packLabel: '500g',
            unitPrice: 525,
            packDeliveryCharge: 0,
            quantity: 1,
            hsnCode: '2103',
            gstPercent: 5,
            gstInclusive: true,
            taxableAmount: 500,
            taxAmount: 25,
          ),
        ],
        subtotal: 525,
        taxableSubtotal: 500,
        totalTax: 25,
        deliveryCharge: 0,
        totalAmount: 525,
        status: 'Confirmed',
        createdAt: DateTime(2026, 11, 30, 9),
      ),
      // Paid Bank Transfer Inter-state B2B order
      OrderModel(
        id: 'ord_a2',
        invoiceNumber: 'INV-261130-11',
        customerName: 'Chennai Grocers',
        customerGstin: '33AABCU9603R1ZM',
        phone: '+91 98400 00002',
        address: 'Anna Nagar, Chennai',
        pincode: '600040',
        placeOfSupply: 'Tamil Nadu',
        isInterState: true,
        paymentStatus: 'Paid',
        paymentMode: 'Bank Transfer',
        paidAmount: 1120,
        items: const [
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
            taxableAmount: 1000,
            taxAmount: 120,
          ),
        ],
        subtotal: 1000,
        taxableSubtotal: 1000,
        totalTax: 120,
        deliveryCharge: 0,
        totalAmount: 1120,
        status: 'Dispatched',
        createdAt: DateTime(2026, 11, 30, 10),
      ),
      // ₹0 Promotional Sample (must be excluded from cash & GST)
      OrderModel(
        id: 'ord_a3_promo',
        invoiceNumber: 'INV-261130-12',
        customerName: 'Food Blogger',
        phone: '+91 99999 88888',
        address: 'Calicut',
        pincode: '673001',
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
            packDeliveryCharge: 0,
            quantity: 1,
          ),
        ],
        subtotal: 0,
        deliveryCharge: 0,
        totalAmount: 0,
        paidAmount: 0,
        createdAt: DateTime(2026, 11, 30, 11),
      ),
    ];

    final ledgerEntries = [
      LedgerEntry(
        id: 'le_exp_1',
        type: 'expense',
        category: 'Courier & Shipping',
        title: 'DTDC Bulk Parcel',
        amount: 300,
        gstAmount: 54,
        accountId: 'acc_cash',
        paymentMode: 'Cash',
        date: DateTime(2026, 11, 30, 12),
        createdAt: DateTime(2026, 11, 30, 12),
      ),
      LedgerEntry(
        id: 'le_inc_1',
        type: 'income',
        category: 'Scrap / By-product Sale',
        title: 'Empty Jar Scrap',
        amount: 200,
        accountId: 'acc_cash',
        paymentMode: 'Cash',
        date: DateTime(2026, 11, 30, 13),
        createdAt: DateTime(2026, 11, 30, 13),
      ),
      LedgerEntry(
        id: 'le_contra_1',
        type: 'contra',
        category: 'Contra Transfer',
        title: 'UPI Settlement to Bank',
        amount: 400,
        accountId: 'acc_upi',
        toAccountId: 'acc_bank',
        paymentMode: 'Bank Transfer',
        date: DateTime(2026, 11, 30, 14),
        createdAt: DateTime(2026, 11, 30, 14),
      ),
    ];

    test('computes Cash & Bank account balances and passbook excluding promo orders', () {
      final summaries = AccountingService.buildAccountSummaries(
        accounts: accounts,
        orders: accountingOrders,
        entries: ledgerEntries,
      );
      final byId = {for (final s in summaries) s.account.id: s};

      // Cash: 1000 opening + 200 other income - 300 expense = 900
      expect(byId['acc_cash']!.currentBalance, 900.0);
      // UPI: 525 order receipt - 400 contra out = 125
      expect(byId['acc_upi']!.currentBalance, 125.0);
      // Bank: 1120 order receipt + 400 contra in = 1520
      expect(byId['acc_bank']!.currentBalance, 1520.0);

      final cashPassbook = AccountingService.buildPassbookMovements(
        account: byId['acc_cash']!.account,
        allAccounts: accounts,
        orders: accountingOrders,
        entries: ledgerEntries,
      );
      expect(cashPassbook.length, 2);
      // Returned newest first: newest row running balance equals final cash balance 900
      expect(cashPassbook.first.runningBalance, 900.0);
      expect(cashPassbook.last.runningBalance, 700.0);
    });

    test('computes P&L, GSTR-1 B2B/B2C/HSN breakdown, CSV, and valid A4 PDF', () async {
      final pnl = AccountingService.buildPnlSummary(
        orders: accountingOrders,
        entries: ledgerEntries,
      );
      expect(pnl.billableOrdersCount, 2);
      expect(pnl.promoOrdersCount, 1);
      expect(pnl.salesTaxable, 1500.0);
      expect(pnl.salesGst, 145.0);
      expect(pnl.otherIncome, 200.0);
      expect(pnl.totalExpenses, 300.0);
      expect(pnl.expenseGstInput, 54.0);
      expect(pnl.estimatedNetProfit, 1400.0); // 1500 + 200 - 300

      final gstr1 = AccountingService.buildGstr1Summary(
        orders: accountingOrders,
        products: testProducts,
        profile: testProfile,
      );
      expect(gstr1.promoExcludedCount, 1);
      expect(gstr1.b2bInvoices.length, 1);
      expect(gstr1.b2cInvoices.length, 1);
      expect(gstr1.totalTaxable, 1500.0);
      expect(gstr1.totalCgst, 12.5);
      expect(gstr1.totalSgst, 12.5);
      expect(gstr1.totalIgst, 120.0);
      expect(gstr1.hsnSummary.length, 2);

      final csv = AccountingService.buildGstr1Csv(gstr1);
      expect(csv.contains('B2B'), isTrue);
      expect(csv.contains('33AABCU9603R1ZM'), isTrue);
      expect(csv.contains('HSN_SUMMARY'), isTrue);

      final pdfBytes = await PdfDocumentService.buildPnlAndGstr1Pdf(
        profile: testProfile,
        pnl: pnl,
        gstr1: gstr1,
        periodLabel: 'Nov 2026',
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(ascii.decode(pdfBytes.take(5).toList()), '%PDF-');
    });
  });

  group('Phase 3 Suppliers, Purchase Bills, Cash/Bank Link, and GSTR-3B ITC', () {
    final accounts = CashAccount.defaultAccounts()
        .map((a) => a.id == 'acc_bank'
            ? a.copyWith(openingBalance: 5000)
            : a)
        .toList();

    final sup1 = SupplierModel(
      id: 'sup_1',
      name: 'Kochi Spice Traders',
      gstin: '32ABCDE1234F1Z5',
      state: 'Kerala',
      stateCode: '32',
      openingPayable: 500,
      createdAt: DateTime(2026, 11, 1),
    );

    final itemWiseBill = PurchaseModel.calculateAndBuild(
      id: 'pur_1',
      supplierId: 'sup_1',
      supplierName: 'Kochi Spice Traders',
      supplierGstin: '32ABCDE1234F1Z5',
      billNumber: 'PB-101',
      billDate: DateTime(2026, 11, 30, 15),
      placeOfSupply: 'Kerala',
      isInterState: false,
      gstMode: 'item_wise',
      items: const [
        PurchaseItem(
          itemName: 'Red Chilli',
          hsnCode: '0904',
          qty: 10,
          unit: 'kg',
          rate: 200,
          gstPercent: 5,
          gstInclusive: false,
        ),
      ],
      paymentStatus: 'Partial',
      requestedPaidAmount: 1000,
      accountId: 'acc_bank',
      paymentMode: 'Bank Transfer',
    );

    final billLevelInterState = PurchaseModel.calculateAndBuild(
      id: 'pur_2',
      supplierId: 'sup_1',
      supplierName: 'Kochi Spice Traders',
      supplierGstin: '32ABCDE1234F1Z5',
      billNumber: 'PB-102',
      billDate: DateTime(2026, 11, 30, 16),
      placeOfSupply: 'Tamil Nadu',
      isInterState: true,
      gstMode: 'bill_level',
      billGstPercent: 18,
      billGstInclusive: false,
      items: const [
        PurchaseItem(
          itemName: 'Glass Jars',
          hsnCode: '7010',
          qty: 100,
          unit: 'pcs',
          rate: 10,
        ),
      ],
      paymentStatus: 'Unpaid',
      accountId: 'acc_bank',
      paymentMode: 'Bank Transfer',
    );

    final nonGstBill = PurchaseModel.calculateAndBuild(
      id: 'pur_3',
      supplierId: '',
      supplierName: 'Local Farmer',
      billNumber: 'PB-103',
      billDate: DateTime(2026, 11, 30, 17),
      gstMode: 'non_gst',
      items: const [
        PurchaseItem(
          itemName: 'Fresh Ginger',
          qty: 10,
          unit: 'kg',
          rate: 60,
          gstPercent: 12,
        ),
      ],
      paymentStatus: 'Paid',
      accountId: 'acc_cash',
      paymentMode: 'Cash',
    );

    test('computes item-wise, bill-level, and non-GST purchase totals correctly', () {
      expect(itemWiseBill.subtotalTaxable, 2000.0);
      expect(itemWiseBill.cgstTotal, 50.0);
      expect(itemWiseBill.sgstTotal, 50.0);
      expect(itemWiseBill.igstTotal, 0.0);
      expect(itemWiseBill.grandTotal, 2100.0);
      expect(itemWiseBill.paidAmount, 1000.0);
      expect(itemWiseBill.balanceDue, 1100.0);

      expect(billLevelInterState.subtotalTaxable, 1000.0);
      expect(billLevelInterState.igstTotal, 180.0);
      expect(billLevelInterState.grandTotal, 1180.0);
      expect(billLevelInterState.paidAmount, 0.0);
      expect(billLevelInterState.balanceDue, 1180.0);

      expect(nonGstBill.totalTax, 0.0);
      expect(nonGstBill.isEligibleItc, isFalse);
      expect(nonGstBill.grandTotal, 600.0);
      expect(nonGstBill.paidAmount, 600.0);
    });

    test('updates Cash & Bank balances, Supplier Payables, and GSTR-3B ITC set-off', () async {
      final purchases = [itemWiseBill, billLevelInterState, nonGstBill];

      final accSummaries = AccountingService.buildAccountSummaries(
        accounts: accounts,
        orders: const [],
        entries: const [],
        purchases: purchases,
        linkPurchasePayments: true,
      );
      final byId = {for (final s in accSummaries) s.account.id: s};
      // Bank: 5000 opening - 1000 partial paid = 4000
      expect(byId['acc_bank']!.currentBalance, 4000.0);
      // Cash: 0 opening - 600 paid = -600
      expect(byId['acc_cash']!.currentBalance, -600.0);

      final supSummaries = AccountingService.buildSupplierSummaries(
        suppliers: [sup1],
        purchases: purchases,
      );
      // Opening 500 + (2100 + 1180) - 1000 = 2780 due
      expect(supSummaries.first.balanceDue, 2780.0);

      final itc = AccountingService.buildPurchaseItcSummary(purchases: purchases);
      expect(itc.billCount, 3);
      expect(itc.itcBillCount, 2);
      expect(itc.cgstItc, 50.0);
      expect(itc.sgstItc, 50.0);
      expect(itc.igstItc, 180.0);
      expect(itc.totalItc, 280.0);

      final csv = AccountingService.buildPurchaseItcCsv(itc);
      expect(csv.contains('PB-101'), isTrue);
      expect(csv.contains('PB-102'), isTrue);
      expect(csv.contains('PB-103'), isFalse);

      // Output GST 500 vs (Purchase ITC 280 + Expense GST 20) = 200 Net Payable
      const gstr1 = Gstr1Summary(
        b2bInvoices: [],
        b2cInvoices: [],
        b2cByState: [],
        hsnSummary: [],
        promoExcludedCount: 0,
        totalTaxable: 5000,
        totalCgst: 250,
        totalSgst: 250,
        totalIgst: 0,
        totalInvoiceValue: 5500,
      );
      final pnl = AccountingService.buildPnlSummary(
        orders: const [],
        entries: [
          LedgerEntry(
            id: 'e1',
            type: 'expense',
            category: 'Courier & Shipping',
            title: 'Courier',
            amount: 100,
            gstAmount: 20,
            accountId: 'acc_cash',
            date: DateTime(2026, 11, 30),
            createdAt: DateTime(2026, 11, 30),
          ),
        ],
        purchases: purchases,
      );
      expect(pnl.purchasesTaxable, 3600.0); // 2000 + 1000 + 600

      final gstr3b = AccountingService.buildGstr3bSummary(
        gstr1: gstr1,
        pnl: pnl,
        itc: itc,
        includePurchaseItc: true,
        isRegularGst: true,
      );
      expect(gstr3b.totalEligibleItc, 300.0);
      expect(gstr3b.netTaxPayable, 200.0);

      final pdfBytes = await PdfDocumentService.buildPnlAndGstr1Pdf(
        profile: testProfile,
        pnl: pnl,
        gstr1: gstr1,
        gstr3b: gstr3b,
        periodLabel: 'Nov 2026',
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(ascii.decode(pdfBytes.take(5).toList()), '%PDF-');
    });
  });

  group('Phase 4 Raw Materials, BOM Batch COGS, Auto-Stock & Valuation', () {
    test('converts compatible units and computes weighted average cost', () {
      expect(InventoryService.areUnitsCompatible('g', 'kg'), isTrue);
      expect(InventoryService.areUnitsCompatible('ml', 'litre'), isTrue);
      expect(InventoryService.areUnitsCompatible('pcs', 'kg'), isFalse);

      expect(InventoryService.convertUnitQty(400, 'g', 'kg'), 0.4);
      expect(InventoryService.convertUnitQty(1.5, 'kg', 'g'), 1500.0);
      expect(InventoryService.convertUnitQty(250, 'ml', 'litre'), 0.25);

      // Existing 10 kg @ ₹200 + Purchased 10 kg @ ₹300 => Weighted Avg ₹250
      final wac = InventoryService.computeWeightedAverageCost(
        currentStock: 10,
        currentAvgCost: 200,
        addedQty: 10,
        addedUnitCost: 300,
      );
      expect(wac, 250.0);
    });

    test('previews BOM batch cost, shortages, and unit COGS accurately', () {
      final rawMaterials = [
        RawMaterialModel(
          id: 'rm_fish',
          name: 'Dry Tuna',
          unit: 'kg',
          currentStock: 5.0,
          minStockAlert: 2.0,
          weightedAvgCost: 400.0,
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
        RawMaterialModel(
          id: 'rm_oil',
          name: 'Gingelly Oil',
          unit: 'litre',
          currentStock: 1.0, // Enough for 10 packs * 100ml = 1L, short for 20 packs (2L)
          minStockAlert: 1.0,
          weightedAvgCost: 300.0,
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
        RawMaterialModel(
          id: 'rm_jar',
          name: '500g Pet Jar',
          unit: 'pcs',
          currentStock: 50,
          minStockAlert: 10,
          weightedAvgCost: 15.0,
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      ];

      final bom = ProductBomModel(
        id: 'p_incl__500g',
        productId: 'p_incl',
        productName: 'ട്യൂണ അച്ചാർ',
        packLabel: '500g',
        yieldQty: 1,
        overheadCostPerPack: 20,
        updatedAt: DateTime(2026, 11, 1),
        ingredients: const [
          BomIngredient(
            rawMaterialId: 'rm_fish',
            rawMaterialName: 'Dry Tuna',
            qtyRequired: 250,
            unit: 'g',
          ),
          BomIngredient(
            rawMaterialId: 'rm_oil',
            rawMaterialName: 'Gingelly Oil',
            qtyRequired: 100,
            unit: 'ml',
          ),
          BomIngredient(
            rawMaterialId: 'rm_jar',
            rawMaterialName: '500g Pet Jar',
            qtyRequired: 1,
            unit: 'pcs',
          ),
        ],
      );

      // Per pack cost: 0.25*400 (100) + 0.1*300 (30) + 1*15 (15) = 145 raw + 20 overhead = 165/pack
      // 10 packs => raw 1450 + overhead 200 = 1650; all sufficient
      final okPlan = InventoryService.previewBatchPlan(
        bom: bom,
        rawMaterials: rawMaterials,
        plannedQty: 10,
        producedQty: 10,
      );
      expect(okPlan.hasAnyShortage, isFalse);
      expect(okPlan.rawCostTotal, 1450.0);
      expect(okPlan.overheadCostTotal, 200.0);
      expect(okPlan.unitCogs, 165.0);

      // 20 packs needs 2.0L oil vs 1.0L available -> shortage detected
      final shortPlan = InventoryService.previewBatchPlan(
        bom: bom,
        rawMaterials: rawMaterials,
        plannedQty: 20,
        producedQty: 20,
      );
      expect(shortPlan.hasAnyShortage, isTrue);
      expect(shortPlan.checks[1].shortageInRawUnit, 1.0);
    });

    test('checks order finished stock shortages idempotently across status transitions', () {
      const stockedProducts = [
        ProductModel(
          id: 'p_incl',
          name: 'ട്യൂണ അച്ചാർ',
          packs: [
            ProductPack(
              label: '500g',
              price: 525,
              finishedStock: 3,
              unitCogs: 165,
            ),
          ],
        ),
      ];
      const orderItems = [
        OrderItem(
          productId: 'p_incl',
          productName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          unitPrice: 525,
          packDeliveryCharge: 0,
          quantity: 5,
        ),
      ];

      // New Inquiry does not deduct stock yet -> no shortage
      expect(
        InventoryService.checkOrderStockShortages(
          targetStatus: 'New Inquiry',
          isDeleted: false,
          targetItems: orderItems,
          products: stockedProducts,
        ),
        isEmpty,
      );

      // Confirming qty 5 with only 3 available -> shortage of 2
      final warn = InventoryService.checkOrderStockShortages(
        targetStatus: 'Confirmed',
        isDeleted: false,
        targetItems: orderItems,
        products: stockedProducts,
      );
      expect(warn.length, 1);
      expect(warn.first.shortageQty, 2.0);

      // Transitioning Confirmed -> Dispatched when already deducted for qty 5 -> delta 0, no shortage
      expect(
        InventoryService.checkOrderStockShortages(
          targetStatus: 'Dispatched',
          isDeleted: false,
          targetItems: orderItems,
          products: stockedProducts,
          previouslyDeducted: true,
          previousDeductedItems: orderItems,
        ),
        isEmpty,
      );
    });

    test('includes promo sample COGS and closing stock valuation in P&L and PDF', () async {
      final rawMaterials = [
        RawMaterialModel(
          id: 'rm_1',
          name: 'Dry Tuna',
          unit: 'kg',
          currentStock: 4,
          weightedAvgCost: 400,
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        ),
      ];
      const finishedProducts = [
        ProductModel(
          id: 'p_incl',
          name: 'ട്യൂണ അച്ചാർ',
          packs: [
            ProductPack(
              label: '500g',
              price: 525,
              finishedStock: 10,
              unitCogs: 165,
            ),
          ],
        ),
      ];
      final stockMovements = [
        StockMovementModel(
          id: 'mv_promo_1',
          itemType: 'finished',
          itemId: 'p_incl',
          itemName: 'ട്യൂണ അച്ചാർ',
          packLabel: '500g',
          direction: 'OUT',
          qty: 2,
          unit: 'packs',
          unitCost: 165,
          totalValue: 330,
          sourceType: 'promo_sample',
          sourceId: 'ord_promo',
          date: DateTime(2026, 11, 30),
        ),
      ];
      final orders = [
        OrderModel(
          id: 'ord_sale',
          customerName: 'Babu',
          phone: '9876543210',
          address: 'Kochi',
          items: const [
            OrderItem(
              productId: 'p_incl',
              productName: 'ട്യൂണ അച്ചാർ',
              packLabel: '500g',
              unitPrice: 525,
              packDeliveryCharge: 0,
              quantity: 2,
              taxableAmount: 1000,
              taxAmount: 50,
            ),
          ],
          subtotal: 1050,
          taxableSubtotal: 1000,
          totalTax: 50,
          deliveryCharge: 0,
          totalAmount: 1050,
          status: 'Confirmed',
          createdAt: DateTime(2026, 11, 30),
        ),
      ];

      final pnl = AccountingService.buildPnlSummary(
        orders: orders,
        entries: const [],
        rawMaterials: rawMaterials,
        products: finishedProducts,
        stockMovements: stockMovements,
      );
      expect(pnl.salesTaxable, 1000.0);
      expect(pnl.promoSampleCost, 330.0);
      expect(pnl.rawInventoryValue, 1600.0); // 4 * 400
      expect(pnl.finishedInventoryValue, 1650.0); // 10 * 165
      expect(pnl.totalInventoryValue, 3250.0);
      expect(pnl.estimatedNetProfit, 670.0); // 1000 - 330

      final gstr1 = AccountingService.buildGstr1Summary(
        orders: orders,
        products: finishedProducts,
        profile: testProfile,
      );
      final pdfBytes = await PdfDocumentService.buildPnlAndGstr1Pdf(
        profile: testProfile,
        pnl: pnl,
        gstr1: gstr1,
        periodLabel: 'Nov 2026',
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(ascii.decode(pdfBytes.take(5).toList()), '%PDF-');
    });
  });

  group('Phase 5 Staff, Advances, Monthly Payroll, Balance Sheet & GSTR-1 JSON', () {
    test('computes staff advance balance, payroll net payable, cash/bank & P&L linking, and honors linkToAccounts=false', () {
      final staff = [
        StaffModel(
          id: 'st_1',
          name: 'Kiran Kumar',
          phone: '9847011111',
          role: 'Production Staff',
          baseSalary: 15000,
          joiningDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
        StaffModel(
          id: 'st_2',
          name: 'Meera Nair',
          role: 'Packing & Dispatch',
          baseSalary: 12000,
          joiningDate: DateTime(2026, 2, 1),
          createdAt: DateTime(2026, 2, 1),
        ),
      ];

      final advances = [
        StaffAdvanceModel(
          id: 'adv_1',
          staffId: 'st_1',
          staffName: 'Kiran Kumar',
          date: DateTime(2026, 11, 10),
          amount: 3000,
          type: 'given',
          linkToAccounts: true,
          accountId: 'acc_cash',
          paymentMode: 'Cash',
          createdAt: DateTime(2026, 11, 10),
        ),
        StaffAdvanceModel(
          id: 'adv_2',
          staffId: 'st_2',
          staffName: 'Meera Nair',
          date: DateTime(2026, 11, 12),
          amount: 1000,
          type: 'given',
          linkToAccounts: false, // Must not affect cash/bank
          accountId: 'acc_cash',
          createdAt: DateTime(2026, 11, 12),
        ),
      ];

      final payrollRuns = [
        PayrollRunModel(
          id: PayrollRunModel.buildDocId('2026-11', 'st_1'),
          monthKey: '2026-11',
          staffId: 'st_1',
          staffName: 'Kiran Kumar',
          staffRole: 'Production Staff',
          baseSalary: 15000,
          overtimeBonus: 1000,
          deductions: 500,
          advanceDeducted: 2000,
          netPayable: PayrollRunModel.computeNetPayable(
            baseSalary: 15000,
            overtimeBonus: 1000,
            deductions: 500,
            advanceDeducted: 2000,
          ),
          status: 'paid',
          paidAt: DateTime(2026, 11, 30),
          linkToAccounts: true,
          accountId: 'acc_bank',
          paymentMode: 'Bank Transfer',
          createdAt: DateTime(2026, 11, 30),
        ),
        PayrollRunModel(
          id: PayrollRunModel.buildDocId('2026-11', 'st_2'),
          monthKey: '2026-11',
          staffId: 'st_2',
          staffName: 'Meera Nair',
          staffRole: 'Packing & Dispatch',
          baseSalary: 12000,
          overtimeBonus: 0,
          deductions: 0,
          advanceDeducted: 0,
          netPayable: 12000,
          status: 'draft', // Unpaid -> balance sheet liability, not cash or P&L yet
          linkToAccounts: true,
          accountId: 'acc_bank',
          createdAt: DateTime(2026, 11, 30),
        ),
      ];

      // Kiran net payable: 15000 + 1000 - 500 - 2000 = 13500; earned = 15500
      expect(payrollRuns.first.netPayable, 13500.0);
      expect(payrollRuns.first.earnedSalary, 15500.0);

      final staffSums = AccountingService.buildStaffSummaries(
        staff: staff,
        advances: advances,
        payrollRuns: payrollRuns,
      );
      expect(staffSums[0].pendingAdvanceBalance, 1000.0); // 3000 - 2000
      expect(staffSums[0].totalSalaryPaid, 15500.0);
      expect(staffSums[1].pendingAdvanceBalance, 1000.0);

      final accounts = CashAccount.defaultAccounts()
          .map((a) => a.id == 'acc_cash'
              ? a.copyWith(openingBalance: 10000)
              : (a.id == 'acc_bank' ? a.copyWith(openingBalance: 50000) : a))
          .toList();

      final accSums = AccountingService.buildAccountSummaries(
        accounts: accounts,
        orders: const [],
        entries: const [],
        staffAdvances: advances,
        payrollRuns: payrollRuns,
      );
      final byId = {for (final a in accSums) a.account.id: a};
      // Cash: 10000 - 3000 (adv_2 unlinked is ignored) = 7000
      expect(byId['acc_cash']!.currentBalance, 7000.0);
      // Bank: 50000 - 13500 (draft run ignored) = 36500
      expect(byId['acc_bank']!.currentBalance, 36500.0);

      final pnl = AccountingService.buildPnlSummary(
        orders: const [],
        entries: const [],
        payrollRuns: payrollRuns,
      );
      expect(pnl.staffPayrollExpense, 15500.0);
      expect(pnl.estimatedNetProfit, -15500.0);
    });

    test('builds Balance Sheet, portal GSTR-1 JSON, and A4 PDFs (Payslip + Balance Sheet)', () async {
      final accounts = CashAccount.defaultAccounts()
          .map((a) => a.id == 'acc_bank'
              ? a.copyWith(openingBalance: 25000)
              : a)
          .toList();
      final staff = [
        StaffModel(
          id: 'st_1',
          name: 'Kiran Kumar',
          phone: '9847011111',
          role: 'Production Staff',
          baseSalary: 15000,
          joiningDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
      ];
      final advances = [
        StaffAdvanceModel(
          id: 'adv_1',
          staffId: 'st_1',
          staffName: 'Kiran Kumar',
          date: DateTime(2026, 11, 10),
          amount: 2000,
          type: 'given',
          linkToAccounts: true,
          accountId: 'acc_bank',
          createdAt: DateTime(2026, 11, 10),
        ),
      ];
      final run = PayrollRunModel(
        id: '2026-11_st_1',
        monthKey: '2026-11',
        staffId: 'st_1',
        staffName: 'Kiran Kumar',
        staffRole: 'Production Staff',
        baseSalary: 15000,
        overtimeBonus: 500,
        deductions: 0,
        advanceDeducted: 1000,
        netPayable: 14500,
        status: 'draft',
        linkToAccounts: true,
        accountId: 'acc_bank',
        createdAt: DateTime(2026, 11, 30),
      );
      final orders = [
        OrderModel(
          id: 'ord_bs1',
          invoiceNumber: 'INV-261130-99',
          customerName: 'Metro Mart',
          customerGstin: '33AABCU9603R1ZM',
          phone: '9840000001',
          address: 'Chennai',
          placeOfSupply: 'Tamil Nadu',
          isInterState: true,
          paymentStatus: 'Pending',
          paymentMode: 'Bank Transfer',
          items: const [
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
              taxableAmount: 1000,
              taxAmount: 120,
            ),
          ],
          subtotal: 1000,
          taxableSubtotal: 1000,
          totalTax: 120,
          deliveryCharge: 0,
          totalAmount: 1120,
          createdAt: DateTime(2026, 11, 30),
        ),
      ];

      final bs = AccountingService.buildBalanceSheetSummary(
        accounts: accounts,
        orders: orders,
        entries: const [],
        suppliers: const [],
        purchases: const [],
        products: testProducts,
        rawMaterials: const [],
        stockMovements: const [],
        staff: staff,
        staffAdvances: advances,
        payrollRuns: [run],
        profile: testProfile,
      );

      // Bank 25000 - 2000 adv = 23000 cash; receivables = 1120; adv recoverable = 1000 (2000 - 1000 deducted)
      expect(bs.cashAndBankTotal, 23000.0);
      expect(bs.customerReceivables, 1120.0);
      expect(bs.staffAdvancesReceivable, 1000.0);
      expect(bs.totalAssets, 25120.0);
      // Liabilities: 14500 unpaid payroll + 120 GST payable = 14620
      expect(bs.unpaidPayrollLiability, 14500.0);
      expect(bs.gstPayableLiability, 120.0);
      expect(bs.totalLiabilities, 14620.0);
      expect(bs.netEquitySurplus, 10500.0);

      final gstr1 = AccountingService.buildGstr1Summary(
        orders: orders,
        products: testProducts,
        profile: testProfile,
      );
      final jsonStr = AccountingService.buildGstr1Json(
        summary: gstr1,
        profile: testProfile,
        fp: '112026',
      );
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      expect(decoded['gstin'], '32AABCU9603R1ZM');
      expect(decoded['fp'], '112026');
      expect((decoded['b2b'] as List).length, 1);
      expect(((decoded['hsn'] as Map)['data'] as List).length, 1);

      final payslipBytes = await PdfDocumentService.buildSalaryPayslipPdf(
        profile: testProfile,
        run: run,
        staff: staff.first,
      );
      expect(payslipBytes.length, greaterThan(500));
      expect(ascii.decode(payslipBytes.take(5).toList()), '%PDF-');

      final pnl = AccountingService.buildPnlSummary(
        orders: orders,
        entries: const [],
        payrollRuns: [run],
      );
      final reportPdfBytes = await PdfDocumentService.buildPnlAndGstr1Pdf(
        profile: testProfile,
        pnl: pnl,
        gstr1: gstr1,
        balanceSheet: bs,
        periodLabel: 'Nov 2026',
      );
      expect(reportPdfBytes.length, greaterThan(500));
      expect(ascii.decode(reportPdfBytes.take(5).toList()), '%PDF-');
    });

    test('BusinessProfile.pinnedTabs defaults, serializes, and preserves empty pin list', () {
      // Legacy doc missing pinnedTabs falls back to starter defaultPinnedTabs
      final legacy = BusinessProfile.fromMap({
        'brandName': 'Malabar Spices',
      });
      expect(legacy.pinnedTabs, BusinessProfile.defaultPinnedTabs);

      // Custom pins roundtrip
      final custom = testProfile.copyWith(
        pinnedTabs: ['orders', 'production', 'gst_reports'],
      );
      final restoredCustom = BusinessProfile.fromMap(custom.toMap());
      expect(
        restoredCustom.pinnedTabs,
        ['orders', 'production', 'gst_reports'],
      );

      // Explicit empty list preserved without reverting to defaults
      final emptyPins = testProfile.copyWith(pinnedTabs: []);
      final restoredEmpty = BusinessProfile.fromMap(emptyPins.toMap());
      expect(restoredEmpty.pinnedTabs, isEmpty);
    });

    test('SidebarSearchService matches bilingual English, Malayalam, and keyword aliases', () {
      expect(
        SidebarSearchService.matches(
          query: '',
          keyId: 'orders',
          label: 'Orders CRM',
        ),
        isTrue,
      );
      expect(
        SidebarSearchService.matches(
          query: 'balance sheet',
          keyId: 'gst_reports',
          label: 'GST & P&L',
        ),
        isTrue,
      );
      expect(
        SidebarSearchService.matches(
          query: 'ശമ്പളം',
          keyId: 'staff_payroll',
          label: 'Staff & Payroll',
        ),
        isTrue,
      );
      expect(
        SidebarSearchService.matches(
          query: 'wa bulk',
          keyId: 'bulk_whatsapp',
          label: 'Bulk WhatsApp',
        ),
        isTrue,
      );
      expect(
        SidebarSearchService.matches(
          query: 'payroll',
          keyId: 'raw_materials',
          label: 'Raw Materials',
        ),
        isFalse,
      );
    });

    test('Phase 6B: RTO freight loss, Credit/Debit Notes in P&L, GSTR-1 CDNR, GSTR-3B & PDFs', () async {
      final salesOrder = OrderModel(
        id: 'ord_s1',
        invoiceNumber: 'INV-261110-01',
        customerName: 'Metro Mart',
        customerGstin: '33AABCU9603R1ZM',
        phone: '9840000001',
        address: 'Chennai',
        placeOfSupply: 'Tamil Nadu',
        isInterState: true,
        paymentStatus: 'Pending',
        paymentMode: 'Bank Transfer',
        items: const [
          OrderItem(
            productId: 'p_excl',
            productName: 'Gift Box',
            packLabel: '1kg',
            unitPrice: 1000,
            packDeliveryCharge: 0,
            quantity: 2,
            hsnCode: '2008',
            gstPercent: 12,
            gstInclusive: false,
            taxableAmount: 2000,
            taxAmount: 240,
          ),
        ],
        subtotal: 2000,
        taxableSubtotal: 2000,
        totalTax: 240,
        deliveryCharge: 0,
        totalAmount: 2240,
        createdAt: DateTime(2026, 11, 10),
      );
      final rtoOrder = OrderModel(
        id: 'ord_rto1',
        invoiceNumber: 'INV-261111-02',
        customerName: 'RTO Buyer',
        phone: '9840000002',
        address: 'Kochi',
        placeOfSupply: 'Kerala',
        status: 'RTO',
        rtoLossCharge: 120,
        items: const [],
        subtotal: 500,
        taxableSubtotal: 476.19,
        totalTax: 23.81,
        deliveryCharge: 0,
        totalAmount: 500,
        createdAt: DateTime(2026, 11, 11),
      );

      final creditNote = CreditDebitNoteModel(
        id: 'cn_1',
        noteNumber: 'CN-261115-01',
        noteType: 'credit_note',
        referenceId: 'ord_s1',
        referenceNumber: 'INV-261110-01',
        partyName: 'Metro Mart',
        partyGstin: '33AABCU9603R1ZM',
        placeOfSupply: 'Tamil Nadu',
        isInterState: true,
        reason: 'Sales Return',
        items: const [
          NoteReturnItem(
            itemId: 'p_excl',
            itemName: 'Gift Box',
            packLabel: '1kg',
            qty: 1,
            rate: 1000,
            gstPercent: 12,
            taxableAmount: 1000,
            taxAmount: 120,
          ),
        ],
        subtotalTaxable: 1000,
        igstTotal: 120,
        totalTax: 120,
        totalAmount: 1120,
        settledViaCash: false,
        date: DateTime(2026, 11, 15),
        createdAt: DateTime(2026, 11, 15),
      );

      final debitNote = CreditDebitNoteModel(
        id: 'dn_1',
        noteNumber: 'DN-261116-01',
        noteType: 'debit_note',
        partyName: 'Spice Source',
        reason: 'Purchase Return',
        subtotalTaxable: 500,
        cgstTotal: 12.5,
        sgstTotal: 12.5,
        totalTax: 25,
        totalAmount: 525,
        settledViaCash: false,
        date: DateTime(2026, 11, 16),
        createdAt: DateTime(2026, 11, 16),
      );

      final purchase = PurchaseModel(
        id: 'pur_1',
        supplierId: 'sup_1',
        supplierName: 'Spice Source',
        supplierGstin: '32AABCS1234R1Z5',
        billNumber: 'PB-101',
        billDate: DateTime(2026, 11, 5),
        items: const [
          PurchaseItem(
            itemName: 'Pepper',
            qty: 10,
            unit: 'kg',
            rate: 200,
            gstPercent: 5,
            taxableAmount: 2000,
            taxAmount: 100,
            lineTotal: 2100,
          ),
        ],
        subtotalTaxable: 2000,
        cgstTotal: 50,
        sgstTotal: 50,
        totalTax: 100,
        grandTotal: 2100,
        paymentStatus: 'Unpaid',
        createdAt: DateTime(2026, 11, 5),
      );

      final pnl = AccountingService.buildPnlSummary(
        orders: [salesOrder, rtoOrder],
        entries: const [],
        purchases: [purchase],
        creditDebitNotes: [creditNote, debitNote],
      );
      expect(pnl.billableOrdersCount, 1);
      expect(pnl.rtoOrdersCount, 1);
      expect(pnl.rtoLogisticsLoss, 120.0);
      expect(pnl.creditNotesTaxable, 1000.0);

      final gstr1 = AccountingService.buildGstr1Summary(
        orders: [salesOrder, rtoOrder],
        products: testProducts,
        profile: testProfile,
        creditDebitNotes: [creditNote],
      );
      expect(gstr1.totalBillableInvoices, 1);
      expect(gstr1.creditNotes.length, 1);
      expect(gstr1.netTaxableValue, 1000.0);
      expect(gstr1.totalOutputTax, 120.0);

      final gstr1Json = jsonDecode(
        AccountingService.buildGstr1Json(
          summary: gstr1,
          profile: testProfile,
          fp: '112026',
        ),
      ) as Map<String, dynamic>;
      expect((gstr1Json['cdnr'] as List).length, 1);

      final itc = AccountingService.buildPurchaseItcSummary(purchases: [purchase]);
      final gstr3b = AccountingService.buildGstr3bSummary(
        gstr1: gstr1,
        pnl: pnl,
        itc: itc,
        creditDebitNotes: [creditNote, debitNote],
      );
      // Purchase ITC 100 - Debit Note ITC 25 = 75 eligible ITC; Output 120 -> Net 45
      expect(gstr3b.purchaseItcTotal, 75.0);
      expect(gstr3b.netTaxPayable, 45.0);

      final quotation = QuotationModel(
        id: 'q_1',
        quoteNumber: 'QT-261101-01',
        customerName: 'Metro Mart',
        phone: '9840000001',
        placeOfSupply: 'Tamil Nadu',
        isInterState: true,
        items: salesOrder.items,
        subtotal: 2000,
        taxableSubtotal: 2000,
        totalTax: 240,
        totalAmount: 2240,
        validUntil: DateTime(2026, 11, 20),
        createdAt: DateTime(2026, 11, 1),
      );
      final quotePdf = await PdfDocumentService.buildQuotationPdf(
        quotation: quotation,
        profile: testProfile,
      );
      expect(ascii.decode(quotePdf.take(5).toList()), '%PDF-');

      final notePdf = await PdfDocumentService.buildCreditDebitNotePdf(
        note: creditNote,
        profile: testProfile,
      );
      expect(ascii.decode(notePdf.take(5).toList()), '%PDF-');
    });

    test('Phase 7: Multi-tier B2B pricing, receivables/payables aging & statement PDF', () async {
      const pack = ProductPack(
        label: '1kg',
        price: 1000,
        wholesalePrice: 820,
        distributorPrice: 740,
        wholesaleMinQty: 5,
      );
      expect(pack.effectivePriceFor('retail', quantity: 2), 1000);
      expect(pack.effectivePriceFor('retail', quantity: 5), 820); // MOQ slab
      expect(pack.effectivePriceFor('wholesale', quantity: 1), 820);
      expect(pack.effectivePriceFor('distributor', quantity: 1), 740);

      final customer = CustomerModel(
        id: 'cust_b2b',
        name: 'Metro Mart',
        phone: '9840000001',
        customerGstin: '33AABCU9603R1ZM',
        priceTier: 'wholesale',
        creditLimit: 5000,
        paymentTermsDays: 30,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final oldOrder = OrderModel(
        id: 'ord_old',
        invoiceNumber: 'INV-260901-01',
        customerName: 'Metro Mart',
        phone: '9840000001',
        address: 'Chennai',
        paymentStatus: 'Pending',
        items: const [],
        subtotal: 4500,
        deliveryCharge: 0,
        totalAmount: 4500,
        createdAt: DateTime(2026, 9, 1), // >60 days old vs 2026-11-20
      );
      final recentOrder = OrderModel(
        id: 'ord_new',
        invoiceNumber: 'INV-261110-02',
        customerName: 'Metro Mart',
        phone: '9840000001',
        address: 'Chennai',
        paymentStatus: 'Pending',
        items: const [],
        subtotal: 1500,
        deliveryCharge: 0,
        totalAmount: 1500,
        createdAt: DateTime(2026, 11, 10),
      );

      final aging = AccountingService.buildCustomerReceivablesAging(
        customers: [customer],
        orders: [oldOrder, recentOrder],
        asOfDate: DateTime(2026, 11, 20),
      );
      expect(aging.length, 1);
      expect(aging.first.bucket0To30, 1500.0);
      expect(aging.first.bucket61Plus, 4500.0);
      expect(aging.first.totalDue, 6000.0);
      expect(aging.first.overLimit, isTrue);

      final movements = AccountingService.buildCustomerStatementMovements(
        customer: customer,
        orders: [oldOrder, recentOrder],
      );
      expect(movements.length, 2);
      expect(movements.last.runningBalance, 6000.0);

      final stmtPdf = await PdfDocumentService.buildPartyStatementPdf(
        partyName: customer.name,
        partyPhone: customer.phone,
        partyGstin: customer.customerGstin,
        partyType: 'Customer',
        rows: movements,
        profile: testProfile,
      );
      expect(ascii.decode(stmtPdf.take(5).toList()), '%PDF-');
    });

    test('Phase 8 & 9: RBAC matrix, GST month lock, SKU margin, expiry/reorder & E-Way Bill JSON', () {
      final assignments = [
        StaffRoleAccess(
          id: 'owner@test.com',
          email: 'owner@test.com',
          role: 'owner',
          updatedAt: DateTime(2026, 11, 1),
        ),
        StaffRoleAccess(
          id: 'sales@test.com',
          email: 'sales@test.com',
          role: 'sales',
          updatedAt: DateTime(2026, 11, 1),
        ),
      ];
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'owner@test.com',
          roleAssignments: assignments,
        ),
        'owner',
      );
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'sales@test.com',
          roleAssignments: assignments,
        ),
        'sales',
      );
      expect(RolePermissionMatrix.canAccessTab('sales', 'new_order'), isTrue);
      expect(RolePermissionMatrix.canAccessTab('sales', 'gst_reports'), isFalse);
      expect(RolePermissionMatrix.canManageGovernance('sales'), isFalse);
      expect(RolePermissionMatrix.canDeletePermanent('owner'), isTrue);

      expect(AccountingService.isDateLocked(DateTime(2026, 10, 15), '2026-10'), isTrue);
      expect(AccountingService.isDateLocked(DateTime(2026, 9, 25), '2026-10'), isTrue);
      expect(AccountingService.isDateLocked(DateTime(2026, 11, 1), '2026-10'), isFalse);
      expect(AccountingService.isValidGstin('32AABCU9603R1ZM'), isTrue);
      expect(AccountingService.isValidGstin('INVALIDGST'), isFalse);

      final costedProducts = [
        const ProductModel(
          id: 'p_excl',
          name: 'Gift Box',
          hsnCode: '2008',
          gstPercent: 12,
          gstInclusive: false,
          packs: [ProductPack(label: '1kg', price: 1000, unitCogs: 600)],
        ),
      ];
      final order = OrderModel(
        id: 'ord_eway',
        invoiceNumber: 'INV-261118-01',
        customerName: 'Metro Mart',
        customerGstin: '33AABCU9603R1ZM',
        phone: '9840000001',
        address: 'Chennai',
        pincode: '600001',
        placeOfSupply: 'Tamil Nadu',
        isInterState: true,
        paymentStatus: 'Paid',
        paymentMode: 'UPI',
        paidAmount: 67200,
        items: const [
          OrderItem(
            productId: 'p_excl',
            productName: 'Gift Box',
            packLabel: '1kg',
            unitPrice: 1000,
            packDeliveryCharge: 0,
            quantity: 60,
            hsnCode: '2008',
            gstPercent: 12,
            gstInclusive: false,
            taxableAmount: 60000,
            taxAmount: 7200,
          ),
        ],
        subtotal: 60000,
        taxableSubtotal: 60000,
        totalTax: 7200,
        deliveryCharge: 0,
        totalAmount: 67200,
        createdAt: DateTime(2026, 11, 18),
      );

      final skuRows = AccountingService.buildSkuProfitability(
        orders: [order],
        products: costedProducts,
      );
      expect(skuRows.length, 1);
      expect(skuRows.first.grossSales, 60000.0);
      expect(skuRows.first.totalCogs, 36000.0);
      expect(skuRows.first.grossProfit, 24000.0);
      expect(skuRows.first.marginPercent, 40.0);

      final split = AccountingService.buildPaymentModeSplit(orders: [order]);
      expect(split.first.mode, 'UPI');
      expect(split.first.collectedAmount, 67200.0);

      final batches = [
        ProductionBatchModel(
          id: 'b_exp',
          batchNumber: 'B-101',
          productId: 'p_excl',
          productName: 'Gift Box',
          packLabel: '1kg',
          plannedQty: 10,
          producedQty: 10,
          productionDate: DateTime(2026, 10, 1),
          expiryDate: DateTime(2026, 11, 25),
          createdAt: DateTime(2026, 10, 1),
        ),
      ];
      final rawMats = [
        RawMaterialModel(
          id: 'rm_1',
          name: 'Dry Ginger',
          unit: 'kg',
          currentStock: 2,
          minStockAlert: 10,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 1),
        ),
      ];
      final alerts = AccountingService.buildExpiryAndReorderAlerts(
        batches: batches,
        rawMaterials: rawMats,
        stockMovements: const [],
        asOfDate: DateTime(2026, 11, 18),
      );
      expect(alerts.expiryAlerts.length, 1);
      expect(alerts.expiryAlerts.first.daysRemaining, 7);
      expect(alerts.reorderSuggestions.length, 1);

      final eway = jsonDecode(
        AccountingService.buildEwayBillJson(
          order: order,
          profile: testProfile,
          products: costedProducts,
          vehicleNo: 'KL07AB1234',
        ),
      ) as Map<String, dynamic>;
      expect(eway['docNo'], 'INV-261118-01');
      expect(eway['toStateCode'], 33);
      expect(eway['vehicleNo'], 'KL07AB1234');
      expect(eway['totInvValue'], 67200.0);

      final closing = AccountingService.buildYearEndClosingSummary(
        pnl: const PnlSummary(
          billableOrdersCount: 1,
          promoOrdersCount: 0,
          salesTaxable: 60000,
          salesGst: 7200,
          salesBilledTotal: 67200,
          salesCollected: 67200,
          salesPending: 0,
          otherIncome: 0,
          totalExpenses: 0,
          expenseGstInput: 0,
          expenseByCategory: {},
          incomeByCategory: {},
        ),
        balanceSheet: const BalanceSheetSummary(
          cashAndBankTotal: 50000,
          customerReceivables: 5000,
          rawInventoryValue: 0,
          finishedInventoryValue: 0,
          staffAdvancesReceivable: 0,
          gstItcCredit: 0,
          supplierPayables: 0,
          unpaidPayrollLiability: 0,
          gstPayableLiability: 1200,
        ),
        gstr3b: const Gstr3bSummary(
          isRegularGst: true,
          outputCgst: 0,
          outputSgst: 0,
          outputIgst: 1200,
          outputTotal: 1200,
          purchaseItcCgst: 0,
          purchaseItcSgst: 0,
          purchaseItcIgst: 0,
          purchaseItcTotal: 0,
          expenseGstInput: 0,
          totalEligibleItc: 0,
          netTaxPayable: 1200,
          itcCarryForward: 0,
        ),
        asOfDate: DateTime(2026, 11, 18),
      );
      expect(closing.fiscalLabel, 'FY 2026-27');
      expect(closing.gstNetPosition, 1200.0);
    });
  });

  group('Phase 10 Universal Exports, Barcodes, COD Matching, Recurring & Restore', () {
    test('generates valid .xlsx workbooks across all ERP modules', () {
      final accounts = CashAccount.defaultAccounts();
      final order = OrderModel(
        id: 'ord_x1',
        invoiceNumber: 'INV-261201-01',
        customerName: 'Fathima Traders',
        phone: '9847012345',
        address: 'Calicut',
        placeOfSupply: 'Kerala',
        paymentStatus: 'Paid',
        paymentMode: 'UPI',
        paidAmount: 1050,
        items: const [
          OrderItem(
            productId: 'p_incl',
            productName: 'ട്യൂണ അച്ചാർ',
            packLabel: '500g',
            unitPrice: 525,
            packDeliveryCharge: 0,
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
        deliveryCharge: 0,
        totalAmount: 1050,
        createdAt: DateTime(2026, 12, 1),
      );
      final rawMats = [
        RawMaterialModel(
          id: 'rm_1',
          name: 'Dry Tuna',
          sku: 'RM-TUNA',
          unit: 'kg',
          currentStock: 10,
          minStockAlert: 3,
          weightedAvgCost: 400,
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
        ),
      ];
      final movements = [
        StockMovementModel(
          id: 'mv_1',
          itemType: 'raw',
          itemId: 'rm_1',
          itemName: 'Dry Tuna',
          direction: 'IN',
          qty: 10,
          unit: 'kg',
          unitCost: 400,
          totalValue: 4000,
          sourceType: 'purchase',
          sourceId: 'pur_1',
          date: DateTime(2026, 12, 1),
        ),
      ];
      final recurring = [
        RecurringExpenseModel(
          id: 'rec_rent',
          title: 'Godown Rent',
          category: 'Rent & Utilities',
          amount: 12000,
          frequency: 'monthly',
          dueDay: 5,
          nextDueDate: DateTime(2026, 12, 5),
          createdAt: DateTime(2026, 11, 1),
        ),
      ];
      final entries = [
        LedgerEntry(
          id: 'le_1',
          type: 'expense',
          category: 'Rent & Utilities',
          title: 'Godown Rent',
          amount: 12000,
          accountId: 'acc_bank',
          paymentMode: 'Bank Transfer',
          date: DateTime(2026, 11, 5),
          createdAt: DateTime(2026, 11, 5),
        ),
      ];
      final staff = [
        StaffModel(
          id: 'st_1',
          name: 'Kiran Kumar',
          role: 'Production Staff',
          baseSalary: 15000,
          joiningDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
      ];
      final runs = [
        PayrollRunModel(
          id: '2026-12_st_1',
          monthKey: '2026-12',
          staffId: 'st_1',
          staffName: 'Kiran Kumar',
          staffRole: 'Production Staff',
          baseSalary: 15000,
          overtimeBonus: 500,
          deductions: 0,
          advanceDeducted: 0,
          netPayable: 15500,
          status: 'paid',
          paidAt: DateTime(2026, 12, 2),
          createdAt: DateTime(2026, 12, 2),
        ),
      ];

      final accSums = AccountingService.buildAccountSummaries(
        accounts: accounts,
        orders: [order],
        entries: entries,
      );
      final passbook = AccountingService.buildPassbookMovements(
        account: accounts.first,
        allAccounts: accounts,
        orders: [order],
        entries: entries,
      );
      final pnl = AccountingService.buildPnlSummary(
        orders: [order],
        entries: entries,
      );
      final gstr1 = AccountingService.buildGstr1Summary(
        orders: [order],
        products: testProducts,
        profile: testProfile,
      );
      final itc = AccountingService.buildPurchaseItcSummary(purchases: const []);
      final gstr3b = AccountingService.buildGstr3bSummary(
        gstr1: gstr1,
        pnl: pnl,
        itc: itc,
      );
      final bs = AccountingService.buildBalanceSheetSummary(
        accounts: accounts,
        orders: [order],
        entries: entries,
        suppliers: const [],
        purchases: const [],
        products: testProducts,
        rawMaterials: rawMats,
        stockMovements: movements,
        staff: staff,
        staffAdvances: const [],
        payrollRuns: runs,
        profile: testProfile,
        gstr3b: gstr3b,
      );
      final staffSums = AccountingService.buildStaffSummaries(
        staff: staff,
        advances: const [],
        payrollRuns: runs,
      );

      final workbooks = [
        ExcelExportService.buildOrdersRegisterXlsx([order]),
        ExcelExportService.buildProductsCatalogXlsx(testProducts),
        ExcelExportService.buildStockLedgerXlsx(
          rawMaterials: rawMats,
          products: testProducts,
          movements: movements,
        ),
        ExcelExportService.buildCashBankPassbookXlsx(
          summaries: accSums,
          selectedAccountName: accounts.first.name,
          passbookRows: passbook,
        ),
        ExcelExportService.buildIncomeExpenseXlsx(
          entries: entries,
          accounts: accounts,
          recurring: recurring,
        ),
        ExcelExportService.buildPayrollRegisterXlsx(
          monthKey: '2026-12',
          staffSummaries: staffSums,
          runs: runs,
          advances: const [],
        ),
        ExcelExportService.buildCaMonthlyAuditWorkbookXlsx(
          profile: testProfile,
          periodLabel: 'Dec 2026',
          pnl: pnl,
          balanceSheet: bs,
          gstr1: gstr1,
          purchaseItc: itc,
          gstr3b: gstr3b,
        ),
        ExcelExportService.buildAnalyticsAndAuditXlsx(
          skuRows: AccountingService.buildSkuProfitability(
            orders: [order],
            products: testProducts,
          ),
          paymentSplit: AccountingService.buildPaymentModeSplit(orders: [order]),
          expiryAlerts: const [],
          reorderSuggestions: const [],
          auditLogs: [
            AuditLogEntry(
              id: 'aud_1',
              actorEmail: 'owner@test.com',
              actorRole: 'owner',
              action: 'SAVE_ORDER',
              entityType: 'order',
              summary: 'Saved INV-261201-01',
              timestamp: DateTime(2026, 12, 1),
            ),
          ],
        ),
      ];

      for (final bytes in workbooks) {
        expect(bytes.length, greaterThan(500));
        // Valid .xlsx ZIP magic header 'PK'
        expect(bytes[0], 0x50);
        expect(bytes[1], 0x4B);
      }
    });

    test('round-trips Product and Raw Material Excel import templates cleanly', () {
      final prodBytes = ExcelImportService.generateProductTemplateBytes();
      expect(prodBytes[0], 0x50);
      expect(prodBytes[1], 0x4B);
      final prodTable = ExcelImportService.decodeXlsxBytes(prodBytes);
      final parsedProds = ExcelImportService.parseProductTable(prodTable);
      expect(parsedProds.length, 2);
      expect(parsedProds.first.productName, 'Tuna Pickle');
      expect(parsedProds.first.packLabel, '350g');
      expect(parsedProds.first.wholesalePrice, 290.0);

      final rawBytes = ExcelImportService.generateRawMaterialTemplateBytes();
      expect(rawBytes[0], 0x50);
      expect(rawBytes[1], 0x4B);
      final rawTable = ExcelImportService.decodeXlsxBytes(rawBytes);
      final parsedRaws = ExcelImportService.parseRawMaterialTable(rawTable);
      expect(parsedRaws.length, 1);
      expect(parsedRaws.first.name, 'Gingelly Oil');
      expect(parsedRaws.first.unit, 'litre');
      expect(parsedRaws.first.weightedAvgCost, 240.0);
    });

    test('generates Code128 Barcode Sticker PDFs (24-up & 12-up) and Phase 10 report PDFs', () async {
      final barcode24 = await PdfDocumentService.buildProductBarcodeLabelsPdf(
        labels: const [
          BarcodeLabelRequest(
            productName: 'Tuna Pickle',
            packLabel: '500g',
            skuCode: 'TP-500G',
            price: 525,
            hsnCode: '2103',
            copies: 3,
          ),
        ],
        profile: testProfile,
        columns: 3,
      );
      final barcode12 = await PdfDocumentService.buildProductBarcodeLabelsPdf(
        labels: const [
          BarcodeLabelRequest(
            productName: 'Gift Box',
            packLabel: '1kg',
            skuCode: 'GB-1KG',
            price: 1000,
            subtitle: 'Batch B-201',
            copies: 2,
          ),
        ],
        profile: testProfile,
        columns: 2,
      );
      expect(ascii.decode(barcode24.take(5).toList()), '%PDF-');
      expect(ascii.decode(barcode12.take(5).toList()), '%PDF-');

      final pur = PurchaseModel.calculateAndBuild(
        id: 'pur_pdf',
        supplierId: 'sup_1',
        supplierName: 'Kochi Spice Traders',
        billNumber: 'PB-201',
        billDate: DateTime(2026, 12, 1),
        gstMode: 'item_wise',
        paymentStatus: 'Paid',
        accountId: 'acc_bank',
        paymentMode: 'Bank Transfer',
        items: const [
          PurchaseItem(
            itemName: 'Pepper',
            hsnCode: '0904',
            qty: 5,
            unit: 'kg',
            rate: 300,
            gstPercent: 5,
            gstInclusive: false,
          ),
        ],
      );
      final purPdf = await PdfDocumentService.buildPurchaseBillPdf(
        purchase: pur,
        profile: testProfile,
      );
      final stockPdf = await PdfDocumentService.buildStockValuationAndLedgerPdf(
        rawMaterials: const [],
        products: testProducts,
        movements: const [],
        profile: testProfile,
      );
      final accounts = CashAccount.defaultAccounts();
      final cbPdf = await PdfDocumentService.buildCashBankPassbookPdf(
        summaries: AccountingService.buildAccountSummaries(
          accounts: accounts,
          orders: const [],
          entries: const [],
        ),
        accountName: accounts.first.name,
        passbookRows: const [],
        profile: testProfile,
      );
      final iePdf = await PdfDocumentService.buildIncomeExpenseStatementPdf(
        entries: const [],
        accounts: accounts,
        recurring: [
          RecurringExpenseModel(
            id: 'r1',
            title: 'Office Rent',
            amount: 8000,
            nextDueDate: DateTime(2026, 12, 5),
            createdAt: DateTime(2026, 11, 1),
          ),
        ],
        profile: testProfile,
      );
      final payPdf = await PdfDocumentService.buildPayrollRegisterPdf(
        monthKey: '2026-12',
        staffSummaries: const [],
        runs: const [],
        profile: testProfile,
      );
      final anaPdf = await PdfDocumentService.buildAnalyticsAndAuditPdf(
        skuRows: const [],
        paymentSplit: const [],
        expiryAlerts: const [],
        reorderSuggestions: const [],
        auditLogs: const [],
        profile: testProfile,
      );

      for (final p in [purPdf, stockPdf, cbPdf, iePdf, payPdf, anaPdf]) {
        expect(p.length, greaterThan(500));
        expect(ascii.decode(p.take(5).toList()), '%PDF-');
      }
    });

    test('reconciles Courier COD settlement CSV rows accurately', () {
      final orders = [
        OrderModel(
          id: 'ord_cod_1',
          invoiceNumber: 'INV-1001',
          customerName: 'Raju',
          phone: '9847000001',
          address: 'Kochi',
          trackingId: 'AWB1001',
          paymentMode: 'COD',
          paymentStatus: 'Pending',
          items: const [],
          subtotal: 750,
          deliveryCharge: 0,
          totalAmount: 750,
          createdAt: DateTime(2026, 12, 1),
        ),
        OrderModel(
          id: 'ord_cod_2',
          invoiceNumber: 'INV-1002',
          customerName: 'Nisha',
          phone: '9847000002',
          address: 'Thrissur',
          trackingId: 'AWB1002',
          paymentMode: 'COD',
          paymentStatus: 'Pending',
          items: const [],
          subtotal: 900,
          deliveryCharge: 0,
          totalAmount: 900,
          createdAt: DateTime(2026, 12, 1),
        ),
        OrderModel(
          id: 'ord_cod_3',
          invoiceNumber: 'INV-1003',
          customerName: 'Arun',
          phone: '9847000003',
          address: 'Kollam',
          trackingId: 'AWB1003',
          paymentMode: 'COD',
          paymentStatus: 'Paid',
          paidAmount: 500,
          codRemitted: true,
          items: const [],
          subtotal: 500,
          deliveryCharge: 0,
          totalAmount: 500,
          createdAt: DateTime(2026, 12, 1),
        ),
      ];

      final rows = AccountingService.reconcileCodCsvRows(
        table: const [
          ['AWB', 'Invoice No', 'Phone', 'COD Amount', 'Status'],
          ['AWB1001', '', '', '750', 'Delivered'],
          ['', 'INV-1002', '', '850', 'Delivered'], // ₹50 short mismatch
          ['AWB1003', '', '', '500', 'Remitted'], // already settled
          ['AWB9999', '', '9999999999', '400', 'Delivered'], // unmatched
        ],
        orders: orders,
      );

      expect(rows.length, 4);
      expect(rows[0].matchStatus, 'matched');
      expect(rows[0].matchedOrder?.id, 'ord_cod_1');
      expect(rows[1].matchStatus, 'amount_mismatch');
      expect(rows[1].matchedOrder?.id, 'ord_cod_2');
      expect(rows[2].matchStatus, 'already_settled');
      expect(rows[3].matchStatus, 'unmatched');
    });

    test('computes RecurringExpenseModel due windows, cycle dates, and backup restore preview', () {
      final dueSoon = RecurringExpenseModel(
        id: 'r_emi',
        title: 'Packaging Machine EMI',
        category: 'EMI & Loan',
        amount: 6500,
        frequency: 'monthly',
        dueDay: 10,
        nextDueDate: DateTime(2026, 12, 10),
        remindDaysBefore: 3,
        createdAt: DateTime(2026, 11, 1),
      );
      expect(dueSoon.isDueOrUpcoming(DateTime(2026, 12, 8)), isTrue);
      expect(dueSoon.isOverdue(DateTime(2026, 12, 8)), isFalse);
      expect(dueSoon.isOverdue(DateTime(2026, 12, 12)), isTrue);
      expect(dueSoon.computeNextCycleDate(), DateTime(2027, 1, 10));

      final quarterly = dueSoon.copyWith(frequency: 'quarterly');
      expect(quarterly.computeNextCycleDate(), DateTime(2027, 3, 10));

      final restored = RecurringExpenseModel.fromMap('r_emi', dueSoon.toMap());
      expect(restored.title, 'Packaging Machine EMI');
      expect(restored.amount, 6500.0);

      final backupJson = jsonEncode({
        'exportedAt': '2026-12-08T10:00:00Z',
        'schemaVersion': 10,
        'collections': {
          'products': [
            {'id': 'p1', 'name': 'Pickle'},
            {'id': 'p2', 'name': 'Oil'},
          ],
          'orders': [
            {'id': 'o1', 'totalAmount': 500},
          ],
          'audit_logs': [
            {'id': 'ignored', 'action': 'TEST'},
          ],
        },
      });
      final preview = FirestoreService.parseBackupRestorePreview(backupJson);
      expect(preview.schemaVersion, 10);
      expect(preview.totalDocs, 3); // audit_logs is immutable and excluded from restore
      expect(preview.collectionCounts['products'], 2);
      expect(preview.collectionCounts['orders'], 1);
      expect(preview.collectionCounts.containsKey('audit_logs'), isFalse);
    });
  });
}
