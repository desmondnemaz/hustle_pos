import 'dart:convert';

import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/features/business_setup/data/business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:sqflite/sqflite.dart';

/// SQLite-backed [BusinessSetupRepository] for offline-first shop persistence.
class SqliteBusinessSetupRepository implements BusinessSetupRepository {
  SqliteBusinessSetupRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  static const String defaultProfileId = 'default';

  final AppDatabase _database;

  @override
  Future<BusinessProfile> loadProfile() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.businessProfile,
      where: 'id = ?',
      whereArgs: [defaultProfileId],
      limit: 1,
    );

    if (rows.isEmpty) {
      return const BusinessProfile.initial();
    }
    return fromRow(rows.first);
  }

  @override
  Future<void> saveProfile(BusinessProfile profile) async {
    final db = await _database.database;
    await db.insert(
      DatabaseTables.businessProfile,
      toRow(profile),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Map<String, Object?> toRow(BusinessProfile profile) {
    return {
      'id': defaultProfileId,
      'business_name': profile.businessName,
      'shop_type': profile.shopType,
      'enabled_modules': jsonEncode(
        profile.enabledModules.map((m) => m.id).toList(),
      ),
      'primary_currency': profile.primaryCurrency.code,
      'zig_rate_per_usd': profile.zigRatePerUsd,
      'is_setup_complete': profile.isSetupComplete ? 1 : 0,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  static BusinessProfile fromRow(Map<String, Object?> row) {
    final rawModules = row['enabled_modules'] as String? ?? '[]';
    final decodedIds = (jsonDecode(rawModules) as List<dynamic>).cast<String>();
    final modules = BusinessModule.values
        .where((m) => decodedIds.contains(m.id))
        .toSet();

    final rawCurrency = row['primary_currency'] as String? ?? 'USD';
    final currency = CurrencyCode.values.firstWhere(
      (c) => c.code == rawCurrency,
      orElse: () => CurrencyCode.usd,
    );

    return BusinessProfile(
      businessName: row['business_name'] as String? ?? '',
      shopType: row['shop_type'] as String? ?? 'Tuckshop / Grocery',
      enabledModules:
          modules.isEmpty ? const {BusinessModule.groceries} : modules,
      primaryCurrency: currency,
      zigRatePerUsd: (row['zig_rate_per_usd'] as num?)?.toDouble() ?? 27.0,
      isSetupComplete: (row['is_setup_complete'] as int? ?? 0) == 1,
    );
  }
}
