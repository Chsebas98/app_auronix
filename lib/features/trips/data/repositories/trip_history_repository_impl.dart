import 'package:auronix_app/app/network/history_profile_error_mapper.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/data/datasources/trip_history_remote_data_source.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';

class TripHistoryRepositoryImpl implements TripHistoryRepository {
  TripHistoryRepositoryImpl({required TripHistoryRemoteDataSource remote})
    : _remote = remote;

  final TripHistoryRemoteDataSource _remote;

  @override
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int page,
    required int size,
  }) async {
    if (page < 0 || size <= 0) {
      return const Left(UnexpectedFailure(message: 'Paginación inválida.'));
    }
    try {
      return Right(await _remote.getHistory(page: page, size: size));
    } on DioException catch (error) {
      return Left(historyProfileError(error));
    } catch (_) {
      return const Left(
        UnexpectedFailure(message: 'Respuesta de historial inválida.'),
      );
    }
  }

  @override
  Future<Either<Failure, TripDetail>> getTripDetail(int tripId) async {
    if (tripId <= 0) {
      return const Left(
        UnexpectedFailure(message: 'Identificador de viaje inválido.'),
      );
    }
    try {
      return Right(await _remote.getTripDetail(tripId));
    } on DioException catch (error) {
      return Left(historyProfileError(error, tripDetail: true));
    } catch (_) {
      return const Left(
        UnexpectedFailure(message: 'Respuesta de viaje inválida.'),
      );
    }
  }
}
