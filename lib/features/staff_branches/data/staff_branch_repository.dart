import 'package:hustle_pos/core/database/app_database.dart';
import 'package:hustle_pos/core/database/database_schema.dart';
import 'package:hustle_pos/features/staff_branches/domain/branch_and_staff.dart';
import 'package:sqflite/sqflite.dart';

/// Persistence contract for branches, staff, and active terminal selection.
abstract interface class StaffBranchRepository {
  Future<List<Branch>> loadBranches();
  Future<void> saveBranch(Branch branch);
  Future<List<StaffMember>> loadStaff();
  Future<void> saveStaffMember(StaffMember member);
  Future<String> getActiveBranchId();
  Future<void> setActiveBranchId(String branchId);
  Future<String?> getActiveStaffId();
  Future<void> setActiveStaffId(String staffId);
}

class SqliteStaffBranchRepository implements StaffBranchRepository {
  SqliteStaffBranchRepository({AppDatabase? database})
      : _database = database ?? AppDatabase.instance;

  final AppDatabase _database;

  @override
  Future<List<Branch>> loadBranches() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.branches,
      orderBy: 'is_default DESC, created_at ASC',
    );
    return rows.map(Branch.fromMap).toList();
  }

  @override
  Future<void> saveBranch(Branch branch) async {
    final db = await _database.database;
    await db.insert(
      DatabaseTables.branches,
      branch.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<StaffMember>> loadStaff() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.staff,
      orderBy: 'created_at ASC',
    );
    return rows.map(StaffMember.fromMap).toList();
  }

  @override
  Future<void> saveStaffMember(StaffMember member) async {
    final db = await _database.database;
    await db.insert(
      DatabaseTables.staff,
      member.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String> getActiveBranchId() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.businessProfile,
      columns: ['active_branch_id'],
      limit: 1,
    );
    if (rows.isEmpty) return 'main';
    return (rows.first['active_branch_id'] as String?) ?? 'main';
  }

  @override
  Future<void> setActiveBranchId(String branchId) async {
    final db = await _database.database;
    await db.update(
      DatabaseTables.businessProfile,
      {'active_branch_id': branchId},
    );
  }

  @override
  Future<String?> getActiveStaffId() async {
    final db = await _database.database;
    final rows = await db.query(
      DatabaseTables.businessProfile,
      columns: ['active_staff_id'],
      limit: 1,
    );
    if (rows.isEmpty) return 'owner';
    return (rows.first['active_staff_id'] as String?) ?? 'owner';
  }

  @override
  Future<void> setActiveStaffId(String staffId) async {
    final db = await _database.database;
    await db.update(
      DatabaseTables.businessProfile,
      {'active_staff_id': staffId},
    );
  }
}

class InMemoryStaffBranchRepository implements StaffBranchRepository {
  final List<Branch> _branches = [
    Branch(
      id: 'main',
      name: 'Main Branch',
      isActive: true,
      isDefault: true,
      createdAt: DateTime(2026, 1, 1),
    ),
  ];

  final List<StaffMember> _staff = [
    StaffMember(
      id: 'owner',
      branchId: 'main',
      fullName: 'Owner',
      role: StaffRole.owner,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
    ),
  ];

  String _activeBranchId = 'main';
  String? _activeStaffId = 'owner';

  @override
  Future<List<Branch>> loadBranches() async => List.unmodifiable(_branches);

  @override
  Future<void> saveBranch(Branch branch) async {
    final index = _branches.indexWhere((b) => b.id == branch.id);
    if (index >= 0) {
      _branches[index] = branch;
    } else {
      _branches.add(branch);
    }
  }

  @override
  Future<List<StaffMember>> loadStaff() async => List.unmodifiable(_staff);

  @override
  Future<void> saveStaffMember(StaffMember member) async {
    final index = _staff.indexWhere((s) => s.id == member.id);
    if (index >= 0) {
      _staff[index] = member;
    } else {
      _staff.add(member);
    }
  }

  @override
  Future<String> getActiveBranchId() async => _activeBranchId;

  @override
  Future<void> setActiveBranchId(String branchId) async {
    _activeBranchId = branchId;
  }

  @override
  Future<String?> getActiveStaffId() async => _activeStaffId;

  @override
  Future<void> setActiveStaffId(String staffId) async {
    _activeStaffId = staffId;
  }
}
