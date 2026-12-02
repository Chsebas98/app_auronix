import 'dart:async';

import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_position_sender.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_trip_socket.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/complete_trip_result.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/driver_cooperative_info.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_entity.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_socket_events.dart';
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

TripEntity _trip(int id, int cooperativaId, TripStatus status) => TripEntity(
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
  estado: status,
  fechaSolicitud: '2026-11-24T00:00:00Z',
);

class _FakeTripRepository implements TripRepository {
  final availableCalls = <int>[];
  final acceptCalls = <({int userId, int tripId})>[];
  final startCalls = <({int userId, int tripId})>[];
  final completeCalls =
      <({int userId, int tripId, double distance, int duration})>[];
  final ratings = <({int userId, int tripId, int rating, String? comment})>[];

  @override
  Future<Either<Failure, List<TripEntity>>> getAvailableTrips(
    int userId,
  ) async {
    availableCalls.add(userId);
    return Right([
      _trip(1, 1, TripStatus.solicitado),
      _trip(3, 2, TripStatus.solicitado),
    ]);
  }

  @override
  Future<Either<Failure, TripEntity>> acceptTrip({
    required int userId,
    required int tripId,
  }) async {
    acceptCalls.add((userId: userId, tripId: tripId));
    return Right(_trip(tripId, 1, TripStatus.aceptado));
  }

  @override
  Future<Either<Failure, TripEntity>> startTrip({
    required int userId,
    required int tripId,
  }) async {
    startCalls.add((userId: userId, tripId: tripId));
    return Right(_trip(tripId, 1, TripStatus.enCurso));
  }

  @override
  Future<Either<Failure, CompleteTripResult>> completeTrip({
    required int userId,
    required int tripId,
    required double distanciaFinalKm,
    required int duracionMinutos,
  }) async {
    completeCalls.add((
      userId: userId,
      tripId: tripId,
      distance: distanciaFinalKm,
      duration: duracionMinutos,
    ));
    return Right(
      CompleteTripResult(
        id: tripId,
        estado: 'COMPLETADO',
        precioTotal: 4.5,
        comisionMonto: 1,
        montoConductor: 3.5,
        fechaFin: '2026-11-24T00:00:00Z',
      ),
    );
  }

