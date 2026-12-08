import 'dart:async';

import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/design/theme/app_theme.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/client_profile/domain/repositories/profile_repository.dart';
import 'package:auronix_app/features/client_profile/presentation/bloc/profile_bloc.dart';
import 'package:auronix_app/features/client_profile/presentation/screens/profile_screen.dart';
import 'package:auronix_app/shared/atoms/buttons/app_button.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

const _profile = UserProfile(
  nombre: 'Ana',
  telefono: '0991234567',
  email: 'ana@example.test',
  rol: UserRole.pasajero,
);

class _ProfileRepository implements ProfileRepository {
  final pendingUpdate = Completer<Either<Failure, UserProfile>>();
  UserProfile? submitted;

  @override
  Future<Either<Failure, UserProfile>> getProfile() async {
    return const Right(_profile);
  }

  @override
  Future<Either<Failure, UserProfile>> updateProfile(UserProfile profile) {
    submitted = profile;
    return pendingUpdate.future;
  }
}

class _ProfileBloc extends ProfileBloc {
  _ProfileBloc(ProfileRepository repository) : super(repository: repository);

  final events = <ProfileEvent>[];

  @override
  void add(ProfileEvent event) {
    events.add(event);
    super.add(event);
  }
}

class _SessionBloc implements SessionBloc {
  final events = <SessionEvent>[];

  @override
  SessionState get state => const SessionUnauthenticated();

  @override
  Stream<SessionState> get stream => const Stream.empty();

  @override
  void add(SessionEvent event) => events.add(event);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _ProfileRepository repository;
  late _ProfileBloc bloc;
  late _SessionBloc session;

  setUp(() {
    repository = _ProfileRepository();
    bloc = _ProfileBloc(repository);
    session = _SessionBloc();
    sl.registerFactory<ProfileBloc>(() => bloc);
  });

  tearDown(() async {
    await sl.unregister<ProfileBloc>();
  });

  // El pump "fake" de flutter_test no drena por sí solo el microtask que
  // resuelve un Future real (p.ej. un Completer completado desde el test);
  // sin este flush, pumpAndSettle() nunca ve el cambio de estado y agota su
  // límite de reintentos.
  Future<void> flushMicrotasks(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
  }

  Future<void> showScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: AppTheme.light,
          // Se excluye semantics a nivel de MaterialApp.builder (y no solo
          // en `home`) porque showDialog() empuja el modal como una ruta
          // más sobre el mismo Navigator: envolver solo `home` no cubre esa
          // ruta. Ver comentario equivalente en login_form_test.dart.
          builder: (_, child) => ExcludeSemantics(child: child),
          home: BlocProvider<SessionBloc>.value(
            value: session,
            child: const ProfileScreen(),
          ),
        ),
      ),
    );
    await flushMicrotasks(tester);
    await tester.pump();
  }

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.text('Editar perfil'));
    await tester.pumpAndSettle();
  }

  testWidgets('T45-C3: muestra perfil y distingue campos editables', (
    tester,
  ) async {
    await showScreen(tester);
    expect(bloc.events, contains(const LoadUserProfile()));
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('ana@example.test'), findsOneWidget);
    expect(find.text('0991234567'), findsOneWidget);
    expect(find.text('Pasajero'), findsOneWidget);
    expect(find.text('Solo lectura'), findsNWidgets(2));
    final emailTile = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('ana@example.test'),
        matching: find.byType(ListTile),
      ),
    );
    expect(emailTile.onTap, isNull);
    final phoneTile = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('0991234567'),
        matching: find.byType(ListTile),
      ),
    );
    expect(phoneTile.onTap, isNotNull);
  });

  testWidgets('T45: envía cambios y muestra carga hasta confirmar', (
    tester,
  ) async {
    await showScreen(tester);
    await openEditor(tester);
    await tester.enterText(
      find.byKey(const Key('profile-name')),
      "Ana O'Connor",
    );
    await tester.enterText(
      find.byKey(const Key('profile-phone')),
      '+525500000000',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(
      bloc.events,
      contains(
        const UpdateUserProfile(
          nombre: "Ana O'Connor",
          telefono: '+525500000000',
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(repository.submitted?.nombre, "Ana O'Connor");
    repository.pendingUpdate.complete(
      const Right(
        UserProfile(
          nombre: "Ana O'Connor",
          telefono: '+525500000000',
          email: 'ana@example.test',
          rol: UserRole.pasajero,
        ),
      ),
    );
    await flushMicrotasks(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text("Ana O'Connor"), findsOneWidget);
    expect(find.text('+525500000000'), findsOneWidget);
  });

  testWidgets('T45-C4: rechaza nombre vacío y teléfono inválido', (
    tester,
  ) async {
    await showScreen(tester);
    await openEditor(tester);
    await tester.enterText(find.byKey(const Key('profile-name')), '   ');
    await tester.pump();
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Guardar'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const Key('profile-name')), 'Ana');
    await tester.enterText(
      find.byKey(const Key('profile-phone')),
      'abcdefghij',
    );
    await tester.pump();
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Guardar'))
          .onPressed,
      isNull,
    );
    expect(bloc.events.whereType<UpdateUserProfile>(), isEmpty);
  });

  testWidgets('T45: muestra error de actualización y permite reintentar', (
    tester,
  ) async {
    await showScreen(tester);
    await openEditor(tester);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    repository.pendingUpdate.complete(
      const Left(NetworkFailure(message: 'Sin conexión')),
    );
    await flushMicrotasks(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Sin conexión'), findsWidgets);
    expect(
      tester
          .widget<AppButton>(find.widgetWithText(AppButton, 'Guardar'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('T45-C5: cerrar sesión despacha el evento', (tester) async {
    await showScreen(tester);
    await tester.tap(find.text('Cerrar sesión'));
    expect(session.events, [const LoggoutUserEvent()]);
  });
}
