import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_backup_service.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Represents a shop tenant row in Supabase `public.shops`.
class CloudShopRecord extends Equatable {
  const CloudShopRecord({
    required this.id,
    required this.ownerUserId,
    required this.businessName,
    required this.plan,
    this.ownerName,
    this.ownerPhone,
    this.ownerEmail,
    this.approvalStatus = 'approved',
    this.registrationNotes,
    this.approvedAt,
    this.subscriptionExpiresAt,
    this.isWaived = false,
    this.waiverReason,
    this.isSuspended = false,
    this.lastSyncedAt,
  });

  final String id;
  final String ownerUserId;
  final String businessName;
  final String plan;
  final String? ownerName;
  final String? ownerPhone;
  final String? ownerEmail;
  final String approvalStatus;
  final String? registrationNotes;
  final DateTime? approvedAt;
  final DateTime? subscriptionExpiresAt;
  final bool isWaived;
  final String? waiverReason;
  final bool isSuspended;
  final DateTime? lastSyncedAt;

  bool get isPendingApproval => approvalStatus == 'pending';
  bool get isApproved => approvalStatus == 'approved';
  bool get isRejected => approvalStatus == 'rejected';

  /// True when the shop is approved and allowed to use Pro Cloud Sync & Backups.
  bool get hasProAccess {
    if (isSuspended || isRejected || !isApproved) return false;
    if (isWaived) return true;
    if (plan != 'pro') return false;
    final expires = subscriptionExpiresAt;
    return expires == null || expires.isAfter(DateTime.now());
  }

  String get entitlementLabel {
    if (isSuspended) return 'SUSPENDED';
    if (isRejected) return 'REJECTED';
    if (isPendingApproval) return 'PENDING APPROVAL';
    if (isWaived) return 'WAIVED (PRO)';
    if (hasProAccess) return 'PRO';
    return 'FREE';
  }

  factory CloudShopRecord.fromMap(Map<String, dynamic> map) {
    final expStr = map['subscription_expires_at'] as String?;
    final syncStr = map['last_synced_at'] as String?;
    final approvedStr = map['approved_at'] as String?;
    return CloudShopRecord(
      id: map['id'] as String,
      ownerUserId: map['owner_user_id'] as String,
      businessName: map['business_name'] as String? ?? 'Unnamed Shop',
      plan: map['plan'] as String? ?? 'free',
      ownerName: map['owner_name'] as String?,
      ownerPhone: map['owner_phone'] as String?,
      ownerEmail: map['owner_email'] as String?,
      approvalStatus: map['approval_status'] as String? ?? 'pending',
      registrationNotes: map['registration_notes'] as String?,
      approvedAt: approvedStr != null ? DateTime.tryParse(approvedStr) : null,
      subscriptionExpiresAt:
          expStr != null ? DateTime.tryParse(expStr) : null,
      isWaived: map['is_waived'] as bool? ?? false,
      waiverReason: map['waiver_reason'] as String?,
      isSuspended: map['is_suspended'] as bool? ?? false,
      lastSyncedAt: syncStr != null ? DateTime.tryParse(syncStr) : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        ownerUserId,
        businessName,
        plan,
        ownerName,
        ownerPhone,
        ownerEmail,
        approvalStatus,
        registrationNotes,
        approvedAt,
        subscriptionExpiresAt,
        isWaived,
        waiverReason,
        isSuspended,
        lastSyncedAt,
      ];
}

class PendingSyncItem {
  const PendingSyncItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.summary,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String summary;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;
}

class CloudSyncSummary {
  const CloudSyncSummary({
    this.syncedSales = 0,
    this.unsyncedSales = 0,
    this.syncedExpenses = 0,
    this.unsyncedExpenses = 0,
    this.syncedMovements = 0,
    this.unsyncedMovements = 0,
    this.totalProducts = 0,
    this.pendingItems = const [],
  });

  final int syncedSales;
  final int unsyncedSales;
  final int syncedExpenses;
  final int unsyncedExpenses;
  final int syncedMovements;
  final int unsyncedMovements;
  final int totalProducts;
  final List<PendingSyncItem> pendingItems;

