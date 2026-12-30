import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';

enum BusinessSetupStatus {
  initial,
  loading,
  editing,
  saving,
  completed,
  failure,
}

class BusinessSetupState extends Equatable {
  const BusinessSetupState({
    this.status = BusinessSetupStatus.initial,
    this.profile = const BusinessProfile.initial(),
    this.errorMessage,
  });

  final BusinessSetupStatus status;
  final BusinessProfile profile;
  final String? errorMessage;

  BusinessSetupState copyWith({
    BusinessSetupStatus? status,
    BusinessProfile? profile,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BusinessSetupState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [status, profile, errorMessage];
}
