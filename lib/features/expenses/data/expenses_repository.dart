import 'dart:convert';

import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/expenses/domain/expense.dart';
import 'package:hustle_pos/features/pos_core/checkout/domain/checkout_models.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Persistence contract for shop expenses.
abstract interface class ExpensesRepository {
  Future<List<Expense>> loadExpenses();

  Future<void> addExpense(Expense expense);

  Future<void> deleteExpense(String id);
}

/// SQLite-backed [ExpensesRepository].
class SqliteExpensesRepository implements ExpensesRepository {
  SqliteExpensesRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  static const Uuid _uuid = Uuid();

  final AppDatabase _database;

  @override
  Future<List<Expense>> loadExpenses() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.expenses,
      orderBy: 'created_at DESC',
    );
    return rows.map(fromRow).toList();
  }

  @override
  Future<void> addExpense(Expense expense) async {
    final db = await _database.database;
    final now = expense.createdAt.toUtc().toIso8601String();
    final row = toRow(expense);

    await db.transaction((txn) async {
      await txn.insert(
        DatabaseTables.expenses,
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(DatabaseTables.syncQueue, {
        'id': _uuid.v4(),
        'entity_type': 'expense',
        'entity_id': expense.id,
        'operation': 'upsert',
        'payload_json': jsonEncode(row),
        'attempts': 0,
        'created_at': now,
      });
    });
    CloudSyncService.instance.notifyLocalChange();
  }

  @override
  Future<void> deleteExpense(String id) async {
    final db = await _database.database;
    await db.delete(
      DatabaseTables.expenses,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Map<String, Object?> toRow(Expense expense) {
    return {
      'id': expense.id,
      'tenant_id': 'local',
      'category': expense.category,
      'description': expense.description,
      'currency_code': expense.currency.code,
      'amount_usd': expense.amountUsd,
      'amount_zig': expense.amountZig,
      'exchange_rate': expense.exchangeRate,
      'payment_method': expense.paymentMethod.id,
      'created_at': expense.createdAt.toUtc().toIso8601String(),
      'sync_status': 'pending',
    };
  }

  static Expense fromRow(Map<String, Object?> row) {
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

    return Expense(
      id: row['id'] as String,
      category: row['category'] as String? ?? 'Other',
      description: row['description'] as String? ?? '',
      currency: currency,
      amountUsd: (row['amount_usd'] as num).toDouble(),
      amountZig: (row['amount_zig'] as num).toDouble(),
      exchangeRate: (row['exchange_rate'] as num?)?.toDouble() ?? 27.0,
      paymentMethod: method,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// In-memory [ExpensesRepository] for platforms without SQLite or tests.
class InMemoryExpensesRepository implements ExpensesRepository {
  final List<Expense> _expenses = [];

  @override
  Future<List<Expense>> loadExpenses() async =>
      List<Expense>.unmodifiable(_expenses);

  @override
  Future<void> addExpense(Expense expense) async {
    _expenses.insert(0, expense);
  }

  @override
  Future<void> deleteExpense(String id) async {
    _expenses.removeWhere((e) => e.id == id);
  }
}
