import 'package:cloud_firestore/cloud_firestore.dart';

DateTime _expParseDt(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
  return DateTime.now();
}

DateTime? _expParseOptDt(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v);
  return null;
}

double _expR2(double v) => (v * 100).roundToDouble() / 100.0;

class StockTransferItem {
  final String productId;
  final String productName;
  final String packLabel;
  final double dispatchedQty;
  final double receivedQty;
  final double unitCogs;

  const StockTransferItem({
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.dispatchedQty,
    this.receivedQty = 0,
    this.unitCogs = 0,
  });

  double get shortageQty =>
      dispatchedQty > receivedQty ? _expR2(dispatchedQty - receivedQty) : 0.0;

  double get stockValue => _expR2(dispatchedQty * unitCogs);

  StockTransferItem copyWith({
    String? productId,
    String? productName,
    String? packLabel,
    double? dispatchedQty,
    double? receivedQty,
    double? unitCogs,
  }) {
    return StockTransferItem(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      packLabel: packLabel ?? this.packLabel,
      dispatchedQty: dispatchedQty ?? this.dispatchedQty,
      receivedQty: receivedQty ?? this.receivedQty,
      unitCogs: unitCogs ?? this.unitCogs,
    );
  }

  factory StockTransferItem.fromMap(Map<String, dynamic> map) {
    return StockTransferItem(
      productId: (map['productId'] ?? '') as String,
      productName: (map['productName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      dispatchedQty: ((map['dispatchedQty'] ?? 0) as num).toDouble(),
      receivedQty: ((map['receivedQty'] ?? 0) as num).toDouble(),
      unitCogs: ((map['unitCogs'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'packLabel': packLabel,
        'dispatchedQty': dispatchedQty,
        'receivedQty': receivedQty,
        'unitCogs': unitCogs,
      };
}

class StockTransferModel {
  static const List<String> statuses = [
    'draft',
    'dispatched',
    'in_transit',
    'received',
    'cancelled',
  ];

  final String id;
  final String transferNumber;
  final String fromUnitId;
  final String fromUnitName;
  final String toUnitId;
  final String toUnitName;
  final List<StockTransferItem> items;
  final String status;
  final String vehicleOrCourier;
  final String driverName;
  final String notes;
  final String linkedRequestId;
  final String createdByEmail;
  final String receivedByEmail;
  final bool sourceDeducted;
  final bool destinationCredited;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? dispatchedAt;
  final DateTime? receivedAt;
  final DateTime? deletedAt;

  const StockTransferModel({
    required this.id,
    required this.transferNumber,
    required this.fromUnitId,
    required this.fromUnitName,
    required this.toUnitId,
    required this.toUnitName,
    required this.items,
    this.status = 'draft',
    this.vehicleOrCourier = '',
    this.driverName = '',
    this.notes = '',
    this.linkedRequestId = '',
    this.createdByEmail = '',
    this.receivedByEmail = '',
    this.sourceDeducted = false,
    this.destinationCredited = false,
    this.isDeleted = false,
    required this.createdAt,
    this.dispatchedAt,
    this.receivedAt,
    this.deletedAt,
  });

  double get totalDispatchedQty =>
      _expR2(items.fold<double>(0, (s, i) => s + i.dispatchedQty));

  double get totalReceivedQty =>
      _expR2(items.fold<double>(0, (s, i) => s + i.receivedQty));

  double get totalStockValue =>
      _expR2(items.fold<double>(0, (s, i) => s + i.stockValue));

  bool get isInTransit => status == 'dispatched' || status == 'in_transit';

  StockTransferModel copyWith({
    String? id,
    String? transferNumber,
    String? fromUnitId,
    String? fromUnitName,
    String? toUnitId,
    String? toUnitName,
    List<StockTransferItem>? items,
    String? status,
    String? vehicleOrCourier,
    String? driverName,
    String? notes,
    String? linkedRequestId,
    String? createdByEmail,
    String? receivedByEmail,
    bool? sourceDeducted,
    bool? destinationCredited,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? dispatchedAt,
    DateTime? receivedAt,
    DateTime? deletedAt,
  }) {
    return StockTransferModel(
      id: id ?? this.id,
      transferNumber: transferNumber ?? this.transferNumber,
      fromUnitId: fromUnitId ?? this.fromUnitId,
      fromUnitName: fromUnitName ?? this.fromUnitName,
      toUnitId: toUnitId ?? this.toUnitId,
      toUnitName: toUnitName ?? this.toUnitName,
      items: items ?? this.items,
      status: status ?? this.status,
      vehicleOrCourier: vehicleOrCourier ?? this.vehicleOrCourier,
      driverName: driverName ?? this.driverName,
      notes: notes ?? this.notes,
      linkedRequestId: linkedRequestId ?? this.linkedRequestId,
      createdByEmail: createdByEmail ?? this.createdByEmail,
      receivedByEmail: receivedByEmail ?? this.receivedByEmail,
      sourceDeducted: sourceDeducted ?? this.sourceDeducted,
      destinationCredited: destinationCredited ?? this.destinationCredited,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      dispatchedAt: dispatchedAt ?? this.dispatchedAt,
      receivedAt: receivedAt ?? this.receivedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory StockTransferModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    final rawStatus = ((map['status'] ?? 'draft') as String).trim().toLowerCase();
    return StockTransferModel(
      id: id,
      transferNumber: (map['transferNumber'] ?? '') as String,
      fromUnitId: (map['fromUnitId'] ?? '') as String,
      fromUnitName: (map['fromUnitName'] ?? '') as String,
      toUnitId: (map['toUnitId'] ?? '') as String,
      toUnitName: (map['toUnitName'] ?? '') as String,
      items: rawItems
          .map((e) =>
              StockTransferItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      status: statuses.contains(rawStatus) ? rawStatus : 'draft',
      vehicleOrCourier: (map['vehicleOrCourier'] ?? '') as String,
      driverName: (map['driverName'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      linkedRequestId: (map['linkedRequestId'] ?? '') as String,
      createdByEmail: (map['createdByEmail'] ?? '') as String,
      receivedByEmail: (map['receivedByEmail'] ?? '') as String,
      sourceDeducted: (map['sourceDeducted'] ?? false) as bool,
      destinationCredited: (map['destinationCredited'] ?? false) as bool,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _expParseDt(map['createdAt']),
      dispatchedAt: _expParseOptDt(map['dispatchedAt']),
      receivedAt: _expParseOptDt(map['receivedAt']),
      deletedAt: _expParseOptDt(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'transferNumber': transferNumber,
        'fromUnitId': fromUnitId,
        'fromUnitName': fromUnitName,
        'toUnitId': toUnitId,
        'toUnitName': toUnitName,
        'items': items.map((e) => e.toMap()).toList(),
        'status': status,
        'vehicleOrCourier': vehicleOrCourier,
        'driverName': driverName,
        'notes': notes,
        'linkedRequestId': linkedRequestId,
        'createdByEmail': createdByEmail,
        'receivedByEmail': receivedByEmail,
        'sourceDeducted': sourceDeducted,
        'destinationCredited': destinationCredited,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'dispatchedAt':
            dispatchedAt != null ? Timestamp.fromDate(dispatchedAt!) : null,
        'receivedAt':
            receivedAt != null ? Timestamp.fromDate(receivedAt!) : null,
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class ProductionRequestItem {
  final String productId;
  final String productName;
  final String packLabel;
  final double requestedQty;
  final double approvedQty;

  const ProductionRequestItem({
    required this.productId,
    required this.productName,
    required this.packLabel,
    required this.requestedQty,
    this.approvedQty = 0,
  });

  double get effectiveQty => approvedQty > 0 ? approvedQty : requestedQty;

  ProductionRequestItem copyWith({
    String? productId,
    String? productName,
    String? packLabel,
    double? requestedQty,
    double? approvedQty,
  }) {
    return ProductionRequestItem(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      packLabel: packLabel ?? this.packLabel,
      requestedQty: requestedQty ?? this.requestedQty,
      approvedQty: approvedQty ?? this.approvedQty,
    );
  }

  factory ProductionRequestItem.fromMap(Map<String, dynamic> map) {
    return ProductionRequestItem(
      productId: (map['productId'] ?? '') as String,
      productName: (map['productName'] ?? '') as String,
      packLabel: (map['packLabel'] ?? '') as String,
      requestedQty: ((map['requestedQty'] ?? 0) as num).toDouble(),
      approvedQty: ((map['approvedQty'] ?? 0) as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'productName': productName,
        'packLabel': packLabel,
        'requestedQty': requestedQty,
        'approvedQty': approvedQty,
      };
}

class ProductionRequestModel {
  static const List<String> statuses = [
    'pending',
    'scheduled',
    'in_production',
    'dispatched',
    'fulfilled',
    'rejected',
  ];

  final String id;
  final String requestNumber;
  final String requestingUnitId;
  final String requestingUnitName;
  final String channelType;
  final List<ProductionRequestItem> items;
  final String urgency; // 'normal' | 'urgent'
  final DateTime? neededByDate;
  final String status;
  final String linkedBatchId;
  final String linkedTransferId;
  final String notes;
  final String requestedByEmail;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const ProductionRequestModel({
    required this.id,
    required this.requestNumber,
    required this.requestingUnitId,
    required this.requestingUnitName,
    this.channelType = 'retail',
    required this.items,
    this.urgency = 'normal',
    this.neededByDate,
    this.status = 'pending',
    this.linkedBatchId = '',
    this.linkedTransferId = '',
    this.notes = '',
    this.requestedByEmail = '',
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  double get totalRequestedUnits =>
      _expR2(items.fold<double>(0, (s, i) => s + i.effectiveQty));

  bool get isUrgent => urgency == 'urgent';
  bool get isOpen =>
      status == 'pending' ||
      status == 'scheduled' ||
      status == 'in_production' ||
      status == 'dispatched';

  ProductionRequestModel copyWith({
    String? id,
    String? requestNumber,
    String? requestingUnitId,
    String? requestingUnitName,
    String? channelType,
    List<ProductionRequestItem>? items,
    String? urgency,
    DateTime? neededByDate,
    String? status,
    String? linkedBatchId,
    String? linkedTransferId,
    String? notes,
    String? requestedByEmail,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return ProductionRequestModel(
      id: id ?? this.id,
      requestNumber: requestNumber ?? this.requestNumber,
      requestingUnitId: requestingUnitId ?? this.requestingUnitId,
      requestingUnitName: requestingUnitName ?? this.requestingUnitName,
      channelType: channelType ?? this.channelType,
      items: items ?? this.items,
      urgency: urgency ?? this.urgency,
      neededByDate: neededByDate ?? this.neededByDate,
      status: status ?? this.status,
      linkedBatchId: linkedBatchId ?? this.linkedBatchId,
      linkedTransferId: linkedTransferId ?? this.linkedTransferId,
      notes: notes ?? this.notes,
      requestedByEmail: requestedByEmail ?? this.requestedByEmail,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory ProductionRequestModel.fromMap(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? []);
    final rawStatus = ((map['status'] ?? 'pending') as String).trim().toLowerCase();
    return ProductionRequestModel(
      id: id,
      requestNumber: (map['requestNumber'] ?? '') as String,
      requestingUnitId: (map['requestingUnitId'] ?? '') as String,
      requestingUnitName: (map['requestingUnitName'] ?? '') as String,
      channelType: (map['channelType'] ?? 'retail') as String,
      items: rawItems
          .map((e) => ProductionRequestItem.fromMap(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
      urgency: (map['urgency'] ?? 'normal') as String,
      neededByDate: _expParseOptDt(map['neededByDate']),
      status: statuses.contains(rawStatus) ? rawStatus : 'pending',
      linkedBatchId: (map['linkedBatchId'] ?? '') as String,
      linkedTransferId: (map['linkedTransferId'] ?? '') as String,
      notes: (map['notes'] ?? '') as String,
      requestedByEmail: (map['requestedByEmail'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _expParseDt(map['createdAt']),
      updatedAt: _expParseDt(map['updatedAt']),
      deletedAt: _expParseOptDt(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'requestNumber': requestNumber,
        'requestingUnitId': requestingUnitId,
        'requestingUnitName': requestingUnitName,
        'channelType': channelType,
        'items': items.map((e) => e.toMap()).toList(),
        'urgency': urgency,
        'neededByDate':
            neededByDate != null ? Timestamp.fromDate(neededByDate!) : null,
        'status': status,
        'linkedBatchId': linkedBatchId,
        'linkedTransferId': linkedTransferId,
        'notes': notes,
        'requestedByEmail': requestedByEmail,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': Timestamp.fromDate(updatedAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class DeliveryRouteModel {
  static const List<String> scheduleDays = [
    'Daily',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  final String id;
  final String name;
  final String code;
  final String dayOfWeek;
  final String assignedStaffId;
  final String assignedStaffName;
  final String assignedStaffEmail;
  final String assignedUnitId;
  final String assignedUnitName;
  final List<String> customerIds;
  final double commissionPercent;
  final double perPackBonus;
  final bool active;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const DeliveryRouteModel({
    required this.id,
    required this.name,
    this.code = '',
    this.dayOfWeek = 'Daily',
    this.assignedStaffId = '',
    this.assignedStaffName = '',
    this.assignedStaffEmail = '',
    this.assignedUnitId = '',
    this.assignedUnitName = '',
    this.customerIds = const [],
    this.commissionPercent = 2.0,
    this.perPackBonus = 0,
    this.active = true,
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
    this.deletedAt,
  });

  DeliveryRouteModel copyWith({
    String? id,
    String? name,
    String? code,
    String? dayOfWeek,
    String? assignedStaffId,
    String? assignedStaffName,
    String? assignedStaffEmail,
    String? assignedUnitId,
    String? assignedUnitName,
    List<String>? customerIds,
    double? commissionPercent,
    double? perPackBonus,
    bool? active,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? deletedAt,
  }) {
    return DeliveryRouteModel(
      id: id ?? this.id,
      name: name ?? this.name,
      code: code ?? this.code,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      assignedStaffId: assignedStaffId ?? this.assignedStaffId,
      assignedStaffName: assignedStaffName ?? this.assignedStaffName,
      assignedStaffEmail: assignedStaffEmail ?? this.assignedStaffEmail,
      assignedUnitId: assignedUnitId ?? this.assignedUnitId,
      assignedUnitName: assignedUnitName ?? this.assignedUnitName,
      customerIds: customerIds ?? this.customerIds,
      commissionPercent: commissionPercent ?? this.commissionPercent,
      perPackBonus: perPackBonus ?? this.perPackBonus,
      active: active ?? this.active,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory DeliveryRouteModel.fromMap(String id, Map<String, dynamic> map) {
    final rawCust = (map['customerIds'] as List<dynamic>? ?? []);
    return DeliveryRouteModel(
      id: id,
      name: (map['name'] ?? '') as String,
      code: (map['code'] ?? '') as String,
      dayOfWeek: (map['dayOfWeek'] ?? 'Daily') as String,
      assignedStaffId: (map['assignedStaffId'] ?? '') as String,
      assignedStaffName: (map['assignedStaffName'] ?? '') as String,
      assignedStaffEmail: (map['assignedStaffEmail'] ?? '') as String,
      assignedUnitId: (map['assignedUnitId'] ?? '') as String,
      assignedUnitName: (map['assignedUnitName'] ?? '') as String,
      customerIds: rawCust.map((e) => e.toString()).toList(),
      commissionPercent: ((map['commissionPercent'] ?? 2.0) as num).toDouble(),
      perPackBonus: ((map['perPackBonus'] ?? 0) as num).toDouble(),
      active: map['active'] is bool ? map['active'] as bool : true,
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _expParseDt(map['createdAt']),
      deletedAt: _expParseOptDt(map['deletedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'code': code,
        'dayOfWeek': dayOfWeek,
        'assignedStaffId': assignedStaffId,
        'assignedStaffName': assignedStaffName,
        'assignedStaffEmail': assignedStaffEmail,
        'assignedUnitId': assignedUnitId,
        'assignedUnitName': assignedUnitName,
        'customerIds': customerIds,
        'commissionPercent': commissionPercent,
        'perPackBonus': perPackBonus,
        'active': active,
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
        'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      };
}

class RouteCollectionEntry {
  final String id;
  final String routeId;
  final String routeName;
  final String staffId;
  final String staffName;
  final String staffEmail;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String orderId;
  final String invoiceNumber;
  final double collectedCash;
  final double collectedUpi;
  final double collectedCheque;
  final String upiUtrRef;
  final int packsSold;
  final double commissionEarned;
  final bool handoverSettled;
  final String handoverAccountId;
  final DateTime? handoverAt;
  final DateTime date;
  final String notes;
  final bool isDeleted;
  final DateTime createdAt;

  const RouteCollectionEntry({
    required this.id,
    required this.routeId,
    required this.routeName,
    this.staffId = '',
    this.staffName = '',
    this.staffEmail = '',
    this.customerId = '',
    required this.customerName,
    this.customerPhone = '',
    this.orderId = '',
    this.invoiceNumber = '',
    this.collectedCash = 0,
    this.collectedUpi = 0,
    this.collectedCheque = 0,
    this.upiUtrRef = '',
    this.packsSold = 0,
    this.commissionEarned = 0,
    this.handoverSettled = false,
    this.handoverAccountId = '',
    this.handoverAt,
    required this.date,
    this.notes = '',
    this.isDeleted = false,
    required this.createdAt,
  });

  double get totalCollected =>
      _expR2(collectedCash + collectedUpi + collectedCheque);

  RouteCollectionEntry copyWith({
    String? id,
    String? routeId,
    String? routeName,
    String? staffId,
    String? staffName,
    String? staffEmail,
    String? customerId,
    String? customerName,
    String? customerPhone,
    String? orderId,
    String? invoiceNumber,
    double? collectedCash,
    double? collectedUpi,
    double? collectedCheque,
    String? upiUtrRef,
    int? packsSold,
    double? commissionEarned,
    bool? handoverSettled,
    String? handoverAccountId,
    DateTime? handoverAt,
    DateTime? date,
    String? notes,
    bool? isDeleted,
    DateTime? createdAt,
  }) {
    return RouteCollectionEntry(
      id: id ?? this.id,
      routeId: routeId ?? this.routeId,
      routeName: routeName ?? this.routeName,
      staffId: staffId ?? this.staffId,
      staffName: staffName ?? this.staffName,
      staffEmail: staffEmail ?? this.staffEmail,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      orderId: orderId ?? this.orderId,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      collectedCash: collectedCash ?? this.collectedCash,
      collectedUpi: collectedUpi ?? this.collectedUpi,
      collectedCheque: collectedCheque ?? this.collectedCheque,
      upiUtrRef: upiUtrRef ?? this.upiUtrRef,
      packsSold: packsSold ?? this.packsSold,
      commissionEarned: commissionEarned ?? this.commissionEarned,
      handoverSettled: handoverSettled ?? this.handoverSettled,
      handoverAccountId: handoverAccountId ?? this.handoverAccountId,
      handoverAt: handoverAt ?? this.handoverAt,
      date: date ?? this.date,
      notes: notes ?? this.notes,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory RouteCollectionEntry.fromMap(String id, Map<String, dynamic> map) {
    return RouteCollectionEntry(
      id: id,
      routeId: (map['routeId'] ?? '') as String,
      routeName: (map['routeName'] ?? '') as String,
      staffId: (map['staffId'] ?? '') as String,
      staffName: (map['staffName'] ?? '') as String,
      staffEmail: (map['staffEmail'] ?? '') as String,
      customerId: (map['customerId'] ?? '') as String,
      customerName: (map['customerName'] ?? '') as String,
      customerPhone: (map['customerPhone'] ?? '') as String,
      orderId: (map['orderId'] ?? '') as String,
      invoiceNumber: (map['invoiceNumber'] ?? '') as String,
      collectedCash: ((map['collectedCash'] ?? 0) as num).toDouble(),
      collectedUpi: ((map['collectedUpi'] ?? 0) as num).toDouble(),
      collectedCheque: ((map['collectedCheque'] ?? 0) as num).toDouble(),
      upiUtrRef: (map['upiUtrRef'] ?? '') as String,
      packsSold: (map['packsSold'] ?? 0) as int,
      commissionEarned: ((map['commissionEarned'] ?? 0) as num).toDouble(),
      handoverSettled: (map['handoverSettled'] ?? false) as bool,
      handoverAccountId: (map['handoverAccountId'] ?? '') as String,
      handoverAt: _expParseOptDt(map['handoverAt']),
      date: _expParseDt(map['date']),
      notes: (map['notes'] ?? '') as String,
      isDeleted: (map['isDeleted'] ?? false) as bool,
      createdAt: _expParseDt(map['createdAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'routeId': routeId,
        'routeName': routeName,
        'staffId': staffId,
        'staffName': staffName,
        'staffEmail': staffEmail,
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'orderId': orderId,
        'invoiceNumber': invoiceNumber,
        'collectedCash': collectedCash,
        'collectedUpi': collectedUpi,
        'collectedCheque': collectedCheque,
        'upiUtrRef': upiUtrRef,
        'packsSold': packsSold,
        'commissionEarned': commissionEarned,
        'handoverSettled': handoverSettled,
        'handoverAccountId': handoverAccountId,
        'handoverAt': handoverAt != null ? Timestamp.fromDate(handoverAt!) : null,
        'date': Timestamp.fromDate(date),
        'notes': notes,
        'isDeleted': isDeleted,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}

class CommissionCalculationHelper {
  static double computeEntryCommission({
    required double netCollectedAmount,
    required int packsSold,
    required double commissionPercent,
    required double perPackBonus,
  }) {
    if (netCollectedAmount <= 0 && packsSold <= 0) return 0;
    final pctPart = (netCollectedAmount.clamp(0, double.infinity) *
            commissionPercent.clamp(0, 100)) /
        100.0;
    final packPart = packsSold.clamp(0, 1000000) * perPackBonus.clamp(0, 10000);
    return _expR2(pctPart + packPart);
  }
}
