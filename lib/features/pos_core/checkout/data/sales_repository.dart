import 'dart:convert';

import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/groceries/products/data/grocery_repository.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:uuid/uuid.dart';

/// Persistence contract for recording sales and queuing sync events.
abstract interface class SalesRepository {
  Future<void> recordSale(CompletedSale sale);

  Future<List<CompletedSale>> loadRecentSales({int limit = 50});
}

/// SQLite-backed [SalesRepository] that atomically records the sale, line items,
/// stock deductions, `stock_movements`, and `sync_queue` entry.
class SqliteSalesRepository implements SalesRepository {
  SqliteSalesRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  static const Uuid _uuid = Uuid();

  final AppDatabase _database;

  @override
  Future<void> recordSale(CompletedSale sale) async {
    final db = await _database.database;
    final now = sale.createdAt.toUtc().toIso8601String();

    await db.transaction((txn) async {
      await txn.insert(DatabaseTables.sales, toSaleRow(sale));

      for (final item in sale.items) {
        await txn.insert(DatabaseTables.saleItems, {
          'id': _uuid.v4(),
          'sale_id': sale.id,
          'product_id': item.productId,
          'product_name': item.name,
          'quantity': item.quantity,
          'unit_price_usd': item.unitPriceUsd,
          'line_total_usd': item.lineTotalUsd,
          'is_deposit': 0,
        });

        await txn.rawUpdate(
          '''
          UPDATE ${DatabaseTables.products}
          SET stock_qty = MAX(0, stock_qty - ?), updated_at = ?
          WHERE id = ?
          ''',
          [item.quantity, now, item.productId],
        );

        final movementId = _uuid.v4();
        final movementRow = {
          'id': movementId,
          'product_id': item.productId,
          'movement_type': 'sale',
          'quantity_delta': -item.quantity,
          'reason': 'Sale ${sale.receiptNumber}',
          'reference_id': sale.id,
          'created_at': now,
          'sync_status': 'pending',
        };
        await txn.insert(DatabaseTables.stockMovements, movementRow);
        await txn.insert(DatabaseTables.syncQueue, {
          'id': _uuid.v4(),
          'entity_type': 'stock_movement',
          'entity_id': movementId,
          'operation': 'upsert',
          'payload_json': jsonEncode(movementRow),
          'attempts': 0,
          'created_at': now,
        });
        final productRows = await txn.query(
          DatabaseTables.products,
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );
        if (productRows.isNotEmpty) {
          await txn.insert(DatabaseTables.syncQueue, {
            'id': _uuid.v4(),
            'entity_type': 'product',
            'entity_id': item.productId,
            'operation': 'upsert',
            'payload_json': jsonEncode(productRows.first),
            'attempts': 0,
            'created_at': now,
          });
        }
      }

      await txn.insert(DatabaseTables.syncQueue, {
        'id': _uuid.v4(),
        'entity_type': 'sale',
        'entity_id': sale.id,
        'operation': 'upsert',
        'payload_json': jsonEncode(toSaleRow(sale)),
        'attempts': 0,
        'created_at': now,
      });
    });
    CloudSyncService.instance.notifyLocalChange();
  }

  @override
  Future<List<CompletedSale>> loadRecentSales({int limit = 50}) async {
    final db = await _database.database;
    final saleRows = await db.query(
      DatabaseTables.sales,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    if (saleRows.isEmpty) return const [];

    final result = <CompletedSale>[];
    for (final row in saleRows) {
      final saleId = row['id'] as String;
      final itemRows = await db.query(
        DatabaseTables.saleItems,
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );
      final items = itemRows.map((ir) {
        return CartItem(
          productId: ir['product_id'] as String,
          name: ir['product_name'] as String,
          category: '',
          unitPriceUsd: (ir['unit_price_usd'] as num).toDouble(),
          quantity: (ir['quantity'] as num).toDouble(),
          maxStock: (ir['quantity'] as num).toDouble(),
        );
      }).toList();

      final rawCurrency = row['currency_code'] as String? ?? 'USD';
      final currency = CurrencyCode.values.firstWhere(
        (c) => c.code == rawCurrency,
        orElse: () => CurrencyCode.usd,
      );

      final rawMethod = row['payment_method'] as String? ?? 'cash';
      final method = PaymentMethod.values.firstWhere(
        (m) => m.id == rawMethod,
        orElse: () => PaymentMethod.cash,
      );

      result.add(
        CompletedSale(
          id: saleId,
          receiptNumber: row['receipt_number'] as String? ?? '',
          items: items,
          currency: currency,
          totalUsd: (row['total_usd'] as num).toDouble(),
          totalZig: (row['total_zig'] as num).toDouble(),
          exchangeRate: (row['exchange_rate'] as num?)?.toDouble() ?? 27.0,
          paymentMethod: method,
          amountTendered: (row['amount_tendered'] as num).toDouble(),
          changeGiven: (row['change_given'] as num?)?.toDouble() ?? 0,
          changeLeft: (row['change_left'] as num?)?.toDouble() ?? 0,
          customerContact: row['customer_contact'] as String?,
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
        ),
      );
    }
    return result;
  }

  static Map<String, Object?> toSaleRow(CompletedSale sale) {
    return {
      'id': sale.id,
      'tenant_id': 'local',
      'receipt_number': sale.receiptNumber,
      'currency_code': sale.currency.code,
      'total_usd': sale.totalUsd,
      'total_zig': sale.totalZig,
      'exchange_rate': sale.exchangeRate,
      'payment_method': sale.paymentMethod.id,
      'amount_tendered': sale.amountTendered,
      'change_given': sale.changeGiven,
      'change_left': sale.changeLeft,
      'customer_contact': sale.customerContact,
      'created_at': sale.createdAt.toUtc().toIso8601String(),
      'sync_status': 'pending',
    };
  }
}

/// In-memory [SalesRepository] for platforms without SQLite or unit tests.
class InMemorySalesRepository implements SalesRepository {
  InMemorySalesRepository({this._groceryRepository});

  final GroceryRepository? _groceryRepository;
  final List<CompletedSale> sales = [];

  @override
  Future<List<CompletedSale>> loadRecentSales({int limit = 50}) async =>
      List<CompletedSale>.unmodifiable(sales.take(limit));

  @override
  Future<void> recordSale(CompletedSale sale) async {
    sales.insert(0, sale);
    final groceryRepo = _groceryRepository;
    if (groceryRepo != null) {
      for (final item in sale.items) {
        await groceryRepo.adjustStock(
          productId: item.productId,
          delta: -item.quantity,
          movementType: 'sale',
          reason: 'Sale ${sale.receiptNumber}',
        );
      }
    }
  }
}
