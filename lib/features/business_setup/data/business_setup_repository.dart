import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';

/// Abstraction for loading and saving the local shop's [BusinessProfile].
abstract interface class BusinessSetupRepository {
  Future<BusinessProfile> loadProfile();

  Future<void> saveProfile(BusinessProfile profile);
}

/// In-memory repository for immediate offline-capable onboarding until
/// `core/database/` SQLite persistence is wired in.
class InMemoryBusinessSetupRepository implements BusinessSetupRepository {
  InMemoryBusinessSetupRepository({
    BusinessProfile initialProfile = const BusinessProfile.initial(),
  }) : _profile = initialProfile;

  BusinessProfile _profile;

  @override
  Future<BusinessProfile> loadProfile() async => _profile;

  @override
  Future<void> saveProfile(BusinessProfile profile) async {
    _profile = profile;
  }
}
