import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:equatable/equatable.dart';

class PaginatedTrips extends Equatable {
  PaginatedTrips({
    required List<TripSummary> content,
    required this.page,
    required this.totalPages,
  }) : content = List.unmodifiable(content);

  /// La paginación usa índices desde cero.
  final List<TripSummary> content;
  final int page;
  final int totalPages;

  bool get hasNextPage => page < totalPages - 1;

  @override
  List<Object?> get props => [content, page, totalPages];
}
