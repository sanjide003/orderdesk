import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../firebase_options.dart';
import '../models/accounting_models.dart';
import '../models/business_profile.dart';
import '../models/business_unit_model.dart';
import '../models/customer_model.dart';
import '../models/delivery_rules.dart';
import '../models/enterprise_models.dart';
import '../models/expansion_models.dart';
import '../models/manufacturing_models.dart';
import '../models/message_log_model.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';
import '../models/purchase_models.dart';
import '../models/staff_models.dart';
import '../models/template_model.dart';
import '../models/voucher_models.dart';
import 'excel_import_service.dart';
import 'inventory_service.dart';
import 'lakfa_seed_data.dart';

class FirestoreService {
  static final FirestoreService _instance = FirestoreService._internal();
  factory FirestoreService() => _instance;
  FirestoreService._internal();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Instant optimistic state notifiers so UI updates immediately across all screens
  final ValueNotifier<String?> languageNotifier = ValueNotifier<String?>(null);
  final ValueNotifier<int?> colorNotifier = ValueNotifier<int?>(null);
  final ValueNotifier<List<String>?> pinnedTabsNotifier =
      ValueNotifier<List<String>?>(null);
  final ValueNotifier<List<TemplateModel>> templatesNotifier =
      ValueNotifier<List<TemplateModel>>(LakfaSeedData.templates);

  List<TemplateModel> get currentTemplates => templatesNotifier.value;

