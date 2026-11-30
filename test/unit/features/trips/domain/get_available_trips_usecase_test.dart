// Prueba GetAvailableTripsUseCase (T31-C3): el filtrado estricto por
// cooperativa del conductor vive en el use case, no en el datasource (T30
// ya valida ahi que cooperativaId sea un entero positivo) ni en el
// repositorio (unico, compartido con el pasajero). Ver DriverCooperativeInfo
// para el gap de backend que motiva el parametro opcional.

import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/complete_trip_result.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_entity.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/repository/trip_repository.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/get_available_trips_usecase.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTripRepository implements TripRepository {
  List<TripEntity> trips = [];
  Failure? failure;

  @override
  Future<Either<Failure, List<TripEntity>>> getAvailableTrips(int userId) async {
    if (failure != null) return Left(failure!);
    return Right(trips);
  }

  @override
  Future<Either<Failure, TripEntity>> requestTrip({
    required int userId,
    required double origenLatitud,
    required double origenLongitud,
    required String origenDireccion,
    required double destinoLatitud,
    required double destinoLongitud,
    required String destinoDireccion,
    required double distanciaEstimadaKm,
    int? metodoPagoId,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, TripEntity>> getTripStatus({
    required int userId,
    required String codigoViaje,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, void>> cancelTrip({
    required int userId,
    required int tripId,
    required String motivo,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, void>> rateDriver({
    required int userId,
    required int tripId,
    required int calificacion,
    String? comentario,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, TripEntity>> acceptTrip({
    required int userId,
    required int tripId,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, void>> rejectTrip({
    required int userId,
    required int tripId,
    String? motivo,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, TripEntity>> startTrip({
    required int userId,
    required int tripId,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, CompleteTripResult>> completeTrip({
    required int userId,
    required int tripId,
    required double distanciaFinalKm,
    required int duracionMinutos,
  }) => throw UnimplementedError();

  @override
  Future<Either<Failure, void>> ratePassenger({
    required int userId,
    required int tripId,
    required int calificacion,
    String? comentario,
  }) => throw UnimplementedError();
}

TripEntity _offer({required int id, required int cooperativaId}) => TripEntity(
  id: id,
  codigoViaje: 'VJ-$id',
  passengerId: 7,
  cooperativaId: cooperativaId,
  origenLatitud: -0.1,
  origenLongitud: -78.5,
  origenDireccion: 'Origen',
  destinoLatitud: -0.2,
  destinoLongitud: -78.4,
  destinoDireccion: 'Destino',
  distanciaKm: 3.2,
  precioTotal: 4.5,
  estado: TripStatus.solicitado,
  fechaSolicitud: '2026-11-24T00:00:00Z',
);

void main() {
  late _FakeTripRepository repo;
  late GetAvailableTripsUseCase useCase;

  setUp(() {
    repo = _FakeTripRepository();
    useCase = GetAvailableTripsUseCase(repo);
  });

  test(
    'T31-C3: sin driverCooperativaId no filtra, devuelve todas las ofertas',
    () async {
      repo.trips = [
        _offer(id: 1, cooperativaId: 1),
        _offer(id: 2, cooperativaId: 2),
      ];

      final result = await useCase(7);

      expect(
        result.fold((_) => null, (trips) => trips.map((t) => t.id).toList()),
        [1, 2],
      );
    },
  );

  test(
    'T31-C3: con driverCooperativaId descarta estrictamente las ofertas de otra cooperativa',
    () async {
      repo.trips = [
        _offer(id: 1, cooperativaId: 1),
        _offer(id: 2, cooperativaId: 2),
        _offer(id: 3, cooperativaId: 1),
      ];

      final result = await useCase(7, driverCooperativaId: 1);

      expect(
        result.fold((_) => null, (trips) => trips.map((t) => t.id).toList()),
        [1, 3],
      );
    },
  );

  test(
    'T31-C3: si ninguna oferta coincide con la cooperativa, devuelve lista vacia (no error)',
    () async {
      repo.trips = [_offer(id: 1, cooperativaId: 2)];

      final result = await useCase(7, driverCooperativaId: 1);

      expect(result.fold((_) => null, (trips) => trips), isEmpty);
    },
  );

  test(
    'un fallo del repositorio se propaga sin tocarlo, incluso con filtro activo',
    () async {
      repo.failure = const NetworkFailure(message: 'Sin conexión');

      final result = await useCase(7, driverCooperativaId: 1);

      expect(result.isLeft(), isTrue);
      expect(
        result.fold((f) => f.message, (_) => null),
        'Sin conexión',
      );
    },
  );
}