  int get totalPending => pendingItems.length;
}

class CloudMonitorSnapshot {
  const CloudMonitorSnapshot({
    this.sales = const [],
    this.expenses = const [],
    this.products = const [],
    this.saleItemsBySaleId = const {},
  });

  final List<Map<String, dynamic>> sales;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> products;
  final Map<String, List<Map<String, dynamic>>> saleItemsBySaleId;
}

/// Coordinates Supabase `.db` Storage backups and incremental `sync_queue`
/// uploads while keeping local SQLite as the offline-first source of truth.
class CloudSyncService {
  CloudSyncService._();

  static final CloudSyncService instance = CloudSyncService._();
  static const String backupBucket = 'shop-backups';
  static const int maxRetainedBackups = 3;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _syncInProgress = false;
  String? _selectedShopId;
  bool? _autoSyncEnabled;

  SupabaseClient get _client => SupabaseService.instance.client;

  /// Returns true when the device has an active network connection.
  Future<bool> isOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// Emits connectivity changes as a simple online/offline boolean stream.
  Stream<bool> get onConnectivityChanged => Connectivity()
      .onConnectivityChanged
      .map((results) => results.any((r) => r != ConnectivityResult.none))
      .distinct();

  Future<File?> _autoSyncFile() async {
    if (kIsWeb) return null;
    final dbPath = await AppDatabase.instance.getDatabasePath();
    return File(p.join(p.dirname(dbPath), 'auto_sync_enabled.txt'));
  }

  /// Returns whether automatic background syncing is enabled (default: true).
  Future<bool> isAutoSyncEnabled() async {
    if (_autoSyncEnabled != null) return _autoSyncEnabled!;
    try {
      final file = await _autoSyncFile();
      if (file != null && await file.exists()) {
        final content = (await file.readAsString()).trim().toLowerCase();
        _autoSyncEnabled = content != 'false';
        return _autoSyncEnabled!;
      }
    } catch (_) {
      // Fallback to true.
    }
    _autoSyncEnabled = true;
    return true;
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    _autoSyncEnabled = enabled;
    try {
      final file = await _autoSyncFile();
      if (file != null) {
        await file.parent.create(recursive: true);
        await file.writeAsString(enabled ? 'true' : 'false', flush: true);
      }
    } catch (_) {
      // Non-fatal.
    }
    if (enabled) {
      unawaited(tryAutoSync());
    }
  }

  Future<File?> _selectedShopFile() async {
    if (kIsWeb) return null;
    final dbPath = await AppDatabase.instance.getDatabasePath();
    return File(p.join(p.dirname(dbPath), 'cloud_shop_id.txt'));
  }

  Future<String?> getSelectedShopId() async {
    if (_selectedShopId != null && _selectedShopId!.isNotEmpty) {
      return _selectedShopId;
    }
    try {
      final file = await _selectedShopFile();
      if (file != null && await file.exists()) {
        final content = (await file.readAsString()).trim();
        if (content.isNotEmpty) {
          _selectedShopId = content;
          return content;
        }
      }
    } catch (_) {
      // Non-fatal fallback to first owned shop.
    }
    return null;
  }

  Future<void> setSelectedShopId(String? shopId) async {
    _selectedShopId = shopId;
    try {
      final file = await _selectedShopFile();
      if (file == null) return;
      if (shopId == null || shopId.isEmpty) {
        if (await file.exists()) await file.delete();
      } else {
        await file.parent.create(recursive: true);
        await file.writeAsString(shopId, flush: true);
      }
    } catch (_) {
      // Non-fatal.
    }
  }

  /// Returns all shops owned by the currently signed-in Supabase user.
  Future<List<CloudShopRecord>> listOwnedShops() async {
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) {
      return const [];
    }
    final rows = await _client
        .from('shops')
        .select()
        .eq('owner_user_id', user.id)
        .order('created_at', ascending: true);
    return rows.map(CloudShopRecord.fromMap).toList();
  }

