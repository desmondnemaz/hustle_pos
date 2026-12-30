import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:intl/intl.dart';

/// Exports and restores the local SQLite database (`hustle_pos.db`).
abstract final class DatabaseBackupService {
  static const List<int> _sqliteHeader = [
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66, // "SQLite f"
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00, // "ormat 3\0"
  ];

  /// Validates that [bytes] starts with the 16-byte SQLite format 3 header.
  static bool isValidSqliteBytes(Uint8List bytes) {
    if (bytes.length < _sqliteHeader.length) return false;
    for (var i = 0; i < _sqliteHeader.length; i++) {
      if (bytes[i] != _sqliteHeader[i]) return false;
    }
    return true;
  }

  /// Exports the local SQLite database to a user-chosen `.db` file.
  ///
  /// Returns `true` if the backup was saved, `false` if cancelled.
  static Future<bool> exportBackup({AppDatabase? database}) async {
    if (kIsWeb) {
      throw UnsupportedError('File backups are not supported on Web.');
    }

    final db = database ?? AppDatabase.instance;
    final dbPath = await db.getDatabasePath();
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      await db.database;
    }

    await db.close();
    final bytes = await dbFile.readAsBytes();
    await db.database;

    final stamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
    final savedUri = await FilePicker.saveFile(
      dialogTitle: 'Save HustlePOS Backup',
      fileName: 'hustle_pos_backup_$stamp.db',
      bytes: bytes,
    );
    return savedUri != null;
  }

  /// Picks a `.db` backup file, validates it, and replaces `hustle_pos.db`.
  ///
  /// Returns `true` if restored, `false` if cancelled.
  static Future<bool> restoreBackup({AppDatabase? database}) async {
    if (kIsWeb) {
      throw UnsupportedError('File restore is not supported on Web.');
    }

    final files = await FilePicker.pickFiles(
      dialogTitle: 'Select HustlePOS Backup (.db)',
      type: FileType.any,
    );
    if (files.isEmpty) return false;

    final bytes = await files.first.readAsBytes();
    if (!isValidSqliteBytes(bytes)) {
      throw const FormatException(
        'Selected file is not a valid HustlePOS SQLite backup (.db).',
      );
    }

    final db = database ?? AppDatabase.instance;
    final dbPath = await db.getDatabasePath();
    await db.close();

    final dbFile = File(dbPath);
    await dbFile.parent.create(recursive: true);
    await dbFile.writeAsBytes(bytes, flush: true);
    await db.database;
    return true;
  }
}
