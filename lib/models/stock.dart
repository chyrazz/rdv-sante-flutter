import '../core/json_util.dart';
import 'medication.dart';

class StockBatch {
  const StockBatch({required this.batchNumber, required this.quantity, this.expiresAt});
  final String batchNumber;
  final int quantity;
  final String? expiresAt;

  factory StockBatch.fromJson(Map<String, dynamic> j) => StockBatch(
        batchNumber: asStr(j['batchNumber']),
        quantity: asInt(j['quantity']),
        expiresAt: j['expiresAt'] == null ? null : asStr(j['expiresAt']),
      );
}

class StockItem {
  const StockItem({
    required this.id,
    required this.medicationId,
    required this.medication,
    required this.quantity,
    required this.lowStockThreshold,
    required this.unit,
    required this.location,
    required this.batches,
    required this.status,
    required this.expirationStatus,
    this.nearestExpiration,
  });

  final String id, medicationId, unit, location;
  final Medication medication;
  final int quantity, lowStockThreshold;
  final List<StockBatch> batches;

  /// IN_STOCK | LOW_STOCK | OUT_OF_STOCK
  final String status;

  /// OK | EXPIRING_SOON | EXPIRED
  final String expirationStatus;
  final String? nearestExpiration;

  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
        id: asStr(j['id']),
        medicationId: asStr(j['medicationId']),
        medication: Medication.fromJson(asMap(j['medication'])),
        quantity: asInt(j['quantity']),
        lowStockThreshold: asInt(j['lowStockThreshold'], 5),
        unit: asStr(j['unit'], 'boîte'),
        location: asStr(j['location']),
        batches: asList(j['batches'], StockBatch.fromJson),
        status: asStr(j['status'], 'IN_STOCK'),
        expirationStatus: asStr(j['expirationStatus'], 'OK'),
        nearestExpiration:
            j['nearestExpiration'] == null ? null : asStr(j['nearestExpiration']),
      );
}

class StockKpis {
  const StockKpis({
    this.totalItems = 0,
    this.totalQuantity = 0,
    this.lowStockCount = 0,
    this.outOfStockCount = 0,
    this.expiringCount = 0,
    this.expiredCount = 0,
  });
  final int totalItems, totalQuantity, lowStockCount, outOfStockCount;
  final int expiringCount, expiredCount;

  factory StockKpis.fromJson(Map<String, dynamic> j) => StockKpis(
        totalItems: asInt(j['totalItems']),
        totalQuantity: asInt(j['totalQuantity']),
        lowStockCount: asInt(j['lowStockCount']),
        outOfStockCount: asInt(j['outOfStockCount']),
        expiringCount: asInt(j['expiringCount']),
        expiredCount: asInt(j['expiredCount']),
      );
}

class StockOverview {
  const StockOverview(this.items, this.kpis);
  final List<StockItem> items;
  final StockKpis kpis;
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.type,
    required this.quantity,
    required this.batchNumber,
    required this.reason,
    required this.createdAt,
  });
  final String id, type, batchNumber, reason, createdAt;
  final int quantity;

  factory StockMovement.fromJson(Map<String, dynamic> j) => StockMovement(
        id: asStr(j['id']),
        type: asStr(j['type']),
        quantity: asInt(j['quantity']),
        batchNumber: asStr(j['batchNumber']),
        reason: asStr(j['reason']),
        createdAt: asStr(j['createdAt']),
      );
}

class AssistantReply {
  const AssistantReply(this.reply, this.suggestions);
  final String reply;
  final List<String> suggestions;
}
