import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/business_profile.dart';
import 'package:orderdesk/models/enterprise_models.dart';
import 'package:orderdesk/models/expansion_models.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/services/esc_pos_builder.dart';
import 'package:orderdesk/services/upi_verification_service.dart';

void main() {
  group('Branch Stock per unit backward compatibility', () {
    test('falls back to central finishedStock when branchStocks is empty', () {
      const pack = ProductPack(
        label: '1kg',
        price: 250,
        finishedStock: 18,
        barcode: 'LKF-1KG',
      );
      expect(pack.barcode, 'LKF-1KG');
      expect(pack.stockForUnit(''), 18);
      expect(pack.stockForUnit('unit_retail_1'), 18);
      expect(pack.exactBranchStock('unit_retail_1'), 0);
    });

    test('reads & updates unit-specific stock independently', () {
      const pack = ProductPack(
        label: '500g',
        price: 130,
        finishedStock: 25,
        branchStocks: {'unit_shop_a': 7},
      );
      expect(pack.stockForUnit('unit_shop_a'), 7);
      expect(pack.exactBranchStock('unit_shop_a'), 7);
      expect(pack.exactBranchStock('unit_shop_b'), 0);

      final updated = pack.withUpdatedBranchStock('unit_shop_b', 12);
      expect(updated.exactBranchStock('unit_shop_a'), 7);
      expect(updated.exactBranchStock('unit_shop_b'), 12);
      expect(updated.finishedStock, 25);
    });
  });

  group('StockTransferModel & ProductionRequestModel round-trip', () {
    test('calculates transfer dispatched value & shortage quantity', () {
      final transfer = StockTransferModel(
        id: 't1',
        transferNumber: 'STN-0001',
        fromUnitId: 'unit_prod',
        fromUnitName: 'Production',
        toUnitId: 'unit_retail_1',
        toUnitName: 'Kochi Shop',
        items: const [
          StockTransferItem(
            productId: 'p1',
            productName: 'Cardamom Powder',
            packLabel: '250g',
            dispatchedQty: 10,
            receivedQty: 9,
            unitCogs: 85,
          ),
        ],
        status: 'received',
        createdAt: DateTime(2026, 12, 10),
      );
      expect(transfer.totalDispatchedQty, 10);
      expect(transfer.totalReceivedQty, 9);
      expect(transfer.totalDispatchedValue, 850);
      expect(transfer.items.first.shortageQty, 1);

      final roundtrip = StockTransferModel.fromMap(transfer.id, transfer.toMap());
      expect(roundtrip.transferNumber, 'STN-0001');
      expect(roundtrip.toUnitName, 'Kochi Shop');
      expect(roundtrip.items.first.shortageQty, 1);
    });

    test('ProductionRequestModel effectiveQty & open/urgent status', () {
      final req = ProductionRequestModel(
        id: 'pr1',
        requestNumber: 'PRQ-0010',
        requestingUnitId: 'unit_retail_1',
        requestingUnitName: 'Kochi Shop',
        channelType: 'retail',
        urgency: 'urgent',
        items: const [
          ProductionRequestItem(
            productId: 'p1',
            productName: 'Turmeric Powder',
            packLabel: '500g',
            requestedQty: 20,
            approvedQty: 24,
          ),
        ],
        createdAt: DateTime(2026, 12, 10),
        updatedAt: DateTime(2026, 12, 10),
      );
      expect(req.isUrgent, true);
      expect(req.isOpen, true);
      expect(req.totalRequestedQty, 20);
      expect(req.totalEffectiveQty, 24);
    });
  });

  group('DeliveryRoute, Collections & CommissionCalculationHelper', () {
    test('computes percentage + per-pack commissions accurately', () {
      final route = DeliveryRouteModel(
        id: 'r1',
        routeCode: 'RT-NORTH',
        name: 'North Calicut Beat',
        salesmanId: 's1',
        salesmanName: 'Arun',
        defaultCommissionPercent: 3.0,
        perPackCommission: 2.0,
        active: true,
        createdAt: DateTime(2026, 12, 1),
      );
      final orders = [
        OrderModel(
          id: 'o1',
          customerName: 'ABC Store',
          phone: '9999999999',
          routeId: 'r1',
          salesmanId: 's1',
          salesmanName: 'Arun',
          status: 'Delivered',
          totalAmount: 1000,
          items: const [
            OrderItem(
              productId: 'p1',
              productName: 'Masala',
              packLabel: '100g',
              unitPrice: 100,
              packDeliveryCharge: 0,
              quantity: 10,
            ),
          ],
          createdAt: DateTime(2026, 12, 5),
        ),
      ];
      final collections = [
        RouteCollectionModel(
          id: 'c1',
          routeId: 'r1',
          routeName: 'North Calicut Beat',
          salesmanId: 's1',
          salesmanName: 'Arun',
          customerName: 'ABC Store',
          amount: 1000,
          mode: 'Cash',
          collectedAt: DateTime(2026, 12, 5),
        ),
      ];

      final summary = CommissionCalculationHelper.summarizeForMonth(
        staffId: 's1',
        staffName: 'Arun',
        monthKey: '2026-12',
        orders: orders,
        collections: collections,
        routes: [route],
      );
      expect(summary.totalSalesAmount, 1000);
      expect(summary.totalCashCollected, 1000);
      expect(summary.unsettledCashAmount, 1000);
      // 3% of 1000 = 30 + (10 packs * 2) = 50
      expect(summary.computedCommissionAmount, 50);
    });
  });

  group('ESC/POS Thermal Builder, UPI Verification & Role Matrix', () {
    test('builds valid 58mm and 80mm ESC/POS byte buffers', () {
      const profile = BusinessProfile(
        brandName: 'Lakfa Spices',
        tagline: 'Pure Kerala Spices',
        phone: '9876543210',
        website: '',
        instagramHandle: '',
        instagramUrl: '',
        reviewUrl: '',
        courierName: '',
        trackingUrl: '',
        paymentBankLabel: '',
        upiId: 'lakfa@upi',
      );
      final order = OrderModel(
        id: 'o_pos',
        customerName: 'Walk-in',
        phone: '',
        invoiceNumber: 'POS-0001',
        totalAmount: 250,
        paidAmount: 250,
        paymentStatus: 'Paid',
        paymentMode: 'UPI',
        items: const [
          OrderItem(
            productId: 'p1',
            productName: 'Cardamom',
            packLabel: '100g',
            unitPrice: 250,
            packDeliveryCharge: 0,
            quantity: 1,
          ),
        ],
        createdAt: DateTime(2026, 12, 10),
      );
      final b58 = EscPosReceiptBuilder.buildOrderReceipt(
        order: order,
        profile: profile,
        paperWidthMm: 58,
      );
      final b80 = EscPosReceiptBuilder.buildOrderReceipt(
        order: order,
        profile: profile,
        paperWidthMm: 80,
      );
      expect(b58.isNotEmpty, true);
      expect(b80.isNotEmpty, true);
      expect(b58.take(2).toList(), [0x1B, 0x40]);
    });

    test('validates 12-digit UTR & generates compact UPI trRef', () {
      final ref = UpiVerificationService.generateUpiRef(
        prefix: 'POS',
        invoiceNo: 'POS-0012',
      );
      expect(ref.startsWith('POS'), true);
      expect(ref.length <= 24, true);

      expect(UpiVerificationService.isValidUtr('412345678901'), true);
      expect(UpiVerificationService.isValidUtr('4123-4567-8901'), true);
      expect(UpiVerificationService.isValidUtr('12345'), false);
    });

    test('authorizes branch_transfers & routes_commissions by RBAC role', () {
      expect(RolePermissionMatrix.canAccessTab('owner', 'branch_transfers'), true);
      expect(RolePermissionMatrix.canAccessTab('warehouse', 'branch_transfers'), true);
      expect(RolePermissionMatrix.canAccessTab('production', 'branch_transfers'), true);
      expect(RolePermissionMatrix.canAccessTab('sales', 'routes_commissions'), true);
      expect(RolePermissionMatrix.canAccessTab('production', 'routes_commissions'), false);
      expect(RolePermissionMatrix.canAccessTab('outlet_partner', 'branch_transfers'), false);
    });
  });
}
