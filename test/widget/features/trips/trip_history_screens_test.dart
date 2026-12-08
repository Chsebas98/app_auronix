import 'dart:async';

import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/interfaces/authentication_credentials.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:auronix_app/features/trips/presentation/screens/trip_detail_screen.dart';
import 'package:auronix_app/features/trips/presentation/screens/trip_history_screen.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Session implements SessionBloc {
  _Session(Roles role)
    : state = SessionAuthenticated(
        dataUser: const AuthenticationCredentials.empty().copyWith(role: role),
      );

  @override
  final SessionState state;

  @override
  Stream<SessionState> get stream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repository implements TripHistoryRepository {
  final pages = <int>[];
  final ids = <int>[];
  Completer<Either<Failure, PaginatedTrips>>? pending;
  bool empty = false;
  bool failDetail = false;
  bool failPage = false;
  bool failHistory = false;

  @override
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int page,
    required int size,
  }) async {
    pages.add(page);
    if (pending != null) return pending!.future;
    if (page == 0 && failHistory) {
      return const Left(NetworkFailure(message: 'Error al cargar historial'));
    }
    if (page > 0 && failPage) {
      return const Left(NetworkFailure(message: 'Error al cargar más viajes'));
    }
    return Right(
      PaginatedTrips(
        content: empty
            ? []
            : List.generate(15, (index) => _trip(page * 15 + index + 1)),
        page: page,
        totalPages: 2,
      ),
    );
  }

  @override
  Future<Either<Failure, TripDetail>> getTripDetail(int tripId) async {
    ids.add(tripId);
    if (failDetail) return const Left(TripNotFoundFailure());
    return Right(
      TripDetail(
        id: tripId,
        codigoViaje: 'V$tripId',
        estado: TripStatus.completado,
        fechaSolicitud: '2026-01-01',
        precioTotal: 12,
        origenDireccion: 'Origen',
        destinoDireccion: 'Destino',
        montoBase: 15,
        descuento: 3,
        metodoPago: 'Efectivo',
        calificacion: 5,
        calificacionComentario: 'Bien',
      ),
    );
  }
}

TripSummary _trip(int id) => TripSummary(
  id: id,
  codigoViaje: 'V$id',
  estado: TripStatus.completado,
  fechaSolicitud: '2026-01-01',
  precioTotal: 12,
  origenDireccion: 'Origen',
  destinoDireccion: 'Destino',
);

void main() {
  late _Repository repository;

  setUp(() {
    repository = _Repository();
    sl.registerFactory<TripHistoryBloc>(
      () => TripHistoryBloc(repository: repository),
    );
  });

  tearDown(() async => sl.unregister<TripHistoryBloc>());

  Future<GoRouter> showHistory(WidgetTester tester, Roles role) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = role == Roles.rolDriver ? '/driver' : '/client';
    final router = GoRouter(
      initialLocation: '$base/trips/history',
      routes: [
        GoRoute(
          path: '$base/trips/history',
          builder: (_, _) => const TripHistoryScreen(),
        ),
        GoRoute(
          path: '$base/trips/:id',
          builder: (_, state) =>
              TripDetailScreen(tripId: int.parse(state.pathParameters['id']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<SessionBloc>.value(
        value: _Session(role),
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => ExcludeSemantics(child: child),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    return router;
  }

  for (final role in [Roles.rolUser, Roles.rolDriver]) {
    testWidgets('T46-C4: abre el detalle del viaje para $role', (tester) async {
      await showHistory(tester, role);
      await tester.pumpAndSettle();
      expect(find.text('V1'), findsOneWidget);
      await tester.tap(find.text('V1'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(repository.ids, [1]);
      expect(find.text('Detalle del viaje'), findsOneWidget);
      expect(find.text('ID'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('COMPLETADO'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Efectivo'), 300);
      expect(find.text('Efectivo'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Bien'), 300);
      expect(find.text('Bien'), findsOneWidget);
    });
  }

  testWidgets('historial muestra carga, lista y solicita la página siguiente', (
    tester,
  ) async {
    repository.pending = Completer<Either<Failure, PaginatedTrips>>();
    await showHistory(tester, Roles.rolUser);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final pending = repository.pending!;
    repository.pending = null;
    pending.complete(
      Right(
        PaginatedTrips(
          content: List.generate(15, (index) => _trip(index + 1)),
          page: 0,
          totalPages: 2,
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('V1'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(repository.pages, contains(1));
  });

  testWidgets('historial vacío permite actualizar', (tester) async {
    repository.empty = true;
    await showHistory(tester, Roles.rolUser);
    await tester.pumpAndSettle();
    expect(find.text('Aún no tienes viajes registrados.'), findsOneWidget);
    repository.empty = false;
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(repository.pages, [0, 0]);
    expect(find.text('V1'), findsOneWidget);
  });

  testWidgets('error inicial del historial permite reintentar', (tester) async {
    repository.failHistory = true;
    await showHistory(tester, Roles.rolUser);
    await tester.pumpAndSettle();
    expect(find.text('Error al cargar historial'), findsOneWidget);
    repository.failHistory = false;
    await tester.tap(find.text('Reintentar'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(repository.pages, [0, 0]);
    expect(find.text('V1'), findsOneWidget);
  });

  testWidgets('error de paginación conserva viajes y permite reintentar', (
    tester,
  ) async {
    repository.failPage = true;
    await showHistory(tester, Roles.rolUser);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1800));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Error al cargar más viajes'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('V15'), 300);
    expect(find.text('V15'), findsOneWidget);
    repository.failPage = false;
    await tester.tap(find.text('Reintentar'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(repository.pages, [0, 1, 1]);
    await tester.scrollUntilVisible(find.text('V30'), 300);
    expect(find.text('V30'), findsOneWidget);
  });

  testWidgets('detalle permite reintentar un error', (tester) async {
    repository.failDetail = true;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => ExcludeSemantics(child: child),
        home: const TripDetailScreen(tripId: 37),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('No se encontró el viaje.'), findsOneWidget);
    repository.failDetail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(repository.ids, [37, 37]);
    expect(find.text('V37'), findsOneWidget);
  });
}
