// Prueba DriverRateTripTemplate (T37-C3) y DriverTripCompletedTemplate
// (T37-C4), y el reseteo del estado del conductor (DriverTripResetEvent)
// al volver a disponible tras calificar.

import 'dart:convert';

import 'package:auronix_app/app/core/bloc/bloc.dart';
import 'package:auronix_app/app/design/theme/app_theme.dart';
import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/app/router/driver/conductor_routes_path.dart';
import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/auth/domain/models/interfaces/authentication_credentials.dart';
import 'package:auronix_app/features/auth/domain/repositories/auth_repository.dart';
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
import 'package:auronix_app/features/trips/presentation/templates/driver/driver_rate_trip_template.dart';
import 'package:auronix_app/features/trips/presentation/templates/driver/driver_trip_completed_template.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rx_shared_preferences/rx_shared_preferences.dart';

class _FakeTripRepository extends Fake implements TripRepository {
  int rateCalls = 0;
  int? calificacion;

  @override
  Future<Either<Failure, void>> ratePassenger({
    required int userId,
    required int tripId,
    required int calificacion,
    String? comentario,
  }) async {
    rateCalls++;
    this.calificacion = calificacion;
    return const Right(null);
  }
}

class _NoopDriverTripSocket extends DriverTripSocket {
  _NoopDriverTripSocket() : super(serverUrl: 'ws://fake');

  @override
  void disconnect() {}
}

class _NoopPositionSender extends DriverPositionSender {
  _NoopPositionSender()
    : super(wsManager: WebSocketManager(wsBaseUrl: 'ws://fake'));

  @override
  void stop() {}
}

class _NoopAuthRepository extends Fake implements AuthUnifiedRepository {}

class _NoopPreferences extends Fake implements RxSharedPreferences {}

TripEntity _trip() => const TripEntity(
  id: 42,
  codigoViaje: 'VJ-ABCDE',
  passengerId: 7,
  driverId: 9,
  cooperativaId: 1,
  origenLatitud: -0.1,
  origenLongitud: -78.5,
  origenDireccion: 'Origen',
  destinoLatitud: -0.2,
  destinoLongitud: -78.4,
  destinoDireccion: 'Destino',
  distanciaKm: 3.2,
  precioTotal: 4.5,
  estado: TripStatus.completado,
  fechaSolicitud: '2026-11-24T00:00:00Z',
);

const _completed = CompleteTripResult(
  id: 42,
  estado: 'COMPLETADO',
  precioTotal: 12.5,
  comisionMonto: 1.25,
  montoConductor: 11.25,
  fechaFin: '2026-11-24T00:30:00Z',
);

