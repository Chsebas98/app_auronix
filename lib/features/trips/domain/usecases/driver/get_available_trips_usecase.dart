import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_entity.dart';
import 'package:auronix_app/features/trips/domain/repository/trip_repository.dart';
import 'package:dartz/dartz.dart';

class GetAvailableTripsUseCase {
  final TripRepository _repo;
  GetAvailableTripsUseCase(this._repo);

  /// T31-C3: cuando se pasa [driverCooperativaId], descarta estrictamente
  /// las ofertas cuyo `cooperativaId` no coincide con el del conductor
  /// autenticado — ver [DriverCooperativeInfo] para el estado real (y el
  /// gap) de esa fuente de datos. Si se omite, no filtra (compatibilidad
  /// con llamadas existentes).
  Future<Either<Failure, List<TripEntity>>> call(
    int userId, {
    int? driverCooperativaId,
  }) async {
    final result = await _repo.getAvailableTrips(userId);
    if (driverCooperativaId == null) return result;
    return result.map(
      (trips) => trips
          .where((trip) => trip.cooperativaId == driverCooperativaId)
          .toList(),
    );
  }
}
