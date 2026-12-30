import 'package:flutter_test/flutter_test.dart';
import 'package:hustle_pos/features/staff_branches/data/staff_branch_repository.dart';
import 'package:hustle_pos/features/staff_branches/domain/branch_and_staff.dart';
import 'package:hustle_pos/features/staff_branches/presentation/cubit/staff_branch_cubit.dart';
import 'package:hustle_pos/features/staff_branches/presentation/cubit/staff_branch_state.dart';

void main() {
  group('StaffBranchCubit', () {
    late InMemoryStaffBranchRepository repo;
    late StaffBranchCubit cubit;

    setUp(() {
      repo = InMemoryStaffBranchRepository();
      cubit = StaffBranchCubit(repository: repo);
    });

    tearDown(() async {
      await cubit.close();
    });

    test('loads default Main Branch and Owner staff', () async {
      await cubit.load();

      expect(cubit.state.status, StaffBranchStatus.loaded);
      expect(cubit.state.branches, hasLength(1));
      expect(cubit.state.activeBranch?.name, 'Main Branch');
      expect(cubit.state.staff, hasLength(1));
      expect(cubit.state.activeStaff?.fullName, 'Owner');
    });

    test('adds and switches active branch', () async {
      await cubit.load();
      await cubit.saveBranch(
        name: 'CBD Branch',
        location: 'First Street',
        phone: '+263771000111',
      );

      expect(cubit.state.branches, hasLength(2));
      final cbd = cubit.state.branches.last;
      expect(cbd.name, 'CBD Branch');

      await cubit.setActiveBranch(cbd.id);
      expect(cubit.state.activeBranchId, cbd.id);
      expect(cubit.state.activeBranch?.name, 'CBD Branch');
    });

    test('adds staff member with PIN and switches active cashier', () async {
      await cubit.load();
      await cubit.saveStaffMember(
        fullName: 'Rudo Moyo',
        branchId: 'main',
        role: StaffRole.cashier,
        pin: '1234',
      );

      expect(cubit.state.staff, hasLength(2));
      final cashier = cubit.state.staff.last;
      expect(cashier.fullName, 'Rudo Moyo');
      expect(cashier.hasPin, isTrue);

      await cubit.setActiveStaff(cashier.id);
      expect(cubit.state.activeStaffId, cashier.id);
      expect(cubit.state.activeStaff?.fullName, 'Rudo Moyo');
    });
  });
}
