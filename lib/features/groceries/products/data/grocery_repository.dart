import 'dart:convert';

import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/features/groceries/products/domain/grocery_product.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Persistence contract for `groceries/` products and stock movements.
abstract interface class GroceryRepository {
  Future<List<GroceryProduct>> loadProducts();

  Future<List<GroceryProduct>> searchProducts(String query);

  Future<void> saveProduct(GroceryProduct product);

  Future<void> deleteProduct(String id);

  Future<void> adjustStock({
    required String productId,
    required double delta,
    required String movementType,
    String? reason,
    double? newCostUsd,
  });

  Future<List<StockMovementEntry>> loadStockMovements(
    String productId, {
    int limit = 50,
  });
}

/// SQLite-backed [GroceryRepository] using `products` and `stock_movements`.
class SqliteGroceryRepository implements GroceryRepository {
  SqliteGroceryRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  static const String moduleId = 'groceries';
  static const Uuid _uuid = Uuid();

  final AppDatabase _database;

  @override
  Future<List<GroceryProduct>> loadProducts() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.products,
      where: 'module_id = ? AND deleted_at IS NULL',
      whereArgs: [moduleId],
      orderBy: 'is_favorite DESC, name ASC',
    );
    return rows.map(fromRow).toList();
  }

  @override
  Future<List<GroceryProduct>> searchProducts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return loadProducts();

    final db = await _database.database;
    final like = '%$trimmed%';
    final rows = await db.query(
      DatabaseTables.products,
      where:
          'module_id = ? AND deleted_at IS NULL AND (name LIKE ? OR sku LIKE ? OR barcode LIKE ? OR category LIKE ?)',
      whereArgs: [moduleId, like, like, like, like],
      orderBy: 'is_favorite DESC, name ASC',
    );
    return rows.map(fromRow).toList();
  }

  @override
  Future<void> saveProduct(GroceryProduct product) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final row = toRow(product);
    await db.transaction((txn) async {
      await txn.insert(
        DatabaseTables.products,
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(DatabaseTables.syncQueue, {
        'id': _uuid.v4(),
        'entity_type': 'product',
        'entity_id': product.id,
        'operation': 'upsert',
        'payload_json': jsonEncode(row),
        'attempts': 0,
        'created_at': now,
      });
    });
    CloudSyncService.instance.notifyLocalChange();
  }

  @override
  Future<void> deleteProduct(String id) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        DatabaseTables.products,
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      final rows = await txn.query(
        DatabaseTables.products,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        await txn.insert(DatabaseTables.syncQueue, {
          'id': _uuid.v4(),
          'entity_type': 'product',
          'entity_id': id,
          'operation': 'upsert',
          'payload_json': jsonEncode(rows.first),
          'attempts': 0,
          'created_at': now,
        });
      }
    });
  }

  @override
  Future<void> adjustStock({
    required String productId,
    required double delta,
    required String movementType,
    String? reason,
    double? newCostUsd,
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final movementId = _uuid.v4();
    await db.transaction((txn) async {
      if (newCostUsd != null && newCostUsd >= 0) {
        await txn.rawUpdate(
          '''
          UPDATE ${DatabaseTables.products}
          SET stock_qty = MAX(0, stock_qty + ?), cost_usd = ?, updated_at = ?
          WHERE id = ?
          ''',
          [delta, newCostUsd, now, productId],
        );
      } else {
        await txn.rawUpdate(
          '''
          UPDATE ${DatabaseTables.products}
          SET stock_qty = MAX(0, stock_qty + ?), updated_at = ?
          WHERE id = ?
          ''',
          [delta, now, productId],
        );
      }
      final movementRow = {
        'id': movementId,
        'product_id': productId,
        'movement_type': movementType,
        'quantity_delta': delta,
        'reason': reason,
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
        whereArgs: [productId],
        limit: 1,
      );
      if (productRows.isNotEmpty) {
        await txn.insert(DatabaseTables.syncQueue, {
          'id': _uuid.v4(),
          'entity_type': 'product',
          'entity_id': productId,
          'operation': 'upsert',
          'payload_json': jsonEncode(productRows.first),
          'attempts': 0,
          'created_at': now,
        });
      }
    });
    CloudSyncService.instance.notifyLocalChange();
  }

  @override
  Future<List<StockMovementEntry>> loadStockMovements(
    String productId, {
    int limit = 50,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.stockMovements,
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map((row) {
      return StockMovementEntry(
        id: row['id'] as String,
        productId: row['product_id'] as String,
        movementType: row['movement_type'] as String? ?? 'adjustment',
        quantityDelta: (row['quantity_delta'] as num).toDouble(),
        reason: row['reason'] as String?,
        createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
    }).toList();
  }

  static Map<String, Object?> toRow(GroceryProduct product) {
    return {
      'id': product.id,
      'tenant_id': 'local',
      'module_id': moduleId,
      'name': product.name,
      'sku': product.sku,
      'barcode': product.barcode,
      'category': product.category,
      'price_usd': product.priceUsd,
      'cost_usd': product.costUsd,
      'unit_type': 'unit',
      'stock_qty': product.stockQty,
      'reorder_level': product.lowStockThreshold,
      'is_favorite': product.isFavorite ? 1 : 0,
      'is_alcoholic': 0,
      'expiry_date': product.expiryDate?.toUtc().toIso8601String(),
      'updated_at': product.updatedAt.toUtc().toIso8601String(),
    };
  }

  static GroceryProduct fromRow(Map<String, Object?> row) {
    final expiryStr = row['expiry_date'] as String?;
    return GroceryProduct(
      id: row['id'] as String,
      name: row['name'] as String,
      category: row['category'] as String? ?? 'General',
      priceUsd: (row['price_usd'] as num).toDouble(),
      costUsd: (row['cost_usd'] as num?)?.toDouble() ?? 0,
      stockQty: (row['stock_qty'] as num?)?.toDouble() ?? 0,
      lowStockThreshold: (row['reorder_level'] as num?)?.toDouble() ?? 5,
      sku: row['sku'] as String?,
      barcode: row['barcode'] as String?,
      isFavorite: (row['is_favorite'] as int? ?? 0) == 1,
      expiryDate: expiryStr != null ? DateTime.tryParse(expiryStr) : null,
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// In-memory repository seeded with starter Zimbabwean tuckshop products.
class InMemoryGroceryRepository implements GroceryRepository {
  InMemoryGroceryRepository({List<GroceryProduct>? initialProducts})
      : _products = List<GroceryProduct>.from(
          initialProducts ?? _defaultSeedProducts(),
        );

  static const Uuid _uuid = Uuid();

  final List<GroceryProduct> _products;
  final List<StockMovementEntry> _movements = [];

  static List<GroceryProduct> _defaultSeedProducts() {
    final now = DateTime.now();
    return [
      GroceryProduct(
        id: 'groc-1',
        name: 'Mazoe Orange Crush 2L',
        category: 'Beverages',
        priceUsd: 3.50,
        costUsd: 2.75,
        stockQty: 18,
        sku: 'MAZ-2L',
        isFavorite: true,
        expiryDate: now.add(const Duration(days: 90)),
        updatedAt: now,
      ),
      GroceryProduct(
        id: 'groc-2',
        name: 'Cooking Oil 2L',
        category: 'Pantry',
        priceUsd: 3.80,
        costUsd: 3.10,
        stockQty: 12,
        sku: 'OIL-2L',
        isFavorite: true,
        expiryDate: now.add(const Duration(days: 120)),
        updatedAt: now,
      ),
      GroceryProduct(
        id: 'groc-3',
        name: 'Pearlenta Mealie Meal 2kg',
        category: 'Pantry',
        priceUsd: 2.20,
        costUsd: 1.70,
        stockQty: 24,
        sku: 'PRL-2KG',
        isFavorite: true,
        updatedAt: now,
      ),
      GroceryProduct(
        id: 'groc-4',
        name: 'Lobels White Bread',
        category: 'Bread & Bakery',
        priceUsd: 1.00,
        costUsd: 0.80,
        stockQty: 4,
        sku: 'LOB-BRD',
        isFavorite: true,
        expiryDate: now.add(const Duration(days: 3)),
        updatedAt: now,
      ),
      GroceryProduct(
        id: 'groc-5',
        name: 'Coca-Cola 500ml PET',
        category: 'Beverages',
        priceUsd: 0.75,
        costUsd: 0.50,
        stockQty: 30,
        sku: 'COK-500',
        expiryDate: now.add(const Duration(days: 60)),
        updatedAt: now,
      ),
      GroceryProduct(
        id: 'groc-6',
        name: 'Sunlight Washing Powder 500g',
        category: 'Household',
        priceUsd: 1.50,
        costUsd: 1.15,
        stockQty: 3,
        sku: 'SUN-500',
        updatedAt: now,
      ),
    ];
  }

  @override
  Future<List<GroceryProduct>> loadProducts() async =>
      List<GroceryProduct>.unmodifiable(_products);

  @override
  Future<List<GroceryProduct>> searchProducts(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return loadProducts();
    return _products.where((p) {
      return p.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          (p.sku?.toLowerCase().contains(q) ?? false) ||
          (p.barcode?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Future<void> saveProduct(GroceryProduct product) async {
    final index = _products.indexWhere((p) => p.id == product.id);
    if (index >= 0) {
      _products[index] = product;
    } else {
      _products.insert(0, product);
    }
  }

  @override
  Future<void> deleteProduct(String id) async {
    _products.removeWhere((p) => p.id == id);
  }

  @override
  Future<void> adjustStock({
    required String productId,
    required double delta,
    required String movementType,
    String? reason,
    double? newCostUsd,
  }) async {
    final index = _products.indexWhere((p) => p.id == productId);
    if (index < 0) return;
    final current = _products[index];
    final nextQty = (current.stockQty + delta).clamp(0.0, double.infinity);
    _products[index] = current.copyWith(
      stockQty: nextQty,
      costUsd: (newCostUsd != null && newCostUsd >= 0) ? newCostUsd : null,
      updatedAt: DateTime.now(),
    );
    _movements.insert(
      0,
      StockMovementEntry(
        id: _uuid.v4(),
        productId: productId,
        movementType: movementType,
        quantityDelta: delta,
        reason: reason,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<List<StockMovementEntry>> loadStockMovements(
    String productId, {
    int limit = 50,
  }) async {
    return _movements
        .where((m) => m.productId == productId)
        .take(limit)
        .toList();
  }
}
