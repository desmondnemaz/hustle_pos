import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/core/sync/cloud_sync_service.dart';

void main() {
  group('CloudShopRecord', () {
    test('fromMap parses all fields and defaults safely', () {
      final shop = CloudShopRecord.fromMap({
        'id': 'shop-1',
        'owner_user_id': 'user-1',
        'business_name': 'KUku Supermarket',
        'plan': 'pro',
        'subscription_expires_at':
            DateTime.now().toUtc().add(const Duration(days: 10)).toIso8601String(),
        'is_waived': false,
        'waiver_reason': null,
        'is_suspended': false,
      });

      expect(shop.id, 'shop-1');
      expect(shop.ownerUserId, 'user-1');
      expect(shop.businessName, 'KUku Supermarket');
      expect(shop.plan, 'pro');
      expect(shop.hasProAccess, isTrue);
      expect(shop.entitlementLabel, 'PRO');
    });

    test('free plan has no Pro access', () {
      const shop = CloudShopRecord(
        id: 's1',
        ownerUserId: 'u1',
        businessName: 'Free Shop',
        plan: 'free',
      );

      expect(shop.hasProAccess, isFalse);
      expect(shop.entitlementLabel, 'FREE');
    });

    test('expired pro plan falls back to FREE', () {
      final shop = CloudShopRecord(
        id: 's2',
        ownerUserId: 'u2',
        businessName: 'Expired Shop',
        plan: 'pro',
        subscriptionExpiresAt:
            DateTime.now().subtract(const Duration(days: 1)),
      );

      expect(shop.hasProAccess, isFalse);
      expect(shop.entitlementLabel, 'FREE');
    });

    test('waived shop grants Pro access even on free plan', () {
      const shop = CloudShopRecord(
        id: 's3',
        ownerUserId: 'u3',
        businessName: 'Founder Shop',
        plan: 'free',
        isWaived: true,
        waiverReason: 'Owner shop',
      );

      expect(shop.hasProAccess, isTrue);
      expect(shop.entitlementLabel, 'WAIVED (PRO)');
    });

    test('suspended shop revokes Pro access even if waived or pro', () {
      const shop = CloudShopRecord(
        id: 's4',
        ownerUserId: 'u4',
        businessName: 'Suspended Shop',
        plan: 'pro',
        isWaived: true,
        isSuspended: true,
      );

      expect(shop.hasProAccess, isFalse);
      expect(shop.entitlementLabel, 'SUSPENDED');
    });

    test('pending approval shop has no Pro access even if plan is pro', () {
      final shop = CloudShopRecord.fromMap({
        'id': 's5',
        'owner_user_id': 'u5',
        'business_name': 'New Tuckshop',
        'owner_name': 'Tatenda Moyo',
        'owner_phone': '+263771234567',
        'owner_email': 'tatenda@example.com',
        'approval_status': 'pending',
        'registration_notes': 'Main branch',
        'plan': 'pro',
      });

      expect(shop.isPendingApproval, isTrue);
      expect(shop.hasProAccess, isFalse);
      expect(shop.entitlementLabel, 'PENDING APPROVAL');
      expect(shop.ownerName, 'Tatenda Moyo');
      expect(shop.ownerPhone, '+263771234567');
    });

    test('rejected shop has no Pro access even if waived', () {
      const shop = CloudShopRecord(
        id: 's6',
        ownerUserId: 'u6',
        businessName: 'Rejected Shop',
        plan: 'pro',
        approvalStatus: 'rejected',
        isWaived: true,
      );

      expect(shop.isRejected, isTrue);
      expect(shop.hasProAccess, isFalse);
      expect(shop.entitlementLabel, 'REJECTED');
    });
  });
}
