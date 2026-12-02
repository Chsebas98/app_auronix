import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:dartz/dartz.dart';

abstract class TripHistoryRepository {
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int userId,
    required int page,
    required int size,
  });

  Future<Either<Failure, TripDetail>> getTripDetail(int tripId);
}
