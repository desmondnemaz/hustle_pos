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
  });
}
