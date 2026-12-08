import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/design/theme/app_theme.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/app/router/app_router.dart';
import 'package:auronix_app/app/router/client/client_routes_path.dart';
import 'package:auronix_app/app/router/driver/conductor_routes_path.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/interfaces/authentication_credentials.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:auronix_app/features/client_profile/presentation/screens/profile_screen.dart';
import 'package:auronix_app/features/home/presentation/bloc/client-bloc/home_client_bloc.dart';
import 'package:auronix_app/features/home/presentation/bloc/driver-bloc/home_driver_bloc.dart';
import 'package:auronix_app/features/home/presentation/organisms/client/client_home_drawer.dart';
import 'package:auronix_app/features/home/presentation/organisms/driver/driver_home_drawer.dart';
import 'package:auronix_app/features/home/presentation/templates/client/client_shell_template.dart';
import 'package:auronix_app/features/home/presentation/templates/driver/conductor_shell_template.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:auronix_app/features/trips/presentation/screens/trip_detail_screen.dart';
import 'package:auronix_app/features/trips/presentation/screens/trip_history_screen.dart';
import 'package:auronix_app/shared/pages/not_found_screen.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

class _SessionBloc implements SessionBloc {
  _SessionBloc(Roles role)
    : state = SessionAuthenticated(
        dataUser: AuthenticationCredentials.empty().copyWith(role: role),
      );

  @override
  final SessionState state;

  @override
  Stream<SessionState> get stream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TripRepository implements TripHistoryRepository {
  final requestedIds = <int>[];

  @override
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int page,
    required int size,
  }) async => Right(PaginatedTrips(content: [], page: 0, totalPages: 0));

  @override
  Future<Either<Failure, TripDetail>> getTripDetail(int tripId) async {
    requestedIds.add(tripId);
    return const Left(TripNotFoundFailure());
  }
}

class _DriverBloc implements HomeDriverBloc {
  @override
  HomeDriverState get state => const HomeDriverState();

  @override
  Stream<HomeDriverState> get stream => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProfileRepository implements ProfileRepository {
  @override
  Future<Either<Failure, UserProfile>> getProfile() async =>
      const Left(ServerFailure(message: 'Perfil no disponible'));

  @override
  Future<Either<Failure, UserProfile>> updateProfile(
    UserProfile profile,
  ) async => const Left(ServerFailure(message: 'Perfil no disponible'));
}

void main() {
  late _TripRepository trips;

  setUp(() {
    trips = _TripRepository();
    sl.registerFactory<TripHistoryBloc>(
      () => TripHistoryBloc(repository: trips),
    );
    sl.registerFactory<ProfileBloc>(
      () => ProfileBloc(repository: _ProfileRepository()),
    );
  });

  tearDown(() async {
    AppRouter.instance.dispose();
    await sl.reset();
  });

  Future<void> open(WidgetTester tester, Roles role, String path) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = _SessionBloc(role);
    AppRouter.initialize(session, GlobalKey<NavigatorState>());
    AppRouter.go(path);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => BlocProvider<SessionBloc>.value(
          value: session,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: AppRouter.instance,
            builder: (_, child) => ExcludeSemantics(child: child),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final entry in [
    (Roles.rolUser, ClientRoutesPath.tripsHistory, ClientRoutesPath.profile),
    (
      Roles.rolDriver,
      ConductorRoutesPath.tripsHistory,
      ConductorRoutesPath.profile,
    ),
  ]) {
    testWidgets('T46-C3: ${entry.$1} abre historial fuera del shell', (
      tester,
    ) async {
      await open(tester, entry.$1, entry.$2);
      expect(find.byType(TripHistoryScreen), findsOneWidget);
      expect(find.byType(ClientShellTemplate), findsNothing);
      expect(find.byType(ConductorShellTemplate), findsNothing);
      expect(AppRouter.currentLocation, entry.$2);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'T46-C1 T46-C5: ${entry.$1} abre el nuevo perfil fuera del shell',
      (tester) async {
        await open(tester, entry.$1, entry.$3);
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.byType(ClientShellTemplate), findsNothing);
        expect(find.byType(ConductorShellTemplate), findsNothing);
        expect(AppRouter.currentLocation, entry.$3);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('T46-C3: ${entry.$1} navega desde el menú', (
      tester,
    ) async {
      await open(tester, entry.$1, entry.$3);
      final clientBloc = HomeClientBloc();
      addTearDown(clientBloc.close);
      final navigatorContext = tester.element(find.byType(ProfileScreen));
      final dialogClosed = showDialog<void>(
        context: navigatorContext,
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider<HomeClientBloc>.value(value: clientBloc),
            BlocProvider<HomeDriverBloc>.value(value: _DriverBloc()),
          ],
          child: Scaffold(
            drawer: entry.$1 == Roles.rolUser
                ? const ClientHomeDrawer()
                : const DriverHomeDrawer(),
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Scaffold.of(context).openDrawer(),
                child: const Text('Abrir menú'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir menú'));
      await tester.pumpAndSettle();
      final historyItem = find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Historial de viajes'),
      );
      expect(historyItem, findsOneWidget);
      await tester.tap(historyItem);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TripHistoryScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      AppRouter.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Abrir menú'), findsOneWidget);
      Navigator.of(tester.element(find.text('Abrir menú'))).pop();
      await tester.pumpAndSettle();
      await dialogClosed;
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final entry in [
    (Roles.rolUser, '/client/trips/42'),
    (Roles.rolDriver, '/driver/trips/42'),
  ]) {
    testWidgets(
      'T46-C2 T46-C4: ${entry.$1} carga el id de la ruta',
      (tester) async {
        await open(tester, entry.$1, entry.$2);
        expect(find.byType(TripDetailScreen), findsOneWidget);
        expect(
          tester.widget<TripDetailScreen>(find.byType(TripDetailScreen)).tripId,
          42,
        );
        expect(trips.requestedIds, [42]);
        expect(find.byType(ClientShellTemplate), findsNothing);
        expect(find.byType(ConductorShellTemplate), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final entry in [
    (Roles.rolUser, '/client/trips/no-es-id'),
    (Roles.rolDriver, '/driver/trips/0'),
  ]) {
    testWidgets('T46-C2: ${entry.$1} rechaza un id inválido', (tester) async {
      await open(tester, entry.$1, entry.$2);
      expect(find.byType(NotFoundScreen), findsOneWidget);
      expect(trips.requestedIds, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
