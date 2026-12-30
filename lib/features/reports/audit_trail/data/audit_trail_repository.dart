import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/features/expenses/data/expenses_repository.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/data/sales_repository.dart';
import 'package:hustle_pos/features/reports/audit_trail/domain/audit_trail_entry.dart';

/// Loads a unified chronological audit trail across sales, expenses, and
/// stock movements.
abstract interface class AuditTrailRepository {
  Future<List<AuditTrailEntry>> loadAuditTrail({int limit = 100});
}

/// SQLite-backed [AuditTrailRepository].
class SqliteAuditTrailRepository implements AuditTrailRepository {
  SqliteAuditTrailRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;

  @override
  Future<List<AuditTrailEntry>> loadAuditTrail({int limit = 100}) async {
    final db = await _database.database;
    final entries = <AuditTrailEntry>[];

    final saleRows = await db.query(
      DatabaseTables.sales,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    for (final row in saleRows) {
      final receipt = row['receipt_number'] as String? ?? 'Sale';
      final method = row['payment_method'] as String? ?? 'cash';
      final currency = row['currency_code'] as String? ?? 'USD';
      final totalUsd = (row['total_usd'] as num).toDouble();
      final totalZig = (row['total_zig'] as num).toDouble();
      final changeLeft = (row['change_left'] as num?)?.toDouble() ?? 0;
      final contact = row['customer_contact'] as String?;

      final leftNote = changeLeft > 0.005
          ? ' • Change left: ${currency == 'USD' ? '\$${changeLeft.toStringAsFixed(2)}' : 'ZiG ${changeLeft.toStringAsFixed(0)}'}${contact != null ? ' ($contact)' : ''}'
          : '';

      entries.add(
        AuditTrailEntry(
          id: 'sale-${row['id']}',
          type: AuditEventType.sale,
          title: 'Sale $receipt',
          subtitle: '${_formatMethod(method)}$leftNote',
          valueLabel: currency == 'USD'
              ? '+\$${totalUsd.toStringAsFixed(2)}'
              : '+ZiG ${totalZig.toStringAsFixed(0)}',
          isPositive: true,
          syncStatus: row['sync_status'] as String? ?? 'pending',
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
        ),
      );
    }

    final expenseRows = await db.query(
      DatabaseTables.expenses,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    for (final row in expenseRows) {
      final desc = row['description'] as String? ?? 'Expense';
      final category = row['category'] as String? ?? 'Other';
      final amountUsd = (row['amount_usd'] as num).toDouble();

      entries.add(
        AuditTrailEntry(
          id: 'exp-${row['id']}',
          type: AuditEventType.expense,
          title: desc,
          subtitle: 'Expense • $category',
          valueLabel: '-\$${amountUsd.toStringAsFixed(2)}',
          isPositive: false,
          syncStatus: row['sync_status'] as String? ?? 'pending',
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
        ),
      );
    }

    final movementRows = await db.rawQuery(
      '''
      SELECT sm.*, p.name AS product_name
      FROM ${DatabaseTables.stockMovements} sm
      LEFT JOIN ${DatabaseTables.products} p ON p.id = sm.product_id
      ORDER BY sm.created_at DESC
      LIMIT ?
      ''',
      [limit],
    );
    for (final row in movementRows) {
      final productName = row['product_name'] as String? ?? 'Product';
      final type = row['movement_type'] as String? ?? 'adjustment';
      final delta = (row['quantity_delta'] as num).toDouble();
      final reason = row['reason'] as String?;

      entries.add(
        AuditTrailEntry(
          id: 'mov-${row['id']}',
          type: AuditEventType.stockMovement,
          title: '$productName (${_formatMovementType(type)})',
          subtitle: reason != null && reason.isNotEmpty ? reason : type,
          valueLabel: delta >= 0
              ? '+${delta.toStringAsFixed(0)} qty'
              : '${delta.toStringAsFixed(0)} qty',
          isPositive: delta >= 0,
          syncStatus: row['sync_status'] as String? ?? 'pending',
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
        ),
      );
    }

    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries.take(limit).toList();
  }

  static String _formatMethod(String id) {
    return switch (id) {
      'mobile_money' => 'Mobile Money',
      'bank' => 'Bank / Swipe',
      _ => 'Cash',
    };
  }

  static String _formatMovementType(String type) {
    return switch (type) {
      'sale' => 'Sale',
      'restock' => 'Restock',
      'owner_withdrawal' => 'Owner Use',
      'spoilage' => 'Expired / Damaged',
      'internal_use' => 'Shop Use',
      _ => 'Adjustment',
    };
  }
}

/// In-memory [AuditTrailRepository] aggregating from in-memory repos.
class InMemoryAuditTrailRepository implements AuditTrailRepository {
  InMemoryAuditTrailRepository({
    required this._salesRepository,
    required this._expensesRepository,
    required this._groceryRepository,
  });

  final SalesRepository _salesRepository;
  final ExpensesRepository _expensesRepository;
  final GroceryRepository _groceryRepository;

  @override
  Future<List<AuditTrailEntry>> loadAuditTrail({int limit = 100}) async {
    final entries = <AuditTrailEntry>[];

    final sales = await _salesRepository.loadRecentSales(limit: limit);
    for (final s in sales) {
      final leftNote = s.changeLeft > 0.005
          ? ' • Change left: ${s.currency.symbol} ${s.changeLeft.toStringAsFixed(2)}${s.customerContact != null ? ' (${s.customerContact})' : ''}'
          : '';
      entries.add(
        AuditTrailEntry(
          id: 'sale-${s.id}',
          type: AuditEventType.sale,
          title: 'Sale ${s.receiptNumber}',
          subtitle: '${s.paymentMethod.label}$leftNote',
          valueLabel: '+\$${s.totalUsd.toStringAsFixed(2)}',
          isPositive: true,
          syncStatus: 'pending',
          createdAt: s.createdAt,
        ),
      );
    }

    final expenses = await _expensesRepository.loadExpenses();
    for (final e in expenses) {
      entries.add(
        AuditTrailEntry(
          id: 'exp-${e.id}',
          type: AuditEventType.expense,
          title: e.description,
          subtitle: 'Expense • ${e.category}',
          valueLabel: '-\$${e.amountUsd.toStringAsFixed(2)}',
          isPositive: false,
          syncStatus: 'pending',
          createdAt: e.createdAt,
        ),
      );
    }

    final products = await _groceryRepository.loadProducts();
    for (final p in products) {
      final movements =
          await _groceryRepository.loadStockMovements(p.id, limit: limit);
      for (final m in movements) {
        entries.add(
          AuditTrailEntry(
            id: 'mov-${m.id}',
            type: AuditEventType.stockMovement,
            title:
                '${p.name} (${SqliteAuditTrailRepository._formatMovementType(m.movementType)})',
            subtitle: m.reason ?? m.movementType,
            valueLabel: m.quantityDelta >= 0
                ? '+${m.quantityDelta.toStringAsFixed(0)} qty'
                : '${m.quantityDelta.toStringAsFixed(0)} qty',
            isPositive: m.quantityDelta >= 0,
            syncStatus: 'pending',
            createdAt: m.createdAt,
          ),
        );
      }
    }

    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries.take(limit).toList();
  }
}
