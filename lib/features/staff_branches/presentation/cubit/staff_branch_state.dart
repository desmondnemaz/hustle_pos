import 'package:equatable/equatable.dart';
import 'package:hustle_pos/features/staff_branches/domain/branch_and_staff.dart';

enum StaffBranchStatus { initial, loading, loaded, failure }

class StaffBranchState extends Equatable {
  const StaffBranchState({
    this.status = StaffBranchStatus.initial,
    this.branches = const [],
    this.staff = const [],
    this.activeBranchId = 'main',
    this.activeStaffId = 'owner',
    this.errorMessage,
  });

  final StaffBranchStatus status;
  final List<Branch> branches;
  final List<StaffMember> staff;
  final String activeBranchId;
  final String? activeStaffId;
  final String? errorMessage;

  Branch? get activeBranch {
    if (branches.isEmpty) return null;
    return branches.firstWhere(
      (b) => b.id == activeBranchId,
      orElse: () => branches.first,
    );
  }

  StaffMember? get activeStaff {
    if (staff.isEmpty) return null;
    return staff.firstWhere(
      (s) => s.id == activeStaffId,
      orElse: () => staff.first,
    );
  }

  StaffBranchState copyWith({
    StaffBranchStatus? status,
    List<Branch>? branches,
    List<StaffMember>? staff,
    String? activeBranchId,
    String? activeStaffId,
    String? errorMessage,
    bool clearError = false,
  }) {
    return StaffBranchState(
      status: status ?? this.status,
      branches: branches ?? this.branches,
      staff: staff ?? this.staff,
      activeBranchId: activeBranchId ?? this.activeBranchId,
      activeStaffId: activeStaffId ?? this.activeStaffId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        branches,
        staff,
        activeBranchId,
        activeStaffId,
        errorMessage,
      ];
}