  static String normalizePhoneKey(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  // -------------------- Business Profile & Settings --------------------

  Stream<BusinessProfile> watchBusinessProfile() {
    return _db.collection('settings').doc('business_profile').snapshots().map(
      (doc) {
        final profile = doc.exists && doc.data() != null
            ? BusinessProfile.fromMap(doc.data()!)
            : LakfaSeedData.profile;
        return profile.copyWith(
          appLanguage: languageNotifier.value ?? profile.appLanguage,
          primaryColorHex: colorNotifier.value ?? profile.primaryColorHex,
          pinnedTabs: pinnedTabsNotifier.value ?? profile.pinnedTabs,
        );
      },
    );
  }

  Future<void> saveBusinessProfile(BusinessProfile profile) async {
    colorNotifier.value = profile.primaryColorHex;
    languageNotifier.value = profile.appLanguage;
    pinnedTabsNotifier.value = List<String>.from(profile.pinnedTabs);
    await _db
        .collection('settings')
        .doc('business_profile')
        .set(profile.toMap(), SetOptions(merge: true));
  }

  Future<void> updateAppLanguage(String lang) async {
    languageNotifier.value = lang;
    await _db
        .collection('settings')
        .doc('business_profile')
        .set({'appLanguage': lang}, SetOptions(merge: true));
  }

  Future<void> updatePinnedTabs(List<String> tabs) async {
    final cleaned = List<String>.from(tabs);
    pinnedTabsNotifier.value = cleaned;
    await _db
        .collection('settings')
        .doc('business_profile')
        .set({'pinnedTabs': cleaned}, SetOptions(merge: true));
  }

  Stream<DeliveryRules> watchDeliveryRules() {
    return _db.collection('settings').doc('delivery_rules').snapshots().map(
          (doc) => doc.exists && doc.data() != null
              ? DeliveryRules.fromMap(doc.data()!)
              : LakfaSeedData.deliveryRules,
        );
  }

  Future<void> saveDeliveryRules(DeliveryRules rules) {
    return _db
        .collection('settings')
        .doc('delivery_rules')
        .set(rules.toMap(), SetOptions(merge: true));
  }

  // -------------------- Products (Active & Recycle Bin) --------------------

  Stream<List<ProductModel>> watchProducts() {
    return _db.collection('products').snapshots().map((snap) {
      if (snap.docs.isEmpty) {
        return LakfaSeedData.products.where((p) => !p.isDeleted).toList();
      }
      return snap.docs
          .map((d) => ProductModel.fromMap(d.id, d.data()))
          .where((p) => !p.isDeleted)
          .toList();
    });
  }

  Stream<List<ProductModel>> watchDeletedProducts() {
    return _db.collection('products').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => ProductModel.fromMap(d.id, d.data()))
          .where((p) => p.isDeleted)
          .toList();
      list.sort((a, b) => (b.deletedAt ?? DateTime(2000))
          .compareTo(a.deletedAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<void> saveProduct(ProductModel product) {
    final doc = product.id.isEmpty
        ? _db.collection('products').doc()
        : _db.collection('products').doc(product.id);
    return doc.set(product.toMap(), SetOptions(merge: true));
  }

  Future<void> toggleProductActive(ProductModel product, bool active) {
    return _db
        .collection('products')
        .doc(product.id)
        .set(product.copyWith(active: active).toMap(), SetOptions(merge: true));
  }

  Future<void> softDeleteProduct(ProductModel product) {
    return _db.collection('products').doc(product.id).set(
          product
              .copyWith(isDeleted: true, deletedAt: DateTime.now())
              .toMap(),
          SetOptions(merge: true),
        );
  }

  Future<void> restoreProduct(String id) {
    return _db.collection('products').doc(id).set(
          {'isDeleted': false, 'deletedAt': null},
          SetOptions(merge: true),
        );
  }

  Future<void> permanentlyDeleteProduct(String id) {
    return _db.collection('products').doc(id).delete();
  }

  // -------------------- Templates (Active & Recycle Bin) --------------------

  Stream<List<TemplateModel>> watchTemplates() {
    return _db
        .collection('templates')
        .orderBy('order')
        .snapshots()
        .map((snap) {
      if (snap.docs.isEmpty) {
        final defaults =
            LakfaSeedData.templates.where((t) => !t.isDeleted).toList();
        templatesNotifier.value = defaults;
        return defaults;
      }
      final allDocs = snap.docs
          .map((d) => TemplateModel.fromMap(d.id, d.data()))
          .toList();
      final existingIds = allDocs.map((t) => t.id).toSet();
      final activeList = allDocs.where((t) => !t.isDeleted).toList();
      for (final defTpl in LakfaSeedData.templates) {
        if (!existingIds.contains(defTpl.id)) {
          activeList.add(defTpl);
        }
      }
      activeList.sort((a, b) {
        if (a.isStarred != b.isStarred) {
          return a.isStarred ? -1 : 1;
        }
        final cmp = a.order.compareTo(b.order);
        return cmp != 0 ? cmp : a.title.compareTo(b.title);
      });
      templatesNotifier.value = activeList;
      return activeList;
    });
  }

  Stream<List<TemplateModel>> watchDeletedTemplates() {
    return _db.collection('templates').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => TemplateModel.fromMap(d.id, d.data()))
          .where((t) => t.isDeleted)
          .toList();
      list.sort((a, b) => (b.deletedAt ?? DateTime(2000))
          .compareTo(a.deletedAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<void> toggleTemplateStar(
    TemplateModel template, {
    bool? isStarred,
  }) async {
    final target = isStarred ?? !template.isStarred;
    final doc = _db.collection('templates').doc(template.id);
    final snap = await doc.get();
    if (snap.exists) {
      await doc.update({'isStarred': target});
    } else {
      await doc.set(
        template.copyWith(isStarred: target).toMap(),
        SetOptions(merge: true),
      );
    }
  }

  Future<void> saveTemplate(
    TemplateModel template, {
    List<TemplateModel> unlinkTemplates = const [],
  }) async {
    final doc = template.id.isEmpty
        ? _db.collection('templates').doc()
        : _db.collection('templates').doc(template.id);
    if (unlinkTemplates.isEmpty) {
      await doc.set(template.toMap(), SetOptions(merge: true));
      return;
    }
    final batch = _db.batch();
    batch.set(doc, template.toMap(), SetOptions(merge: true));
    for (final other in unlinkTemplates) {
      if (other.id.isEmpty || other.id == doc.id) continue;
      batch.set(
        _db.collection('templates').doc(other.id),
        other.copyWith(stage: 'custom').toMap(),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  Future<int> syncMissingDefaultTemplates({bool restoreDeleted = false}) async {
    final snap = await _db.collection('templates').get();
    final existingMap = <String, TemplateModel>{
      for (final d in snap.docs) d.id: TemplateModel.fromMap(d.id, d.data()),
    };
    final batch = _db.batch();
    int added = 0;
    for (final defTpl in LakfaSeedData.templates) {
      final existing = existingMap[defTpl.id];
      if (existing == null || (restoreDeleted && existing.isDeleted)) {
        batch.set(
          _db.collection('templates').doc(defTpl.id),
          defTpl.toMap(),
          SetOptions(merge: true),
        );
        added++;
      }
    }
    if (added > 0) {
      await batch.commit();
    }
    return added;
  }

  Future<void> softDeleteTemplate(TemplateModel template) {
    return _db.collection('templates').doc(template.id).set(
          template
              .copyWith(isDeleted: true, deletedAt: DateTime.now())
              .toMap(),
          SetOptions(merge: true),
        );
  }

  Future<void> restoreTemplate(String id) {
    return _db.collection('templates').doc(id).set(
          {'isDeleted': false, 'deletedAt': null},
          SetOptions(merge: true),
        );
  }

  Future<void> permanentlyDeleteTemplate(String id) {
    return _db.collection('templates').doc(id).delete();
  }

  // -------------------- Orders (Active & Recycle Bin) --------------------

  Stream<List<OrderModel>> watchOrders() {
    return _db
        .collection('orders')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.id, d.data()))
            .where((o) => !o.isDeleted)
            .toList());
  }

  Stream<List<OrderModel>> watchDeletedOrders() {
    return _db.collection('orders').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => OrderModel.fromMap(d.id, d.data()))
          .where((o) => o.isDeleted)
          .toList();
      list.sort((a, b) => (b.deletedAt ?? DateTime(2000))
          .compareTo(a.deletedAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<String> createOrder(OrderModel order) async {
    final ref = await _db.collection('orders').add(order.toMap());
    if (!order.isPendingApproval && order.phone.trim().isNotEmpty) {
      await upsertCustomerFromDetails(
        name: order.customerName,
        phone: order.phone,
        address: order.address,
        pincode: order.pincode,
        district: order.district,
        state: order.placeOfSupply,
        source: 'order',
      );
    }
    return ref.id;
  }

  Future<String> createOutletOrder(OrderModel order) async {
    final ref = await _db.collection('orders').add(order.toMap());
    return ref.id;
  }

  Future<void> saveOrder(OrderModel order) {
    return _db
        .collection('orders')
        .doc(order.id)
        .set(order.toMap(), SetOptions(merge: true));
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required String status,
    String? trackingId,
    bool? reviewSent,
  }) {
    final data = <String, dynamic>{'status': status};
    if (trackingId != null) data['trackingId'] = trackingId;
    if (status == 'Dispatched') {
      data['dispatchedAt'] = Timestamp.fromDate(DateTime.now());
    }
    if (reviewSent != null) data['reviewSent'] = reviewSent;
    return _db
        .collection('orders')
        .doc(orderId)
        .set(data, SetOptions(merge: true));
  }

  Future<void> updateOrderPayment({
    required String orderId,
    required String paymentStatus,
    required double paidAmount,
    String? paymentMode,
  }) {
    final data = <String, dynamic>{
      'paymentStatus': paymentStatus,
      'paidAmount': paidAmount,
      'paidAt': paymentStatus == 'Pending'
          ? null
          : Timestamp.fromDate(DateTime.now()),
      if (paymentMode != null) 'paymentMode': paymentMode,
    };
    return _db
        .collection('orders')
        .doc(orderId)
        .set(data, SetOptions(merge: true));
  }

  // -------------------- WhatsApp Message Logs --------------------

  Stream<List<MessageLogModel>> watchMessageLogs() {
    return _db
        .collection('message_logs')
        .orderBy('sentAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => MessageLogModel.fromMap(d.id, d.data()))
            .toList());
  }

  Future<void> logMessageSend({
    required String phone,
    String recipientName = '',
    String orderId = '',
    String customerId = '',
    String templateId = '',
    String templateTitle = '',
    String stage = '',
    String lang = '',
    String messagePreview = '',
    String mode = 'direct',
    DateTime? sentAt,
  }) {
    final norm = normalizePhoneKey(phone);
    final resolvedCustomerId = customerId.isNotEmpty
        ? customerId
        : (norm.isNotEmpty ? 'cust_$norm' : '');
    final log = MessageLogModel(
      id: '',
      recipientName: recipientName.trim(),
      phone: phone.trim(),
      normalizedPhone: norm,
      orderId: orderId.trim(),
      customerId: resolvedCustomerId,
      templateId: templateId.trim(),
      templateTitle: templateTitle.trim(),
      stage: stage.trim(),
      lang: lang.trim(),
      messagePreview: messagePreview.trim(),
      mode: mode,
      sentAt: sentAt ?? DateTime.now(),
    );
    return _db.collection('message_logs').add(log.toMap());
  }

  Future<void> softDeleteOrder(String orderId) {
    return _db.collection('orders').doc(orderId).set(
      {
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> restoreOrder(String orderId) {
    return _db.collection('orders').doc(orderId).set(
      {
        'isDeleted': false,
        'deletedAt': null,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> permanentlyDeleteOrder(String orderId) {
    return _db.collection('orders').doc(orderId).delete();
  }

  // -------------------- Customers & Excel Import --------------------

  Stream<List<CustomerModel>> watchCustomers() {
    return _db.collection('customers').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => CustomerModel.fromMap(d.id, d.data()))
          .where((c) => !c.isDeleted)
          .toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  Stream<List<CustomerModel>> watchDeletedCustomers() {
    return _db.collection('customers').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => CustomerModel.fromMap(d.id, d.data()))
          .where((c) => c.isDeleted)
          .toList();
      list.sort((a, b) => (b.deletedAt ?? DateTime(2000))
          .compareTo(a.deletedAt ?? DateTime(2000)));
      return list;
    });
  }

  Future<void> saveCustomer(CustomerModel customer) {
    final norm = normalizePhoneKey(customer.phone);
    final docId = customer.id.isNotEmpty
        ? customer.id
        : (norm.isNotEmpty
            ? 'cust_$norm'
            : _db.collection('customers').doc().id);
    return _db
        .collection('customers')
        .doc(docId)
        .set(customer.copyWith(id: docId).toMap(), SetOptions(merge: true));
  }

  Future<void> upsertCustomerFromDetails({
    required String name,
    required String phone,
    String address = '',
    String pincode = '',
    String district = '',
    String state = '',
    String notes = '',
    String source = 'manual',
  }) {
    final norm = normalizePhoneKey(phone);
    final docId = norm.isNotEmpty
        ? 'cust_$norm'
        : _db.collection('customers').doc().id;
    final now = DateTime.now();
    return _db.collection('customers').doc(docId).set(
      {
        'name': name,
        'phone': phone,
        if (address.isNotEmpty) 'address': address,
        if (pincode.isNotEmpty) 'pincode': pincode,
        if (district.isNotEmpty) 'district': district,
        if (state.isNotEmpty) 'state': state,
        if (notes.isNotEmpty) 'notes': notes,
        'source': source,
        'isDeleted': false,
        'deletedAt': null,
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': Timestamp.fromDate(now),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> softDeleteCustomer(String id) {
    return _db.collection('customers').doc(id).set(
      {
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> restoreCustomer(String id) {
    return _db.collection('customers').doc(id).set(
      {
        'isDeleted': false,
        'deletedAt': null,
      },
      SetOptions(merge: true),
    );
  }

  Future<void> permanentlyDeleteCustomer(String id) {
    return _db.collection('customers').doc(id).delete();
  }

  Future<void> importExcelRows({
    required List<ExcelImportRow> rows,
    required bool saveCustomers,
    required bool saveOrders,
    required String defaultOrderStatus,
    void Function(int processed, int total)? onProgress,
  }) async {
    final now = DateTime.now();
    final total = rows.length;
    onProgress?.call(0, total);

    var batch = _db.batch();
    int opCount = 0;
    int processed = 0;

    Future<void> commitChunk() async {
      if (opCount > 0) {
        await batch.commit();
        batch = _db.batch();
        opCount = 0;
      }
    }

    for (final row in rows) {
      if (saveCustomers) {
        final norm = normalizePhoneKey(row.phone);
        final custId = norm.isNotEmpty
            ? 'cust_$norm'
            : _db.collection('customers').doc().id;
        batch.set(
          _db.collection('customers').doc(custId),
          {
            'name': row.name,
            'phone': row.phone,
            'address': row.address,
            'notes': row.notes,
            'source': 'excel',
            'isDeleted': false,
            'deletedAt': null,
            'createdAt': Timestamp.fromDate(now),
            'updatedAt': Timestamp.fromDate(now),
          },
          SetOptions(merge: true),
        );
        opCount++;
      }

      if (saveOrders) {
        final (resolvedStatus, resolvedPayment, resolvedPaidAmt) =
            OrderModel.resolveLegacyStatuses(
          rawStatus:
              row.status.trim().isEmpty ? defaultOrderStatus : row.status.trim(),
          totalAmount: row.amount,
        );
        final items = row.productName.isNotEmpty
            ? [
                OrderItem(
                  productId: '',
                  productName: row.productName,
                  packLabel:
                      row.packLabel.isNotEmpty ? row.packLabel : 'Standard',
                  unitPrice:
                      row.quantity > 0 ? row.amount / row.quantity : row.amount,
                  packDeliveryCharge: 0,
                  quantity: row.quantity,
                ),
              ]
            : <OrderItem>[];
        final order = OrderModel(
          id: '',
          customerName: row.name,
          phone: row.phone,
          address: row.address,
          items: items,
          subtotal: row.amount,
          deliveryCharge: 0,
          totalAmount: row.amount,
          status: resolvedStatus,
          paymentStatus: resolvedPayment,
          paidAmount: resolvedPaidAmt,
          paidAt: resolvedPayment == 'Pending' ? null : now,
          notes: row.notes,
          createdAt: now,
        );
        batch.set(_db.collection('orders').doc(), order.toMap());
        opCount++;
      }

      processed++;
      if (opCount >= 40) {
        await commitChunk();
        onProgress?.call(processed, total);
      }
    }

    await commitChunk();
    onProgress?.call(total, total);
  }

  // -------------------- Accounting: Cash/Bank Accounts & Ledger --------------------

  Stream<List<CashAccount>> watchCashAccounts() {
    return _db.collection('cash_accounts').snapshots().map((snap) {
      if (snap.docs.isEmpty) {
        return CashAccount.defaultAccounts();
      }
      final list = snap.docs
          .map((d) => CashAccount.fromMap(d.id, d.data()))
          .where((a) => !a.isDeleted)
          .toList();
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return list;
    });
  }

  Future<void> saveCashAccount(CashAccount account) async {
    final doc = account.id.isEmpty
        ? _db.collection('cash_accounts').doc()
        : _db.collection('cash_accounts').doc(account.id);
    await doc.set(account.copyWith(id: doc.id).toMap(), SetOptions(merge: true));
  }

  Future<void> ensureDefaultCashAccountsSeeded() async {
    try {
      final snap = await _db.collection('cash_accounts').limit(1).get();
      if (snap.docs.isNotEmpty) return;
      final batch = _db.batch();
      for (final acc in CashAccount.defaultAccounts()) {
        batch.set(_db.collection('cash_accounts').doc(acc.id), acc.toMap());
      }
      await batch.commit();
    } catch (_) {
      // Non-financial roles (e.g., sales returning stock without cash refund)
      // may not have read/write permission on cash_accounts under RBAC rules.
    }
  }

  Future<void> softDeleteCashAccount(String id) {
    return _db.collection('cash_accounts').doc(id).set(
          {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
          SetOptions(merge: true),
        );
  }

  Stream<List<LedgerEntry>> watchLedgerEntries() {
    return _db
        .collection('ledger_entries')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => LedgerEntry.fromMap(d.id, d.data()))
            .where((e) => !e.isDeleted)
            .toList());
  }

  Future<void> saveLedgerEntry(LedgerEntry entry) async {
    await ensureDefaultCashAccountsSeeded();
    final doc = entry.id.isEmpty
        ? _db.collection('ledger_entries').doc()
        : _db.collection('ledger_entries').doc(entry.id);
    await doc.set(entry.copyWith(id: doc.id).toMap(), SetOptions(merge: true));
  }

  Future<void> softDeleteLedgerEntry(String id) {
    return _db.collection('ledger_entries').doc(id).set(
          {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
          SetOptions(merge: true),
        );
  }

  // -------------------- Phase 3: Suppliers & Purchase Bills --------------------

  Stream<List<SupplierModel>> watchSuppliers() {
    return _db.collection('suppliers').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => SupplierModel.fromMap(d.id, d.data()))
          .where((s) => !s.isDeleted)
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Future<String> saveSupplier(SupplierModel supplier) async {
    final doc = supplier.id.isEmpty
        ? _db.collection('suppliers').doc()
        : _db.collection('suppliers').doc(supplier.id);
    await doc.set(supplier.copyWith(id: doc.id).toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> softDeleteSupplier(String id) {
    return _db.collection('suppliers').doc(id).set(
          {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
          SetOptions(merge: true),
        );
  }

  Stream<List<PurchaseModel>> watchPurchases() {
    return _db
        .collection('purchases')
        .orderBy('billDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PurchaseModel.fromMap(d.id, d.data()))
            .where((p) => !p.isDeleted)
            .toList());
  }

  Future<String> savePurchase(PurchaseModel purchase) async {
    await ensureDefaultCashAccountsSeeded();
    final doc = purchase.id.isEmpty
        ? _db.collection('purchases').doc()
        : _db.collection('purchases').doc(purchase.id);
    await doc.set(purchase.copyWith(id: doc.id).toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> recordPurchasePayment({
    required PurchaseModel purchase,
    required PurchasePayment payment,
  }) async {
    await ensureDefaultCashAccountsSeeded();
    final updatedPayments = [...purchase.payments, payment];
    final nextPaid = ((purchase.paidAmount + payment.amount) * 100)
            .roundToDouble() /
        100.0;
    final clampedPaid = nextPaid.clamp(0.0, purchase.grandTotal);
    final nextStatus = (purchase.grandTotal - clampedPaid) <= 0.01
        ? 'Paid'
        : (clampedPaid > 0 ? 'Partial' : 'Unpaid');
    await _db.collection('purchases').doc(purchase.id).set(
          {
            'paidAmount': clampedPaid,
            'paymentStatus': nextStatus,
            'accountId': payment.accountId,
            'paymentMode': payment.paymentMode,
            'payments': updatedPayments.map((e) => e.toMap()).toList(),
          },
          SetOptions(merge: true),
        );
  }

  Future<void> softDeletePurchase(String id) {
    return _db.collection('purchases').doc(id).set(
          {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
          SetOptions(merge: true),
        );
  }

  // -------------------- Phase 4: Raw Materials, BOM, Production & Stock --------------------

  Stream<List<RawMaterialModel>> watchRawMaterials() {
    return _db.collection('raw_materials').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => RawMaterialModel.fromMap(d.id, d.data()))
          .where((m) => !m.isDeleted)
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Future<String> saveRawMaterial(RawMaterialModel material) async {
    final doc = material.id.isEmpty
        ? _db.collection('raw_materials').doc()
        : _db.collection('raw_materials').doc(material.id);
    final saved = material.copyWith(id: doc.id, updatedAt: DateTime.now());
    await doc.set(saved.toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> softDeleteRawMaterial(String id) {
    return _db.collection('raw_materials').doc(id).set(
      {
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  Future<void> adjustRawMaterialStock({
    required RawMaterialModel material,
    required double deltaQty,
    double? unitCostOverride,
    required String reason,
    DateTime? date,
  }) async {
    final when = date ?? DateTime.now();
    final ref = _db.collection('raw_materials').doc(material.id);
    final snap = await ref.get();
    final live = snap.exists
        ? RawMaterialModel.fromMap(snap.id, snap.data()!)
        : material;

    final nextStock =
        ((live.currentStock + deltaQty) * 10000).roundToDouble() / 10000.0;
    final costToUse = unitCostOverride ?? live.weightedAvgCost;
    final nextAvg = (deltaQty > 0 && costToUse > 0)
        ? InventoryService.computeWeightedAverageCost(
            currentStock: live.currentStock,
            currentAvgCost: live.weightedAvgCost,
            addedQty: deltaQty,
            addedUnitCost: costToUse,
          )
        : live.weightedAvgCost;

    final batch = _db.batch();
    batch.set(
      ref,
      {
        'currentStock': nextStock,
        'weightedAvgCost': nextAvg,
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );

    if (deltaQty.abs() > 0.0001) {
      final mvRef = _db.collection('stock_movements').doc();
      final absQty = deltaQty.abs();
      final totalVal = ((absQty * costToUse) * 100).roundToDouble() / 100.0;
      batch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'raw',
          itemId: live.id,
          itemName: live.name,
          direction: deltaQty >= 0 ? 'IN' : 'OUT',
          qty: absQty,
          unit: live.unit,
          unitCost: costToUse,
          totalValue: totalVal,
          sourceType: 'adjustment',
          sourceId: live.id,
          date: when,
          notes: reason,
        ).toMap(),
      );
    }
    await batch.commit();
  }

  Stream<List<ProductBomModel>> watchProductBoms() {
    return _db.collection('product_boms').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => ProductBomModel.fromMap(d.id, d.data()))
          .toList();
      list.sort((a, b) =>
          '${a.productName} ${a.packLabel}'.toLowerCase().compareTo(
              '${b.productName} ${b.packLabel}'.toLowerCase()));
      return list;
    });
  }

  Future<String> saveProductBom(ProductBomModel bom) async {
    final docId = bom.id.isNotEmpty
        ? bom.id
        : ProductBomModel.buildDocId(bom.productId, bom.packLabel);
    final saved = bom.copyWith(id: docId, updatedAt: DateTime.now());
    await _db
        .collection('product_boms')
        .doc(docId)
        .set(saved.toMap(), SetOptions(merge: true));
    return docId;
  }

  Future<void> deleteProductBom(String id) {
    return _db.collection('product_boms').doc(id).delete();
  }

  Stream<List<ProductionBatchModel>> watchProductionBatches() {
    return _db
        .collection('production_batches')
        .orderBy('productionDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ProductionBatchModel.fromMap(d.id, d.data()))
            .where((b) => !b.isDeleted)
            .toList());
  }

  Stream<List<StockMovementModel>> watchStockMovements() {
    return _db
        .collection('stock_movements')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => StockMovementModel.fromMap(d.id, d.data()))
            .toList());
  }

  Future<String> saveProductionBatch(
    ProductionBatchModel batchModel, {
    String targetUnitId = 'unit_prod',
  }) async {
    final docRef = batchModel.id.isEmpty
        ? _db.collection('production_batches').doc()
        : _db.collection('production_batches').doc(batchModel.id);
    final savedBatch = batchModel.copyWith(id: docRef.id);
    final writeBatch = _db.batch();
    writeBatch.set(docRef, savedBatch.toMap(), SetOptions(merge: true));

    // 1. Deduct consumed raw materials & log movements
    for (final ing in savedBatch.consumedIngredients) {
      if (ing.rawMaterialId.isEmpty || ing.qtyConsumedInBaseUnit <= 0) continue;
      final matRef = _db.collection('raw_materials').doc(ing.rawMaterialId);
      final matSnap = await matRef.get();
      if (matSnap.exists) {
        final live = RawMaterialModel.fromMap(matSnap.id, matSnap.data()!);
        final nextStock = ((live.currentStock - ing.qtyConsumedInBaseUnit) * 10000)
                .roundToDouble() /
            10000.0;
        writeBatch.set(
          matRef,
          {
            'currentStock': nextStock,
            'updatedAt': Timestamp.fromDate(DateTime.now()),
          },
          SetOptions(merge: true),
        );
      }
      final mvRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'raw',
          itemId: ing.rawMaterialId,
          itemName: ing.rawMaterialName,
          direction: 'OUT',
          qty: ing.qtyConsumedInBaseUnit,
          unit: ing.rawUnit,
          unitCost: ing.unitCostAtBatch,
          totalValue: ing.totalCost,
          sourceType: 'batch_raw',
          sourceId: docRef.id,
          unitId: targetUnitId,
          date: savedBatch.productionDate,
          notes:
              'Batch ${savedBatch.batchNumber} (${savedBatch.productName} - ${savedBatch.packLabel})',
        ).toMap(),
      );
    }

    // 2. Credit finished product pack stock & update latest unitCogs (+ target branch stock)
    if (savedBatch.productId.isNotEmpty && savedBatch.producedQty > 0) {
      final prodRef = _db.collection('products').doc(savedBatch.productId);
      final prodSnap = await prodRef.get();
      if (prodSnap.exists) {
        final prod = ProductModel.fromMap(prodSnap.id, prodSnap.data()!);
        final cleanUnit = targetUnitId.trim();
        final updatedPacks = prod.packs.map((pk) {
          if (pk.label.trim().toLowerCase() ==
              savedBatch.packLabel.trim().toLowerCase()) {
            final nextFin = ((pk.finishedStock + savedBatch.producedQty) * 100)
                    .roundToDouble() /
                100.0;
            final nextBranches = Map<String, double>.from(pk.branchStocks);
            if (cleanUnit.isNotEmpty) {
              final curUnit = pk.exactBranchStock(cleanUnit);
              nextBranches[cleanUnit] =
                  ((curUnit + savedBatch.producedQty) * 100).roundToDouble() /
                      100.0;
            }
            return pk.copyWith(
              finishedStock: nextFin,
              unitCogs: savedBatch.unitCogs,
              branchStocks: nextBranches,
            );
          }
          return pk;
        }).toList();
        writeBatch.set(
          prodRef,
          {'packs': updatedPacks.map((e) => e.toMap()).toList()},
          SetOptions(merge: true),
        );
      }

      final mvFinRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvFinRef,
        StockMovementModel(
          id: mvFinRef.id,
          itemType: 'finished',
          itemId: savedBatch.productId,
          itemName: savedBatch.productName,
          packLabel: savedBatch.packLabel,
          direction: 'IN',
          qty: savedBatch.producedQty,
          unit: 'packs',
          unitCost: savedBatch.unitCogs,
          totalValue:
              ((savedBatch.producedQty * savedBatch.unitCogs) * 100)
                      .roundToDouble() /
                  100.0,
          sourceType: 'batch_finished',
          sourceId: docRef.id,
          unitId: targetUnitId,
          date: savedBatch.productionDate,
          notes: 'Batch ${savedBatch.batchNumber}',
        ).toMap(),
      );
    }

    await writeBatch.commit();
    return docRef.id;
  }

  Future<void> softDeleteProductionBatch(ProductionBatchModel batchModel) async {
    final writeBatch = _db.batch();
    writeBatch.set(
      _db.collection('production_batches').doc(batchModel.id),
      {
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );

    // Reverse raw material deductions
    for (final ing in batchModel.consumedIngredients) {
      if (ing.rawMaterialId.isEmpty || ing.qtyConsumedInBaseUnit <= 0) continue;
      final matRef = _db.collection('raw_materials').doc(ing.rawMaterialId);
      final matSnap = await matRef.get();
      if (matSnap.exists) {
        final live = RawMaterialModel.fromMap(matSnap.id, matSnap.data()!);
        final restored =
            ((live.currentStock + ing.qtyConsumedInBaseUnit) * 10000)
                    .roundToDouble() /
                10000.0;
        writeBatch.set(
          matRef,
          {
            'currentStock': restored,
            'updatedAt': Timestamp.fromDate(DateTime.now()),
          },
          SetOptions(merge: true),
        );
      }
      final mvRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'raw',
          itemId: ing.rawMaterialId,
          itemName: ing.rawMaterialName,
          direction: 'IN',
          qty: ing.qtyConsumedInBaseUnit,
          unit: ing.rawUnit,
          unitCost: ing.unitCostAtBatch,
          totalValue: ing.totalCost,
          sourceType: 'adjustment',
          sourceId: batchModel.id,
          date: DateTime.now(),
          notes: 'Reversed deleted batch ${batchModel.batchNumber}',
        ).toMap(),
      );
    }

    // Reverse finished pack credit
    if (batchModel.productId.isNotEmpty && batchModel.producedQty > 0) {
      final prodRef = _db.collection('products').doc(batchModel.productId);
      final prodSnap = await prodRef.get();
      if (prodSnap.exists) {
        final prod = ProductModel.fromMap(prodSnap.id, prodSnap.data()!);
        final updatedPacks = prod.packs.map((pk) {
          if (pk.label.trim().toLowerCase() ==
              batchModel.packLabel.trim().toLowerCase()) {
            final nextFin = ((pk.finishedStock - batchModel.producedQty) * 100)
                    .roundToDouble() /
                100.0;
            return pk.copyWith(finishedStock: nextFin);
          }
          return pk;
        }).toList();
        writeBatch.set(
          prodRef,
          {'packs': updatedPacks.map((e) => e.toMap()).toList()},
          SetOptions(merge: true),
        );
      }
      final mvFinRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvFinRef,
        StockMovementModel(
          id: mvFinRef.id,
          itemType: 'finished',
          itemId: batchModel.productId,
          itemName: batchModel.productName,
          packLabel: batchModel.packLabel,
          direction: 'OUT',
          qty: batchModel.producedQty,
          unit: 'packs',
          unitCost: batchModel.unitCogs,
          totalValue:
              ((batchModel.producedQty * batchModel.unitCogs) * 100)
                      .roundToDouble() /
                  100.0,
          sourceType: 'adjustment',
          sourceId: batchModel.id,
          date: DateTime.now(),
          notes: 'Reversed deleted batch ${batchModel.batchNumber}',
        ).toMap(),
      );
    }

    await writeBatch.commit();
  }

  Future<void> adjustFinishedPackStock({
    required ProductModel product,
    required String packLabel,
    required double deltaQty,
    double? unitCogsOverride,
    required String reason,
    DateTime? date,
  }) async {
    final prodRef = _db.collection('products').doc(product.id);
    final prodSnap = await prodRef.get();
    final liveProd =
        prodSnap.exists ? ProductModel.fromMap(prodSnap.id, prodSnap.data()!) : product;

    double usedCogs = unitCogsOverride ?? 0.0;
    final updatedPacks = liveProd.packs.map((pk) {
      if (pk.label.trim().toLowerCase() == packLabel.trim().toLowerCase()) {
        final nextFin =
            ((pk.finishedStock + deltaQty) * 100).roundToDouble() / 100.0;
        if (unitCogsOverride == null) usedCogs = pk.unitCogs;
        return pk.copyWith(
          finishedStock: nextFin,
          unitCogs: unitCogsOverride ?? pk.unitCogs,
        );
      }
      return pk;
    }).toList();

    final writeBatch = _db.batch();
    writeBatch.set(
      prodRef,
      {'packs': updatedPacks.map((e) => e.toMap()).toList()},
      SetOptions(merge: true),
    );
    if (deltaQty.abs() > 0.0001) {
      final mvRef = _db.collection('stock_movements').doc();
      final absQty = deltaQty.abs();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: liveProd.id,
          itemName: liveProd.name,
          packLabel: packLabel,
          direction: deltaQty >= 0 ? 'IN' : 'OUT',
          qty: absQty,
          unit: 'packs',
          unitCost: usedCogs,
          totalValue: ((absQty * usedCogs) * 100).roundToDouble() / 100.0,
          sourceType: 'adjustment',
          sourceId: liveProd.id,
          date: date ?? DateTime.now(),
          notes: reason,
        ).toMap(),
      );
    }
    await writeBatch.commit();
  }

  Future<void> syncPurchaseRawMaterialStock({
    required PurchaseModel savedPurchase,
    PurchaseModel? previousPurchase,
    required bool enabled,
  }) async {
    final hasPrevLinked = previousPurchase != null &&
        previousPurchase.items.any((i) => i.rawMaterialId.isNotEmpty);
    final hasNewLinked =
        savedPurchase.items.any((i) => i.rawMaterialId.isNotEmpty);
    if (!hasPrevLinked && (!enabled || !hasNewLinked)) return;

    final writeBatch = _db.batch();
    final stockDeltaByMat = <String, double>{};
    final liveMatCache = <String, RawMaterialModel>{};

    Future<RawMaterialModel?> loadMat(String id) async {
      if (liveMatCache.containsKey(id)) return liveMatCache[id];
      final snap = await _db.collection('raw_materials').doc(id).get();
      if (!snap.exists) return null;
      final m = RawMaterialModel.fromMap(snap.id, snap.data()!);
      liveMatCache[id] = m;
      return m;
    }

    // Reverse previous purchase items if any
    if (previousPurchase != null) {
      for (final item in previousPurchase.items) {
        if (item.rawMaterialId.isEmpty || item.qty <= 0) continue;
        final mat = await loadMat(item.rawMaterialId);
        if (mat == null) continue;
        final qtyInBase =
            InventoryService.convertUnitQty(item.qty, item.unit, mat.unit);
        stockDeltaByMat[mat.id] = (stockDeltaByMat[mat.id] ?? 0) - qtyInBase;
        final mvRef = _db.collection('stock_movements').doc();
        writeBatch.set(
          mvRef,
          StockMovementModel(
            id: mvRef.id,
            itemType: 'raw',
            itemId: mat.id,
            itemName: mat.name,
            direction: 'OUT',
            qty: qtyInBase,
            unit: mat.unit,
            unitCost: mat.weightedAvgCost,
            totalValue: ((qtyInBase * mat.weightedAvgCost) * 100)
                    .roundToDouble() /
                100.0,
            sourceType: 'adjustment',
            sourceId: previousPurchase.id,
            date: DateTime.now(),
            notes: 'Reversed edit/delete Bill #${previousPurchase.billNumber}',
          ).toMap(),
        );
      }
    }

    final newCostByMat = <String, double>{};
    if (enabled && !savedPurchase.isDeleted) {
      for (final item in savedPurchase.items) {
        if (item.rawMaterialId.isEmpty || item.qty <= 0) continue;
        final mat = await loadMat(item.rawMaterialId);
        if (mat == null) continue;
        final qtyInBase =
            InventoryService.convertUnitQty(item.qty, item.unit, mat.unit);
        final effectiveTotal = item.taxableAmount > 0
            ? item.taxableAmount
            : (item.qty * item.rate);
        final ratePerBaseUnit = qtyInBase > 0 ? (effectiveTotal / qtyInBase) : item.rate;
        final baseStock =
            mat.currentStock + (stockDeltaByMat[mat.id] ?? 0.0);
        final nextAvg = InventoryService.computeWeightedAverageCost(
          currentStock: baseStock,
          currentAvgCost: mat.weightedAvgCost,
          addedQty: qtyInBase,
          addedUnitCost: ratePerBaseUnit,
        );
        newCostByMat[mat.id] = nextAvg;
        stockDeltaByMat[mat.id] = (stockDeltaByMat[mat.id] ?? 0) + qtyInBase;

        final mvRef = _db.collection('stock_movements').doc();
        writeBatch.set(
          mvRef,
          StockMovementModel(
            id: mvRef.id,
            itemType: 'raw',
            itemId: mat.id,
            itemName: mat.name,
            direction: 'IN',
            qty: qtyInBase,
            unit: mat.unit,
            unitCost: ratePerBaseUnit,
            totalValue: ((effectiveTotal) * 100).roundToDouble() / 100.0,
            sourceType: 'purchase',
            sourceId: savedPurchase.id,
            date: savedPurchase.billDate,
            notes:
                'Purchase #${savedPurchase.billNumber} (${savedPurchase.supplierName})',
          ).toMap(),
        );
      }
    }

    for (final entry in stockDeltaByMat.entries) {
      final mat = liveMatCache[entry.key];
      if (mat == null) continue;
      final nextStock =
          ((mat.currentStock + entry.value) * 10000).roundToDouble() / 10000.0;
      writeBatch.set(
        _db.collection('raw_materials').doc(mat.id),
        {
          'currentStock': nextStock,
          if (newCostByMat.containsKey(mat.id))
            'weightedAvgCost': newCostByMat[mat.id],
          'updatedAt': Timestamp.fromDate(DateTime.now()),
        },
        SetOptions(merge: true),
      );
    }

    await writeBatch.commit();
  }

  Future<void> softDeletePurchaseWithStock(
    PurchaseModel purchase, {
    required bool autoStockEnabled,
  }) async {
    await softDeletePurchase(purchase.id);
    if (autoStockEnabled) {
      await syncPurchaseRawMaterialStock(
        savedPurchase: purchase.copyWith(isDeleted: true),
        previousPurchase: purchase,
        enabled: false,
      );
    }
  }

  /// Idempotently synchronizes finished product pack stock for an [order]
  /// based on [order.status], [order.isDeleted], [order.stockDeducted], and [order.stockDeductedItems].
  Future<void> syncOrderFinishedStock({
    required String orderId,
    required bool autoDeductEnabled,
  }) async {
    final orderRef = _db.collection('orders').doc(orderId);
    final orderSnap = await orderRef.get();
    if (!orderSnap.exists) return;
    final order = OrderModel.fromMap(orderSnap.id, orderSnap.data()!);

    final shouldHaveDeducted = autoDeductEnabled &&
        !order.isDeleted &&
        order.isApprovedOrder &&
        OrderModel.isStockTriggerStatus(order.status);

    final prevByKey = <String, OrderItem>{};
    if (order.stockDeducted) {
      for (final it in order.stockDeductedItems) {
        if (it.productId.isEmpty) continue;
        final k = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
        final existing = prevByKey[k];
        prevByKey[k] = existing == null
            ? it
            : existing.copyWith(quantity: existing.quantity + it.quantity);
      }
    }

    final targetByKey = <String, OrderItem>{};
    if (shouldHaveDeducted) {
      for (final it in order.items) {
        if (it.productId.isEmpty) continue;
        final k = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
        final existing = targetByKey[k];
        targetByKey[k] = existing == null
            ? it
            : existing.copyWith(quantity: existing.quantity + it.quantity);
      }
    }

    final allKeys = {...prevByKey.keys, ...targetByKey.keys};
    if (allKeys.isEmpty &&
        order.stockDeducted == shouldHaveDeducted) {
      return;
    }

    final prodCache = <String, ProductModel>{};
    Future<ProductModel?> loadProd(String pid) async {
      if (prodCache.containsKey(pid)) return prodCache[pid];
      final snap = await _db.collection('products').doc(pid).get();
      if (!snap.exists) return null;
      final p = ProductModel.fromMap(snap.id, snap.data()!);
      prodCache[pid] = p;
      return p;
    }

    final writeBatch = _db.batch();
    final updatedProducts = <String, ProductModel>{};

    for (final k in allKeys) {
      final prev = prevByKey[k];
      final next = targetByKey[k];
      final deltaOut = (next?.quantity ?? 0) - (prev?.quantity ?? 0);
      if (deltaOut == 0) continue;

      final meta = next ?? prev!;
      final prod = updatedProducts[meta.productId] ?? await loadProd(meta.productId);
      if (prod == null) continue;

      double unitCogs = 0;
      final orderUnit = order.unitId.trim();
      final nextPacks = prod.packs.map((pk) {
        if (pk.label.trim().toLowerCase() ==
            meta.packLabel.trim().toLowerCase()) {
          unitCogs = pk.unitCogs;
          final nextStock =
              ((pk.finishedStock - deltaOut) * 100).roundToDouble() / 100.0;
          final nextBranches = Map<String, double>.from(pk.branchStocks);
          if (orderUnit.isNotEmpty) {
            final curBranch = pk.exactBranchStock(orderUnit);
            nextBranches[orderUnit] =
                ((curBranch - deltaOut) * 100).roundToDouble() / 100.0;
          }
          return pk.copyWith(
            finishedStock: nextStock,
            branchStocks: nextBranches,
          );
        }
        return pk;
      }).toList();

      final updatedProd = prod.copyWith(packs: nextPacks);
      updatedProducts[prod.id] = updatedProd;

      final mvRef = _db.collection('stock_movements').doc();
      final absQty = deltaOut.abs().toDouble();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: prod.id,
          itemName: prod.name,
          packLabel: meta.packLabel,
          direction: deltaOut > 0 ? 'OUT' : 'IN',
          qty: absQty,
          unit: 'packs',
          unitCost: unitCogs,
          totalValue: ((absQty * unitCogs) * 100).roundToDouble() / 100.0,
          sourceType: order.isPromotional ? 'promo_sample' : 'order_sale',
          sourceId: order.id,
          unitId: order.unitId,
          date: DateTime.now(),
          notes:
              '${order.isPromotional ? "Promo" : "Order"} ${order.displayInvoiceNumber} (${order.customerName})',
        ).toMap(),
      );
    }

    for (final entry in updatedProducts.entries) {
      writeBatch.set(
        _db.collection('products').doc(entry.key),
        {'packs': entry.value.packs.map((e) => e.toMap()).toList()},
        SetOptions(merge: true),
      );
    }

    writeBatch.set(
      orderRef,
      {
        'stockDeducted': shouldHaveDeducted && targetByKey.isNotEmpty,
        'stockDeductedItems':
            shouldHaveDeducted ? order.items.map((e) => e.toMap()).toList() : [],
      },
      SetOptions(merge: true),
    );

    await writeBatch.commit();
  }

  // -------------------- Phase 5: Staff Profiles, Advances & Payroll --------------------

  Stream<List<StaffModel>> watchStaff() {
    return _db.collection('staff').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => StaffModel.fromMap(d.id, d.data()))
          .where((s) => !s.isDeleted)
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Future<String> saveStaff(StaffModel staff) async {
    final doc = staff.id.isEmpty
        ? _db.collection('staff').doc()
        : _db.collection('staff').doc(staff.id);
    await doc.set(staff.copyWith(id: doc.id).toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> softDeleteStaff(String id) {
    return _db.collection('staff').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
  }

  Stream<List<StaffAdvanceModel>> watchStaffAdvances() {
    return _db
        .collection('staff_advances')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => StaffAdvanceModel.fromMap(d.id, d.data()))
            .where((a) => !a.isDeleted)
            .toList());
  }

  Future<String> saveStaffAdvance(StaffAdvanceModel advance) async {
    await ensureDefaultCashAccountsSeeded();
    final doc = advance.id.isEmpty
        ? _db.collection('staff_advances').doc()
        : _db.collection('staff_advances').doc(advance.id);
    await doc.set(
      advance.copyWith(id: doc.id).toMap(),
      SetOptions(merge: true),
    );
    return doc.id;
  }

  Future<void> softDeleteStaffAdvance(String id) {
    return _db.collection('staff_advances').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
  }

  Stream<List<PayrollRunModel>> watchPayrollRuns() {
    return _db
        .collection('payroll_runs')
        .orderBy('monthKey', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PayrollRunModel.fromMap(d.id, d.data()))
            .where((r) => !r.isDeleted)
            .toList());
  }

  Future<String> savePayrollRun(PayrollRunModel run) async {
    await ensureDefaultCashAccountsSeeded();
    final docId = run.id.isNotEmpty
        ? run.id
        : PayrollRunModel.buildDocId(run.monthKey, run.staffId);
    await _db
        .collection('payroll_runs')
        .doc(docId)
        .set(run.copyWith(id: docId).toMap(), SetOptions(merge: true));
    return docId;
  }

  Future<void> softDeletePayrollRun(String id) {
    return _db.collection('payroll_runs').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
  }

  // -------------------- Empty Bin & Defaults --------------------

  Future<void> emptyBin({
    required List<OrderModel> orders,
    required List<ProductModel> products,
    required List<TemplateModel> templates,
    required List<CustomerModel> customers,
  }) async {
    var batch = _db.batch();
    int opCount = 0;

    Future<void> commitIfNeeded() async {
      if (opCount >= 400) {
        await batch.commit();
        batch = _db.batch();
        opCount = 0;
      }
    }

    for (final o in orders) {
      batch.delete(_db.collection('orders').doc(o.id));
      opCount++;
      await commitIfNeeded();
    }
    for (final p in products) {
      batch.delete(_db.collection('products').doc(p.id));
      opCount++;
      await commitIfNeeded();
    }
    for (final t in templates) {
      batch.delete(_db.collection('templates').doc(t.id));
      opCount++;
      await commitIfNeeded();
    }
    for (final c in customers) {
      batch.delete(_db.collection('customers').doc(c.id));
      opCount++;
      await commitIfNeeded();
    }
    if (opCount > 0) {
      await batch.commit();
    }
  }

  Future<void> seedLakfaDefaults() async {
    languageNotifier.value = LakfaSeedData.profile.appLanguage;
    colorNotifier.value = LakfaSeedData.profile.primaryColorHex;
    final batch = _db.batch();
    batch.set(
      _db.collection('settings').doc('business_profile'),
      LakfaSeedData.profile.toMap(),
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection('settings').doc('delivery_rules'),
      LakfaSeedData.deliveryRules.toMap(),
    );
    for (final p in LakfaSeedData.products) {
      batch.set(_db.collection('products').doc(p.id), p.toMap());
    }
    for (final t in LakfaSeedData.templates) {
      batch.set(_db.collection('templates').doc(t.id), t.toMap());
    }
    await batch.commit();
  }

  // -------------------- Phase 6B: Quotations, Credit/Debit Notes, COD & RTO --------------------

  Stream<List<QuotationModel>> watchQuotations() {
    return _db
        .collection('quotations')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => QuotationModel.fromMap(d.id, d.data()))
            .where((q) => !q.isDeleted)
            .toList());
  }

  Future<String> saveQuotation(QuotationModel quotation) async {
    final doc = quotation.id.isEmpty
        ? _db.collection('quotations').doc()
        : _db.collection('quotations').doc(quotation.id);
    final quoteNo = quotation.quoteNumber.trim().isNotEmpty
        ? quotation.quoteNumber.trim()
        : await allocateNextDocumentNumber(
            VoucherTypeKey.quotation,
            null,
            date: quotation.createdAt,
          );
    final next = quotation.copyWith(id: doc.id, quoteNumber: quoteNo);
    await doc.set(next.toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> softDeleteQuotation(String id) {
    return _db.collection('quotations').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
  }

  Future<String> convertQuotationToOrder({
    required QuotationModel quotation,
    required bool autoDeductStock,
    String targetStatus = 'Confirmed',
  }) async {
    final now = DateTime.now();
    final orderRef = _db.collection('orders').doc();
    final invNo = await allocateNextDocumentNumber(
      VoucherTypeKey.saleInvoice,
      null,
      date: now,
    );
    final order = OrderModel(
      id: orderRef.id,
      customerName: quotation.customerName,
      phone: quotation.phone,
      address: quotation.address,
      pincode: quotation.pincode,
      district: quotation.district,
      customerGstin: quotation.customerGstin,
      placeOfSupply: quotation.placeOfSupply,
      isInterState: quotation.isInterState,
      invoiceNumber: invNo,
      items: quotation.items,
      subtotal: quotation.subtotal,
      taxableSubtotal: quotation.taxableSubtotal,
      totalTax: quotation.totalTax,
      discountPercent: quotation.discountPercent,
      discountAmount: quotation.discountAmount,
      deliveryCharge: quotation.deliveryCharge,
      totalAmount: quotation.totalAmount,
      status: targetStatus,
      paymentStatus: 'Pending',
      pricingTier: quotation.pricingTier,
      quotationId: quotation.id,
      notes: quotation.notes,
      createdAt: now,
    );

    final batch = _db.batch();
    batch.set(orderRef, order.toMap());
    batch.set(
      _db.collection('quotations').doc(quotation.id),
      {'status': 'Converted', 'convertedOrderId': orderRef.id},
      SetOptions(merge: true),
    );
    await batch.commit();

    if (autoDeductStock && OrderModel.isStockTriggerStatus(targetStatus)) {
      await syncOrderFinishedStock(
        orderId: orderRef.id,
        autoDeductEnabled: true,
      );
    }
    await logAudit(
      action: 'CONVERT_QUOTE',
      entityType: 'quotation',
      entityId: quotation.id,
      summary: 'Converted ${quotation.displayQuoteNumber} -> Order $invNo',
    );
    return orderRef.id;
  }

  Stream<List<CreditDebitNoteModel>> watchCreditDebitNotes() {
    return _db
        .collection('credit_debit_notes')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => CreditDebitNoteModel.fromMap(d.id, d.data()))
            .where((n) => !n.isDeleted)
            .toList());
  }

  Future<String> saveCreditDebitNoteWithStock(CreditDebitNoteModel note) async {
    await ensureDefaultCashAccountsSeeded();
    final doc = note.id.isEmpty
        ? _db.collection('credit_debit_notes').doc()
        : _db.collection('credit_debit_notes').doc(note.id);
    final resolvedNo = note.noteNumber.trim().isNotEmpty
        ? note.noteNumber.trim()
        : await allocateNextDocumentNumber(
            note.isCreditNote ? VoucherTypeKey.creditNote : VoucherTypeKey.debitNote,
            null,
            date: note.date,
          );

    var finalNote = note.copyWith(id: doc.id, noteNumber: resolvedNo);

    if (!note.stockSynced && note.items.isNotEmpty) {
      final writeBatch = _db.batch();
      bool touchedStock = false;

      if (note.isCreditNote) {
        // Restore returned finished packs back into inventory
        for (final it in note.items) {
          if (!it.restoreToStock || it.itemId.isEmpty || it.qty <= 0) continue;
          final pSnap = await _db.collection('products').doc(it.itemId).get();
          if (!pSnap.exists) continue;
          final prod = ProductModel.fromMap(pSnap.id, pSnap.data()!);
          double unitCogs = 0;
          final nextPacks = prod.packs.map((pk) {
            if (pk.label.trim().toLowerCase() ==
                it.packLabel.trim().toLowerCase()) {
              unitCogs = pk.unitCogs;
              final nextStock =
                  ((pk.finishedStock + it.qty) * 100).roundToDouble() / 100.0;
              return pk.copyWith(finishedStock: nextStock);
            }
            return pk;
          }).toList();
          writeBatch.set(
            _db.collection('products').doc(prod.id),
            {'packs': nextPacks.map((e) => e.toMap()).toList()},
            SetOptions(merge: true),
          );
          final mvRef = _db.collection('stock_movements').doc();
          writeBatch.set(
            mvRef,
            StockMovementModel(
              id: mvRef.id,
              itemType: 'finished',
              itemId: prod.id,
              itemName: prod.name,
              packLabel: it.packLabel,
              direction: 'IN',
              qty: it.qty,
              unit: 'packs',
              unitCost: unitCogs,
              totalValue: ((it.qty * unitCogs) * 100).roundToDouble() / 100.0,
              sourceType: 'credit_note_return',
              sourceId: doc.id,
              date: note.date,
              notes: 'Credit Note $resolvedNo (${note.partyName})',
            ).toMap(),
          );
          touchedStock = true;
        }
      } else {
        // Debit Note (Purchase Return): reduce raw material stock
        for (final it in note.items) {
          if (!it.restoreToStock || it.itemId.isEmpty || it.qty <= 0) continue;
          final rSnap =
              await _db.collection('raw_materials').doc(it.itemId).get();
          if (!rSnap.exists) continue;
          final mat = RawMaterialModel.fromMap(rSnap.id, rSnap.data()!);
          final qtyInBase =
              InventoryService.convertUnitQty(it.qty, it.unit, mat.unit);
          final nextStock =
              ((mat.currentStock - qtyInBase) * 10000).roundToDouble() /
                  10000.0;
          writeBatch.set(
            _db.collection('raw_materials').doc(mat.id),
            {
              'currentStock': nextStock,
              'updatedAt': Timestamp.fromDate(DateTime.now()),
            },
            SetOptions(merge: true),
          );
          final mvRef = _db.collection('stock_movements').doc();
          writeBatch.set(
            mvRef,
            StockMovementModel(
              id: mvRef.id,
              itemType: 'raw',
              itemId: mat.id,
              itemName: mat.name,
              direction: 'OUT',
              qty: qtyInBase,
              unit: mat.unit,
              unitCost: mat.weightedAvgCost,
              totalValue:
                  ((qtyInBase * mat.weightedAvgCost) * 100).roundToDouble() /
                      100.0,
              sourceType: 'debit_note_return',
              sourceId: doc.id,
              date: note.date,
              notes: 'Debit Note $resolvedNo (${note.partyName})',
            ).toMap(),
          );
          touchedStock = true;
        }
      }

      if (touchedStock) {
        finalNote = finalNote.copyWith(stockSynced: true);
        writeBatch.set(doc, finalNote.toMap(), SetOptions(merge: true));
        await writeBatch.commit();
        await logAudit(
          action: 'CREATE_NOTE',
          entityType: note.noteType,
          entityId: doc.id,
          summary: '$resolvedNo · ${note.partyName} · ₹${note.totalAmount.toStringAsFixed(0)}',
        );
        return doc.id;
      }
    }

    await doc.set(finalNote.toMap(), SetOptions(merge: true));
    await logAudit(
      action: 'SAVE_NOTE',
      entityType: note.noteType,
      entityId: doc.id,
      summary: '$resolvedNo · ${note.partyName} · ₹${note.totalAmount.toStringAsFixed(0)}',
    );
    return doc.id;
  }

  Future<void> softDeleteCreditDebitNote(String id) {
    return _db.collection('credit_debit_notes').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
  }

  Future<void> markCodOrdersRemitted(
    List<OrderModel> orders, {
    required String paymentMode,
  }) async {
    if (orders.isEmpty) return;
    final batch = _db.batch();
    final now = Timestamp.fromDate(DateTime.now());
    for (final o in orders) {
      batch.set(
        _db.collection('orders').doc(o.id),
        {
          'codRemitted': true,
          'paymentStatus': 'Paid',
          'paidAmount': o.totalAmount,
          'paidAt': now,
          'paymentMode': paymentMode,
        },
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    await logAudit(
      action: 'COD_REMITTANCE',
      entityType: 'order',
      summary: 'Settled ${orders.length} COD order(s) via $paymentMode',
    );
  }

  Future<void> recordRtoOrder(
    OrderModel order, {
    required double rtoLossCharge,
    required bool restoreStock,
  }) async {
    await _db.collection('orders').doc(order.id).set(
      {
        'status': 'RTO',
        'rtoLossCharge': rtoLossCharge,
        'paymentStatus': 'Pending',
        'paidAmount': 0.0,
      },
      SetOptions(merge: true),
    );
    if (restoreStock) {
      await syncOrderFinishedStock(
        orderId: order.id,
        autoDeductEnabled: true,
      );
    }
    await logAudit(
      action: 'MARK_RTO',
      entityType: 'order',
      entityId: order.id,
      summary:
          'Marked ${order.displayInvoiceNumber} as RTO (Freight Loss ₹${rtoLossCharge.toStringAsFixed(0)})',
    );
  }

  // -------------------- Phase 8: Staff RBAC Roles & Audit Trail --------------------

  static Future<({
    String authEmail,
    String? errorKey,
    String? emailForReset,
    bool isPhoneInput,
  })> resolveLoginIdentifier(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return (
        authEmail: '',
        errorKey: 'email_or_mobile_required',
        emailForReset: null,
        isPhoneInput: false,
      );
    }
    if (trimmed.contains('@')) {
      final email = StaffRoleAccess.normalizeEmailId(trimmed);
      final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
      if (!valid) {
        return (
          authEmail: '',
          errorKey: 'email_or_mobile_required',
          emailForReset: null,
          isPhoneInput: false,
        );
      }
      return (
        authEmail: email,
        errorKey: null,
        emailForReset: email,
        isPhoneInput: false,
      );
    }
    final phoneKey = StaffRoleAccess.normalizePhoneKey(trimmed);
    if (!StaffRoleAccess.isValidPhoneKey(phoneKey)) {
      return (
        authEmail: '',
        errorKey: 'email_or_mobile_required',
        emailForReset: null,
        isPhoneInput: true,
      );
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('auth_phone_index')
          .doc(phoneKey)
          .get();
      if (!doc.exists || doc.data() == null) {
        return (
          authEmail: '',
          errorKey: 'mobile_not_registered',
          emailForReset: null,
          isPhoneInput: true,
        );
      }
      final data = doc.data()!;
      final active = (data['active'] ?? true) as bool;
      if (!active) {
        return (
          authEmail: '',
          errorKey: 'account_disabled_login',
          emailForReset: null,
          isPhoneInput: true,
        );
      }
      final resolvedAuth =
          ((data['authEmail'] ?? '') as String).trim().toLowerCase();
      if (!resolvedAuth.contains('@')) {
        return (
          authEmail: '',
          errorKey: 'mobile_not_registered',
          emailForReset: null,
          isPhoneInput: true,
        );
      }
      final resetEmail =
          StaffRoleAccess.isSyntheticPhoneEmail(resolvedAuth)
              ? null
              : resolvedAuth;
      return (
        authEmail: resolvedAuth,
        errorKey: null,
        emailForReset: resetEmail,
        isPhoneInput: true,
      );
    } on FirebaseException catch (_) {
      return (
        authEmail: StaffRoleAccess.syntheticPhoneAuthEmail(phoneKey),
        errorKey: null,
        emailForReset: null,
        isPhoneInput: true,
      );
    }
  }

  Stream<StaffRoleAccess?> watchMyStaffRole(String? email) {
    final docId = StaffRoleAccess.normalizeEmailId(email ?? '');
    if (docId.isEmpty) {
      return Stream<StaffRoleAccess?>.value(null);
    }
    return _db.collection('staff_roles').doc(docId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return StaffRoleAccess.fromMap(doc.id, doc.data()!);
    });
  }

  Stream<List<StaffRoleAccess>> watchStaffRoles() {
    return _db.collection('staff_roles').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => StaffRoleAccess.fromMap(d.id, d.data()))
          .toList();
      list.sort((a, b) => a.displayContact.compareTo(b.displayContact));
      return list;
    });
  }

  Future<void> saveStaffRole(StaffRoleAccess roleAccess) async {
    final docId = StaffRoleAccess.normalizeEmailId(roleAccess.effectiveAuthEmail);
    if (docId.isEmpty) return;

    final cleanPhone = StaffRoleAccess.normalizePhoneKey(roleAccess.phone);
    final existingSnap = await _db.collection('staff_roles').get();
    final existingRoles = existingSnap.docs
        .map((d) => StaffRoleAccess.fromMap(d.id, d.data()))
        .toList();
    final hadAnyActiveOwner =
        existingRoles.any((r) => r.active && r.role == 'owner');
    final remainingActiveOwners = existingRoles
        .where((r) => r.id != docId && r.active && r.role == 'owner')
        .length;
    final incomingIsActiveOwner =
        roleAccess.active && roleAccess.role == 'owner';

    if (hadAnyActiveOwner &&
        remainingActiveOwners == 0 &&
        !incomingIsActiveOwner) {
      throw Exception('cannot_remove_last_owner');
    }

    if (cleanPhone.isNotEmpty &&
        existingRoles.any((r) => r.id != docId && r.phone == cleanPhone)) {
      throw Exception('staff_phone_duplicate');
    }

    final currentEmail =
        (FirebaseAuth.instance.currentUser?.email ?? '').trim().toLowerCase();
    if (!hadAnyActiveOwner &&
        currentEmail.isNotEmpty &&
        currentEmail != docId &&
        !existingRoles.any((r) => r.id == currentEmail)) {
      await _db.collection('staff_roles').doc(currentEmail).set(
            StaffRoleAccess(
              id: currentEmail,
              email: StaffRoleAccess.isSyntheticPhoneEmail(currentEmail)
                  ? ''
                  : currentEmail,
              phone: StaffRoleAccess.isSyntheticPhoneEmail(currentEmail)
                  ? StaffRoleAccess.extractPhoneFromSyntheticEmail(currentEmail)
                  : '',
              authEmail: currentEmail,
              name: FirebaseAuth.instance.currentUser?.displayName ?? 'Owner',
              role: 'owner',
              active: true,
              updatedAt: DateTime.now(),
            ).toMap(),
            SetOptions(merge: true),
          );
    }

    StaffRoleAccess? prevRole;
    for (final r in existingRoles) {
      if (r.id == docId) {
        prevRole = r;
        break;
      }
    }

    await _db.collection('staff_roles').doc(docId).set(
          roleAccess
              .copyWith(
                id: docId,
                phone: cleanPhone,
                authEmail: docId,
                updatedAt: DateTime.now(),
              )
              .toMap(),
          SetOptions(merge: true),
        );

    try {
      if (prevRole != null &&
          prevRole.phone.isNotEmpty &&
          prevRole.phone != cleanPhone) {
        await _db.collection('auth_phone_index').doc(prevRole.phone).delete();
      }
      if (cleanPhone.isNotEmpty) {
        await _db.collection('auth_phone_index').doc(cleanPhone).set({
          'authEmail': docId,
          'active': roleAccess.active,
          'updatedAt': Timestamp.fromDate(DateTime.now()),
        });
      }
    } catch (_) {
      // Non-fatal if phone index rules have not been deployed yet
    }

    if (hadAnyActiveOwner || incomingIsActiveOwner || currentEmail.isNotEmpty) {
      await _db.collection('settings').doc('rbac_config').set(
            {
              'enforced': true,
              'updatedAt': Timestamp.fromDate(DateTime.now()),
            },
            SetOptions(merge: true),
          );
    }

    await logAudit(
      action: 'SAVE_ROLE',
      entityType: 'staff_role',
      entityId: docId,
      summary: '${roleAccess.displayContact} assigned role ${roleAccess.role}',
    );
  }

  Future<void> deleteStaffRole(String docId) async {
    final existingSnap = await _db.collection('staff_roles').get();
    final existingRoles = existingSnap.docs
        .map((d) => StaffRoleAccess.fromMap(d.id, d.data()))
        .toList();
    final remainingActiveOwners = existingRoles
        .where((r) => r.id != docId && r.active && r.role == 'owner')
        .length;
    final target = existingRoles.where((r) => r.id == docId).toList();
    if (target.isNotEmpty &&
        target.first.active &&
        target.first.role == 'owner' &&
        remainingActiveOwners == 0) {
      throw Exception('cannot_remove_last_owner');
    }

    await _db.collection('staff_roles').doc(docId).delete();
    if (target.isNotEmpty && target.first.phone.isNotEmpty) {
      try {
        await _db
            .collection('auth_phone_index')
            .doc(target.first.phone)
            .delete();
      } catch (_) {}
    }
    await logAudit(
      action: 'DELETE_ROLE',
      entityType: 'staff_role',
      entityId: docId,
      summary: 'Removed role assignment $docId',
    );
  }

  /// Creates an Email/Password login for a staff member using an isolated
  /// secondary FirebaseApp so the currently logged-in Owner is never signed out.
  Future<String> createStaffAuthLogin({
    required String email,
    required String password,
  }) async {
    FirebaseApp? tempApp;
    try {
      tempApp = await Firebase.initializeApp(
        name: 'StaffProvisioner_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: tempApp);
      await secondaryAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await secondaryAuth.signOut();
      await logAudit(
        action: 'CREATE_LOGIN',
        entityType: 'staff_role',
        entityId: StaffRoleAccess.normalizeEmailId(email),
        summary:
            'Auto-created Firebase Auth login for ${StaffRoleAccess.formatAuthIdentifier(email)}',
      );
      return 'created';
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'already_exists';
        case 'operation-not-allowed':
          return 'email_auth_disabled';
        case 'weak-password':
          return 'weak_password';
        case 'invalid-email':
          return 'invalid_email';
        default:
          return 'error:${e.message ?? e.code}';
      }
    } catch (e) {
      return 'error:$e';
    } finally {
      if (tempApp != null) {
        try {
          await tempApp.delete();
        } catch (_) {}
      }
    }
  }

  Future<String> sendStaffPasswordResetEmail(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail.contains('@')) return 'invalid_email';
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
      await logAudit(
        action: 'RESET_PASSWORD_EMAIL',
        entityType: 'staff_role',
        entityId: StaffRoleAccess.normalizeEmailId(cleanEmail),
        summary: 'Sent password reset email to $cleanEmail',
      );
      return 'sent';
    } on FirebaseAuthException catch (e) {
      return 'error:${e.message ?? e.code}';
    } catch (e) {
      return 'error:$e';
    }
  }

  Stream<List<AuditLogEntry>> watchAuditLogs({int limit = 150}) {
    return _db
        .collection('audit_logs')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AuditLogEntry.fromMap(d.id, d.data()))
            .toList());
  }

