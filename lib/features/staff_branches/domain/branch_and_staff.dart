import 'package:equatable/equatable.dart';

/// Supported roles for shop staff members.
enum StaffRole {
  owner(id: 'owner', label: 'Owner'),
  manager(id: 'manager', label: 'Manager'),
  cashier(id: 'cashier', label: 'Cashier');

  const StaffRole({required this.id, required this.label});

  final String id;
  final String label;

  static StaffRole fromId(String? value) {
    return StaffRole.values.firstWhere(
      (r) => r.id == value,
      orElse: () => StaffRole.cashier,
    );
  }
}

/// Represents a physical shop branch/location.
class Branch extends Equatable {
  const Branch({
    required this.id,
    required this.name,
    this.location,
    this.phone,
    this.isActive = true,
    this.isDefault = false,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String? location;
  final String? phone;
  final bool isActive;
  final bool isDefault;
  final DateTime createdAt;

  Branch copyWith({
    String? id,
    String? name,
    String? location,
    String? phone,
    bool? isActive,
    bool? isDefault,
    DateTime? createdAt,
  }) {
    return Branch(
      id: id ?? this.id,
      name: name ?? this.name,
      location: location ?? this.location,
      phone: phone ?? this.phone,
      isActive: isActive ?? this.isActive,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'location': location,
        'phone': phone,
        'is_active': isActive ? 1 : 0,
        'is_default': isDefault ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory Branch.fromMap(Map<String, dynamic> map) {
    return Branch(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'Main Branch',
      location: map['location'] as String?,
      phone: map['phone'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      isDefault: (map['is_default'] as int? ?? 0) == 1,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        location,
        phone,
        isActive,
        isDefault,
        createdAt,
      ];
}

/// Represents a cashier, manager, or owner operating the POS.
class StaffMember extends Equatable {
  const StaffMember({
    required this.id,
    required this.branchId,
    required this.fullName,
    this.role = StaffRole.cashier,
    this.pin,
    this.isActive = true,
    required this.createdAt,
  });

  final String id;
  final String branchId;
  final String fullName;
  final StaffRole role;
  final String? pin;
  final bool isActive;
  final DateTime createdAt;

  bool get hasPin => pin != null && pin!.trim().isNotEmpty;

  StaffMember copyWith({
    String? id,
    String? branchId,
    String? fullName,
    StaffRole? role,
    String? pin,
    bool clearPin = false,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return StaffMember(
      id: id ?? this.id,
      branchId: branchId ?? this.branchId,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      pin: clearPin ? null : (pin ?? this.pin),
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_id': branchId,
        'full_name': fullName,
        'role': role.id,
        'pin': pin,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory StaffMember.fromMap(Map<String, dynamic> map) {
    return StaffMember(
      id: map['id'] as String,
      branchId: map['branch_id'] as String? ?? 'main',
      fullName: map['full_name'] as String? ?? 'Cashier',
      role: StaffRole.fromId(map['role'] as String?),
      pin: map['pin'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        branchId,
        fullName,
        role,
        pin,
        isActive,
        createdAt,
      ];
}
