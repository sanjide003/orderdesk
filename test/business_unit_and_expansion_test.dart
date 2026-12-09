import 'package:flutter_test/flutter_test.dart';
import 'package:orderdesk/models/business_unit_model.dart';
import 'package:orderdesk/models/enterprise_models.dart';
import 'package:orderdesk/models/order_model.dart';
import 'package:orderdesk/models/product_model.dart';
import 'package:orderdesk/services/inventory_service.dart';

void main() {
  group('BusinessUnitModel startup & expansion mapping', () {
    test('provides Main Office and Production Unit startup defaults', () {
      final defaults = BusinessUnitModel.defaultStartupUnits(
        now: DateTime(2026, 12, 9),
      );
      expect(defaults.length, 2);
      expect(defaults[0].id, 'unit_hq');
      expect(defaults[0].unitType, 'main_office');
      expect(defaults[0].isInternalUnit, true);
      expect(defaults[0].isChannelUnit, false);
      expect(defaults[0].canPlaceOrders, false);

      expect(defaults[1].id, 'unit_prod');
      expect(defaults[1].unitType, 'production');
      expect(defaults[1].isInternalUnit, true);
      expect(defaults[1].channelType, 'direct');
    });

    test('maps future channel unit types and price tiers cleanly', () {
      expect(BusinessUnitModel.channelTypeForUnitType('retail'), 'retail');
      expect(
          BusinessUnitModel.channelTypeForUnitType('wholesale'), 'wholesale');
      expect(BusinessUnitModel.channelTypeForUnitType('distributor'),
          'distributor');
      expect(BusinessUnitModel.defaultTierForUnitType('wholesale'), 'wholesale');
      expect(BusinessUnitModel.defaultTierForUnitType('distributor'),
          'distributor');

      final unit = BusinessUnitModel(
        id: 'u_dist_1',
        name: 'Calicut Hub',
        code: 'DIST-01',
        unitType: 'distributor',
        defaultPriceTier: 'distributor',
        phone: '9876543210',
        creditLimit: 50000,
        paymentTermsDays: 15,
        canPlaceOrders: true,
        active: true,
        createdAt: DateTime(2026, 12, 9),
      );
      final roundtrip = BusinessUnitModel.fromMap(unit.id, unit.toMap());
      expect(roundtrip.name, 'Calicut Hub');
      expect(roundtrip.code, 'DIST-01');
      expect(roundtrip.unitType, 'distributor');
      expect(roundtrip.defaultPriceTier, 'distributor');
      expect(roundtrip.channelType, 'distributor');
      expect(roundtrip.isChannelUnit, true);
      expect(roundtrip.creditLimit, 50000);
      expect(roundtrip.paymentTermsDays, 15);
      expect(roundtrip.canPlaceOrders, true);
    });
  });

  group('RolePermissionMatrix lean startup & outlet_partner portal', () {
    test('allows production tabs without financial governance access', () {
      expect(RolePermissionMatrix.canAccessTab('production', 'production'), true);
      expect(
          RolePermissionMatrix.canAccessTab('production', 'raw_materials'), true);
      expect(
          RolePermissionMatrix.canAccessTab('production', 'stock_ledger'), true);
      expect(RolePermissionMatrix.canAccessTab('production', 'orders'), true);
      expect(
          RolePermissionMatrix.canAccessTab('production', 'governance'), false);
      expect(
          RolePermissionMatrix.canAccessTab('production', 'cash_bank'), false);
    });

    test('isolates outlet_partner strictly to outlet_portal', () {
      expect(RolePermissionMatrix.isOutletPartner('outlet_partner'), true);
      expect(RolePermissionMatrix.canAccessTab('outlet_partner', 'outlet_portal'),
          true);
      expect(RolePermissionMatrix.canAccessTab('outlet_partner', 'orders'), false);
      expect(
          RolePermissionMatrix.canAccessTab('outlet_partner', 'governance'), false);
      expect(RolePermissionMatrix.canApproveOutletOrders('owner'), true);
      expect(RolePermissionMatrix.canApproveOutletOrders('accountant'), true);
      expect(
          RolePermissionMatrix.canApproveOutletOrders('outlet_partner'), false);
      expect(RolePermissionMatrix.canManageBusinessUnits('owner'), true);
      expect(RolePermissionMatrix.canManageBusinessUnits('accountant'), false);
    });

    test('preserves owner bootstrap fallback and unit binding lookup', () {
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'founder@lakfa.in',
          roleAssignments: const [],
        ),
        'owner',
      );
      final roles = [
        StaffRoleAccess(
          id: 'owner@lakfa.in',
          email: 'owner@lakfa.in',
          role: 'owner',
          unitId: 'unit_hq',
          unitName: 'Main Office',
          active: true,
          updatedAt: DateTime(2026, 12, 9),
        ),
        StaffRoleAccess(
          id: 'shop1@lakfa.in',
          email: 'shop1@lakfa.in',
          role: 'outlet_partner',
          unitId: 'u_retail_1',
          unitName: 'Kochi Retail',
          active: true,
          updatedAt: DateTime(2026, 12, 9),
        ),
      ];
      final found = RolePermissionMatrix.findRoleAssignment(
        userEmail: 'SHOP1@LAKFA.IN',
        roleAssignments: roles,
      );
      expect(found?.unitId, 'u_retail_1');
      expect(found?.unitName, 'Kochi Retail');
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'shop1@lakfa.in',
          roleAssignments: roles,
        ),
        'outlet_partner',
      );
      expect(
        RolePermissionMatrix.resolveUserRole(
          userEmail: 'stranger@lakfa.in',
          roleAssignments: roles,
        ),
        'unassigned',
      );
    });
  });

  group('OrderModel channel defaults, stock gating & branchStocks', () {
    test('defaults legacy direct orders as approved and supports pending outlet orders', () {
      final legacy = OrderModel(
        id: 'o_legacy',
        customerName: 'Direct Buyer',
        phone: '9876543210',
        items: const [],
        subtotal: 500,
        deliveryCharge: 0,
        totalAmount: 500,
        createdAt: DateTime(2026, 12, 9),
      );
      expect(legacy.channelType, 'direct');
      expect(legacy.approvalStatus, 'approved');
      expect(legacy.isApprovedOrder, true);
      expect(legacy.isPendingApproval, false);
      expect(legacy.isOutletOrder, false);

      final outletOrder = OrderModel(
        id: 'o_outlet',
        customerName: 'Calicut Wholesale',
        phone: '9876543210',
        items: const [],
        subtotal: 5000,
        deliveryCharge: 0,
        totalAmount: 5000,
        unitId: 'u_ws_1',
        unitName: 'Calicut Wholesale',
        channelType: 'wholesale',
        approvalStatus: 'pending_approval',
        submittedByEmail: 'ws1@lakfa.in',
        createdAt: DateTime(2026, 12, 9),
      );
      final map = outletOrder.toMap();
      final decoded = OrderModel.fromMap('o_outlet', map);
      expect(decoded.unitId, 'u_ws_1');
      expect(decoded.unitName, 'Calicut Wholesale');
      expect(decoded.channelType, 'wholesale');
      expect(decoded.approvalStatus, 'pending_approval');
      expect(decoded.submittedByEmail, 'ws1@lakfa.in');
      expect(decoded.isPendingApproval, true);
      expect(decoded.isApprovedOrder, false);
      expect(decoded.isOutletOrder, true);
    });

    test('skips stock shortage check until outlet order is approved', () {
      const product = ProductModel(
        id: 'prod_1',
        name: 'Puttu Podi',
        packs: [
          ProductPack(
            label: '1kg',
            price: 120,
            finishedStock: 2,
            branchStocks: {'u_ret_1': 5},
          ),
        ],
      );
      expect(product.packs.first.stockForUnit('u_ret_1'), 5);
      expect(product.packs.first.stockForUnit('unit_hq'), 2);

      const items = [
        OrderItem(
          productId: 'prod_1',
          productName: 'Puttu Podi',
          packLabel: '1kg',
          unitPrice: 120,
          packDeliveryCharge: 0,
          quantity: 4,
        ),
      ];

      final pendingShortages = InventoryService.checkOrderStockShortages(
        targetStatus: 'Confirmed',
        isDeleted: false,
        targetItems: items,
        products: const [product],
        autoDeductEnabled: true,
        isApprovedOrder: false,
      );
      expect(pendingShortages, isEmpty);

      final approvedShortages = InventoryService.checkOrderStockShortages(
        targetStatus: 'Confirmed',
        isDeleted: false,
        targetItems: items,
        products: const [product],
        autoDeductEnabled: true,
        isApprovedOrder: true,
      );
      expect(approvedShortages.length, 1);
      expect(approvedShortages.first.shortageQty, 2);
    });
  });
}
