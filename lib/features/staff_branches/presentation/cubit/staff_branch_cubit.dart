import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/staff_branches/data/staff_branch_repository.dart';
import 'package:hustle_pos/features/staff_branches/domain/branch_and_staff.dart';
import 'package:hustle_pos/features/staff_branches/presentation/cubit/staff_branch_state.dart';
import 'package:uuid/uuid.dart';

class StaffBranchCubit extends Cubit<StaffBranchState> {
  StaffBranchCubit({required StaffBranchRepository repository})
      : _repository = repository,
        super(const StaffBranchState());

  final StaffBranchRepository _repository;
  static const _uuid = Uuid();

  Future<void> load() async {
    emit(state.copyWith(status: StaffBranchStatus.loading, clearError: true));
    try {
      final branches = await _repository.loadBranches();
      final staff = await _repository.loadStaff();
      final activeBranchId = await _repository.getActiveBranchId();
      final activeStaffId = await _repository.getActiveStaffId();

      emit(
        state.copyWith(
          status: StaffBranchStatus.loaded,
          branches: branches,
          staff: staff,
          activeBranchId: activeBranchId,
          activeStaffId: activeStaffId,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: StaffBranchStatus.failure,
          errorMessage: 'Failed to load staff & branches: $e',
        ),
      );
    }
  }

  Future<void> saveBranch({
    Branch? existing,
    required String name,
    String? location,
    String? phone,
    bool isActive = true,
  }) async {
    final branch = existing != null
        ? existing.copyWith(
            name: name.trim(),
            location: _cleanOptional(location),
            phone: _cleanOptional(phone),
            isActive: isActive,
          )
        : Branch(
            id: _uuid.v4(),
            name: name.trim(),
            location: _cleanOptional(location),
            phone: _cleanOptional(phone),
            isActive: isActive,
            isDefault: state.branches.isEmpty,
            createdAt: DateTime.now(),
          );
    await _repository.saveBranch(branch);
    await load();
  }

  Future<void> setActiveBranch(String branchId) async {
    await _repository.setActiveBranchId(branchId);
    emit(state.copyWith(activeBranchId: branchId));
  }

  Future<void> saveStaffMember({
    StaffMember? existing,
    required String fullName,
    required String branchId,
    required StaffRole role,
    String? pin,
    bool clearPin = false,
    bool isActive = true,
  }) async {
    final cleanedPin = _cleanOptional(pin);
    final member = existing != null
        ? existing.copyWith(
            fullName: fullName.trim(),
            branchId: branchId,
            role: role,
            pin: cleanedPin,
            clearPin: clearPin,
            isActive: isActive,
          )
        : StaffMember(
            id: _uuid.v4(),
            branchId: branchId,
            fullName: fullName.trim(),
            role: role,
            pin: cleanedPin,
            isActive: isActive,
            createdAt: DateTime.now(),
          );
    await _repository.saveStaffMember(member);
    await load();
  }

  Future<void> setActiveStaff(String staffId) async {
    await _repository.setActiveStaffId(staffId);
    emit(state.copyWith(activeStaffId: staffId));
  }

  String? _cleanOptional(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