  Future<void> logAudit({
    required String action,
    required String entityType,
    String entityId = '',
    required String summary,
    String role = 'owner',
  }) async {
    try {
      final userEmail = FirebaseAuth.instance.currentUser?.email ?? 'system';
      final ref = _db.collection('audit_logs').doc();
      await ref.set(AuditLogEntry(
        id: ref.id,
        actorEmail: userEmail,
        actorRole: role,
        action: action,
        entityType: entityType,
        entityId: entityId,
        summary: summary,
        timestamp: DateTime.now(),
      ).toMap());
    } catch (_) {
      // Never block primary business actions if audit write fails offline
    }
  }

  // -------------------- Phase 9: Full JSON Cloud Backup Export --------------------

  static dynamic _jsonSafeValue(dynamic val) {
    if (val is Timestamp) return val.toDate().toIso8601String();
    if (val is DateTime) return val.toIso8601String();
    if (val is Map) {
      return val.map((k, v) => MapEntry('$k', _jsonSafeValue(v)));
    }
    if (val is List) return val.map(_jsonSafeValue).toList();
    return val;
  }

  Future<String> exportFullBackupJson() async {
    const collections = [
      'settings',
      'products',
      'customers',
      'orders',
      'quotations',
      'credit_debit_notes',
      'templates',
      'suppliers',
      'purchases',
      'raw_materials',
      'product_boms',
      'production_batches',
      'stock_movements',
      'cash_accounts',
      'ledger_entries',
      'recurring_expenses',
      'staff',
      'staff_advances',
      'payroll_runs',
      'staff_roles',
      'business_units',
      'sale_documents',
      'purchase_orders',
      'payment_vouchers',
      'stock_transfers',
      'production_requests',
      'delivery_routes',
      'route_collections',
    ];

    final exportMap = <String, dynamic>{
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'OrderDesk ERP',
      'schemaVersion': 10,
      'collections': <String, dynamic>{},
    };

    final colTarget = exportMap['collections'] as Map<String, dynamic>;
    for (final col in collections) {
      final snap = await _db.collection(col).get();
      colTarget[col] = snap.docs
          .map((d) => {
                'id': d.id,
                ...Map<String, dynamic>.from(_jsonSafeValue(d.data()) as Map),
              })
          .toList();
    }

    await logAudit(
      action: 'EXPORT_BACKUP',
      entityType: 'system',
      summary: 'Exported full Firestore JSON backup (${collections.length} collections)',
    );

    return const JsonEncoder.withIndent('  ').convert(exportMap);
  }

