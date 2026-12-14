import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/accounting_models.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/customer_model.dart';
import 'package:orderdesk/models/enterprise_models.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/models/purchase_models.dart';
import 'package:orderdesk/models/voucher_models.dart';
import 'package:orderdesk/services/accounting_service.dart';
import 'package:orderdesk/services/excel_export_service.dart';
import 'package:orderdesk/services/pdf_document_service.dart';
import 'package:orderdesk/services/sidebar_search_service.dart';
import 'package:orderdesk/services/template_engine.dart';
import 'package:orderdesk/widgets/brand_media_widgets.dart';
import 'package:orderdesk/widgets/compact_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  group('DocumentSeriesConfig & Fiscal Year formatting', () {
    test('calculates fiscal year tag properly across March and April boundary', () {
      expect(DocumentSeriesConfig.fiscalYearTag(DateTime(2026, 3, 31)), '25-26');
      expect(DocumentSeriesConfig.fiscalYearTag(DateTime(2026, 4, 1)), '26-27');
      expect(DocumentSeriesConfig.fiscalYearTag(DateTime(2027, 1, 15)), '26-27');
    });

    test('formats series numbers with YYMMDD date code by default and optional FY tag', () {
      const plain = DocumentSeriesConfig(
        prefix: 'POS-',
        nextNumber: 7,
        padding: 4,
        includeFy: false,
      );
      expect(plain.preview(DateTime(2026, 5, 10)), 'POS-260510-0007');
      expect(
        plain.preview(DateTime(2026, 5, 10), globalIncludeDate: false),
        'POS-0007',
      );

      const withFy = DocumentSeriesConfig(
        prefix: 'PI-',
        nextNumber: 42,
        padding: 5,
        includeFy: true,
      );
      expect(withFy.preview(DateTime(2026, 5, 10)), 'PI/26-27/260510/00042');
      expect(
        withFy.preview(DateTime(2026, 5, 10), globalIncludeDate: false),
        'PI/26-27/00042',
      );

      final overriddenOff = plain.copyWith(includeDate: false);
      expect(
        overriddenOff.preview(DateTime(2026, 12, 8), globalIncludeDate: true),
        'POS-0007',
      );
      final overriddenOn = plain.copyWith(includeDate: true);
      expect(
        overriddenOn.preview(DateTime(2026, 12, 8), globalIncludeDate: false),
        'POS-261208-0007',
      );
    });

    test('BusinessProfile defaults includeDateInSeries to true and resolves all 12 voucher keys', () {
      final profile = BusinessProfile(
        brandName: testProfile.brandName,
        tagline: testProfile.tagline,
        phone: testProfile.phone,
        website: testProfile.website,
        instagramHandle: testProfile.instagramHandle,
        instagramUrl: testProfile.instagramUrl,
        reviewUrl: testProfile.reviewUrl,
        courierName: testProfile.courierName,
        trackingUrl: testProfile.trackingUrl,
        paymentBankLabel: testProfile.paymentBankLabel,
        invoicePrefix: 'MS-',
        documentSeries: const {
          VoucherTypeKey.purchaseOrder: DocumentSeriesConfig(
            prefix: 'MPO/',
            nextNumber: 15,
            padding: 3,
            includeFy: true,
          ),
        },
      );

      expect(profile.includeDateInSeries, true);
      final effective = profile.effectiveDocumentSeries;
      expect(effective.keys.length, VoucherTypeKey.allKeys.length);
      expect(profile.seriesFor(VoucherTypeKey.saleInvoice).prefix, 'MS-');
      expect(
        profile
            .seriesFor(VoucherTypeKey.saleInvoice)
            .preview(DateTime(2026, 12, 8),
                globalIncludeDate: profile.includeDateInSeries),
        'MS-261208-0001',
      );
      expect(
        profile
            .seriesFor(VoucherTypeKey.purchaseOrder)
            .preview(DateTime(2026, 6, 1),
                globalIncludeDate: profile.includeDateInSeries),
        'MPO/26-27/260601/015',
      );
      expect(
        profile
            .seriesFor(VoucherTypeKey.purchaseOrder)
            .preview(DateTime(2026, 6, 1), globalIncludeDate: false),
        'MPO/26-27/015',
      );
      expect(profile.seriesFor(VoucherTypeKey.deliveryChallan).prefix, 'DC-');
    });
  });

  group('DateFilterSelection presets, bounds and matching', () {
    final ref = DateTime(2026, 12, 8, 15, 30);

    test('today preset matches today boundaries and excludes yesterday/tomorrow', () {
      const filter = DateFilterSelection.today;
      final (start, end) = filter.resolveBounds(reference: ref);
      expect(start, DateTime(2026, 12, 8, 0, 0, 0));
      expect(end, DateTime(2026, 12, 8, 23, 59, 59, 999));

      expect(filter.matches(DateTime(2026, 12, 8, 0, 0), reference: ref), true);
      expect(filter.matches(DateTime(2026, 12, 8, 23, 59), reference: ref), true);
      expect(filter.matches(DateTime(2026, 12, 7, 23, 59), reference: ref), false);
      expect(filter.matches(DateTime(2026, 12, 9, 0, 0), reference: ref), false);
    });

    test('yesterday, thisMonth, lastMonth, custom and all resolve properly', () {
      expect(
        DateFilterSelection.yesterday
            .matches(DateTime(2026, 12, 7, 12, 0), reference: ref),
        true,
      );
      expect(
        DateFilterSelection.yesterday
            .matches(DateTime(2026, 12, 8, 9, 0), reference: ref),
        false,
      );

      expect(
        DateFilterSelection.thisMonth
            .matches(DateTime(2026, 12, 1, 0, 0), reference: ref),
        true,
      );
      expect(
        DateFilterSelection.thisMonth
            .matches(DateTime(2026, 11, 30, 23, 59), reference: ref),
        false,
      );

      const lastMonth = DateFilterSelection(preset: DateFilterPreset.lastMonth);
      expect(lastMonth.matches(DateTime(2026, 11, 15), reference: ref), true);
      expect(lastMonth.matches(DateTime(2026, 12, 1), reference: ref), false);

      final custom = DateFilterSelection(
        preset: DateFilterPreset.custom,
        customStart: DateTime(2026, 12, 5),
        customEnd: DateTime(2026, 12, 2), // intentionally reversed to test ordering
      );
      expect(custom.matches(DateTime(2026, 12, 3, 18, 0), reference: ref), true);
      expect(custom.matches(DateTime(2026, 12, 6, 0, 0), reference: ref), false);

      expect(
        DateFilterSelection.all.matches(DateTime(2020, 1, 1), reference: ref),
        true,
      );
    });
  });

  group('PurchaseOrderModel GST & SaleDocumentModel calculations', () {
    test('calculates item_wise GST inclusive/exclusive & intra/inter-state split', () {
      final intraPo = PurchaseOrderModel.calculateAndBuild(
        id: 'po1',
        poNumber: 'PO-0001',
        supplierId: 'sup1',
        supplierName: 'Kochi Spice Traders',
        supplierGstin: '32ABCDE1234F1Z5',
        poDate: DateTime(2026, 5, 1),
        expectedDate: DateTime(2026, 5, 5),
        isInterState: false,
        gstMode: 'item_wise',
        items: const [
          PurchaseItem(
            itemName: 'Cardamom',
            hsnCode: '0908',
            qty: 10,
            unit: 'kg',
            rate: 1000,
            gstPercent: 5,
            gstInclusive: false,
          ),
          PurchaseItem(
            itemName: 'Packaging Pouches',
            hsnCode: '3923',
            qty: 100,
            unit: 'pcs',
            rate: 11.8,
            gstPercent: 18,
            gstInclusive: true,
          ),
        ],
        otherCharges: 120,
      );

      expect(intraPo.subtotalTaxable, 11000.0);
      expect(intraPo.totalTax, 680.0);
      expect(intraPo.cgstTotal, 340.0);
      expect(intraPo.sgstTotal, 340.0);
      expect(intraPo.igstTotal, 0.0);
      expect(intraPo.grandTotal, 11800.0);

      final interPo = PurchaseOrderModel.calculateAndBuild(
        id: 'po2',
        poNumber: 'PO-0002',
        supplierId: 'sup2',
        supplierName: 'Mumbai Packaging Co',
        poDate: DateTime(2026, 5, 1),
        expectedDate: DateTime(2026, 5, 8),
        isInterState: true,
        gstMode: 'bill_level',
        billGstPercent: 18,
        billGstInclusive: false,
        items: const [
          PurchaseItem(itemName: 'Cartons', qty: 50, unit: 'pcs', rate: 40),
        ],
      );

      expect(interPo.subtotalTaxable, 2000.0);
      expect(interPo.totalTax, 360.0);
      expect(interPo.igstTotal, 360.0);
      expect(interPo.cgstTotal, 0.0);
      expect(interPo.sgstTotal, 0.0);
      expect(interPo.grandTotal, 2360.0);

      final nonGstPo = PurchaseOrderModel.calculateAndBuild(
        id: 'po3',
        poNumber: 'PO-0003',
        supplierId: 'sup3',
        supplierName: 'Local Farm',
        poDate: DateTime(2026, 5, 2),
        expectedDate: DateTime(2026, 5, 3),
        gstMode: 'non_gst',
        items: const [
          PurchaseItem(itemName: 'Ginger', qty: 20, unit: 'kg', rate: 95, gstPercent: 5),
        ],
      );
      expect(nonGstPo.totalTax, 0.0);
      expect(nonGstPo.grandTotal, 1900.0);
    });

    test('SaleDocumentModel helpers and conversion fields work cleanly', () {
      final dc = SaleDocumentModel(
        id: 'dc_abc123',
        docNumber: '',
        docType: SaleDocumentModel.typeDeliveryChallan,
        customerName: 'Amina Foods',
        items: const [
          OrderItem(
            productId: 'p1',
            productName: 'Fish Pickle',
            packLabel: '500g',
            unitPrice: 450,
            packDeliveryCharge: 0,
            quantity: 3,
          ),
        ],
        totalAmount: 1350,
        docDate: DateTime(2026, 5, 4),
        dueDate: DateTime(2026, 5, 5),
        vehicleNumber: 'KL-07-CD-4411',
        transporterName: 'KPN Travels',
        hidePriceOnChallan: true,
        stockDeducted: true,
        createdAt: DateTime(2026, 5, 4),
      );

      expect(dc.isDeliveryChallan, true);
      expect(dc.displayDocNumber, 'DC-DC_ABC');
      expect(dc.itemsSummary, 'Fish Pickle (500g) x3');

      final converted = dc.copyWith(
        status: 'Converted',
        convertedToDocId: 'ord_99',
        convertedToDocNumber: 'INV-0099',
        convertedToType: 'sale_invoice',
      );
      expect(converted.status, 'Converted');
      expect(converted.convertedToDocNumber, 'INV-0099');
    });
  });

  group('PaymentVoucherModel FIFO bill-by-bill allocation', () {
    test('allocates oldest unpaid bills first and leaves advance when overpaid', () {
      final allocs = PaymentVoucherModel.allocateFifo(
        totalPayment: 1500,
        unpaidBills: [
          (
            id: 'b2',
            number: 'INV-0002',
            date: DateTime(2026, 5, 10),
            total: 900,
            balanceDue: 900,
          ),
          (
            id: 'b1',
            number: 'INV-0001',
            date: DateTime(2026, 5, 1),
            total: 1000,
            balanceDue: 400,
          ),
          (
            id: 'b3',
            number: 'INV-0003',
            date: DateTime(2026, 5, 12),
            total: 500,
            balanceDue: 0,
          ),
        ],
      );

      expect(allocs.length, 2);
      expect(allocs[0].billNumber, 'INV-0001');
      expect(allocs[0].allocatedAmount, 400.0);
      expect(allocs[1].billNumber, 'INV-0002');
      expect(allocs[1].allocatedAmount, 900.0);
      final allocatedSum = allocs.fold<double>(0, (s, a) => s + a.allocatedAmount);
      expect(allocatedSum, 1300.0);
      expect(1500 - allocatedSum, 200.0); // Advance
    });
  });

  group('AccountingService integration with Payment-In / Payment-Out vouchers', () {
    final accounts = CashAccount.defaultAccounts();
    final customer = CustomerModel(
      id: 'cust1',
      name: 'Nadia Traders',
      phone: '9876543210',
      createdAt: DateTime(2026, 4, 1),
      updatedAt: DateTime(2026, 4, 1),
    );
    final supplier = SupplierModel(
      id: 'sup1',
      name: 'Kerala Spices Wholesale',
      phone: '9123456789',
      openingPayable: 500,
      createdAt: DateTime(2026, 4, 1),
    );

    final orderPaidViaVoucher = OrderModel(
      id: 'ord1',
      invoiceNumber: 'INV-0001',
      customerName: 'Nadia Traders',
      phone: '9876543210',
      items: const [
        OrderItem(
          productId: 'p1',
          productName: 'Tuna Pickle',
          packLabel: '500g',
          unitPrice: 500,
          packDeliveryCharge: 0,
          quantity: 2,
        ),
      ],
      subtotal: 1000,
      deliveryCharge: 0,
      totalAmount: 1000,
      paymentStatus: 'Paid',
      paymentMode: 'UPI',
      paidAmount: 1000,
      voucherAllocatedAmount: 700, // 300 direct at order + 700 via voucher
      paidAt: DateTime(2026, 5, 2),
      createdAt: DateTime(2026, 5, 2),
    );

    final purchaseWithVoucherPay = PurchaseModel(
      id: 'pur1',
      supplierId: 'sup1',
      supplierName: 'Kerala Spices Wholesale',
      billNumber: 'PB-001',
      billDate: DateTime(2026, 5, 3),
      grandTotal: 2000,
      paymentStatus: 'Partial',
      paidAmount: 1200,
      accountId: 'acc_bank',
      paymentMode: 'Bank Transfer',
      payments: [
        PurchasePayment(
          id: 'pp1',
          amount: 400,
          date: DateTime(2026, 5, 3),
          accountId: 'acc_cash',
          paymentMode: 'Cash',
        ),
        PurchasePayment(
          id: 'pp2',
          amount: 800,
          date: DateTime(2026, 5, 6),
          accountId: 'acc_bank',
          paymentMode: 'UPI',
          voucherId: 'pv_out1',
        ),
      ],
      createdAt: DateTime(2026, 5, 3),
    );

    final payIn = PaymentVoucherModel(
      id: 'pv_in1',
      voucherNumber: 'PAYIN-0001',
      voucherType: PaymentVoucherModel.typeIn,
      date: DateTime(2026, 5, 5),
      partyId: 'cust1',
      partyName: 'Nadia Traders',
      partyPhone: '9876543210',
      accountId: 'acc_upi',
      paymentMode: 'UPI',
      totalAmount: 900, // 700 bill + 200 advance
      allocatedAmount: 700,
      advanceAmount: 200,
      allocations: [
        PaymentAllocation(
          billId: 'ord1',
          billNumber: 'INV-0001',
          billDate: DateTime(2026, 5, 2),
          billTotal: 1000,
          allocatedAmount: 700,
        ),
      ],
      createdAt: DateTime(2026, 5, 5),
    );

    final payOut = PaymentVoucherModel(
      id: 'pv_out1',
      voucherNumber: 'PAYOUT-0001',
      voucherType: PaymentVoucherModel.typeOut,
      date: DateTime(2026, 5, 6),
      partyId: 'sup1',
      partyName: 'Kerala Spices Wholesale',
      partyPhone: '9123456789',
      accountId: 'acc_bank',
      paymentMode: 'Bank Transfer',
      totalAmount: 800,
      allocatedAmount: 800,
      advanceAmount: 0,
      allocations: [
        PaymentAllocation(
          billId: 'pur1',
          billNumber: 'PB-001',
          billDate: DateTime(2026, 5, 3),
          billTotal: 2000,
          allocatedAmount: 800,
        ),
      ],
      createdAt: DateTime(2026, 5, 6),
    );

    test('account summaries and passbook do not double-count voucher settlements', () {
      final summaries = AccountingService.buildAccountSummaries(
        accounts: accounts,
        orders: [orderPaidViaVoucher],
        entries: const [],
        purchases: [purchaseWithVoucherPay],
        paymentVouchers: [payIn, payOut],
      );

      final cash = summaries.firstWhere((a) => a.account.id == 'acc_cash');
      final upi = summaries.firstWhere((a) => a.account.id == 'acc_upi');
      final bank = summaries.firstWhere((a) => a.account.id == 'acc_bank');

      // UPI: 300 direct order + 900 Payment-In = 1200 (not 1000 + 900)
      expect(upi.orderReceipts, 1200.0);
      expect(upi.currentBalance, 1200.0);
      // Cash: 400 direct purchase payment
      expect(cash.purchasePayments, 400.0);
      expect(cash.currentBalance, -400.0);
      // Bank: 800 Payment-Out (linked pp2 skipped!)
      expect(bank.purchasePayments, 800.0);
      expect(bank.currentBalance, -800.0);

      final upiPassbook = AccountingService.buildPassbookMovements(
        account: accounts[1], // acc_upi
        allAccounts: accounts,
        orders: [orderPaidViaVoucher],
        entries: const [],
        purchases: [purchaseWithVoucherPay],
        paymentVouchers: [payIn, payOut],
      );
      expect(upiPassbook.length, 2);
      expect(upiPassbook.first.sourceType, 'payment_in');
      expect(upiPassbook.first.runningBalance, 1200.0);

      final bs = AccountingService.buildBalanceSheetSummary(
        accounts: accounts,
        orders: [orderPaidViaVoucher],
        entries: const [],
        suppliers: [supplier],
        purchases: [purchaseWithVoucherPay],
        products: const [],
        rawMaterials: const [],
        stockMovements: const [],
        staff: const [],
        staffAdvances: const [],
        payrollRuns: const [],
        profile: testProfile,
        paymentVouchers: [payIn, payOut],
      );
      // 1200 - 400 - 800 = 0 net cash & bank
      expect(bs.cashAndBankTotal, 0.0);
    });

    test('customer and supplier ledgers show vouchers and window Opening B/F', () {
      final custRows = AccountingService.buildCustomerStatementMovements(
        customer: customer,
        orders: [orderPaidViaVoucher],
        paymentVouchers: [payIn],
      );
      // Events: +1000 invoice debit, -300 direct payment, -900 Payment-In -> -200 (advance)
      expect(custRows.length, 3);
      expect(custRows.last.runningBalance, -200.0);

      final custWindowed = AccountingService.buildCustomerStatementMovements(
        customer: customer,
        orders: [orderPaidViaVoucher],
        paymentVouchers: [payIn],
        start: DateTime(2026, 5, 4),
        end: DateTime(2026, 5, 10),
      );
      expect(custWindowed.first.refNo, 'B/F');
      expect(custWindowed.first.runningBalance, 700.0); // 1000 - 300 before May 4
      expect(custWindowed.last.runningBalance, -200.0);

      final supRows = AccountingService.buildSupplierStatementMovements(
        supplier: supplier,
        purchases: [purchaseWithVoucherPay],
        paymentVouchers: [payOut],
      );
      // Opening 500 + Bill 2000 - Direct Cash 400 - Payment-Out 800 = 1300
      expect(supRows.last.runningBalance, 1300.0);
    });
  });

  group('PDF & Excel exports for Sale/Purchase/POS/Voucher/Ledger suite', () {
    test('generates valid %PDF bytes for A4 documents, vouchers, and 58/80mm thermal receipts', () async {
      final saleDoc = SaleDocumentModel(
        id: 'doc1',
        docNumber: 'PI-0001',
        docType: SaleDocumentModel.typeProforma,
        customerName: 'Nadia Traders',
        phone: '9876543210',
        address: 'Calicut, Kerala',
        items: const [
          OrderItem(
            productId: 'p1',
            productName: 'Tuna Pickle',
            packLabel: '500g',
            unitPrice: 525,
            packDeliveryCharge: 40,
            quantity: 2,
            hsnCode: '2103',
            gstPercent: 5,
            gstInclusive: true,
          ),
        ],
        taxableSubtotal: 1000,
        totalTax: 50,
        deliveryCharge: 80,
        totalAmount: 1130,
        docDate: DateTime(2026, 5, 5),
        dueDate: DateTime(2026, 5, 12),
        createdAt: DateTime(2026, 5, 5),
      );

      final challanDoc = saleDoc.copyWith(
        id: 'dc1',
        docNumber: 'DC-0001',
        docType: SaleDocumentModel.typeDeliveryChallan,
        vehicleNumber: 'KL-11-AB-9090',
        transporterName: 'SafeExpress',
        hidePriceOnChallan: true,
      );

      final po = PurchaseOrderModel.calculateAndBuild(
        id: 'po1',
        poNumber: 'PO-0001',
        supplierId: 'sup1',
        supplierName: 'Kochi Spice Traders',
        poDate: DateTime(2026, 5, 5),
        expectedDate: DateTime(2026, 5, 9),
        gstMode: 'item_wise',
        items: const [
          PurchaseItem(
            itemName: 'Pepper',
            hsnCode: '0904',
            qty: 10,
            unit: 'kg',
            rate: 600,
            gstPercent: 5,
          ),
        ],
      );

      final voucher = PaymentVoucherModel(
        id: 'pv1',
        voucherNumber: 'PAYIN-0001',
        voucherType: PaymentVoucherModel.typeIn,
        date: DateTime(2026, 5, 6),
        partyName: 'Nadia Traders',
        paymentMode: 'UPI',
        referenceNo: 'UTR123456',
        totalAmount: 1000,
        allocatedAmount: 800,
        advanceAmount: 200,
        allocations: [
          PaymentAllocation(
            billId: 'o1',
            billNumber: 'INV-0001',
            billDate: DateTime(2026, 5, 1),
            billTotal: 800,
            allocatedAmount: 800,
          ),
        ],
        createdAt: DateTime(2026, 5, 6),
      );

      final posOrder = OrderModel(
        id: 'pos1',
        invoiceNumber: 'POS-0001',
        customerName: 'Walk-in Customer',
        phone: '9999999999',
        items: saleDoc.items,
        subtotal: 1050,
        taxableSubtotal: 1000,
        totalTax: 50,
        deliveryCharge: 0,
        totalAmount: 1050,
        status: 'Delivered',
        paymentStatus: 'Paid',
        paymentMode: 'Split',
        paidAmount: 1050,
        isPosOrder: true,
        paymentBreakdown: const {'Cash': 500, 'UPI': 550},
        createdAt: DateTime(2026, 5, 6),
      );

      final outputs = await Future.wait([
        PdfDocumentService.buildSaleDocumentPdf(doc: saleDoc, profile: testProfile),
        PdfDocumentService.buildSaleDocumentPdf(doc: challanDoc, profile: testProfile),
        PdfDocumentService.buildSaleDocumentsRegisterPdf(
          docType: SaleDocumentModel.typeProforma,
          docs: [saleDoc],
          profile: testProfile,
        ),
        PdfDocumentService.buildPurchaseOrderPdf(po: po, profile: testProfile),
        PdfDocumentService.buildPurchaseOrdersRegisterPdf(pos: [po], profile: testProfile),
        PdfDocumentService.buildPaymentVoucherPdf(voucher: voucher, profile: testProfile),
        PdfDocumentService.buildPaymentVouchersRegisterPdf(
          voucherType: PaymentVoucherModel.typeIn,
          vouchers: [voucher],
          profile: testProfile,
        ),
        PdfDocumentService.buildThermalPosReceiptPdf(
          order: posOrder,
          profile: testProfile,
          paperWidthMm: 58,
        ),
        PdfDocumentService.buildThermalPosReceiptPdf(
          order: posOrder,
          profile: testProfile,
          paperWidthMm: 80,
        ),
        PdfDocumentService.buildThermalPaymentVoucherPdf(
          voucher: voucher,
          profile: testProfile,
          paperWidthMm: 58,
        ),
        PdfDocumentService.buildThermalPaymentVoucherPdf(
          voucher: voucher,
          profile: testProfile,
          paperWidthMm: 80,
        ),
      ]);

      for (final bytes in outputs) {
        expect(bytes.length, greaterThan(500));
        expect(utf8.decode(bytes.sublist(0, 4)), '%PDF');
      }
    });

    test('generates valid .xlsx ZIP archives for new Sale/Purchase/Voucher/Ledger registers', () {
      final saleDoc = SaleDocumentModel(
        id: 'doc1',
        docNumber: 'SO-0001',
        docType: SaleDocumentModel.typeSaleOrder,
        customerName: 'Nadia Traders',
        totalAmount: 1130,
        docDate: DateTime(2026, 5, 5),
        dueDate: DateTime(2026, 5, 10),
        createdAt: DateTime(2026, 5, 5),
      );
      final po = PurchaseOrderModel.calculateAndBuild(
        id: 'po1',
        poNumber: 'PO-0001',
        supplierId: 'sup1',
        supplierName: 'Kochi Spice Traders',
        poDate: DateTime(2026, 5, 5),
        expectedDate: DateTime(2026, 5, 8),
        gstMode: 'item_wise',
        items: const [PurchaseItem(itemName: 'Pepper', qty: 5, rate: 500)],
      );
      final pv = PaymentVoucherModel(
        id: 'pv1',
        voucherNumber: 'PAYOUT-0001',
        voucherType: PaymentVoucherModel.typeOut,
        date: DateTime(2026, 5, 6),
        partyName: 'Kochi Spice Traders',
        totalAmount: 2500,
        createdAt: DateTime(2026, 5, 6),
      );
      final ledgerRows = [
        PartyStatementRow(
          date: DateTime(2026, 5, 1),
          refNo: 'INV-0001',
          description: 'Sales Invoice',
          debit: 1000,
          credit: 0,
          runningBalance: 1000,
        ),
      ];

      final xlFiles = [
        ExcelExportService.buildSaleDocumentsXlsx(
          docType: SaleDocumentModel.typeSaleOrder,
          docs: [saleDoc],
        ),
        ExcelExportService.buildPurchaseOrdersXlsx([po]),
        ExcelExportService.buildPaymentVouchersXlsx(
          voucherType: PaymentVoucherModel.typeOut,
          vouchers: [pv],
        ),
        ExcelExportService.buildPartyLedgerXlsx(
          partyName: 'Nadia Traders',
          partyType: 'Customer',
          rows: ledgerRows,
        ),
      ];

      for (final bytes in xlFiles) {
        expect(bytes.length, greaterThan(500));
        expect(bytes[0], 0x50); // 'P'
        expect(bytes[1], 0x4B); // 'K'
      }
    });
  });

  group('SidebarSearchService bilingual matching for Sale/Purchase suite', () {
    test('matches English and Malayalam search terms for new modules', () {
      expect(
        SidebarSearchService.matches(
          query: 'thermal 80mm',
          keyId: 'mobile_pos',
          label: 'Mobile POS',
        ),
        true,
      );
      expect(
        SidebarSearchService.matches(
          query: 'ചലാൻ',
          keyId: 'delivery_challan',
          label: 'Delivery Challan',
        ),
        true,
      );
      expect(
        SidebarSearchService.matches(
          query: 'debit note',
          keyId: 'purchase_return',
          label: 'Purchase Return',
        ),
        true,
      );
      expect(
        SidebarSearchService.matches(
          query: 'രസീത്',
          keyId: 'payment_in',
          label: 'Payment-In',
        ),
        true,
      );
      expect(
        SidebarSearchService.matches(
          query: 'supplier ledger',
          keyId: 'supplier_ledger',
          label: 'Supplier Ledger',
        ),
        true,
      );
    });
  });

  group('Business Logo, Hybrid Payment QR & Staff RBAC', () {
    test('BusinessProfile serializes Logo + QR fields and builds UPI URIs', () {
      final qrPng = BrandMediaHelper.generateQrPngBytes(
        'upi://pay?pa=malabar@okaxis&pn=Malabar',
        sizePx: 120,
      );
      final resized = BrandMediaHelper.encodeAndResizeImage(
        qrPng,
        maxDimension: 96,
        preferPng: true,
      );
      expect(resized, isNotNull);
      expect(resized!.isNotEmpty, true);
      final b64 = BrandMediaHelper.encodeBase64(resized);

      final autoProfile = testProfile.copyWith(
        brandLogoBase64: b64,
        upiId: 'malabar@okaxis',
        upiPayeeName: 'Malabar Spices',
        paymentQrMode: 'auto_upi',
        showPaymentQrOnBills: true,
      );
      final roundTrip = BusinessProfile.fromMap(autoProfile.toMap());
      expect(roundTrip.hasCustomLogo, true);
      expect(roundTrip.hasValidUpiId, true);
      expect(roundTrip.upiId, 'malabar@okaxis');
      expect(roundTrip.paymentQrMode, 'auto_upi');

      final uri = roundTrip.buildUpiUri(
        amount: 450.5,
        note: 'Invoice INV-001',
        trRef: 'INV001',
      );
      expect(uri.startsWith('upi://pay?'), true);
      expect(uri.contains('pa=malabar%40okaxis'), true);
      expect(uri.contains('am=450.50'), true);
      expect(uri.contains('cu=INR'), true);

      final resolvedAuto = roundTrip.resolvePaymentQr(
        amount: 450.5,
        note: 'Invoice INV-001',
        trRef: 'INV001',
      );
      expect(resolvedAuto.isCustomImage, false);
      expect(resolvedAuto.upiUri, uri);

      final customProfile = roundTrip.copyWith(
        paymentQrBase64: b64,
        paymentQrMode: 'custom_image',
      );
      final resolvedCustom = customProfile.resolvePaymentQr(amount: 450.5);
      expect(resolvedCustom.isCustomImage, true);
      expect(resolvedCustom.customImageBytes, isNotNull);
    });

    test('PDF generators embed Logo + Auto/Custom Payment QR cleanly', () async {
      final png = BrandMediaHelper.generateQrPngBytes('LOGO_TEST', sizePx: 100);
      final b64 = BrandMediaHelper.encodeBase64(png);
      final logoAndUpiProfile = testProfile.copyWith(
        brandLogoBase64: b64,
        upiId: 'malabar@okaxis',
        upiPayeeName: 'Malabar Spices',
        paymentQrMode: 'auto_upi',
        showPaymentQrOnBills: true,
      );
      final customQrProfile = logoAndUpiProfile.copyWith(
        paymentQrBase64: b64,
        paymentQrMode: 'custom_image',
      );

      final order = OrderModel(
        id: 'o_qr1',
        invoiceNumber: 'INV-261209-0001',
        customerName: 'Amina Foods',
        phone: '9876543210',
        address: 'Calicut, Kerala',
        items: const [
          OrderItem(
            productId: 'p1',
            productName: 'Cardamom',
            packLabel: '250g',
            unitPrice: 400,
            packDeliveryCharge: 0,
            quantity: 2,
          ),
        ],
        subtotal: 800,
        taxableSubtotal: 761.90,
        totalTax: 38.10,
        deliveryCharge: 0,
        totalAmount: 800,
        status: 'Confirmed',
        paymentStatus: 'Pending',
        paidAmount: 0,
        createdAt: DateTime(2026, 12, 9),
      );

      final proforma = SaleDocumentModel(
        id: 'pi_qr1',
        docNumber: 'PI-261209-0001',
        docType: SaleDocumentModel.typeProforma,
        customerName: 'Amina Foods',
        totalAmount: 800,
        docDate: DateTime(2026, 12, 9),
        dueDate: DateTime(2026, 12, 16),
        createdAt: DateTime(2026, 12, 9),
      );

      final voucherIn = PaymentVoucherModel(
        id: 'pv_qr1',
        voucherNumber: 'PAYIN-261209-0001',
        voucherType: PaymentVoucherModel.typeIn,
        date: DateTime(2026, 12, 9),
        partyName: 'Amina Foods',
        paymentMode: 'UPI',
        totalAmount: 800,
        createdAt: DateTime(2026, 12, 9),
      );

      for (final prof in [logoAndUpiProfile, customQrProfile]) {
        final pdfs = await Future.wait([
          PdfDocumentService.buildGstTaxInvoicesPdf(
            orders: [order],
            profile: prof,
            products: const [],
          ),
          PdfDocumentService.buildSaleDocumentPdf(
            doc: proforma,
            profile: prof,
          ),
          PdfDocumentService.buildPaymentVoucherPdf(
            voucher: voucherIn,
            profile: prof,
          ),
          PdfDocumentService.buildThermalPosReceiptPdf(
            order: order.copyWith(isPosOrder: true),
            profile: prof,
            paperWidthMm: 80,
          ),
          PdfDocumentService.buildThermalPaymentVoucherPdf(
            voucher: voucherIn,
            profile: prof,
            paperWidthMm: 58,
          ),
        ]);
        for (final bytes in pdfs) {
          expect(bytes.length, greaterThan(500));
          expect(utf8.decode(bytes.sublist(0, 4)), '%PDF');
        }
      }
    });

    test('TemplateEngine populates UPI ID & dynamic UPI Pay Link on payment stage', () {
      final profileWithUpi = testProfile.copyWith(
        upiId: 'malabar@okaxis',
        upiPayeeName: 'Malabar Spices',
      );
      const items = [
        OrderItem(
          productId: 'p1',
          productName: 'Pepper',
          packLabel: '1kg',
          unitPrice: 600,
          packDeliveryCharge: 0,
          quantity: 1,
        ),
      ];
      final res = TemplateEngine.buildOrderStatusMessage(
        profile: profileWithUpi,
        products: const [],
        templates: const [],
        lang: 'en',
        orderStatus: 'Pending',
        paymentStatus: 'Pending',
        paymentMode: 'UPI',
        orderItems: items,
        subtotal: 600,
        deliveryCharge: 0,
        totalAmount: 600,
        paidAmount: 0,
        balanceDue: 600,
        customerName: 'Hana',
        customerPhone: '9876543210',
        customerAddress: 'Kochi',
        invoiceNumber: 'INV-007',
        packSummary: 'Pepper (1kg)',
        stageOverride: 'payment',
      );
      expect(res.message.contains('malabar@okaxis'), true);
      expect(res.message.contains('upi://pay?'), true);
      expect(res.message.contains('am=600.00'), true);
    });

    test('RolePermissionMatrix resolves owner, sales, disabled, and unassigned cleanly', () {
      final team = [
        StaffRoleAccess(
          id: 'owner@shop.com',
          email: 'owner@shop.com',
          name: 'Owner',
          role: 'owner',
          active: true,
          updatedAt: DateTime(2026, 12, 9),
        ),
        StaffRoleAccess(
          id: 'sales@shop.com',
          email: 'sales@shop.com',
          name: 'Cashier',
          role: 'sales',
          active: true,
          updatedAt: DateTime(2026, 12, 9),
        ),
        StaffRoleAccess(
          id: 'old@shop.com',
          email: 'old@shop.com',
          name: 'Former Staff',
          role: 'sales',
          active: false,
          updatedAt: DateTime(2026, 12, 9),
        ),
      ];

      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'owner@shop.com',
          roleAssignments: team,
        ),
        'owner',
      );
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'SALES@shop.com',
          roleAssignments: team,
        ),
        'sales',
      );
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'old@shop.com',
          roleAssignments: team,
        ),
        'disabled',
      );
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'stranger@shop.com',
          roleAssignments: team,
        ),
        'unassigned',
      );
      expect(RolePermissionMatrix.canAccessTab('disabled', 'home'), false);
      expect(RolePermissionMatrix.canAccessTab('unassigned', 'orders'), false);
      expect(RolePermissionMatrix.canAccessTab('sales', 'payment_in'), true);
      expect(RolePermissionMatrix.canAccessTab('sales', 'governance'), false);
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'first@shop.com',
          roleAssignments: const [],
        ),
        'owner',
      );
    });
  });

  group('Commercial Invoice Profile, Due Date, Signature & PDF Redesign', () {
    test('BusinessProfile roundtrips PAN, email, structured bank, due days, terms & signature bytes', () {
      const tinyPngB64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final profile = testProfile.copyWith(
        panNumber: 'AANFL3778R',
        businessEmail: 'sales@malabarspices.in',
        bankAccountName: 'Malabar Spices Pvt Ltd',
        bankAccountNumber: '2597639886035380',
        bankIfscCode: 'AUBL0002670',
        bankNameBranch: 'AU Small Finance Bank, MG Road Kochi',
        signatureBase64: tinyPngB64,
        defaultDueDays: 10,
        invoiceTerms:
            'Goods once sold will not be taken back\n2. Subject to Kochi jurisdiction',
      );

      final restored = BusinessProfile.fromMap(profile.toMap());
      expect(restored.panNumber, 'AANFL3778R');
      expect(restored.businessEmail, 'sales@malabarspices.in');
      expect(restored.bankAccountName, 'Malabar Spices Pvt Ltd');
      expect(restored.bankAccountNumber, '2597639886035380');
      expect(restored.bankIfscCode, 'AUBL0002670');
      expect(restored.bankNameBranch, 'AU Small Finance Bank, MG Road Kochi');
      expect(restored.hasStructuredBankDetails, isTrue);
      expect(restored.hasSignature, isTrue);
      expect(restored.signatureBytes?.isNotEmpty, isTrue);
      expect(restored.defaultDueDays, 10);
      expect(restored.effectiveDueDateFor(DateTime(2026, 12, 1)),
          DateTime(2026, 12, 11));
      expect(restored.formattedTermsLines, [
        '1. Goods once sold will not be taken back',
        '2. Subject to Kochi jurisdiction',
      ]);
    });

    test('OrderModel resolves explicit or default dueDate and TemplateEngine replaces commercial tokens', () {
      final orderDefault = OrderModel(
        id: 'o_due1',
        customerName: 'Sulthan',
        phone: '9188453042',
        items: const [],
        subtotal: 1300,
        deliveryCharge: 250,
        totalAmount: 1550,
        createdAt: DateTime(2026, 12, 12),
      );
      expect(orderDefault.resolveDueDate(7), DateTime(2026, 12, 19));

      final orderCustom = orderDefault.copyWith(dueDate: DateTime(2026, 12, 25));
      expect(orderCustom.resolveDueDate(7), DateTime(2026, 12, 25));
      final roundtrip = OrderModel.fromMap('o_due1', orderCustom.toMap());
      expect(roundtrip.dueDate, DateTime(2026, 12, 25));

      final profile = testProfile.copyWith(
        panNumber: 'AANFL3778R',
        businessEmail: 'sales@malabarspices.in',
        bankAccountName: 'Malabar Spices',
        bankIfscCode: 'AUBL0002670',
        bankAccountNumber: '1234567890',
        bankNameBranch: 'AU Bank Kochi',
      );
      final rendered = TemplateEngine.render(
        templateBody:
            'PAN: {{pan_number}} | Email: {{business_email}} | Due: {{due_date}}\n{{bank_details}}',
        profile: profile,
        products: const [],
        dueDate: DateTime(2026, 12, 19),
      );
      expect(rendered.contains('AANFL3778R'), isTrue);
      expect(rendered.contains('sales@malabarspices.in'), isTrue);
      expect(rendered.contains('19/12/2026'), isTrue);
      expect(rendered.contains('AUBL0002670'), isTrue);
    });

    test('Redesigned commercial PDF builders emit valid %PDF bytes for Invoice, Quotation, Proforma, and Challan', () async {
      const tinyPngB64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final profile = testProfile.copyWith(
        panNumber: 'AANFL3778R',
        businessEmail: 'dweepdelights@gmail.com',
        upiId: 'malabar@aubiz',
        bankAccountName: 'Malabar Spices Pvt Ltd',
        bankIfscCode: 'AUBL0002670',
        bankAccountNumber: '2597639886035380',
        bankNameBranch: 'AU Small Finance Bank, MG Road Kochi',
        signatureBase64: tinyPngB64,
        brandLogoBase64: tinyPngB64,
        invoiceTerms:
            '1. Goods once sold will not be taken back or exchanged\n2. All disputes are subject to Ernakulam jurisdiction only',
      );

      final order = OrderModel(
        id: 'inv_479',
        invoiceNumber: '479',
        customerName: 'Sulthan Mohammed',
        phone: '9188453042',
        address: 'Kavaratti, Lakshadweep',
        items: const [
          OrderItem(
            productId: 'p1',
            productName: 'KARAKKA - PACK OF 250 GMS',
            packLabel: '1 PACK',
            unitPrice: 150,
            packDeliveryCharge: 0,
            quantity: 1,
            hsnCode: '2106',
            gstPercent: 5,
            gstInclusive: true,
          ),
        ],
        subtotal: 150,
        deliveryCharge: 250,
        totalAmount: 400,
        paymentMode: 'UPI',
        paymentStatus: 'Pending',
        createdAt: DateTime(2026, 12, 12),
        dueDate: DateTime(2026, 12, 19),
      );

      final invPdf = await PdfDocumentService.buildGstTaxInvoicesPdf(
        orders: [order],
        profile: profile,
        products: const [
          ProductModel(
            id: 'p1',
            name: 'KARAKKA - PACK OF 250 GMS',
            hsnCode: '2106',
            gstPercent: 5,
            gstInclusive: true,
          ),
        ],
      );
      expect(invPdf.length, greaterThan(500));
      expect(String.fromCharCodes(invPdf.take(4)), '%PDF');

      final quotePdf = await PdfDocumentService.buildQuotationPdf(
        quotation: QuotationModel(
          id: 'q_1',
          quoteNumber: 'QTN-01',
          customerName: 'Sulthan Mohammed',
          phone: '9188453042',
          items: order.items,
          subtotal: 150,
          taxableSubtotal: 142.86,
          totalTax: 7.14,
          deliveryCharge: 250,
          totalAmount: 400,
          validUntil: DateTime(2026, 12, 19),
          createdAt: DateTime(2026, 12, 12),
        ),
        profile: profile,
      );
      expect(quotePdf.length, greaterThan(500));
      expect(String.fromCharCodes(quotePdf.take(4)), '%PDF');

      final salePdf = await PdfDocumentService.buildSaleDocumentPdf(
        doc: SaleDocumentModel(
          id: 'pi_1',
          docNumber: 'PI-01',
          docType: SaleDocumentModel.typeProforma,
          customerName: 'Sulthan Mohammed',
          phone: '9188453042',
          items: order.items,
          subtotal: 150,
          taxableSubtotal: 142.86,
          totalTax: 7.14,
          deliveryCharge: 250,
          totalAmount: 400,
          docDate: DateTime(2026, 12, 12),
          dueDate: DateTime(2026, 12, 19),
          createdAt: DateTime(2026, 12, 12),
        ),
        profile: profile,
      );
      expect(salePdf.length, greaterThan(500));
      expect(String.fromCharCodes(salePdf.take(4)), '%PDF');
    });
  });
}
