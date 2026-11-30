import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/accounting_models.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/delivery_rules.dart';
import 'package:orderdesk/models/manufacturing_models.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/models/purchase_models.dart';
import 'package:orderdesk/services/accounting_service.dart';
import 'package:orderdesk/services/delivery_calculator.dart';
import 'package:orderdesk/services/inventory_service.dart';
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
}
