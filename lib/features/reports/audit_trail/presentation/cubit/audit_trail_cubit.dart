import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hustle_pos/features/reports/audit_trail/data/audit_trail_repository.dart';
import 'package:hustle_pos/features/reports/audit_trail/domain/audit_trail_entry.dart';

enum AuditTrailStatus { initial, loading, loaded, failure }

enum AuditDatePreset {
  all(label: 'All Dates'),
  today(label: 'Today'),
  last7Days(label: 'Last 7 Days'),
  custom(label: 'Custom Range');

  const AuditDatePreset({required this.label});

  final String label;
}

class AuditTrailState extends Equatable {
  const AuditTrailState({
    this.status = AuditTrailStatus.initial,
    this.entries = const [],
    this.selectedType,
    this.datePreset = AuditDatePreset.all,
    this.customDateRange,
    this.searchQuery = '',
    this.errorMessage,
  });

  final AuditTrailStatus status;
  final List<AuditTrailEntry> entries;
  final AuditEventType? selectedType;
  final AuditDatePreset datePreset;
  final DateTimeRange? customDateRange;
  final String searchQuery;
  final String? errorMessage;

  List<AuditTrailEntry> get filteredEntries {
    final query = searchQuery.trim().toLowerCase();
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    return entries.where((entry) {
      if (selectedType != null && entry.type != selectedType) {
        return false;
      }

      final local = entry.createdAt.toLocal();
      final entryDay = DateTime(local.year, local.month, local.day);
      switch (datePreset) {
        case AuditDatePreset.all:
          break;
        case AuditDatePreset.today:
          if (entryDay != todayStart) return false;
        case AuditDatePreset.last7Days:
          final sevenDaysAgo = todayStart.subtract(const Duration(days: 6));
          if (entryDay.isBefore(sevenDaysAgo) || entryDay.isAfter(todayStart)) {
            return false;
          }
        case AuditDatePreset.custom:
          final range = customDateRange;
          if (range != null) {
            final start = DateTime(
              range.start.year,
              range.start.month,
              range.start.day,
            );
            final end = DateTime(
              range.end.year,
              range.end.month,
              range.end.day,
            );
            if (entryDay.isBefore(start) || entryDay.isAfter(end)) {
              return false;
            }
          }
      }

      if (query.isEmpty) return true;
      return entry.title.toLowerCase().contains(query) ||
          entry.subtitle.toLowerCase().contains(query);
    }).toList();
  }

  AuditTrailState copyWith({
    AuditTrailStatus? status,
    List<AuditTrailEntry>? entries,
    AuditEventType? selectedType,
    bool clearType = false,
    AuditDatePreset? datePreset,
    DateTimeRange? customDateRange,
    bool clearCustomRange = false,
    String? searchQuery,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuditTrailState(
      status: status ?? this.status,
      entries: entries ?? this.entries,
      selectedType: clearType ? null : (selectedType ?? this.selectedType),
      datePreset: datePreset ?? this.datePreset,
      customDateRange: clearCustomRange
          ? null
          : (customDateRange ?? this.customDateRange),
      searchQuery: searchQuery ?? this.searchQuery,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        status,
        entries,
        selectedType,
        datePreset,
        customDateRange,
        searchQuery,
        errorMessage,
      ];
}

/// Manages chronological transaction audit logs across sales, expenses,
/// and stock movements.
class AuditTrailCubit extends Cubit<AuditTrailState> {
  AuditTrailCubit({required this._repository})
      : super(const AuditTrailState());

  final AuditTrailRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: AuditTrailStatus.loading, clearError: true));
    try {
      final entries = await _repository.loadAuditTrail();
      emit(
        state.copyWith(
          status: AuditTrailStatus.loaded,
          entries: entries,
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: AuditTrailStatus.failure,
          errorMessage: 'Failed to load audit trail: $e',
        ),
      );
    }
  }

  void setFilter(AuditEventType? type) {
    if (type == null || type == state.selectedType) {
      emit(state.copyWith(clearType: true));
    } else {
      emit(state.copyWith(selectedType: type));
    }
  }

  void setDatePreset(AuditDatePreset preset) {
    emit(
      state.copyWith(
        datePreset: preset,
        clearCustomRange: preset != AuditDatePreset.custom,
      ),
    );
  }

  void setCustomDateRange(DateTimeRange range) {
    emit(
      state.copyWith(
        datePreset: AuditDatePreset.custom,
        customDateRange: range,
      ),
    );
  }

  void setSearchQuery(String query) {
    emit(state.copyWith(searchQuery: query));
  }
}