  // -------------------- Phase 10: Recurring Expenses, Bulk Excel Imports & Backup Restore --------------------

  Stream<List<RecurringExpenseModel>> watchRecurringExpenses() {
    return _db
        .collection('recurring_expenses')
        .orderBy('nextDueDate')
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => RecurringExpenseModel.fromMap(d.id, d.data()))
            .where((e) => !e.isDeleted)
            .toList());
  }

  Future<String> saveRecurringExpense(RecurringExpenseModel expense) async {
    final doc = expense.id.isEmpty
        ? _db.collection('recurring_expenses').doc()
        : _db.collection('recurring_expenses').doc(expense.id);
    final saved = expense.copyWith(id: doc.id);
    await doc.set(saved.toMap(), SetOptions(merge: true));
    await logAudit(
      action: expense.id.isEmpty ? 'ADD_RECURRING_EXPENSE' : 'EDIT_RECURRING_EXPENSE',
      entityType: 'recurring_expense',
      entityId: doc.id,
      summary: '${saved.title} · ₹${saved.amount.toStringAsFixed(0)} (${saved.frequency})',
    );
    return doc.id;
  }

  Future<void> softDeleteRecurringExpense(String id) async {
    await _db.collection('recurring_expenses').doc(id).set(
      {
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
    await logAudit(
      action: 'DELETE_RECURRING_EXPENSE',
      entityType: 'recurring_expense',
      entityId: id,
      summary: 'Deleted recurring expense schedule $id',
    );
  }

  Future<void> payAndAdvanceRecurringExpense({
    required RecurringExpenseModel expense,
    DateTime? paymentDate,
    String? accountId,
    String? paymentMode,
  }) async {
    await ensureDefaultCashAccountsSeeded();
    final when = paymentDate ?? DateTime.now();
    final nextCycle = expense.computeNextCycleDate();
    final batch = _db.batch();

    final entryRef = _db.collection('ledger_entries').doc();
    final entry = LedgerEntry(
      id: entryRef.id,
      type: 'expense',
      category: expense.category,
      title: expense.title,
      amount: expense.amount,
      gstAmount: expense.gstAmount,
      gstRate: expense.gstRate,
      partyName: expense.partyName,
      accountId: (accountId != null && accountId.isNotEmpty)
          ? accountId
          : expense.accountId,
      paymentMode: (paymentMode != null && paymentMode.isNotEmpty)
          ? paymentMode
          : expense.paymentMode,
      date: when,
      notes: expense.notes.isNotEmpty
          ? '${expense.notes} (Recurring ${expense.frequency})'
          : 'Recurring ${expense.frequency} payment',
      createdAt: DateTime.now(),
    );
    batch.set(entryRef, entry.toMap());

    batch.set(
      _db.collection('recurring_expenses').doc(expense.id),
      {
        'lastPaidAt': Timestamp.fromDate(when),
        'nextDueDate': Timestamp.fromDate(nextCycle),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
    await logAudit(
      action: 'PAY_RECURRING_EXPENSE',
      entityType: 'recurring_expense',
      entityId: expense.id,
      summary:
          'Paid ${expense.title} ₹${expense.amount.toStringAsFixed(0)} · Next due ${nextCycle.toIso8601String().substring(0, 10)}',
    );
  }

  Future<({int created, int updated})> importProductExcelRows(
    List<ProductExcelImportRow> rows, {
    List<ProductModel> existingProducts = const [],
  }) async {
    if (rows.isEmpty) return (created: 0, updated: 0);

    final existingByName = {
      for (final p in existingProducts.where((e) => !e.isDeleted))
        p.name.trim().toLowerCase(): p,
    };

    final grouped = <String, List<ProductExcelImportRow>>{};
    for (final r in rows) {
      final key = r.productName.trim().toLowerCase();
      if (key.isEmpty) continue;
      grouped.putIfAbsent(key, () => []).add(r);
    }

    var batch = _db.batch();
    int ops = 0;
    int created = 0;
    int updated = 0;

    Future<void> flushIfNeeded() async {
      if (ops >= 350) {
        await batch.commit();
        batch = _db.batch();
        ops = 0;
      }
    }

    for (final entry in grouped.entries) {
      final list = entry.value;
      final head = list.first;
      final existing = existingByName[entry.key];

      final packMap = <String, ProductPack>{
        if (existing != null)
          for (final pk in existing.packs)
            pk.label.trim().toLowerCase(): pk,
      };

      for (final row in list) {
        final pkKey = row.packLabel.trim().toLowerCase();
        final prev = packMap[pkKey];
        packMap[pkKey] = ProductPack(
          label: row.packLabel,
          mrp: row.mrp > 0 ? row.mrp : (prev?.mrp ?? 0),
          price: row.retailPrice > 0 ? row.retailPrice : (prev?.price ?? 0),
          wholesalePrice: row.wholesalePrice > 0
              ? row.wholesalePrice
              : (prev?.wholesalePrice ?? 0),
          distributorPrice: row.distributorPrice > 0
              ? row.distributorPrice
              : (prev?.distributorPrice ?? 0),
          wholesaleMinQty: row.wholesaleMinQty > 1
              ? row.wholesaleMinQty
              : (prev?.wholesaleMinQty ?? 1),
          taxNote: prev?.taxNote ?? '',
          deliveryCharge: row.deliveryCharge > 0
              ? row.deliveryCharge
              : (prev?.deliveryCharge ?? 0),
          finishedStock: row.finishedStock > 0
              ? row.finishedStock
              : (prev?.finishedStock ?? 0),
          unitCogs: row.unitCogs > 0 ? row.unitCogs : (prev?.unitCogs ?? 0),
        );
      }

      if (existing != null) {
        final next = existing.copyWith(
          origin: head.origin.isNotEmpty ? head.origin : existing.origin,
          hsnCode: head.hsnCode.isNotEmpty ? head.hsnCode : existing.hsnCode,
          gstPercent: head.gstPercent > 0 ? head.gstPercent : existing.gstPercent,
          gstInclusive: head.gstInclusive,
          packs: packMap.values.toList(),
        );
        batch.set(
          _db.collection('products').doc(existing.id),
          next.toMap(),
          SetOptions(merge: true),
        );
        updated++;
      } else {
        final docRef = _db.collection('products').doc();
        final model = ProductModel(
          id: docRef.id,
          name: head.productName.trim(),
          origin: head.origin,
          hsnCode: head.hsnCode,
          gstPercent: head.gstPercent,
          gstInclusive: head.gstInclusive,
          packs: packMap.values.toList(),
        );
        batch.set(docRef, model.toMap());
        created++;
      }
      ops++;
      await flushIfNeeded();
    }

    if (ops > 0) await batch.commit();
    await logAudit(
      action: 'IMPORT_PRODUCTS',
      entityType: 'product',
      summary: 'Imported products from Excel ($created created, $updated updated)',
    );
    return (created: created, updated: updated);
  }

  Future<({int created, int updated})> importRawMaterialExcelRows(
    List<RawMaterialExcelImportRow> rows, {
    List<RawMaterialModel> existingMaterials = const [],
  }) async {
    if (rows.isEmpty) return (created: 0, updated: 0);

    final bySku = {
      for (final m in existingMaterials.where((e) => !e.isDeleted && e.sku.trim().isNotEmpty))
        m.sku.trim().toLowerCase(): m,
    };
    final byName = {
      for (final m in existingMaterials.where((e) => !e.isDeleted))
        m.name.trim().toLowerCase(): m,
    };

    var batch = _db.batch();
    int ops = 0;
    int created = 0;
    int updated = 0;
    final now = DateTime.now();

    Future<void> flushIfNeeded() async {
      if (ops >= 350) {
        await batch.commit();
        batch = _db.batch();
        ops = 0;
      }
    }

    for (final row in rows) {
      final cleanName = row.name.trim();
      if (cleanName.isEmpty) continue;
      final skuKey = row.sku.trim().toLowerCase();
      final existing = (skuKey.isNotEmpty ? bySku[skuKey] : null) ??
          byName[cleanName.toLowerCase()];

      if (existing != null) {
        final next = existing.copyWith(
          sku: row.sku.isNotEmpty ? row.sku : existing.sku,
          unit: row.unit.isNotEmpty ? row.unit : existing.unit,
          currentStock: row.currentStock > 0
              ? row.currentStock
              : existing.currentStock,
          minStockAlert: row.minStockAlert > 0
              ? row.minStockAlert
              : existing.minStockAlert,
          weightedAvgCost: row.weightedAvgCost > 0
              ? row.weightedAvgCost
              : existing.weightedAvgCost,
          hsnCode: row.hsnCode.isNotEmpty ? row.hsnCode : existing.hsnCode,
          gstPercent: row.gstPercent > 0 ? row.gstPercent : existing.gstPercent,
          updatedAt: now,
        );
        batch.set(
          _db.collection('raw_materials').doc(existing.id),
          next.toMap(),
          SetOptions(merge: true),
        );
        updated++;
      } else {
        final docRef = _db.collection('raw_materials').doc();
        final model = RawMaterialModel(
          id: docRef.id,
          name: cleanName,
          sku: row.sku.trim(),
          unit: row.unit.trim().isEmpty ? 'kg' : row.unit.trim().toLowerCase(),
          currentStock: row.currentStock,
          minStockAlert: row.minStockAlert,
          weightedAvgCost: row.weightedAvgCost,
          hsnCode: row.hsnCode.trim(),
          gstPercent: row.gstPercent,
          createdAt: now,
          updatedAt: now,
        );
        batch.set(docRef, model.toMap());
        created++;
      }
      ops++;
      await flushIfNeeded();
    }

    if (ops > 0) await batch.commit();
    await logAudit(
      action: 'IMPORT_RAW_MATERIALS',
      entityType: 'raw_material',
      summary: 'Imported raw materials ($created created, $updated updated)',
    );
    return (created: created, updated: updated);
  }

  static const Set<String> _validBackupCollections = {
    'settings',
    'products',
    'customers',
    'orders',
    'quotations',
    'credit_debit_notes',
    'templates',
    'suppliers',
    'purchases',
    'raw_materials',
    'product_boms',
    'production_batches',
    'stock_movements',
    'cash_accounts',
    'ledger_entries',
    'recurring_expenses',
    'staff',
    'staff_advances',
    'payroll_runs',
    'staff_roles',
    'business_units',
    'sale_documents',
    'purchase_orders',
    'payment_vouchers',
    'stock_transfers',
    'production_requests',
    'delivery_routes',
    'route_collections',
  };

  static const Set<String> _timestampFields = {
    'createdAt',
    'updatedAt',
    'deletedAt',
    'paidAt',
    'dispatchedAt',
    'receivedAt',
    'neededByDate',
    'upiVerifiedAt',
    'handoverAt',
    'billDate',
    'date',
    'docDate',
    'dueDate',
    'poDate',
    'expectedDate',
    'validUntil',
    'productionDate',
    'expiryDate',
    'joiningDate',
    'nextDueDate',
    'lastPaidAt',
    'timestamp',
    'sentAt',
  };

  static dynamic _restoreJsonValue(String? key, dynamic val) {
    if (val == null) return null;
    if (key != null && _timestampFields.contains(key) && val is String) {
      final parsed = DateTime.tryParse(val);
      if (parsed != null) return Timestamp.fromDate(parsed);
    }
    if (val is Map) {
      return val.map(
        (k, v) => MapEntry('$k', _restoreJsonValue('$k', v)),
      );
    }
    if (val is List) {
      return val.map((item) => _restoreJsonValue(null, item)).toList();
    }
    return val;
  }

  static BackupRestorePreview parseBackupRestorePreview(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid JSON root object');
    }
    final rawCols = decoded['collections'];
    if (rawCols is! Map) {
      throw const FormatException('Missing "collections" section in backup file');
    }

    final counts = <String, int>{};
    final parsedCollections = <String, List<Map<String, dynamic>>>{};
    int total = 0;

    for (final entry in rawCols.entries) {
      final colName = '${entry.key}';
      if (!_validBackupCollections.contains(colName)) continue;
      if (entry.value is! List) continue;
      final list = <Map<String, dynamic>>[];
      for (final rawDoc in entry.value as List) {
        if (rawDoc is Map) {
          list.add(Map<String, dynamic>.from(rawDoc));
        }
      }
      counts[colName] = list.length;
      parsedCollections[colName] = list;
      total += list.length;
    }

    return BackupRestorePreview(
      exportedAt: '${decoded['exportedAt'] ?? ''}',
      schemaVersion: (decoded['schemaVersion'] as num?)?.toInt() ?? 9,
      collectionCounts: counts,
      parsedCollections: parsedCollections,
      totalDocs: total,
    );
  }

  Future<int> executeBackupRestore(
    BackupRestorePreview preview, {
    bool overwriteExisting = false,
  }) async {
    var batch = _db.batch();
    int opCount = 0;
    int totalRestored = 0;

    Future<void> flushIfNeeded() async {
      if (opCount >= 400) {
        await batch.commit();
        batch = _db.batch();
        opCount = 0;
      }
    }

    for (final entry in preview.parsedCollections.entries) {
      final colName = entry.key;
      for (final rawDoc in entry.value) {
        final docId = '${rawDoc['id'] ?? ''}'.trim();
        if (docId.isEmpty) continue;
        final copy = Map<String, dynamic>.from(rawDoc)..remove('id');
        final restoredData = Map<String, dynamic>.from(
          _restoreJsonValue(null, copy) as Map,
        );
        batch.set(
          _db.collection(colName).doc(docId),
          restoredData,
          SetOptions(merge: !overwriteExisting),
        );
        opCount++;
        totalRestored++;
        await flushIfNeeded();
      }
    }

    if (opCount > 0) {
      await batch.commit();
    }

    await logAudit(
      action: 'RESTORE_BACKUP',
      entityType: 'system',
      summary:
          'Restored $totalRestored documents across ${preview.parsedCollections.length} collections (${overwriteExisting ? "overwrite" : "smart merge"})',
    );
    return totalRestored;
  }

  // -------------------- Phase 11: Document Series Numbering --------------------

  Future<String> allocateNextDocumentNumber(
    String typeKey,
    BusinessProfile? profile, {
    DateTime? date,
  }) async {
    final when = date ?? DateTime.now();
    final defaults = DocumentSeriesConfig.defaults(
      invoicePrefix: profile?.invoicePrefix ?? 'INV-',
    );
    final fallbackSeries = profile?.seriesFor(typeKey) ??
        defaults[typeKey] ??
        const DocumentSeriesConfig(prefix: 'DOC-');
    try {
      final ref = _db.collection('settings').doc('business_profile');
      return await _db.runTransaction<String>((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data() ?? const <String, dynamic>{};
        final invPrefix =
            (data['invoicePrefix'] ?? profile?.invoicePrefix ?? 'INV-')
                as String;
        final resolvedDefaults =
            DocumentSeriesConfig.defaults(invoicePrefix: invPrefix);
        final rawSeriesMap = data['documentSeries'];
        DocumentSeriesConfig cfg = profile?.seriesFor(typeKey) ??
            resolvedDefaults[typeKey] ??
            fallbackSeries;
        if (rawSeriesMap is Map && rawSeriesMap[typeKey] is Map) {
          cfg = DocumentSeriesConfig.fromMap(
            Map<String, dynamic>.from(rawSeriesMap[typeKey] as Map),
            defaultPrefix: resolvedDefaults[typeKey]?.prefix ?? fallbackSeries.prefix,
          );
        }
        final globalIncludeDate = data['includeDateInSeries'] is bool
            ? data['includeDateInSeries'] as bool
            : (profile?.includeDateInSeries ?? true);
        final allocatedNo = cfg.format(
          cfg.nextNumber,
          when,
          globalIncludeDate: globalIncludeDate,
        );
        final nextCfg = cfg.copyWith(nextNumber: cfg.nextNumber + 1).toMap();
        if (snap.exists) {
          tx.set(
            ref,
            {
              'documentSeries': {typeKey: nextCfg},
            },
            SetOptions(merge: true),
          );
        } else if (profile != null) {
          final initMap = profile.effectiveDocumentSeries.map(
            (k, v) => MapEntry(k, k == typeKey ? nextCfg : v.toMap()),
          );
          tx.set(
            ref,
            {
              ...profile.toMap(),
              'documentSeries': initMap,
            },
            SetOptions(merge: true),
          );
        } else {
          final initMap = resolvedDefaults.map(
            (k, v) => MapEntry(k, k == typeKey ? nextCfg : v.toMap()),
          );
          tx.set(
            ref,
            {
              'includeDateInSeries': globalIncludeDate,
              'documentSeries': initMap,
            },
            SetOptions(merge: true),
          );
        }
        return allocatedNo;
      });
    } catch (_) {
      return fallbackSeries.preview(
        when,
        globalIncludeDate: profile?.includeDateInSeries ?? true,
      );
    }
  }

  // -------------------- Phase 11: Proforma, Sale Order & Delivery Challan --------------------

  Stream<List<SaleDocumentModel>> watchSaleDocuments({String? docType}) {
    return _db
        .collection('sale_documents')
        .orderBy('docDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => SaleDocumentModel.fromMap(d.id, d.data()))
            .where((doc) =>
                !doc.isDeleted &&
                (docType == null || doc.docType == docType))
            .toList());
  }

  Future<String> saveSaleDocumentWithStock({
    required SaleDocumentModel doc,
    required bool autoDeductEnabled,
    BusinessProfile? profile,
  }) async {
    final docRef = doc.id.isEmpty
        ? _db.collection('sale_documents').doc()
        : _db.collection('sale_documents').doc(doc.id);

    String resolvedNo = doc.docNumber.trim();
    if (resolvedNo.isEmpty) {
      if (profile != null) {
        resolvedNo = await allocateNextDocumentNumber(
          doc.docType,
          profile,
          date: doc.docDate,
        );
      } else {
        resolvedNo =
            '${doc.defaultPrefix}-${docRef.id.substring(0, 6).toUpperCase()}';
      }
    }

    final saved = doc.copyWith(id: docRef.id, docNumber: resolvedNo);
    await docRef.set(saved.toMap(), SetOptions(merge: true));

    if (saved.phone.trim().isNotEmpty) {
      await upsertCustomerFromDetails(
        name: saved.customerName,
        phone: saved.phone,
        address: saved.address,
        pincode: saved.pincode,
        district: saved.district,
        state: saved.placeOfSupply,
        source: saved.docType,
      );
    }

    if (saved.isDeliveryChallan) {
      await syncDeliveryChallanStock(
        challanId: docRef.id,
        autoDeductEnabled: autoDeductEnabled,
      );
    }

    await logAudit(
      action: doc.id.isEmpty ? 'CREATE_SALE_DOC' : 'UPDATE_SALE_DOC',
      entityType: saved.docType,
      entityId: docRef.id,
      summary:
          '${saved.displayDocNumber} · ${saved.customerName} · ₹${saved.totalAmount.toStringAsFixed(0)}',
    );
    return docRef.id;
  }

  Future<void> syncDeliveryChallanStock({
    required String challanId,
    required bool autoDeductEnabled,
  }) async {
    final ref = _db.collection('sale_documents').doc(challanId);
    final snap = await ref.get();
    if (!snap.exists) return;
    final doc = SaleDocumentModel.fromMap(snap.id, snap.data()!);
    if (!doc.isDeliveryChallan) return;

    final shouldHaveDeducted = autoDeductEnabled &&
        !doc.isDeleted &&
        doc.status != 'Cancelled';

    final prevByKey = <String, OrderItem>{};
    if (doc.stockDeducted) {
      for (final it in doc.stockDeductedItems) {
        if (it.productId.isEmpty) continue;
        final k = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
        final existing = prevByKey[k];
        prevByKey[k] = existing == null
            ? it
            : existing.copyWith(quantity: existing.quantity + it.quantity);
      }
    }

    final targetByKey = <String, OrderItem>{};
    if (shouldHaveDeducted) {
      for (final it in doc.items) {
        if (it.productId.isEmpty) continue;
        final k = '${it.productId}__${it.packLabel.trim().toLowerCase()}';
        final existing = targetByKey[k];
        targetByKey[k] = existing == null
            ? it
            : existing.copyWith(quantity: existing.quantity + it.quantity);
      }
    }

    final allKeys = {...prevByKey.keys, ...targetByKey.keys};
    if (allKeys.isEmpty && doc.stockDeducted == shouldHaveDeducted) {
      return;
    }

    final prodCache = <String, ProductModel>{};
    Future<ProductModel?> loadProd(String pid) async {
      if (prodCache.containsKey(pid)) return prodCache[pid];
      final pSnap = await _db.collection('products').doc(pid).get();
      if (!pSnap.exists) return null;
      final p = ProductModel.fromMap(pSnap.id, pSnap.data()!);
      prodCache[pid] = p;
      return p;
    }

    final writeBatch = _db.batch();
    final updatedProducts = <String, ProductModel>{};

    for (final k in allKeys) {
      final prev = prevByKey[k];
      final next = targetByKey[k];
      final deltaOut = (next?.quantity ?? 0) - (prev?.quantity ?? 0);
      if (deltaOut == 0) continue;

      final meta = next ?? prev!;
      final prod =
          updatedProducts[meta.productId] ?? await loadProd(meta.productId);
      if (prod == null) continue;

      double unitCogs = 0;
      final nextPacks = prod.packs.map((pk) {
        if (pk.label.trim().toLowerCase() ==
            meta.packLabel.trim().toLowerCase()) {
          unitCogs = pk.unitCogs;
          final nextStock =
              ((pk.finishedStock - deltaOut) * 100).roundToDouble() / 100.0;
          return pk.copyWith(finishedStock: nextStock);
        }
        return pk;
      }).toList();

      final updatedProd = prod.copyWith(packs: nextPacks);
      updatedProducts[prod.id] = updatedProd;

      final mvRef = _db.collection('stock_movements').doc();
      final absQty = deltaOut.abs().toDouble();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: prod.id,
          itemName: prod.name,
          packLabel: meta.packLabel,
          direction: deltaOut > 0 ? 'OUT' : 'IN',
          qty: absQty,
          unit: 'packs',
          unitCost: unitCogs,
          totalValue: ((absQty * unitCogs) * 100).roundToDouble() / 100.0,
          sourceType: 'delivery_challan',
          sourceId: doc.id,
          date: DateTime.now(),
          notes:
              'Delivery Challan ${doc.displayDocNumber} (${doc.customerName})',
        ).toMap(),
      );
    }

    for (final entry in updatedProducts.entries) {
      writeBatch.set(
        _db.collection('products').doc(entry.key),
        {'packs': entry.value.packs.map((e) => e.toMap()).toList()},
        SetOptions(merge: true),
      );
    }

    writeBatch.set(
      ref,
      {
        'stockDeducted': shouldHaveDeducted && targetByKey.isNotEmpty,
        'stockDeductedItems':
            shouldHaveDeducted ? doc.items.map((e) => e.toMap()).toList() : [],
      },
      SetOptions(merge: true),
    );

    await writeBatch.commit();
  }

  Future<void> softDeleteSaleDocument(
    SaleDocumentModel doc, {
    required bool autoDeductEnabled,
  }) async {
    await _db.collection('sale_documents').doc(doc.id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
    if (doc.isDeliveryChallan && doc.stockDeducted) {
      await syncDeliveryChallanStock(
        challanId: doc.id,
        autoDeductEnabled: autoDeductEnabled,
      );
    }
    await logAudit(
      action: 'DELETE_SALE_DOC',
      entityType: doc.docType,
      entityId: doc.id,
      summary: 'Deleted ${doc.displayDocNumber}',
    );
  }

  Future<String> convertQuotationToSaleDocument({
    required QuotationModel quotation,
    required String targetDocType,
    required BusinessProfile profile,
    required bool autoDeductStock,
  }) async {
    final now = DateTime.now();
    final targetNo =
        await allocateNextDocumentNumber(targetDocType, profile, date: now);
    final newDoc = SaleDocumentModel(
      id: '',
      docNumber: targetNo,
      docType: targetDocType,
      customerName: quotation.customerName,
      phone: quotation.phone,
      address: quotation.address,
      pincode: quotation.pincode,
      district: quotation.district,
      customerGstin: quotation.customerGstin,
      placeOfSupply: quotation.placeOfSupply,
      isInterState: quotation.isInterState,
      pricingTier: quotation.pricingTier,
      items: quotation.items,
      subtotal: quotation.subtotal,
      taxableSubtotal: quotation.taxableSubtotal,
      totalTax: quotation.totalTax,
      discountPercent: quotation.discountPercent,
      discountAmount: quotation.discountAmount,
      deliveryCharge: quotation.deliveryCharge,
      totalAmount: quotation.totalAmount,
      docDate: now,
      dueDate: quotation.validUntil,
      status: targetDocType == SaleDocumentModel.typeDeliveryChallan
          ? 'Dispatched'
          : 'Open',
      sourceDocId: quotation.id,
      sourceDocType: 'quotation',
      sourceDocNumber: quotation.displayQuoteNumber,
      notes: quotation.notes,
      createdAt: now,
    );

    final newId = await saveSaleDocumentWithStock(
      doc: newDoc,
      autoDeductEnabled: autoDeductStock,
      profile: profile,
    );

    await _db.collection('quotations').doc(quotation.id).set(
      {'status': 'Converted', 'convertedOrderId': newId},
      SetOptions(merge: true),
    );
    await logAudit(
      action: 'CONVERT_QUOTE_TO_DOC',
      entityType: targetDocType,
      entityId: newId,
      summary: 'Converted ${quotation.displayQuoteNumber} -> $targetNo',
    );
    return newId;
  }

  Future<String> convertSaleDocumentToSaleDocument({
    required SaleDocumentModel source,
    required String targetDocType,
    required BusinessProfile profile,
    required bool autoDeductStock,
  }) async {
    final now = DateTime.now();
    final targetNo =
        await allocateNextDocumentNumber(targetDocType, profile, date: now);
    final newDoc = SaleDocumentModel(
      id: '',
      docNumber: targetNo,
      docType: targetDocType,
      customerId: source.customerId,
      customerName: source.customerName,
      phone: source.phone,
      address: source.address,
      pincode: source.pincode,
      district: source.district,
      customerGstin: source.customerGstin,
      placeOfSupply: source.placeOfSupply,
      isInterState: source.isInterState,
      pricingTier: source.pricingTier,
      items: source.items,
      subtotal: source.subtotal,
      taxableSubtotal: source.taxableSubtotal,
      totalTax: source.totalTax,
      discountPercent: source.discountPercent,
      discountAmount: source.discountAmount,
      deliveryCharge: source.deliveryCharge,
      totalAmount: source.totalAmount,
      docDate: now,
      dueDate: source.dueDate,
      status: targetDocType == SaleDocumentModel.typeDeliveryChallan
          ? 'Dispatched'
          : 'Open',
      sourceDocId: source.id,
      sourceDocType: source.docType,
      sourceDocNumber: source.displayDocNumber,
      notes: source.notes,
      createdAt: now,
    );

    final newId = await saveSaleDocumentWithStock(
      doc: newDoc,
      autoDeductEnabled: autoDeductStock,
      profile: profile,
    );

    await _db.collection('sale_documents').doc(source.id).set(
      {
        'status': 'Converted',
        'convertedToDocId': newId,
        'convertedToDocNumber': targetNo,
        'convertedToType': targetDocType,
      },
      SetOptions(merge: true),
    );
    await logAudit(
      action: 'CONVERT_SALE_DOC',
      entityType: targetDocType,
      entityId: newId,
      summary: 'Converted ${source.displayDocNumber} -> $targetNo',
    );
    return newId;
  }

  Future<String> convertSaleDocumentToOrder({
    required SaleDocumentModel source,
    required BusinessProfile profile,
    required bool autoDeductStock,
    String targetStatus = 'Confirmed',
  }) async {
    final now = DateTime.now();
    final invNo = await allocateNextDocumentNumber(
      VoucherTypeKey.saleInvoice,
      profile,
      date: now,
    );
    final orderRef = _db.collection('orders').doc();
    final alreadyDeductedFromChallan =
        source.isDeliveryChallan && source.stockDeducted;

    final order = OrderModel(
      id: orderRef.id,
      customerName: source.customerName,
      phone: source.phone,
      address: source.address,
      pincode: source.pincode,
      district: source.district,
      customerGstin: source.customerGstin,
      placeOfSupply: source.placeOfSupply,
      isInterState: source.isInterState,
      invoiceNumber: invNo,
      items: source.items,
      subtotal: source.subtotal,
      taxableSubtotal: source.taxableSubtotal,
      totalTax: source.totalTax,
      discountPercent: source.discountPercent,
      discountAmount: source.discountAmount,
      deliveryCharge: source.deliveryCharge,
      totalAmount: source.totalAmount,
      status: targetStatus,
      paymentStatus: 'Pending',
      pricingTier: source.pricingTier,
      sourceDocId: source.id,
      sourceDocType: source.docType,
      sourceChallanId: source.isDeliveryChallan ? source.id : '',
      stockDeducted: alreadyDeductedFromChallan,
      stockDeductedItems:
          alreadyDeductedFromChallan ? source.stockDeductedItems : const [],
      notes: source.notes,
      createdAt: now,
    );

    final batch = _db.batch();
    batch.set(orderRef, order.toMap());
    batch.set(
      _db.collection('sale_documents').doc(source.id),
      {
        'status': 'Converted',
        'convertedToDocId': orderRef.id,
        'convertedToDocNumber': invNo,
        'convertedToType': VoucherTypeKey.saleInvoice,
      },
      SetOptions(merge: true),
    );
    await batch.commit();

    if (autoDeductStock &&
        !alreadyDeductedFromChallan &&
        OrderModel.isStockTriggerStatus(targetStatus)) {
      await syncOrderFinishedStock(
        orderId: orderRef.id,
        autoDeductEnabled: true,
      );
    }

    await logAudit(
      action: 'CONVERT_DOC_TO_INVOICE',
      entityType: 'order',
      entityId: orderRef.id,
      summary: 'Converted ${source.displayDocNumber} -> Invoice $invNo',
    );
    return orderRef.id;
  }

  // -------------------- Phase 11: Purchase Orders --------------------

  Stream<List<PurchaseOrderModel>> watchPurchaseOrders() {
    return _db
        .collection('purchase_orders')
        .orderBy('poDate', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PurchaseOrderModel.fromMap(d.id, d.data()))
            .where((po) => !po.isDeleted)
            .toList());
  }

  Future<String> savePurchaseOrder(
    PurchaseOrderModel po, {
    BusinessProfile? profile,
  }) async {
    final docRef = po.id.isEmpty
        ? _db.collection('purchase_orders').doc()
        : _db.collection('purchase_orders').doc(po.id);
    String resolvedNo = po.poNumber.trim();
    if (resolvedNo.isEmpty) {
      if (profile != null) {
        resolvedNo = await allocateNextDocumentNumber(
          VoucherTypeKey.purchaseOrder,
          profile,
          date: po.poDate,
        );
      } else {
        resolvedNo = 'PO-${docRef.id.substring(0, 6).toUpperCase()}';
      }
    }
    final saved = po.copyWith(id: docRef.id, poNumber: resolvedNo);
    await docRef.set(saved.toMap(), SetOptions(merge: true));
    await logAudit(
      action: po.id.isEmpty ? 'CREATE_PO' : 'UPDATE_PO',
      entityType: 'purchase_order',
      entityId: docRef.id,
      summary:
          '${saved.displayPoNumber} · ${saved.supplierName} · ₹${saved.grandTotal.toStringAsFixed(0)}',
    );
    return docRef.id;
  }

  Future<void> softDeletePurchaseOrder(String id) async {
    await _db.collection('purchase_orders').doc(id).set(
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );
    await logAudit(
      action: 'DELETE_PO',
      entityType: 'purchase_order',
      entityId: id,
      summary: 'Deleted Purchase Order $id',
    );
  }

  Future<String> convertPurchaseOrderToPurchaseBill({
    required PurchaseOrderModel po,
    required BusinessProfile profile,
    String? overrideBillNumber,
    String paymentStatus = 'Unpaid',
    double paidAmount = 0,
    String accountId = 'acc_bank',
    String paymentMode = 'Bank Transfer',
  }) async {
    await ensureDefaultCashAccountsSeeded();
    final now = DateTime.now();
    final billNo = (overrideBillNumber != null &&
            overrideBillNumber.trim().isNotEmpty)
        ? overrideBillNumber.trim()
        : await allocateNextDocumentNumber(
            VoucherTypeKey.purchaseBill,
            profile,
            date: now,
          );

    final billRef = _db.collection('purchases').doc();
    final purchase = PurchaseModel.calculateAndBuild(
      id: billRef.id,
      supplierId: po.supplierId,
      supplierName: po.supplierName,
      supplierGstin: po.supplierGstin,
      billNumber: billNo,
      billDate: now,
      placeOfSupply: po.placeOfSupply,
      isInterState: po.isInterState,
      gstMode: po.gstMode,
      billGstPercent: po.billGstPercent,
      billGstInclusive: po.billGstInclusive,
      items: po.items,
      otherCharges: po.otherCharges,
      paymentStatus: paymentStatus,
      requestedPaidAmount: paidAmount,
      accountId: accountId,
      paymentMode: paymentMode,
      sourcePoId: po.id,
      sourcePoNumber: po.displayPoNumber,
      notes: po.notes,
      createdAt: now,
    );

    final batch = _db.batch();
    batch.set(billRef, purchase.toMap());
    batch.set(
      _db.collection('purchase_orders').doc(po.id),
      {
        'status': 'Converted',
        'convertedPurchaseId': billRef.id,
        'convertedBillNumber': billNo,
      },
      SetOptions(merge: true),
    );
    await batch.commit();

    if (profile.autoUpdateRawStockFromPurchases) {
      await syncPurchaseRawMaterialStock(
        savedPurchase: purchase,
        enabled: true,
      );
    }

    await logAudit(
      action: 'CONVERT_PO_TO_BILL',
      entityType: 'purchase',
      entityId: billRef.id,
      summary: 'Converted ${po.displayPoNumber} -> Bill $billNo',
    );
    return billRef.id;
  }

  // -------------------- Phase 11: Payment-In & Payment-Out Vouchers --------------------

  Stream<List<PaymentVoucherModel>> watchPaymentVouchers({String? voucherType}) {
    return _db
        .collection('payment_vouchers')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => PaymentVoucherModel.fromMap(d.id, d.data()))
            .where((v) =>
                !v.isDeleted &&
                (voucherType == null || v.voucherType == voucherType))
            .toList());
  }

  Future<String> savePaymentVoucherAndAllocate({
    required PaymentVoucherModel voucher,
    required BusinessProfile profile,
  }) async {
    await ensureDefaultCashAccountsSeeded();
    final docRef = voucher.id.isEmpty
        ? _db.collection('payment_vouchers').doc()
        : _db.collection('payment_vouchers').doc(voucher.id);
    String resolvedNo = voucher.voucherNumber.trim();
    if (resolvedNo.isEmpty) {
      resolvedNo = await allocateNextDocumentNumber(
        voucher.isPaymentIn
            ? VoucherTypeKey.paymentIn
            : VoucherTypeKey.paymentOut,
        profile,
        date: voucher.date,
      );
    }

    final allocSum = voucher.allocations.fold<double>(
      0,
      (s, a) => ((s + a.allocatedAmount) * 100).roundToDouble() / 100.0,
    );
    final advanceAmt = ((voucher.totalAmount - allocSum) * 100).roundToDouble() / 100.0;
    final saved = voucher.copyWith(
      id: docRef.id,
      voucherNumber: resolvedNo,
      allocatedAmount: allocSum,
      advanceAmount: advanceAmt > 0 ? advanceAmt : 0.0,
    );

    final batch = _db.batch();
    batch.set(docRef, saved.toMap(), SetOptions(merge: true));

    if (voucher.id.isEmpty && saved.allocations.isNotEmpty) {
      if (saved.isPaymentIn) {
        for (final alloc in saved.allocations) {
          if (alloc.billId.isEmpty || alloc.allocatedAmount <= 0) continue;
          final oRef = _db.collection('orders').doc(alloc.billId);
          final oSnap = await oRef.get();
          if (!oSnap.exists) continue;
          final order = OrderModel.fromMap(oSnap.id, oSnap.data()!);
          final nextPaid = ((order.effectivePaidAmount + alloc.allocatedAmount) * 100)
                  .roundToDouble() /
              100.0;
          final clampedPaid = nextPaid.clamp(0.0, order.totalAmount);
          final nextVoucherAlloc =
              ((order.voucherAllocatedAmount + alloc.allocatedAmount) * 100)
                      .roundToDouble() /
                  100.0;
          final nextPayStatus = (order.totalAmount - clampedPaid) <= 0.01
              ? 'Paid'
              : (clampedPaid > 0 ? 'Partial' : 'Pending');
          batch.set(
            oRef,
            {
              'paidAmount': clampedPaid,
              'voucherAllocatedAmount': nextVoucherAlloc.clamp(0.0, order.totalAmount),
              'paymentStatus': nextPayStatus,
              'paymentMode': saved.paymentMode,
              'paidAt': Timestamp.fromDate(saved.date),
            },
            SetOptions(merge: true),
          );
        }
      } else {
        for (final alloc in saved.allocations) {
          if (alloc.billId.isEmpty || alloc.allocatedAmount <= 0) continue;
          final pRef = _db.collection('purchases').doc(alloc.billId);
          final pSnap = await pRef.get();
          if (!pSnap.exists) continue;
          final bill = PurchaseModel.fromMap(pSnap.id, pSnap.data()!);
          final nextPaid =
              ((bill.paidAmount + alloc.allocatedAmount) * 100).roundToDouble() /
                  100.0;
          final clampedPaid = nextPaid.clamp(0.0, bill.grandTotal);
          final nextStatus = (bill.grandTotal - clampedPaid) <= 0.01
              ? 'Paid'
              : (clampedPaid > 0 ? 'Partial' : 'Unpaid');
          final nextPayments = [
            ...bill.payments,
            PurchasePayment(
              id: 'pv_${docRef.id}_${alloc.billId}',
              amount: alloc.allocatedAmount,
              date: saved.date,
              accountId: saved.accountId,
              paymentMode: saved.paymentMode,
              notes: 'Voucher $resolvedNo',
              voucherId: docRef.id,
            ),
          ];
          batch.set(
            pRef,
            {
              'paidAmount': clampedPaid,
              'paymentStatus': nextStatus,
              'accountId': saved.accountId,
              'paymentMode': saved.paymentMode,
              'payments': nextPayments.map((e) => e.toMap()).toList(),
            },
            SetOptions(merge: true),
          );
        }
      }
    }

    await batch.commit();
    await logAudit(
      action: saved.isPaymentIn ? 'PAYMENT_IN' : 'PAYMENT_OUT',
      entityType: saved.voucherType,
      entityId: docRef.id,
      summary:
          '$resolvedNo · ${saved.partyName} · ₹${saved.totalAmount.toStringAsFixed(0)} (${saved.allocations.length} bill(s))',
    );
    return docRef.id;
  }

  Future<void> softDeletePaymentVoucher(PaymentVoucherModel voucher) async {
    final batch = _db.batch();
    batch.set(
      _db.collection('payment_vouchers').doc(voucher.id),
      {'isDeleted': true, 'deletedAt': Timestamp.fromDate(DateTime.now())},
      SetOptions(merge: true),
    );

    if (voucher.isPaymentIn) {
      for (final alloc in voucher.allocations) {
        if (alloc.billId.isEmpty || alloc.allocatedAmount <= 0) continue;
        final oRef = _db.collection('orders').doc(alloc.billId);
        final oSnap = await oRef.get();
        if (!oSnap.exists) continue;
        final order = OrderModel.fromMap(oSnap.id, oSnap.data()!);
        final nextPaid = ((order.effectivePaidAmount - alloc.allocatedAmount) * 100)
                .roundToDouble() /
            100.0;
        final clampedPaid = nextPaid < 0 ? 0.0 : nextPaid;
        final nextVoucherAlloc =
            ((order.voucherAllocatedAmount - alloc.allocatedAmount) * 100)
                    .roundToDouble() /
                100.0;
        final nextStatus = (order.totalAmount - clampedPaid) <= 0.01 && clampedPaid > 0
            ? 'Paid'
            : (clampedPaid > 0 ? 'Partial' : 'Pending');
        batch.set(
          oRef,
          {
            'paidAmount': clampedPaid,
            'voucherAllocatedAmount': nextVoucherAlloc < 0 ? 0.0 : nextVoucherAlloc,
            'paymentStatus': nextStatus,
          },
          SetOptions(merge: true),
        );
      }
    } else {
      for (final alloc in voucher.allocations) {
        if (alloc.billId.isEmpty || alloc.allocatedAmount <= 0) continue;
        final pRef = _db.collection('purchases').doc(alloc.billId);
        final pSnap = await pRef.get();
        if (!pSnap.exists) continue;
        final bill = PurchaseModel.fromMap(pSnap.id, pSnap.data()!);
        final remainingPayments = bill.payments
            .where((p) => p.voucherId != voucher.id)
            .toList();
        final nextPaid = remainingPayments.isNotEmpty
            ? remainingPayments.fold<double>(0, (s, p) => s + p.amount)
            : ((bill.paidAmount - alloc.allocatedAmount) < 0
                ? 0.0
                : bill.paidAmount - alloc.allocatedAmount);
        final roundedPaid = (nextPaid * 100).roundToDouble() / 100.0;
        final nextStatus = (bill.grandTotal - roundedPaid) <= 0.01 && roundedPaid > 0
            ? 'Paid'
            : (roundedPaid > 0 ? 'Partial' : 'Unpaid');
        batch.set(
          pRef,
          {
            'paidAmount': roundedPaid,
            'paymentStatus': nextStatus,
            'payments': remainingPayments.map((e) => e.toMap()).toList(),
          },
          SetOptions(merge: true),
        );
      }
    }

    await batch.commit();
    await logAudit(
      action: voucher.isPaymentIn ? 'DELETE_PAYMENT_IN' : 'DELETE_PAYMENT_OUT',
      entityType: voucher.voucherType,
      entityId: voucher.id,
      summary: 'Reversed & deleted ${voucher.displayVoucherNumber}',
    );
  }

  // -------------------- Business Units & Multi-Channel Expansion --------------------

  Stream<List<BusinessUnitModel>> watchBusinessUnits({bool activeOnly = false}) {
    return _db.collection('business_units').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => BusinessUnitModel.fromMap(d.id, d.data()))
          .where((u) => !u.isDeleted && (!activeOnly || u.active))
          .toList();
      list.sort((a, b) {
        final orderA = BusinessUnitModel.unitTypes.indexOf(a.unitType);
        final orderB = BusinessUnitModel.unitTypes.indexOf(b.unitType);
        if (orderA != orderB) return orderA.compareTo(orderB);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return list;
    });
  }

  Stream<BusinessUnitModel?> watchBusinessUnit(String unitId) {
    final clean = unitId.trim();
    if (clean.isEmpty) return Stream.value(null);
    return _db.collection('business_units').doc(clean).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return BusinessUnitModel.fromMap(doc.id, doc.data()!);
    });
  }

  Stream<List<OrderModel>> watchOrdersForUnit(String unitId) {
    final clean = unitId.trim();
    if (clean.isEmpty) return Stream.value(const []);
    return _db
        .collection('orders')
        .where('unitId', isEqualTo: clean)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => OrderModel.fromMap(d.id, d.data()))
          .where((o) => !o.isDeleted)
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> ensureDefaultBusinessUnitsSeeded() async {
    final snap = await _db.collection('business_units').limit(1).get();
    if (snap.docs.isNotEmpty) return;
    final batch = _db.batch();
    for (final u in BusinessUnitModel.defaultStartupUnits()) {
      batch.set(
        _db.collection('business_units').doc(u.id),
        u.toMap(),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    await logAudit(
      action: 'SEED_BUSINESS_UNITS',
      entityType: 'business_unit',
      summary: 'Initialized default startup units (Main Office & Production Unit)',
    );
  }

  Future<String> saveBusinessUnit(BusinessUnitModel unit) async {
    final docRef = unit.id.trim().isEmpty
        ? _db.collection('business_units').doc()
        : _db.collection('business_units').doc(unit.id.trim());
    final saved = unit.copyWith(id: docRef.id);
    await docRef.set(saved.toMap(), SetOptions(merge: true));
    await logAudit(
      action: unit.id.trim().isEmpty ? 'ADD_BUSINESS_UNIT' : 'EDIT_BUSINESS_UNIT',
      entityType: 'business_unit',
      entityId: docRef.id,
      summary: '${saved.name} (${saved.code}) · ${saved.unitType}',
    );
    return docRef.id;
  }

  Future<void> softDeleteBusinessUnit(String unitId) async {
    final clean = unitId.trim();
    if (clean.isEmpty) return;
    await _db.collection('business_units').doc(clean).set(
      {
        'isDeleted': true,
        'active': false,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
    await logAudit(
      action: 'DELETE_BUSINESS_UNIT',
      entityType: 'business_unit',
      entityId: clean,
      summary: 'Deactivated / deleted business unit $clean',
    );
  }

  Future<OrderModel> approveOutletOrder({
    required OrderModel order,
    required BusinessProfile profile,
    String actorRole = 'owner',
  }) async {
    String resolvedInv = order.invoiceNumber.trim();
    if (resolvedInv.isEmpty && !order.isPromotional) {
      resolvedInv = await allocateNextDocumentNumber(
        VoucherTypeKey.saleInvoice,
        profile,
        date: order.createdAt,
      );
    }
    final nextStatus =
        (order.status == 'New Inquiry' || order.status == 'Address Received')
            ? 'Confirmed'
            : order.status;
    final updated = order.copyWith(
      approvalStatus: 'approved',
      status: nextStatus,
      invoiceNumber: resolvedInv,
    );
    await _db.collection('orders').doc(order.id).set(
      {
        'approvalStatus': 'approved',
        'status': nextStatus,
        if (resolvedInv.isNotEmpty) 'invoiceNumber': resolvedInv,
      },
      SetOptions(merge: true),
    );
    if (order.phone.trim().isNotEmpty) {
      await upsertCustomerFromDetails(
        name: order.customerName,
        phone: order.phone,
        address: order.address,
        pincode: order.pincode,
        district: order.district,
        state: order.placeOfSupply,
        source: 'order',
      );
    }
    await syncOrderFinishedStock(
      orderId: order.id,
      autoDeductEnabled: profile.autoDeductStockOnOrderConfirm,
    );
    await logAudit(
      action: 'APPROVE_OUTLET_ORDER',
      entityType: 'order',
      entityId: order.id,
      role: actorRole,
      summary:
          'Approved ${order.unitName.isNotEmpty ? order.unitName : order.customerName} · ${updated.displayInvoiceNumber} (₹${order.totalAmount.toStringAsFixed(0)})',
    );
    return updated;
  }

  Future<void> rejectOutletOrder({
    required OrderModel order,
    String actorRole = 'owner',
    String reason = '',
  }) async {
    final trimmedReason = reason.trim();
    final updatedNotes = trimmedReason.isEmpty
        ? order.notes
        : (order.notes.trim().isEmpty
            ? 'Rejected: $trimmedReason'
            : '${order.notes.trim()}\nRejected: $trimmedReason');
    await _db.collection('orders').doc(order.id).set(
      {
        'approvalStatus': 'rejected',
        if (trimmedReason.isNotEmpty) 'notes': updatedNotes,
      },
      SetOptions(merge: true),
    );
    await syncOrderFinishedStock(
      orderId: order.id,
      autoDeductEnabled: false,
    );
    await logAudit(
      action: 'REJECT_OUTLET_ORDER',
      entityType: 'order',
      entityId: order.id,
      role: actorRole,
      summary:
          'Rejected outlet order from ${order.unitName.isNotEmpty ? order.unitName : order.customerName}${trimmedReason.isNotEmpty ? " ($trimmedReason)" : ""}',
    );
  }

  // -------------------- Phase 11B: Branch Stock, Transfers & Production Requests --------------------

  Stream<List<StockTransferModel>> watchStockTransfers({String? unitId}) {
    final cleanUnit = unitId?.trim() ?? '';
    return _db
        .collection('stock_transfers')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => StockTransferModel.fromMap(d.id, d.data()))
            .where((t) =>
                !t.isDeleted &&
                (cleanUnit.isEmpty ||
                    t.fromUnitId == cleanUnit ||
                    t.toUnitId == cleanUnit))
            .toList());
  }

  Future<String> saveStockTransfer(StockTransferModel transfer) async {
    final docRef = transfer.id.trim().isEmpty
        ? _db.collection('stock_transfers').doc()
        : _db.collection('stock_transfers').doc(transfer.id.trim());
    final saved = transfer.copyWith(id: docRef.id);
    await docRef.set(saved.toMap(), SetOptions(merge: true));
    return docRef.id;
  }

  Future<void> dispatchStockTransfer({
    required StockTransferModel transfer,
    String actorEmail = '',
    String actorRole = 'owner',
  }) async {
    if (transfer.sourceDeducted) return;
    final fromUnit = transfer.fromUnitId.trim();
    if (fromUnit.isEmpty || transfer.toUnitId.trim().isEmpty) {
      throw StateError('Both source and destination units are required.');
    }

    final transferRef = transfer.id.trim().isEmpty
        ? _db.collection('stock_transfers').doc()
        : _db.collection('stock_transfers').doc(transfer.id.trim());
    final now = DateTime.now();

    final prodIds = transfer.items
        .map((e) => e.productId.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final prodSnapshots = <String, ProductModel>{};
    for (final pid in prodIds) {
      final snap = await _db.collection('products').doc(pid).get();
      if (snap.exists && snap.data() != null) {
        prodSnapshots[pid] = ProductModel.fromMap(snap.id, snap.data()!);
      }
    }

    final writeBatch = _db.batch();
    final updatedProducts = <String, ProductModel>{};

    for (final item in transfer.items) {
      if (item.productId.trim().isEmpty || item.dispatchedQty <= 0) continue;
      final prod = updatedProducts[item.productId] ?? prodSnapshots[item.productId];
      if (prod == null) continue;
      double unitCogs = item.unitCogs;
      final nextPacks = prod.packs.map((pk) {
        if (pk.label.trim().toLowerCase() ==
            item.packLabel.trim().toLowerCase()) {
          if (unitCogs <= 0) unitCogs = pk.unitCogs;
          final nextBranches = Map<String, double>.from(pk.branchStocks);
          final curSource = pk.exactBranchStock(fromUnit);
          nextBranches[fromUnit] =
              ((curSource - item.dispatchedQty) * 100).roundToDouble() / 100.0;
          return pk.copyWith(branchStocks: nextBranches);
        }
        return pk;
      }).toList();
      updatedProducts[prod.id] = prod.copyWith(packs: nextPacks);

      final mvRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: prod.id,
          itemName: prod.name,
          packLabel: item.packLabel,
          direction: 'OUT',
          qty: item.dispatchedQty,
          unit: 'packs',
          unitCost: unitCogs,
          totalValue:
              ((item.dispatchedQty * unitCogs) * 100).roundToDouble() / 100.0,
          sourceType: 'branch_transfer_out',
          sourceId: transferRef.id,
          unitId: fromUnit,
          date: now,
          notes:
              'Transfer ${transfer.transferNumber}: ${transfer.fromUnitName} -> ${transfer.toUnitName}',
        ).toMap(),
      );
    }

    for (final entry in updatedProducts.entries) {
      writeBatch.set(
        _db.collection('products').doc(entry.key),
        {'packs': entry.value.packs.map((e) => e.toMap()).toList()},
        SetOptions(merge: true),
      );
    }

    final dispatched = transfer.copyWith(
      id: transferRef.id,
      status: 'dispatched',
      sourceDeducted: true,
      dispatchedAt: now,
      createdByEmail: transfer.createdByEmail.isNotEmpty
          ? transfer.createdByEmail
          : actorEmail,
    );
    writeBatch.set(transferRef, dispatched.toMap(), SetOptions(merge: true));

    if (transfer.linkedRequestId.trim().isNotEmpty) {
      writeBatch.set(
        _db.collection('production_requests').doc(transfer.linkedRequestId.trim()),
        {
          'status': 'dispatched',
          'linkedTransferId': transferRef.id,
          'updatedAt': Timestamp.fromDate(now),
        },
        SetOptions(merge: true),
      );
    }

    await writeBatch.commit();
    await logAudit(
      action: 'DISPATCH_STOCK_TRANSFER',
      entityType: 'stock_transfer',
      entityId: transferRef.id,
      role: actorRole,
      summary:
          'Dispatched ${transfer.transferNumber} (${transfer.fromUnitName} -> ${transfer.toUnitName}, ${transfer.totalDispatchedQty.toStringAsFixed(0)} units)',
    );
  }

  Future<void> receiveStockTransfer({
    required StockTransferModel transfer,
    required Map<String, double> receivedQuantitiesByKey,
    String receiverEmail = '',
    String actorRole = 'owner',
  }) async {
    if (transfer.destinationCredited) return;
    final toUnit = transfer.toUnitId.trim();
    if (toUnit.isEmpty) return;

    final transferRef = _db.collection('stock_transfers').doc(transfer.id);
    final now = DateTime.now();

    final prodIds = transfer.items
        .map((e) => e.productId.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final prodSnapshots = <String, ProductModel>{};
    for (final pid in prodIds) {
      final snap = await _db.collection('products').doc(pid).get();
      if (snap.exists && snap.data() != null) {
        prodSnapshots[pid] = ProductModel.fromMap(snap.id, snap.data()!);
      }
    }

    final writeBatch = _db.batch();
    final updatedProducts = <String, ProductModel>{};
    final finalizedItems = <StockTransferItem>[];

    for (final item in transfer.items) {
      final key = '${item.productId}__${item.packLabel.trim().toLowerCase()}';
      final recQty =
          (receivedQuantitiesByKey[key] ?? item.dispatchedQty).clamp(0.0, 999999.0);
      finalizedItems.add(item.copyWith(receivedQty: recQty));

      if (item.productId.trim().isEmpty || recQty <= 0) continue;
      final prod = updatedProducts[item.productId] ?? prodSnapshots[item.productId];
      if (prod == null) continue;

      final nextPacks = prod.packs.map((pk) {
        if (pk.label.trim().toLowerCase() ==
            item.packLabel.trim().toLowerCase()) {
          final nextBranches = Map<String, double>.from(pk.branchStocks);
          final curDest = pk.exactBranchStock(toUnit);
          nextBranches[toUnit] =
              ((curDest + recQty) * 100).roundToDouble() / 100.0;
          return pk.copyWith(branchStocks: nextBranches);
        }
        return pk;
      }).toList();
      updatedProducts[prod.id] = prod.copyWith(packs: nextPacks);

      final mvRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: prod.id,
          itemName: prod.name,
          packLabel: item.packLabel,
          direction: 'IN',
          qty: recQty,
          unit: 'packs',
          unitCost: item.unitCogs,
          totalValue: ((recQty * item.unitCogs) * 100).roundToDouble() / 100.0,
          sourceType: 'branch_transfer_in',
          sourceId: transfer.id,
          unitId: toUnit,
          date: now,
          notes:
              'Received ${transfer.transferNumber} at ${transfer.toUnitName}',
        ).toMap(),
      );
    }

    for (final entry in updatedProducts.entries) {
      writeBatch.set(
        _db.collection('products').doc(entry.key),
        {'packs': entry.value.packs.map((e) => e.toMap()).toList()},
        SetOptions(merge: true),
      );
    }

    writeBatch.set(
      transferRef,
      {
        'items': finalizedItems.map((e) => e.toMap()).toList(),
        'status': 'received',
        'destinationCredited': true,
        'receivedAt': Timestamp.fromDate(now),
        'receivedByEmail': receiverEmail.trim(),
      },
      SetOptions(merge: true),
    );

    if (transfer.linkedRequestId.trim().isNotEmpty) {
      writeBatch.set(
        _db.collection('production_requests').doc(transfer.linkedRequestId.trim()),
        {
          'status': 'fulfilled',
          'linkedTransferId': transfer.id,
          'updatedAt': Timestamp.fromDate(now),
        },
        SetOptions(merge: true),
      );
    }

    await writeBatch.commit();
    await logAudit(
      action: 'RECEIVE_STOCK_TRANSFER',
      entityType: 'stock_transfer',
      entityId: transfer.id,
      role: actorRole,
      summary:
          'Received ${transfer.transferNumber} at ${transfer.toUnitName}',
    );
  }

  Future<void> adjustUnitBranchStock({
    required ProductModel product,
    required String packLabel,
    required String unitId,
    required double newQty,
    String notes = '',
  }) async {
    final cleanUnit = unitId.trim();
    if (cleanUnit.isEmpty) return;
    double oldQty = 0;
    double unitCogs = 0;
    final nextPacks = product.packs.map((pk) {
      if (pk.label.trim().toLowerCase() == packLabel.trim().toLowerCase()) {
        oldQty = pk.exactBranchStock(cleanUnit);
        unitCogs = pk.unitCogs;
        final nextBranches = Map<String, double>.from(pk.branchStocks);
        nextBranches[cleanUnit] = (newQty * 100).roundToDouble() / 100.0;
        final nextTotal = nextBranches.isNotEmpty
            ? nextBranches.values.fold<double>(0, (s, v) => s + v)
            : newQty;
        return pk.copyWith(
          branchStocks: nextBranches,
          finishedStock: (nextTotal * 100).roundToDouble() / 100.0,
        );
      }
      return pk;
    }).toList();

    final writeBatch = _db.batch();
    writeBatch.set(
      _db.collection('products').doc(product.id),
      {'packs': nextPacks.map((e) => e.toMap()).toList()},
      SetOptions(merge: true),
    );

    final delta = ((newQty - oldQty) * 100).roundToDouble() / 100.0;
    if (delta.abs() > 0.001) {
      final mvRef = _db.collection('stock_movements').doc();
      writeBatch.set(
        mvRef,
        StockMovementModel(
          id: mvRef.id,
          itemType: 'finished',
          itemId: product.id,
          itemName: product.name,
          packLabel: packLabel,
          direction: delta > 0 ? 'IN' : 'OUT',
          qty: delta.abs(),
          unit: 'packs',
          unitCost: unitCogs,
          totalValue: ((delta.abs() * unitCogs) * 100).roundToDouble() / 100.0,
          sourceType: 'unit_adjustment',
          sourceId: product.id,
          unitId: cleanUnit,
          date: DateTime.now(),
          notes: notes.trim().isEmpty
              ? 'Unit Stock Adjustment ($cleanUnit)'
              : notes.trim(),
        ).toMap(),
      );
    }
    await writeBatch.commit();
  }

  Stream<List<ProductionRequestModel>> watchProductionRequests({String? unitId}) {
    Query<Map<String, dynamic>> query = _db.collection('production_requests');
    final cleanUnit = unitId?.trim() ?? '';
    if (cleanUnit.isNotEmpty) {
      query = query.where('requestingUnitId', isEqualTo: cleanUnit);
    }
    return query.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => ProductionRequestModel.fromMap(d.id, d.data()))
          .where((r) => !r.isDeleted)
          .toList();
      list.sort((a, b) {
        if (a.isUrgent != b.isUrgent) return a.isUrgent ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
      return list;
    });
  }

  Future<String> saveProductionRequest(ProductionRequestModel req) async {
    final docRef = req.id.trim().isEmpty
        ? _db.collection('production_requests').doc()
        : _db.collection('production_requests').doc(req.id.trim());
    final saved = req.copyWith(id: docRef.id, updatedAt: DateTime.now());
    await docRef.set(saved.toMap(), SetOptions(merge: true));
    await logAudit(
      action: req.id.trim().isEmpty
          ? 'CREATE_PRODUCTION_REQUEST'
          : 'UPDATE_PRODUCTION_REQUEST',
      entityType: 'production_request',
      entityId: docRef.id,
      summary:
          '${saved.requestNumber} · ${saved.requestingUnitName} (${saved.totalRequestedUnits.toStringAsFixed(0)} packs)',
    );
    return docRef.id;
  }

  Future<void> updateProductionRequestStatus({
    required String requestId,
    required String status,
    String linkedBatchId = '',
    String linkedTransferId = '',
  }) async {
    await _db.collection('production_requests').doc(requestId).set(
      {
        'status': status,
        if (linkedBatchId.trim().isNotEmpty)
          'linkedBatchId': linkedBatchId.trim(),
        if (linkedTransferId.trim().isNotEmpty)
          'linkedTransferId': linkedTransferId.trim(),
        'updatedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  // -------------------- Phase 11D: Dynamic UPI Verification --------------------

  Future<void> verifyOrderUpiPayment({
    required OrderModel order,
    required String utrNumber,
    required String verificationMethod, // 'utr_verified' | 'gateway_verified' | 'pending'
    String? upiRefId,
    bool markOrderPaid = true,
    double? paidAmount,
    String? accountId,
  }) async {
    final now = DateTime.now();
    final cleanUtr = utrNumber.trim().toUpperCase();
    final effectivePaid = markOrderPaid
        ? (paidAmount ?? order.totalAmount).clamp(0.0, order.totalAmount)
        : order.paidAmount;
    final nextPayStatus = markOrderPaid
        ? (effectivePaid >= order.totalAmount - 0.01
            ? 'Paid'
            : (effectivePaid > 0 ? 'Partial' : order.paymentStatus))
        : order.paymentStatus;
    final updated = order.copyWith(
      paymentStatus: nextPayStatus,
      paymentMode: markOrderPaid ? 'UPI / Online' : order.paymentMode,
      paidAmount: effectivePaid,
      paidAt: markOrderPaid ? (order.paidAt ?? now) : order.paidAt,
      upiRefId: (upiRefId != null && upiRefId.trim().isNotEmpty)
          ? upiRefId.trim()
          : order.upiRefId,
      upiTransactionUtr: cleanUtr.isNotEmpty ? cleanUtr : order.upiTransactionUtr,
      upiVerificationStatus: verificationMethod,
      upiVerifiedAt: markOrderPaid ? now : order.upiVerifiedAt,
    );
    await _db.collection('orders').doc(order.id).set(
      updated.toMap(),
      SetOptions(merge: true),
    );
    await logAudit(
      action: markOrderPaid ? 'VERIFY_UPI_PAYMENT' : 'SAVE_UPI_REF',
      entityType: 'order',
      entityId: order.id,
      summary:
          'UPI (${order.displayInvoiceNumber}) ₹${effectivePaid.toStringAsFixed(0)} · Ref: ${updated.upiRefId} · UTR: $cleanUtr ($verificationMethod)',
    );
  }

  // -------------------- Phase 11D: Delivery Routes & Salesman Commissions --------------------

  Stream<List<DeliveryRouteModel>> watchDeliveryRoutes() {
    return _db.collection('delivery_routes').snapshots().map((snap) {
      final list = snap.docs
          .map((d) => DeliveryRouteModel.fromMap(d.id, d.data()))
          .where((r) => !r.isDeleted)
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Future<String> saveDeliveryRoute(DeliveryRouteModel route) async {
    final docRef = route.id.trim().isEmpty
        ? _db.collection('delivery_routes').doc()
        : _db.collection('delivery_routes').doc(route.id.trim());
    final saved = route.copyWith(id: docRef.id);
    await docRef.set(saved.toMap(), SetOptions(merge: true));
    await logAudit(
      action: route.id.trim().isEmpty ? 'ADD_DELIVERY_ROUTE' : 'EDIT_DELIVERY_ROUTE',
      entityType: 'delivery_route',
      entityId: docRef.id,
      summary: '${saved.name} (${saved.dayOfWeek}) · ${saved.assignedStaffName}',
    );
    return docRef.id;
  }

  Future<void> softDeleteDeliveryRoute(String routeId) async {
    await _db.collection('delivery_routes').doc(routeId).set(
      {
        'isDeleted': true,
        'active': false,
        'deletedAt': Timestamp.fromDate(DateTime.now()),
      },
      SetOptions(merge: true),
    );
  }

  Stream<List<RouteCollectionEntry>> watchRouteCollections() {
    return _db
        .collection('route_collections')
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => RouteCollectionEntry.fromMap(d.id, d.data()))
            .where((c) => !c.isDeleted)
            .toList());
  }

  Future<String> saveRouteCollection(RouteCollectionEntry entry) async {
    final docRef = entry.id.trim().isEmpty
        ? _db.collection('route_collections').doc()
        : _db.collection('route_collections').doc(entry.id.trim());
    final saved = entry.copyWith(id: docRef.id);
    await docRef.set(saved.toMap(), SetOptions(merge: true));

    if (saved.orderId.trim().isNotEmpty && saved.totalCollected > 0) {
      final orderSnap =
          await _db.collection('orders').doc(saved.orderId.trim()).get();
      if (orderSnap.exists && orderSnap.data() != null) {
        final o = OrderModel.fromMap(orderSnap.id, orderSnap.data()!);
        final newPaid = (o.paidAmount + saved.totalCollected)
            .clamp(0.0, o.totalAmount);
        final nextStatus = newPaid >= o.totalAmount - 0.01
            ? 'Paid'
            : (newPaid > 0 ? 'Partial' : o.paymentStatus);
        await _db.collection('orders').doc(o.id).set(
          {
            'paidAmount': newPaid,
            'paymentStatus': nextStatus,
            'paidAt': Timestamp.fromDate(saved.date),
            if (saved.collectedUpi > 0 && saved.upiUtrRef.isNotEmpty)
              'upiTransactionUtr': saved.upiUtrRef,
            if (saved.collectedUpi > 0 && saved.upiUtrRef.isNotEmpty)
              'upiVerificationStatus': 'utr_verified',
            if (saved.routeId.isNotEmpty) 'routeId': saved.routeId,
            if (saved.routeName.isNotEmpty) 'routeName': saved.routeName,
            if (saved.staffId.isNotEmpty) 'salesmanId': saved.staffId,
            if (saved.staffName.isNotEmpty) 'salesmanName': saved.staffName,
          },
          SetOptions(merge: true),
        );
      }
    }

    await logAudit(
      action: 'RECORD_ROUTE_COLLECTION',
      entityType: 'route_collection',
      entityId: docRef.id,
      summary:
          '${saved.routeName} · ${saved.customerName} ₹${saved.totalCollected.toStringAsFixed(0)}',
    );
    return docRef.id;
  }

  Future<void> settleRouteCashHandover({
    required List<RouteCollectionEntry> entries,
    required String targetAccountId,
    required String routeName,
    required String staffName,
  }) async {
    final unsettled = entries
        .where((e) => !e.handoverSettled && e.collectedCash > 0)
        .toList();
    if (unsettled.isEmpty) return;
    final totalCash = unsettled.fold<double>(0, (s, e) => s + e.collectedCash);
    final now = DateTime.now();
    final batch = _db.batch();
    for (final e in unsettled) {
      batch.set(
        _db.collection('route_collections').doc(e.id),
        {
          'handoverSettled': true,
          'handoverAccountId': targetAccountId,
          'handoverAt': Timestamp.fromDate(now),
        },
        SetOptions(merge: true),
      );
    }
    final ledgerRef = _db.collection('ledger_entries').doc();
    batch.set(
      ledgerRef,
      LedgerEntry(
        id: ledgerRef.id,
        type: 'income',
        category: 'Route Cash Handover',
        title: 'Route Handover: $routeName ($staffName)',
        amount: totalCash,
        accountId: targetAccountId,
        paymentMode: 'Cash',
        date: now,
        notes: '${unsettled.length} stop collections settled',
        createdAt: now,
      ).toMap(),
    );
    await batch.commit();
    await logAudit(
      action: 'SETTLE_ROUTE_HANDOVER',
      entityType: 'route_collection',
      summary:
          '$routeName ($staffName) handed over ₹${totalCash.toStringAsFixed(0)} cash',
    );
  }

  Future<void> postCommissionToPayroll({
    required StaffModel staff,
    required String monthKey,
    required double commissionAmount,
  }) async {
    final runId = '${monthKey}_${staff.id}';
    final runRef = _db.collection('payroll_runs').doc(runId);
    final snap = await runRef.get();
    final now = DateTime.now();
    if (snap.exists && snap.data() != null) {
      final existing = PayrollRunModel.fromMap(snap.id, snap.data()!);
      final nextNet = (existing.baseSalary +
              commissionAmount -
              existing.deductions -
              existing.advanceDeducted)
          .clamp(0.0, 99999999.0);
      await runRef.set(
        existing
            .copyWith(
              overtimeBonus: commissionAmount,
              netPayable: nextNet,
            )
            .toMap(),
        SetOptions(merge: true),
      );
    } else {
      final nextNet = staff.baseSalary + commissionAmount;
      await runRef.set(
        PayrollRunModel(
          id: runId,
          monthKey: monthKey,
          staffId: staff.id,
          staffName: staff.name,
          staffRole: staff.role,
          baseSalary: staff.baseSalary,
          overtimeBonus: commissionAmount,
          deductions: 0,
          advanceDeducted: 0,
          netPayable: nextNet,
          status: 'draft',
          notes: 'Auto-posted route sales commission',
          createdAt: now,
        ).toMap(),
        SetOptions(merge: true),
      );
    }
    await logAudit(
      action: 'POST_COMMISSION_PAYROLL',
      entityType: 'payroll_run',
      entityId: runId,
      summary:
          'Posted ₹${commissionAmount.toStringAsFixed(0)} commission for ${staff.name} ($monthKey)',
    );
  }
}

class BackupRestorePreview {
  final String exportedAt;
  final int schemaVersion;
  final Map<String, int> collectionCounts;
  final Map<String, List<Map<String, dynamic>>> parsedCollections;
  final int totalDocs;

  const BackupRestorePreview({
    required this.exportedAt,
    required this.schemaVersion,
    required this.collectionCounts,
    required this.parsedCollections,
    required this.totalDocs,
  });
}
