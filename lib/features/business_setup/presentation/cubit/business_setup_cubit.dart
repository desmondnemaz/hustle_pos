import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/business_setup/data/business_setup_repository.dart';
import 'package:hustle_pos/features/business_setup/domain/business_profile.dart';
import 'package:hustle_pos/features/business_setup/presentation/cubit/business_setup_state.dart';

/// Manages onboarding and module activation for HustlePOS.
class BusinessSetupCubit extends Cubit<BusinessSetupState> {
  BusinessSetupCubit({
    required this._repository,
  }) : super(const BusinessSetupState());

  final BusinessSetupRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: BusinessSetupStatus.loading, clearError: true));
    try {
      final profile = await _repository.loadProfile().timeout(
            const Duration(seconds: 3),
          );
      emit(
        state.copyWith(
          status: profile.isSetupComplete
              ? BusinessSetupStatus.completed
              : BusinessSetupStatus.editing,
          profile: profile,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: BusinessSetupStatus.editing,
          errorMessage: 'Could not load saved setup ($e).',
        ),
      );
    }
  }

  void updateBusinessName(String name) {
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(businessName: name),
        clearError: true,
      ),
    );
  }

  void updateShopType(String shopType, {Set<BusinessModule>? presetModules}) {
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(
          shopType: shopType,
          enabledModules: presetModules ?? state.profile.enabledModules,
        ),
        clearError: true,
      ),
    );
  }

  void toggleModule(BusinessModule module) {
    final nextModules = Set<BusinessModule>.from(state.profile.enabledModules);
    if (!nextModules.add(module)) {
      nextModules.remove(module);
    }
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(enabledModules: nextModules),
        clearError: true,
      ),
    );
  }

  void updatePrimaryCurrency(CurrencyCode currency) {
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(primaryCurrency: currency),
        clearError: true,
      ),
    );
  }

  void updateZigRate(double rate) {
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(zigRatePerUsd: rate),
        clearError: true,
      ),
    );
  }

  Future<void> completeSetup() async {
    final trimmedName = state.profile.businessName.trim();
    if (trimmedName.isEmpty) {
      emit(
        state.copyWith(
          status: BusinessSetupStatus.editing,
          errorMessage: 'Please enter your shop or business name.',
        ),
      );
      return;
    }

    if (state.profile.enabledModules.isEmpty) {
      emit(
        state.copyWith(
          status: BusinessSetupStatus.editing,
          errorMessage: 'Select at least one business module to enable.',
        ),
      );
      return;
    }

    if (state.profile.zigRatePerUsd <= 0) {
      emit(
        state.copyWith(
          status: BusinessSetupStatus.editing,
          errorMessage: 'ZiG exchange rate must be greater than zero.',
        ),
      );
      return;
    }

    emit(state.copyWith(status: BusinessSetupStatus.saving, clearError: true));
    final completedProfile = state.profile.copyWith(
      businessName: trimmedName,
      isSetupComplete: true,
    );
    await _repository.saveProfile(completedProfile);
    emit(
      state.copyWith(
        status: BusinessSetupStatus.completed,
        profile: completedProfile,
        clearError: true,
      ),
    );
  }

  void reopenSetup() {
    emit(
      state.copyWith(
        status: BusinessSetupStatus.editing,
        profile: state.profile.copyWith(isSetupComplete: false),
        clearError: true,
      ),
    );
  }
}