void main() {
  late _FakeTripRepository repo;
  late DriverTripBloc bloc;
  late SessionBloc sessionBloc;
  late GoRouter router;

  setUp(() {
    repo = _FakeTripRepository();
    bloc = DriverTripBloc(
      getAvailableTrips: GetAvailableTripsUseCase(repo),
      acceptTrip: AcceptTripUseCase(repo),
      rejectTrip: RejectTripUseCase(repo),
      startTrip: StartTripUseCase(repo),
      completeTrip: CompleteTripUseCase(repo),
      ratePassenger: RatePassengerUseCase(repo),
      socket: _NoopDriverTripSocket(),
      positionSender: _NoopPositionSender(),
    );
    sessionBloc = SessionBloc(_NoopAuthRepository(), _NoopPreferences());
    final payload = base64Url.encode(utf8.encode('{"sub":9}'));
    sessionBloc.add(
      LoginUserEvent(
        dataUser: const AuthenticationCredentials.empty().copyWith(
          tokenAccess: 'test.$payload.signature',
        ),
      ),
    );
    router = GoRouter(
      initialLocation: '/rate',
      routes: [
        GoRoute(
          path: '/rate',
          builder: (_, __) => const DriverRateTripTemplate(),
        ),
        GoRoute(
          path: ConductorRoutesPath.tripCompleted,
          builder: (_, __) => const DriverTripCompletedTemplate(),
        ),
        GoRoute(
          path: ConductorRoutesPath.startTrips,
          builder: (_, __) => const Scaffold(body: Text('Disponible')),
        ),
      ],
    );
  });

  tearDown(() async {
    router.dispose();
    await sessionBloc.close();
    await bloc.close();
  });

  Widget wrap() => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: bloc),
      BlocProvider.value(value: sessionBloc),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) =>
          MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );

  testWidgets(
    'T37-C3: el boton de enviar esta deshabilitado con 0 estrellas y se habilita al seleccionar',
    (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      bloc.emit(
        DriverTripState(
          status: DriverTripStatus.completed,
          activeTrip: _trip(),
        ),
      );
      await tester.pumpWidget(wrap());
      await tester.pump();

      final submit = find.text('ENVIAR CALIFICACIÓN');
      await tester.tap(submit);
      await tester.pump();
      expect(repo.rateCalls, 0);

      await tester.tap(find.byIcon(Icons.star_outline_rounded).first);
      await tester.pump();
      await tester.tap(submit);
      // AppButton muestra CircularProgressIndicator.adaptive mientras
      // isRating es true: su animacion indefinida bloquea tester.pump()
      // de drenar cualquier trabajo async pendiente, incluso en una
      // llamada fake sin demora real (ver memoria del proyecto sobre
      // este gotcha, antes solo confirmado con GoogleMap). Se espera la
      // transicion real con runAsync en su lugar.
      await tester.runAsync(
        () => bloc.stream.firstWhere(
          (state) => state.status == DriverTripStatus.rated,
        ),
      );

      expect(repo.rateCalls, 1);
      expect(repo.calificacion, 1);
      expect(bloc.state.status, DriverTripStatus.rated);
    },
  );

  test(
    'T37-C3: enviar la calificacion ejecuta la llamada REST y transiciona a rated',
    () async {
      bloc.add(
        const DriverTripRatePassengerEvent(
          userId: 9,
          tripId: 42,
          calificacion: 4,
        ),
      );
      await bloc.stream.firstWhere(
        (state) => state.status == DriverTripStatus.rated,
      );

      expect(repo.rateCalls, 1);
      expect(repo.calificacion, 4);
      expect(bloc.state.status, DriverTripStatus.rated);
    },
  );

  test(
    'T37-C3: tras calificar, DriverTripResetEvent limpia activeTrip/completedTrip/selectedRequest y vuelve a initial',
    () async {
      // ignore: invalid_use_of_visible_for_testing_member
      bloc.emit(
        DriverTripState(
          status: DriverTripStatus.rated,
          activeTrip: _trip(),
          completedTrip: _completed,
        ),
      );

      bloc.add(const DriverTripResetEvent());
      await Future<void>.delayed(Duration.zero);

      expect(bloc.state.activeTrip, isNull);
      expect(bloc.state.completedTrip, isNull);
      expect(bloc.state.selectedRequest, isNull);
      expect(bloc.state.status, DriverTripStatus.initial);
    },
  );

  testWidgets(
    'T37-C3: VOLVER AL INICIO resetea el estado y navega a la pantalla de inicio',
    (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      bloc.emit(
        DriverTripState(
          status: DriverTripStatus.rated,
          activeTrip: _trip(),
          completedTrip: _completed,
        ),
      );
      await tester.pumpWidget(wrap());
      router.go(ConductorRoutesPath.tripCompleted);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('VOLVER AL INICIO'));
      await tester.pump();
      await tester.pump();

      expect(bloc.state, const DriverTripState());
      expect(find.text('Disponible'), findsOneWidget);
    },
  );

  testWidgets(
    'T37-C4: el resumen muestra precioTotal, comisionMonto y montoConductor',
    (tester) async {
      // ignore: invalid_use_of_visible_for_testing_member
      bloc.emit(
        DriverTripState(
          status: DriverTripStatus.rated,
          completedTrip: _completed,
        ),
      );
      await tester.pumpWidget(wrap());
      router.go(ConductorRoutesPath.tripCompleted);
      await tester.pump();
      await tester.pump();

      expect(find.text('\$12.50'), findsOneWidget);
      expect(find.text('\$1.25'), findsOneWidget);
      expect(find.text('\$11.25'), findsOneWidget);
    },
  );
}
