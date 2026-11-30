import 'package:auronix_app/app/core/bloc/dialog-cubit/dialog_cubit.dart';
import 'package:auronix_app/app/design/theme/app_theme.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/places_service.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_position_sender.dart';
import 'package:auronix_app/features/trips/data/datasources/socket/driver_trip_socket.dart';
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
import 'package:auronix_app/features/trips/presentation/templates/driver/driver_trip_in_progress_template.dart';
import 'package:auronix_app/features/trips/presentation/templates/driver/driver_trip_template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class _FakeTripRepository implements TripRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePlacesService extends PlacesService {
  _FakePlacesService() : super(apiKey: '');

  @override
  Future<List<List<double>>> getRoutePoints({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) async => [];
}

class _NoopPositionSender extends DriverPositionSender {
  _NoopPositionSender()
    : super(wsManager: WebSocketManager(wsBaseUrl: 'ws://fake'));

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
  late DriverTripBloc bloc;
  late GoogleMap map;
  const mapKey = Key('map-placeholder');

  setUp(() {
    final repo = _FakeTripRepository();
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
    sl.registerSingleton<PlacesService>(_FakePlacesService());
  });

  tearDown(() async {
    await bloc.close();
    await sl.unregister<PlacesService>();
  });

  Future<void> pumpScreen(WidgetTester tester, TripEntity trip) async {
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      DriverTripState(status: DriverTripStatus.accepted, activeTrip: trip),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (context, _) => MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider.value(
            value: bloc,
            child: DriverTripInProgressTemplate(
              mapBuilder: (value) {
                map = value;
                return const SizedBox(key: mapKey);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('T36-C3: el botón cambia según el estado del viaje', (
    tester,
  ) async {
    await pumpScreen(tester, _trip(TripStatus.aceptado));
    expect(find.text('INICIAR VIAJE'), findsOneWidget);
    expect(find.text('COMPLETAR VIAJE'), findsNothing);

    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        status: DriverTripStatus.inProgress,
        activeTrip: _trip(TripStatus.enCurso),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('COMPLETAR VIAJE'), findsOneWidget);
    expect(find.text('INICIAR VIAJE'), findsNothing);
  });

  testWidgets('T36-C4: el error muestra aviso y conserva viaje y mapa', (
    tester,
  ) async {
    final trip = _trip(TripStatus.enCurso);
    await pumpScreen(tester, trip);
    final mapElement = tester.element(find.byKey(mapKey));
    // BitmapDescriptor no tiene igualdad por valor entre llamadas separadas a
    // defaultMarkerWithHue, así que comparar el Set<Marker> completo entre
    // builds da falsos negativos aunque las posiciones sean idénticas.
    final markerPositions = map.markers.map((m) => m.position).toSet();
    final route = map.polylines.single.points;

    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        status: DriverTripStatus.error,
        errorMessage: 'Sin conexión',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Sin conexión'), findsOneWidget);
    expect(find.textContaining('Verifica tu conexión'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(bloc.state.activeTrip, same(trip));
    expect(find.text('COMPLETAR VIAJE'), findsOneWidget);
    expect(tester.element(find.byKey(mapKey)), same(mapElement));
    expect(map.markers.map((m) => m.position).toSet(), markerPositions);
    expect(map.polylines.single.points, route);
    expect(find.text('Origen'), findsOneWidget);
    expect(find.text('Destino'), findsOneWidget);
  });

  testWidgets('T36-C4: la pantalla anterior no abre un diálogo modal', (
    tester,
  ) async {
    final dialog = DialogCubit();
    addTearDown(dialog.close);
    final navigatorKey = GlobalKey<NavigatorState>();
    final trip = _trip(TripStatus.enCurso);
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      DriverTripState(status: DriverTripStatus.inProgress, activeTrip: trip),
    );

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: bloc),
          BlocProvider.value(value: dialog),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (context, _) => MaterialApp(
            theme: AppTheme.light,
            navigatorKey: navigatorKey,
            home: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => const DriverTripTemplate(nearbyMap: SizedBox()),
              ),
            ),
          ),
        ),
      ),
    );
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => DriverTripInProgressTemplate(
          mapBuilder: (value) => const SizedBox(key: mapKey),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        status: DriverTripStatus.error,
        errorMessage: 'Sin conexión',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(dialog.state, isA<DialogIdle>());
    expect(find.byType(SnackBar), findsOneWidget);
    expect(bloc.state.activeTrip, same(trip));

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(bloc.state.copyWith(status: DriverTripStatus.ready));
    await tester.pump();
    // ignore: invalid_use_of_visible_for_testing_member
    bloc.emit(
      bloc.state.copyWith(
        status: DriverTripStatus.error,
        errorMessage: 'Otro error',
      ),
    );
    await tester.pump();
    expect(dialog.state, isA<DialogMessage>());
  });
}
