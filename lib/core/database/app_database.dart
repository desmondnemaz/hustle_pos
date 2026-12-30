import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Manages the local SQLite database lifecycle for HustlePOS.
class AppDatabase {
  AppDatabase({
    this._factory,
    this._pathOverride,
  });

  static final AppDatabase instance = AppDatabase();

  final DatabaseFactory? _factory;
  final String? _pathOverride;
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final inFlight = _opening;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _open();
    _opening = future;
    try {
      final db = await future;
      _database = db;
      return db;
    } finally {
      _opening = null;
    }
  }

  Future<String> getDatabasePath() async {
    final factory = _factory;
    return _pathOverride ??
        p.join(
          factory != null
              ? await factory.getDatabasesPath()
              : await getDatabasesPath(),
          DatabaseSchema.databaseName,
        );
  }

  Future<Database> _open() async {
    final factory = _factory;
    final dbPath = await getDatabasePath();

    if (factory != null) {
      return factory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: DatabaseSchema.version,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
    }

    return openDatabase(
      dbPath,
      version: DatabaseSchema.version,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute(DatabaseSchema.createExpensesTableSql);
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_expenses_created ON ${DatabaseTables.expenses} (created_at)',
      );
      final columns = await db.rawQuery(
        'PRAGMA table_info(${DatabaseTables.products})',
      );
      final hasReorder = columns.any((c) => c['name'] == 'reorder_level');
      if (!hasReorder) {
        await db.execute(
          'ALTER TABLE ${DatabaseTables.products} ADD COLUMN reorder_level REAL NOT NULL DEFAULT 5',
        );
      }
    }
    if (oldVersion < 4) {
      final saleColumns = await db.rawQuery(
        'PRAGMA table_info(${DatabaseTables.sales})',
      );
      if (!saleColumns.any((c) => c['name'] == 'change_left')) {
        await db.execute(
          'ALTER TABLE ${DatabaseTables.sales} ADD COLUMN change_left REAL NOT NULL DEFAULT 0',
        );
      }
      if (!saleColumns.any((c) => c['name'] == 'customer_contact')) {
        await db.execute(
          'ALTER TABLE ${DatabaseTables.sales} ADD COLUMN customer_contact TEXT',
        );
      }
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final sql in DatabaseSchema.createTableStatements) {
      batch.execute(sql);
    }
    for (final sql in DatabaseSchema.createIndexStatements) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
  }

  Future<void> close() async {
    final db = _database;
    if (db != null && db.isOpen) {
      await db.close();
    }
    _database = null;
  }
}
