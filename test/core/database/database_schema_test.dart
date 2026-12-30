import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/database/database_backup_service.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/features/business_setup/data/sqlite_business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';

void main() {
  group('DatabaseSchema', () {
    test('defines all 7 core offline-first tables and indexes', () {
      expect(DatabaseSchema.createTableStatements, hasLength(7));
      expect(DatabaseSchema.createIndexStatements, hasLength(7));

      final allSql = DatabaseSchema.createTableStatements.join('\n');
      expect(allSql, contains(DatabaseTables.businessProfile));
      expect(allSql, contains(DatabaseTables.products));
      expect(allSql, contains(DatabaseTables.sales));
      expect(allSql, contains(DatabaseTables.saleItems));
      expect(allSql, contains(DatabaseTables.stockMovements));
      expect(allSql, contains(DatabaseTables.expenses));
      expect(allSql, contains(DatabaseTables.syncQueue));
      expect(allSql, contains('barcode TEXT'));
      expect(allSql, contains('is_alcoholic INTEGER'));
      expect(allSql, contains('logo_path TEXT'));
    });
  });

  group('SqliteBusinessSetupRepository row mapping', () {
    test('round-trips BusinessProfile through toRow and fromRow', () {
      const profile = BusinessProfile(
        businessName: 'Mbare Fresh & Liquor',
        shopType: 'General Dealer',
        enabledModules: {
          BusinessModule.groceries,
          BusinessModule.produce,
          BusinessModule.liquor,
        },
        primaryCurrency: CurrencyCode.zig,
        zigRatePerUsd: 28.5,
        isSetupComplete: true,
      );

      final row = SqliteBusinessSetupRepository.toRow(profile);
      final restored = SqliteBusinessSetupRepository.fromRow(row);

      expect(restored, profile);
    });
  });

  group('DatabaseBackupService', () {
    test('validates SQLite format 3 magic header', () {
      final valid = Uint8List.fromList([
        0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
        0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
        0x10, 0x00,
      ]);
      final invalid = Uint8List.fromList([1, 2, 3, 4]);

      expect(DatabaseBackupService.isValidSqliteBytes(valid), isTrue);
      expect(DatabaseBackupService.isValidSqliteBytes(invalid), isFalse);
    });
  });
}
