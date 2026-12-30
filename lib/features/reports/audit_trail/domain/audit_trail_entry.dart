import 'package:equatable/equatable.dart';

/// Category of event in the unified transaction audit trail.
enum AuditEventType {
  sale(label: 'Sales'),
  expense(label: 'Expenses'),
  stockMovement(label: 'Stock');

  const AuditEventType({required this.label});

  final String label;
}

/// Unified chronological record from `sales`, `expenses`, or `stock_movements`.
class AuditTrailEntry extends Equatable {
  const AuditTrailEntry({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.valueLabel,
    required this.isPositive,
    required this.syncStatus,
    required this.createdAt,
  });

  final String id;
  final AuditEventType type;
  final String title;
  final String subtitle;
  final String valueLabel;
  final bool isPositive;
  final String syncStatus;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        type,
        title,
        subtitle,
        valueLabel,
        isPositive,
        syncStatus,
        createdAt,
      ];
}
