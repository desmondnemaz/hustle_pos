import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_backup_service.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/core/network/supabase_service.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:intl/intl.dart';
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

/// Coordinates Supabase `.db` Storage backups and incremental `sync_queue`
/// uploads while keeping local SQLite as the offline-first source of truth.
class CloudSyncService {
  CloudSyncService._();

  static final CloudSyncService instance = CloudSyncService._();
  static const String backupBucket = 'shop-backups';
  static const int maxRetainedBackups = 3;

  SupabaseClient get _client => SupabaseService.instance.client;

  Future<CloudShopRecord?> ensureShopLinked(BusinessProfile profile) async {
    final user = SupabaseService.instance.currentUser;
    if (!SupabaseService.instance.isReady || user == null) return null;

    final existing = await _client
        .from('shops')
        .select()
        .eq('owner_user_id', user.id)
        .limit(1);

    if (existing.isNotEmpty) {
      return CloudShopRecord.fromMap(existing.first);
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

    return CloudShopRecord.fromMap(inserted);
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
      return CloudShopRecord.fromMap(updated);
    }

    final inserted = await _client
        .from('shops')
        .insert({
          'owner_user_id': user.id,
          ...payload,
        })
        .select()
        .single();

    return CloudShopRecord.fromMap(inserted);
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

    final db = await AppDatabase.instance.database;
    final queueRows = await db.query(
      DatabaseTables.syncQueue,
      orderBy: 'created_at ASC',
      limit: 50,
    );

    var syncedCount = 0;
    for (final qRow in queueRows) {
      final queueId = qRow['id'] as String;
      final entityType = qRow['entity_type'] as String;
      final entityId = qRow['entity_id'] as String;
      final payload =
          jsonDecode(qRow['payload_json'] as String) as Map<String, dynamic>;

      try {
        if (entityType == 'sale') {
          await _client.from('sales').upsert({
            'id': payload['id'],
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
          await db.update(
            DatabaseTables.sales,
            {'sync_status': 'synced'},
            where: 'id = ?',
            whereArgs: [entityId],
          );
        } else if (entityType == 'expense') {
          await _client.from('expenses').upsert({
            'id': payload['id'],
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
            whereArgs: [entityId],
          );
        }

        await db.delete(
          DatabaseTables.syncQueue,
          where: 'id = ?',
          whereArgs: [queueId],
        );
        syncedCount += 1;
      } catch (e) {
        await db.rawUpdate(
          'UPDATE ${DatabaseTables.syncQueue} SET attempts = attempts + 1, last_error = ? WHERE id = ?',
          [e.toString(), queueId],
        );
      }
    }

    await _client.from('shops').update({
      'last_synced_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', shop.id);

    return syncedCount;
  }
}
