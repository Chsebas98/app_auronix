import 'dart:async';

import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_position_sender.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_trip_socket.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/complete_trip_result.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_entity.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/repository/trip_repository.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/accept_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/complete_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/get_available_trips_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/rate_passenger_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/reject_trip_usecase.dart';
import 'package:auronix_app/features/trips/domain/usecases/driver/start_trip_usecase.dart';
import 'package:auronix_app/features/trips/presentation/bloc/driver-bloc/driver_trip_bloc.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTripRepository implements TripRepository {
  int acceptCalls = 0;
  int startCalls = 0;
  int completeCalls = 0;
  TripStatus acceptedStatus = TripStatus.aceptado;
  Completer<Either<Failure, TripEntity>>? pendingStart;

  @override
  Future<Either<Failure, List<TripEntity>>> getAvailableTrips(
    int userId,
  ) async => Right([_trip(TripStatus.solicitado)]);

  @override
  Future<Either<Failure, TripEntity>> acceptTrip({
    required int userId,
    required int tripId,
  }) async {
    acceptCalls++;
    return Right(_trip(acceptedStatus));
  }

  @override
  Future<Either<Failure, TripEntity>> startTrip({
    required int userId,
    required int tripId,
  }) {
    startCalls++;
    return pendingStart?.future ??
        Future.value(Right(_trip(TripStatus.enCurso)));
  }

  @override
  Future<Either<Failure, CompleteTripResult>> completeTrip({
    required int userId,
    required int tripId,
    required double distanciaFinalKm,
    required int duracionMinutos,
  }) async {
    completeCalls++;
    return const Right(
      CompleteTripResult(
        id: 1,
        estado: 'COMPLETADO',
        precioTotal: 4.5,
        comisionMonto: 1,
        montoConductor: 3.5,
        fechaFin: '2026-11-24T00:00:00Z',
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopPositionSender extends DriverPositionSender {
  _NoopPositionSender()
    : super(wsManager: WebSocketManager(wsBaseUrl: 'ws://fake'));

  @override
  void start(int driverId) {}

  @override
  void stop() {}
}

TripEntity _trip(TripStatus status) => TripEntity(
  id: 1,
  codigoViaje: 'VJ-ABCDE',
  passengerId: 7,
  cooperativaId: 1,
  origenLatitud: -0.1,
  origenLongitud: -78.5,
  origenDireccion: 'Origen',
  destinoLatitud: -0.2,
  destinoLongitud: -78.4,
  destinoDireccion: 'Destino',
  distanciaKm: 3.2,
  precioTotal: 4.5,
  estado: status,
  fechaSolicitud: '2026-11-24T00:00:00Z',
);

void main() {
  late _FakeTripRepository repo;
  late DriverTripBloc bloc;

  setUp(() {
    repo = _FakeTripRepository();
    bloc = DriverTripBloc(
      getAvailableTrips: GetAvailableTripsUseCase(repo),
      acceptTrip: AcceptTripUseCase(repo),
      rejectTrip: RejectTripUseCase(repo),
      startTrip: StartTripUseCase(repo),
      completeTrip: CompleteTripUseCase(repo),
      ratePassenger: RatePassengerUseCase(repo),
      socket: DriverTripSocket(serverUrl: 'ws://fake'),
      positionSender: _NoopPositionSender(),
    );
  });

  tearDown(() => bloc.close());

  Future<void> accept() async {
    bloc.add(const DriverTripAcceptEvent(userId: 7, tripId: 1, requestId: '1'));
    await pumpEventQueue();
  }

  Future<void> start({int tripId = 1}) async {
    bloc.add(DriverTripStartEvent(userId: 7, tripId: tripId));
    await pumpEventQueue();
  }

  Future<void> complete() async {
    bloc.add(
      const DriverTripCompleteEvent(
        userId: 7,
        tripId: 1,
        distanciaFinalKm: 3.2,
        duracionMinutos: 10,
      ),
    );
    await pumpEventQueue();
  }

  void expectInvalid() {
    expect(bloc.state.status, DriverTripStatus.error);
    expect(bloc.state.errorMessage, 'Transición de estado inválida');
  }

  test('T33-C4: cargar viajes cercanos activa la disponibilidad', () async {
    final statuses = <DriverTripStatus>[];
    final subscription = bloc.stream.listen(
      (state) => statuses.add(state.status),
    );
    bloc.add(const DriverTripLoadNearbyEvent(userId: 7));
    await pumpEventQueue();

    expect(
      statuses,
      containsAllInOrder([DriverTripStatus.loading, DriverTripStatus.ready]),
    );
    expect(bloc.state.nearbyRequests.single.id, '1');
    await subscription.cancel();
  });

  test('T33-C3: sin viaje activo no se inicia ni completa', () async {
    await start();
    expectInvalid();
    expect(repo.startCalls, 0);

    await complete();
    expectInvalid();
    expect(repo.completeCalls, 0);
  });

  test(
    'T33-C3: rechaza saltos y viajes distintos sin llamar al repositorio',
    () async {
      repo.acceptedStatus = TripStatus.solicitado;
      await accept();
      await start();
      expectInvalid();
      expect(repo.startCalls, 0);
      await complete();
      expectInvalid();
      expect(repo.completeCalls, 0);

      repo.acceptedStatus = TripStatus.aceptado;
      await accept();
      await start(tripId: 2);
      expectInvalid();
      expect(repo.startCalls, 0);
      await complete();
      expectInvalid();
      expect(repo.completeCalls, 0);
    },
  );

  test(
    'T33-C3: permite el flujo válido y rechaza acciones repetidas',
    () async {
      await accept();
      expect(bloc.state.status, DriverTripStatus.accepted);
      await accept();
      expectInvalid();
      expect(repo.acceptCalls, 1);

      await start();
      expect(bloc.state.status, DriverTripStatus.inProgress);
      await start();
      expectInvalid();
      expect(repo.startCalls, 1);
      expect(bloc.state.isTripInProgress, isTrue);

      await complete();
      expect(bloc.state.status, DriverTripStatus.completed);
      await complete();
      expectInvalid();
      expect(repo.completeCalls, 1);
    },
  );

  test(
    'T33-C3: bloquea doble tap mientras la transición está pendiente',
    () async {
      await accept();
      repo.pendingStart = Completer<Either<Failure, TripEntity>>();
      await start();
      await start();
      expectInvalid();
      expect(repo.startCalls, 1);

      repo.pendingStart!.complete(Right(_trip(TripStatus.enCurso)));
      await pumpEventQueue();
      expect(bloc.state.status, DriverTripStatus.inProgress);
    },
  );
}