  /// Starts listening for network connectivity to auto-sync pending items
  /// in the background for approved Pro/Waived shops.
  void startAutoSync() {
    if (_connectivitySub != null) return;
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) {
        unawaited(tryAutoSync());
      }
    });
    unawaited(tryAutoSync());
  }

  Future<void> stopAutoSync() async {
    await _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  /// Permanently deletes the signed-in user's cloud account, shops, and cloud
  /// backups via `public.delete_my_account()`, leaving local SQLite intact.
  Future<void> deleteCloudAccount() async {
    if (!SupabaseService.instance.isReady ||
        SupabaseService.instance.currentUser == null) {
      throw StateError('No cloud account is signed in.');
    }
    await _client.rpc('delete_my_account');
    await setSelectedShopId(null);
    try {
      await SupabaseService.instance.signOut();
    } catch (_) {
      // Session is already invalidated once auth.users row is deleted.
    }
  }

  void notifyLocalChange() {
    unawaited(tryAutoSync());
  }

  /// Realtime stream of sales for [shopId] so a second device can watch live.
  Stream<List<Map<String, dynamic>>> watchShopSales(String shopId) {
    return _client
        .from('sales')
        .stream(primaryKey: ['id'])
        .eq('shop_id', shopId)
        .order('created_at', ascending: false)
        .limit(50);
  }

  /// Loads recent sales, sale items, expenses, and products from Supabase.
  Future<CloudMonitorSnapshot> fetchCloudMonitorSnapshot(String shopId) async {
    final salesRows = await _client
        .from('sales')
        .select()
        .eq('shop_id', shopId)
        .order('created_at', ascending: false)
        .limit(50);
    final sales = List<Map<String, dynamic>>.from(salesRows);

    final saleIds = sales.map((s) => s['id'] as String).toList();
    final itemsBySale = <String, List<Map<String, dynamic>>>{};
    if (saleIds.isNotEmpty) {
      final itemRows = await _client
          .from('sale_items')
          .select()
          .eq('shop_id', shopId)
          .inFilter('sale_id', saleIds);
      for (final raw in itemRows) {
        final item = Map<String, dynamic>.from(raw);
        final sid = item['sale_id'] as String?;
        if (sid != null) {
          itemsBySale.putIfAbsent(sid, () => []).add(item);
        }
      }
    }

    final expenseRows = await _client
        .from('expenses')
        .select()
        .eq('shop_id', shopId)
        .order('created_at', ascending: false)
        .limit(50);
    final expenses = List<Map<String, dynamic>>.from(expenseRows);

    final productRows = await _client
        .from('products')
        .select()
        .eq('shop_id', shopId)
        .isFilter('deleted_at', null)
        .order('name', ascending: true);
    final products = List<Map<String, dynamic>>.from(productRows);

    return CloudMonitorSnapshot(
      sales: sales,
      expenses: expenses,
      products: products,
      saleItemsBySaleId: itemsBySale,
    );
  }

  /// Best-effort background sync; never throws or blocks offline POS usage.
  Future<int> tryAutoSync() async {
    if (_syncInProgress) return 0;
    if (!await isAutoSyncEnabled()) return 0;
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) return 0;

    try {
      final pending = await pendingSyncCount();
      if (pending == 0) return 0;

      final shops = await listOwnedShops();
      if (shops.isEmpty) return 0;

      final selectedId = await getSelectedShopId();
      final shop = shops.firstWhere(
        (s) => s.id == selectedId,
        orElse: () => shops.first,
      );
      if (!shop.hasProAccess) return 0;
      return await syncPendingQueue(shop);
    } catch (_) {
      return 0;
    }
  }

  Future<CloudShopRecord?> ensureShopLinked(BusinessProfile profile) async {
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) return null;

    final shops = await listOwnedShops();
    if (shops.isNotEmpty) {
      final selectedId = await getSelectedShopId();
      final matched = shops.where((s) => s.id == selectedId).firstOrNull;
      final active = matched ?? shops.first;
      if (matched == null) {
        await setSelectedShopId(active.id);
      }
      return active;
    }

    final inserted = await _client
        .from('shops')
        .insert({
          'owner_user_id': user.id,
          'business_name': profile.businessName.isEmpty
              ? 'My Shop'
              : profile.businessName,
          'owner_email': user.email,
          'shop_type': profile.shopType,
          'enabled_modules': profile.enabledModules.map((m) => m.id).toList(),
          'primary_currency': profile.primaryCurrency.code,
          'zig_rate_per_usd': profile.zigRatePerUsd,
        })
        .select()
        .single();

    final created = CloudShopRecord.fromMap(inserted);
    await setSelectedShopId(created.id);
    return created;
  }

  /// Creates or updates the signed-in owner's shop registration for admin approval.
  Future<CloudShopRecord?> registerShop({
    required BusinessProfile profile,
    required String shopName,
    required String ownerName,
    required String ownerPhone,
    String? notes,
  }) async {
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) return null;

    final existing = await _client
        .from('shops')
        .select()
        .eq('owner_user_id', user.id)
        .limit(1);

    final payload = {
      'business_name': shopName.trim(),
      'owner_name': ownerName.trim(),
      'owner_phone': ownerPhone.trim(),
      'owner_email': user.email,
      'registration_notes':
          (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
      'shop_type': profile.shopType,
      'enabled_modules': profile.enabledModules.map((m) => m.id).toList(),
      'primary_currency': profile.primaryCurrency.code,
      'zig_rate_per_usd': profile.zigRatePerUsd,
    };

    if (existing.isNotEmpty) {
      final updated = await _client
          .from('shops')
          .update(payload)
          .eq('id', existing.first['id'] as String)
          .select()
          .single();
      final shop = CloudShopRecord.fromMap(updated);
      await setSelectedShopId(shop.id);
      return shop;
    }

    final inserted = await _client
        .from('shops')
        .insert({
          'owner_user_id': user.id,
          ...payload,
        })
        .select()
        .single();

    final created = CloudShopRecord.fromMap(inserted);
    await setSelectedShopId(created.id);
    return created;
  }

  /// Registers an additional separate shop under the same owner email.
  Future<CloudShopRecord?> createAdditionalShop({
    required BusinessProfile profile,
    required String shopName,
    required String ownerName,
    required String ownerPhone,
    String? notes,
  }) async {
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) return null;

    final inserted = await _client
        .from('shops')
        .insert({
          'owner_user_id': user.id,
          'business_name': shopName.trim(),
          'owner_name': ownerName.trim(),
          'owner_phone': ownerPhone.trim(),
          'owner_email': user.email,
          'registration_notes':
              (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
          'shop_type': profile.shopType,
          'enabled_modules': profile.enabledModules.map((m) => m.id).toList(),
          'primary_currency': profile.primaryCurrency.code,
          'zig_rate_per_usd': profile.zigRatePerUsd,
        })
        .select()
        .single();

    final created = CloudShopRecord.fromMap(inserted);
    await setSelectedShopId(created.id);
    return created;
  }

  Future<int> pendingSyncCount() async {
    try {
      final db = await AppDatabase.instance.database;
      final rows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM ${DatabaseTables.syncQueue}',
      );
      return (rows.first['cnt'] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Returns synced vs unsynced counts across tables plus recent queued items.
  Future<CloudSyncSummary> getSyncSummary() async {
    try {
      final db = await AppDatabase.instance.database;

      Future<(int synced, int unsynced)> countTable(String table) async {
        final rows = await db.rawQuery(
          'SELECT sync_status, COUNT(*) AS cnt FROM $table GROUP BY sync_status',
        );
        var synced = 0;
        var unsynced = 0;
        for (final row in rows) {
          final status = row['sync_status'] as String?;
          final cnt = (row['cnt'] as int?) ?? 0;
          if (status == 'synced') {
            synced += cnt;
          } else {
            unsynced += cnt;
          }
        }
        return (synced, unsynced);
      }

      final sales = await countTable(DatabaseTables.sales);
      final expenses = await countTable(DatabaseTables.expenses);
      final movements = await countTable(DatabaseTables.stockMovements);
      final productRows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM ${DatabaseTables.products} WHERE deleted_at IS NULL',
      );
      final totalProducts = (productRows.first['cnt'] as int?) ?? 0;

      final queueRows = await db.query(
        DatabaseTables.syncQueue,
        orderBy: 'created_at DESC',
        limit: 20,
      );
      final pendingItems = queueRows.map((row) {
        final entityType = row['entity_type'] as String? ?? 'item';
        var summary = entityType.toUpperCase();
        try {
          final payload =
              jsonDecode(row['payload_json'] as String) as Map<String, dynamic>;
          summary = switch (entityType) {
            'sale' =>
              'Sale ${payload['receipt_number'] ?? ''} (\$${(payload['total_usd'] as num?)?.toStringAsFixed(2) ?? '0.00'})',
            'expense' =>
              'Expense: ${payload['description'] ?? payload['category'] ?? ''}',
            'product' => 'Product: ${payload['name'] ?? ''}',
            'stock_movement' =>
              'Stock (${payload['movement_type'] ?? ''}): ${payload['quantity_delta'] ?? 0}',
            _ => entityType,
          };
        } catch (_) {}
        return PendingSyncItem(
          id: row['id'] as String,
          entityType: entityType,
          entityId: row['entity_id'] as String? ?? '',
          summary: summary,
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
              DateTime.now(),
          attempts: (row['attempts'] as int?) ?? 0,
          lastError: row['last_error'] as String?,
        );
      }).toList();

      return CloudSyncSummary(
        syncedSales: sales.$1,
        unsyncedSales: sales.$2,
        syncedExpenses: expenses.$1,
        unsyncedExpenses: expenses.$2,
        syncedMovements: movements.$1,
        unsyncedMovements: movements.$2,
        totalProducts: totalProducts,
        pendingItems: pendingItems,
      );
    } catch (_) {
      return const CloudSyncSummary();
    }
  }

  /// Uploads a `.db` snapshot to Supabase Storage and keeps only the latest 3.
  Future<String> uploadCloudBackup(CloudShopRecord shop) async {
    if (!shop.hasProAccess) {
      throw StateError(
        'Cloud backup requires an active Pro or Waived plan.',
      );
    }
    if (kIsWeb) {
      throw UnsupportedError('SQLite file backups are not supported on Web.');
    }

    final db = AppDatabase.instance;
    final dbPath = await db.getDatabasePath();
    final dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      await db.database;
    }

    await db.close();
    final bytes = await dbFile.readAsBytes();
    await db.database;

    final stamp = DateFormat('yyyy-MM-dd_HHmmss').format(DateTime.now());
    final fileName = 'hustle_pos_$stamp.db';
    final objectPath = '${shop.id}/$fileName';

    await _client.storage.from(backupBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'application/octet-stream',
            upsert: true,
          ),
        );

    await _rotateOldBackups(shop.id);
    return fileName;
  }

  Future<void> _rotateOldBackups(String shopId) async {
    try {
      final files = await _client.storage.from(backupBucket).list(path: shopId);
      if (files.length <= maxRetainedBackups) return;

      files.sort((a, b) => b.name.compareTo(a.name));
      final toDelete = files
          .skip(maxRetainedBackups)
          .map((f) => '$shopId/${f.name}')
          .toList();
      if (toDelete.isNotEmpty) {
        await _client.storage.from(backupBucket).remove(toDelete);
      }
    } catch (_) {
      // Non-fatal: rotation failure should not block the backup itself.
    }
  }

  Future<List<FileObject>> listCloudBackups(String shopId) async {
    final files = await _client.storage.from(backupBucket).list(path: shopId);
    files.sort((a, b) => b.name.compareTo(a.name));
    return files;
  }

  Future<void> restoreCloudBackup(String shopId, String fileName) async {
    if (kIsWeb) {
      throw UnsupportedError('SQLite restore is not supported on Web.');
    }

    final bytes = await _client.storage
        .from(backupBucket)
        .download('$shopId/$fileName');

    if (!DatabaseBackupService.isValidSqliteBytes(bytes)) {
      throw const FormatException('Downloaded cloud file is not a valid .db.');
    }

    final db = AppDatabase.instance;
    final dbPath = await db.getDatabasePath();
    await db.close();

    final dbFile = File(dbPath);
    await dbFile.parent.create(recursive: true);
    await dbFile.writeAsBytes(bytes, flush: true);
    await db.database;
  }

  /// Drains pending `sync_queue` events to Supabase Postgres.
  Future<int> syncPendingQueue(CloudShopRecord shop) async {
    if (!shop.hasProAccess) {
      throw StateError(
        'Online sync requires an active Pro or Waived plan.',
      );
    }
    if (_syncInProgress) return 0;
    _syncInProgress = true;

    try {
      final db = await AppDatabase.instance.database;
      var syncedCount = 0;
      final failedQueueIds = <String>{};

      while (true) {
        final queueRows = await db.query(
          DatabaseTables.syncQueue,
          orderBy: 'created_at ASC',
          limit: 50,
        );
        final batch = queueRows
            .where((row) => !failedQueueIds.contains(row['id'] as String))
            .toList();
        if (batch.isEmpty) break;

        for (final qRow in batch) {
          final queueId = qRow['id'] as String;
          final entityType = qRow['entity_type'] as String;
          final entityId = qRow['entity_id'] as String;
          final payload =
              jsonDecode(qRow['payload_json'] as String) as Map<String, dynamic>;

          try {
            if (entityType == 'sale') {
              await _upsertSaleWithItems(db, shop, payload);
            } else if (entityType == 'expense') {
              await _upsertExpense(db, shop, payload);
            } else if (entityType == 'product') {
              await _upsertProduct(shop, payload);
            } else if (entityType == 'stock_movement') {
              await _upsertStockMovement(db, shop, payload);
            }

            await db.delete(
              DatabaseTables.syncQueue,
              where: 'id = ?',
              whereArgs: [queueId],
            );
            syncedCount += 1;
          } catch (e) {
            failedQueueIds.add(queueId);
            await db.rawUpdate(
              'UPDATE ${DatabaseTables.syncQueue} SET attempts = attempts + 1, last_error = ? WHERE id = ?',
              [e.toString(), queueId],
            );
          }
        }
      }

      if (syncedCount > 0) {
        await _client.from('shops').update({
          'last_synced_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', shop.id);
      }

      return syncedCount;
    } finally {
      _syncInProgress = false;
    }
  }

  /// Pushes all existing local products, sales, stock movements, and expenses
  /// to Supabase Postgres (ideal when a live shop first enables Cloud Sync).
  Future<int> syncAllLocalData(CloudShopRecord shop) async {
    if (!shop.hasProAccess) {
      throw StateError(
        'Online sync requires an active Pro or Waived plan.',
      );
    }
    if (_syncInProgress) return 0;
    _syncInProgress = true;

    try {
      final db = await AppDatabase.instance.database;
      var totalSynced = 0;

      final productRows = await db.query(DatabaseTables.products);
      for (final row in productRows) {
        await _upsertProduct(shop, row);
        totalSynced += 1;
      }

      final saleRows = await db.query(
        DatabaseTables.sales,
        orderBy: 'created_at ASC',
      );
      for (final row in saleRows) {
        await _upsertSaleWithItems(db, shop, row);
        totalSynced += 1;
      }

      final movementRows = await db.query(
        DatabaseTables.stockMovements,
        orderBy: 'created_at ASC',
      );
      for (final row in movementRows) {
        await _upsertStockMovement(db, shop, row);
        totalSynced += 1;
      }

      final expenseRows = await db.query(
        DatabaseTables.expenses,
        orderBy: 'created_at ASC',
      );
      for (final row in expenseRows) {
        await _upsertExpense(db, shop, row);
        totalSynced += 1;
      }

      await db.delete(DatabaseTables.syncQueue);
      await _client.from('shops').update({
        'last_synced_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', shop.id);

      return totalSynced;
    } finally {
      _syncInProgress = false;
    }
  }

  Future<void> _upsertProduct(
    CloudShopRecord shop,
    Map<String, dynamic> payload,
  ) async {
    await _client.from('products').upsert({
      'id': payload['id'],
      'shop_id': shop.id,
      'branch_id': 'main',
      'module_id': payload['module_id'] ?? 'groceries',
      'name': payload['name'],
      'sku': payload['sku'],
      'barcode': payload['barcode'],
      'category': payload['category'] ?? 'General',
      'price_usd': payload['price_usd'],
      'cost_usd': payload['cost_usd'] ?? 0,
      'unit_type': payload['unit_type'] ?? 'unit',
      'stock_qty': payload['stock_qty'] ?? 0,
      'reorder_level': payload['reorder_level'] ?? 5,
      'is_favorite': _toBool(payload['is_favorite']),
      'is_alcoholic': _toBool(payload['is_alcoholic']),
      'expiry_date': payload['expiry_date'],
      'updated_at': payload['updated_at'],
      'deleted_at': payload['deleted_at'],
    });
  }

  Future<void> _upsertSaleWithItems(
    Database db,
    CloudShopRecord shop,
    Map<String, dynamic> payload,
  ) async {
    final saleId = payload['id'] as String;
    await _client.from('sales').upsert({
      'id': saleId,
      'shop_id': shop.id,
      'branch_id': 'main',
      'receipt_number': payload['receipt_number'],
      'currency_code': payload['currency_code'],
      'total_usd': payload['total_usd'],
      'total_zig': payload['total_zig'],
      'exchange_rate': payload['exchange_rate'],
      'payment_method': payload['payment_method'],
      'amount_tendered': payload['amount_tendered'],
      'change_given': payload['change_given'] ?? 0,
      'change_left': payload['change_left'] ?? 0,
      'customer_contact': payload['customer_contact'],
      'created_at': payload['created_at'],
    });

    final itemRows = await db.query(
      DatabaseTables.saleItems,
      where: 'sale_id = ?',
      whereArgs: [saleId],
    );
    if (itemRows.isNotEmpty) {
      await _client.from('sale_items').upsert(
            itemRows
                .map((ir) => {
                      'id': ir['id'],
                      'shop_id': shop.id,
                      'sale_id': saleId,
                      'product_id': ir['product_id'],
                      'product_name': ir['product_name'],
                      'quantity': ir['quantity'],
                      'unit_price_usd': ir['unit_price_usd'],
                      'line_total_usd': ir['line_total_usd'],
                      'is_deposit': _toBool(ir['is_deposit']),
                    })
                .toList(),
          );
    }

    await db.update(
      DatabaseTables.sales,
      {'sync_status': 'synced'},
      where: 'id = ?',
      whereArgs: [saleId],
    );
  }

  Future<void> _upsertStockMovement(
    Database db,
    CloudShopRecord shop,
    Map<String, dynamic> payload,
  ) async {
    final movementId = payload['id'] as String;
    await _client.from('stock_movements').upsert({
      'id': movementId,
      'shop_id': shop.id,
      'branch_id': 'main',
      'product_id': payload['product_id'],
      'movement_type': payload['movement_type'],
      'quantity_delta': payload['quantity_delta'],
      'reason': payload['reason'],
      'reference_id': payload['reference_id'],
      'created_at': payload['created_at'],
    });
    await db.update(
      DatabaseTables.stockMovements,
      {'sync_status': 'synced'},
      where: 'id = ?',
      whereArgs: [movementId],
    );
  }

  Future<void> _upsertExpense(
    Database db,
    CloudShopRecord shop,
    Map<String, dynamic> payload,
  ) async {
    final expenseId = payload['id'] as String;
    await _client.from('expenses').upsert({
      'id': expenseId,
      'shop_id': shop.id,
      'branch_id': 'main',
      'category': payload['category'],
      'description': payload['description'],
      'currency_code': payload['currency_code'],
      'amount_usd': payload['amount_usd'],
      'amount_zig': payload['amount_zig'],
      'exchange_rate': payload['exchange_rate'],
      'payment_method': payload['payment_method'],
      'created_at': payload['created_at'],
    });
    await db.update(
      DatabaseTables.expenses,
      {'sync_status': 'synced'},
      where: 'id = ?',
      whereArgs: [expenseId],
    );
  }

  static bool _toBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    return false;
  }
}
