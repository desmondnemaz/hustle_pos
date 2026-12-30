/// Table names and DDL statements for HustlePOS's offline-first SQLite store.
abstract final class DatabaseTables {
  static const String businessProfile = 'business_profile';
  static const String branches = 'branches';
  static const String staff = 'staff';
  static const String products = 'products';
  static const String sales = 'sales';
  static const String saleItems = 'sale_items';
  static const String stockMovements = 'stock_movements';
  static const String expenses = 'expenses';
  static const String syncQueue = 'sync_queue';
}

abstract final class DatabaseSchema {
  static const int version = 5;
  static const String databaseName = 'hustle_pos.db';

  static const String createBranchesTableSql = '''
    CREATE TABLE IF NOT EXISTS ${DatabaseTables.branches} (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      location TEXT,
      phone TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      is_default INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )
    ''';

  static const String createStaffTableSql = '''
    CREATE TABLE IF NOT EXISTS ${DatabaseTables.staff} (
      id TEXT PRIMARY KEY,
      branch_id TEXT NOT NULL DEFAULT 'main',
      full_name TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'cashier',
      pin TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    )
    ''';

  static const String createExpensesTableSql = '''
    CREATE TABLE IF NOT EXISTS ${DatabaseTables.expenses} (
      id TEXT PRIMARY KEY,
      tenant_id TEXT NOT NULL DEFAULT 'local',
      category TEXT NOT NULL,
      description TEXT NOT NULL,
      currency_code TEXT NOT NULL,
      amount_usd REAL NOT NULL,
      amount_zig REAL NOT NULL,
      exchange_rate REAL NOT NULL,
      payment_method TEXT NOT NULL,
      created_at TEXT NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'pending'
    )
    ''';

  static const List<String> createTableStatements = [
    '''
    CREATE TABLE ${DatabaseTables.businessProfile} (
      id TEXT PRIMARY KEY,
      business_name TEXT NOT NULL,
      shop_type TEXT NOT NULL,
      enabled_modules TEXT NOT NULL,
      primary_currency TEXT NOT NULL,
      zig_rate_per_usd REAL NOT NULL,
      logo_path TEXT,
      is_setup_complete INTEGER NOT NULL DEFAULT 0,
      active_branch_id TEXT NOT NULL DEFAULT 'main',
      active_staff_id TEXT,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE ${DatabaseTables.products} (
      id TEXT PRIMARY KEY,
      tenant_id TEXT NOT NULL DEFAULT 'local',
      module_id TEXT NOT NULL,
      name TEXT NOT NULL,
      sku TEXT,
      barcode TEXT,
      category TEXT NOT NULL DEFAULT 'General',
      price_usd REAL NOT NULL,
      cost_usd REAL NOT NULL DEFAULT 0,
      unit_type TEXT NOT NULL DEFAULT 'unit',
      stock_qty REAL NOT NULL DEFAULT 0,
      reorder_level REAL NOT NULL DEFAULT 5,
      is_favorite INTEGER NOT NULL DEFAULT 0,
      is_alcoholic INTEGER NOT NULL DEFAULT 0,
      expiry_date TEXT,
      updated_at TEXT NOT NULL,
      deleted_at TEXT
    )
    ''',
    '''
    CREATE TABLE ${DatabaseTables.sales} (
      id TEXT PRIMARY KEY,
      tenant_id TEXT NOT NULL DEFAULT 'local',
      receipt_number TEXT NOT NULL,
      currency_code TEXT NOT NULL,
      total_usd REAL NOT NULL,
      total_zig REAL NOT NULL,
      exchange_rate REAL NOT NULL,
      payment_method TEXT NOT NULL,
      amount_tendered REAL NOT NULL,
      change_given REAL NOT NULL DEFAULT 0,
      change_left REAL NOT NULL DEFAULT 0,
      customer_contact TEXT,
      created_at TEXT NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'pending'
    )
    ''',
    '''
    CREATE TABLE ${DatabaseTables.saleItems} (
      id TEXT PRIMARY KEY,
      sale_id TEXT NOT NULL,
      product_id TEXT NOT NULL,
      product_name TEXT NOT NULL,
      quantity REAL NOT NULL,
      unit_price_usd REAL NOT NULL,
      line_total_usd REAL NOT NULL,
      is_deposit INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (sale_id) REFERENCES ${DatabaseTables.sales} (id) ON DELETE CASCADE
    )
    ''',
    '''
    CREATE TABLE ${DatabaseTables.stockMovements} (
      id TEXT PRIMARY KEY,
      product_id TEXT NOT NULL,
      movement_type TEXT NOT NULL,
      quantity_delta REAL NOT NULL,
      reason TEXT,
      reference_id TEXT,
      created_at TEXT NOT NULL,
      sync_status TEXT NOT NULL DEFAULT 'pending',
      FOREIGN KEY (product_id) REFERENCES ${DatabaseTables.products} (id) ON DELETE CASCADE
    )
    ''',
    createExpensesTableSql,
    createBranchesTableSql,
    createStaffTableSql,
    '''
    CREATE TABLE ${DatabaseTables.syncQueue} (
      id TEXT PRIMARY KEY,
      entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      operation TEXT NOT NULL,
      payload_json TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      last_error TEXT,
      created_at TEXT NOT NULL
    )
    ''',
  ];

  static const List<String> createIndexStatements = [
    'CREATE INDEX idx_products_module ON ${DatabaseTables.products} (module_id)',
    'CREATE INDEX idx_products_name ON ${DatabaseTables.products} (name)',
    'CREATE INDEX idx_sales_created ON ${DatabaseTables.sales} (created_at)',
    'CREATE INDEX idx_sale_items_sale ON ${DatabaseTables.saleItems} (sale_id)',
    'CREATE INDEX idx_stock_movements_product ON ${DatabaseTables.stockMovements} (product_id)',
    'CREATE INDEX IF NOT EXISTS idx_expenses_created ON ${DatabaseTables.expenses} (created_at)',
    'CREATE INDEX IF NOT EXISTS idx_staff_branch ON ${DatabaseTables.staff} (branch_id)',
    'CREATE INDEX idx_sync_queue_created ON ${DatabaseTables.syncQueue} (created_at)',
  ];
}