  @override
  Future<Either<Failure, void>> ratePassenger({
    required int userId,
    required int tripId,
    required int calificacion,
    String? comentario,
  }) async {
    ratings.add((
      userId: userId,
      tripId: tripId,
      rating: calificacion,
      comment: comentario,
    ));
    return const Right(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDriverTripSocket extends DriverTripSocket {
  _FakeDriverTripSocket() : super(serverUrl: 'ws://fake');

  final controller = StreamController<TripRequestEvent>.broadcast();
  final connectedDriverId = Completer<int>();
  int disconnectCalls = 0;

  @override
  Stream<TripRequestEvent> connect(int driverId) {
    connectedDriverId.complete(driverId);
    return controller.stream;
  }

  @override
  void disconnect() => disconnectCalls++;
}

class _NoopPositionSender extends DriverPositionSender {
  _NoopPositionSender()
    : super(wsManager: WebSocketManager(wsBaseUrl: 'ws://fake'));

  final startedDriverIds = <int>[];
  int stopCalls = 0;

  @override
  void start(int driverId) => startedDriverIds.add(driverId);

  @override
  void stop() => stopCalls++;
}

void main() {
  late _FakeTripRepository repo;
  late _FakeDriverTripSocket socket;
  late _NoopPositionSender positions;
  late DriverTripBloc bloc;

  setUp(() {
    repo = _FakeTripRepository();
    socket = _FakeDriverTripSocket();
    positions = _NoopPositionSender();
    bloc = DriverTripBloc(
      getAvailableTrips: GetAvailableTripsUseCase(repo),
      acceptTrip: AcceptTripUseCase(repo),
      rejectTrip: RejectTripUseCase(repo),
      startTrip: StartTripUseCase(repo),
      completeTrip: CompleteTripUseCase(repo),
      ratePassenger: RatePassengerUseCase(repo),
      socket: socket,
      positionSender: positions,
    );
  });

  tearDown(() async {
    if (!bloc.isClosed) await bloc.close();
    await socket.controller.close();
  });

  Future<DriverTripState> nextStatus(DriverTripStatus status) =>
      bloc.stream.firstWhere((state) => state.status == status);

  test('T38-C3: ciclo completo del viaje del conductor', () async {
    final statuses = <DriverTripStatus>[];
    final subscription = bloc.stream.listen((state) {
      if (statuses.isEmpty || statuses.last != state.status) {
        statuses.add(state.status);
      }
    });

    final ready = nextStatus(DriverTripStatus.ready);
    bloc.add(
      DriverTripLoadNearbyEvent(
        userId: 42,
        driverCooperativaId: DriverCooperativeInfo.placeholder().cooperativaId,
      ),
    );
    final loaded = await ready;
    expect(loaded.nearbyRequests.map((request) => request.id), ['1']);
    expect(repo.availableCalls, [42]);

    bloc.add(const DriverTripConnectSocketEvent(driverId: 42));
    expect(await socket.connectedDriverId.future, 42);
    final incoming = bloc.stream.firstWhere(
      (state) => state.nearbyRequests.any((request) => request.id == '2'),
    );
    socket.controller.add(
      const TripRequestEvent(
        id: 2,
        codigoViaje: 'VJ-2',
        origenDireccion: 'Origen',
        destinoDireccion: 'Destino',
        origenLatitud: -0.1,
        origenLongitud: -78.5,
        distanciaKm: 3.2,
        precioTotal: 4.5,
      ),
    );
    final request = (await incoming).nearbyRequests.last;
    expect(bloc.state.status, DriverTripStatus.ready);
    expect(request.id, '2');
    expect(request.originAddress, 'Origen');
    expect(request.destinationAddress, 'Destino');
    expect(request.estimatedFare, 4.5);

    final selected = bloc.stream.firstWhere(
      (state) => state.selectedRequest?.id == '2',
    );
    bloc.add(DriverTripSelectRequestEvent(request: request));
    expect((await selected).selectedRequest, request);

    final accepted = nextStatus(DriverTripStatus.accepted);
    bloc.add(
      const DriverTripAcceptEvent(userId: 42, tripId: 2, requestId: '2'),
    );
    final acceptedState = await accepted;
    expect(acceptedState.activeTrip?.id, 2);
    expect(acceptedState.activeTrip?.estado, TripStatus.aceptado);
    expect(acceptedState.selectedRequest, isNull);
    expect(repo.acceptCalls, [(userId: 42, tripId: 2)]);
    expect(positions.startedDriverIds, [42]);

    final inProgress = nextStatus(DriverTripStatus.inProgress);
    bloc.add(const DriverTripStartEvent(userId: 42, tripId: 2));
    final startedState = await inProgress;
    expect(startedState.activeTrip?.id, 2);
    expect(startedState.activeTrip?.estado, TripStatus.enCurso);
    expect(repo.startCalls, [(userId: 42, tripId: 2)]);

    final completed = nextStatus(DriverTripStatus.completed);
    bloc.add(
      const DriverTripCompleteEvent(
        userId: 42,
        tripId: 2,
        distanciaFinalKm: 3.2,
        duracionMinutos: 10,
      ),
    );
    final completedState = await completed;
    expect(completedState.completedTrip?.id, 2);
    expect(completedState.completedTrip?.estado, 'COMPLETADO');
    expect(repo.completeCalls, [
      (userId: 42, tripId: 2, distance: 3.2, duration: 10),
    ]);
    expect(positions.stopCalls, 1);

    final rated = nextStatus(DriverTripStatus.rated);
    bloc.add(
      const DriverTripRatePassengerEvent(
        userId: 42,
        tripId: 2,
        calificacion: 5,
        comentario: 'Buen viaje',
      ),
    );
    expect((await rated).completedTrip?.id, 2);
    expect(repo.ratings, [
      (userId: 42, tripId: 2, rating: 5, comment: 'Buen viaje'),
    ]);

    final reset = nextStatus(DriverTripStatus.initial);
    bloc.add(const DriverTripResetEvent());
    final resetState = await reset;
    expect(resetState.activeTrip, isNull);
    expect(resetState.completedTrip, isNull);
    expect(resetState.selectedRequest, isNull);
    expect(resetState.nearbyRequests, isEmpty);
    expect(statuses, [
      DriverTripStatus.loading,
      DriverTripStatus.ready,
      DriverTripStatus.accepting,
      DriverTripStatus.accepted,
      DriverTripStatus.starting,
      DriverTripStatus.inProgress,
      DriverTripStatus.completing,
      DriverTripStatus.completed,
      DriverTripStatus.rating,
      DriverTripStatus.rated,
      DriverTripStatus.initial,
    ]);

    await bloc.close();
    expect(socket.disconnectCalls, 1);
    expect(socket.controller.hasListener, isFalse);
    await subscription.cancel();
  });
}
