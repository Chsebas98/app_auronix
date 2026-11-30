// Prueba T31-C4: las transiciones REST del conductor (accept/start/complete)
// envian tanto el id de conductor (X-User-Id, propio del datasource) como
// el token (Authorization: Bearer, agregado por AuthInterceptor sobre el
// Dio compartido — ver dependency_injection.dart, DriverTripRemoteDatasource
// usa sl<Dio>()). Mismo patron que dio_interceptors_test.dart (AuthInterceptor
// contra una AppDatabase real via sqflite_common_ffi) + trip_repository_impl_test.dart
// (servidor HTTP real local, sin mockear Dio).

import 'dart:convert';
import 'dart:io';

import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/core/network/interceptors/auth_interceptor.dart';
import 'package:auronix_app/app/database/app_database.dart';
import 'package:auronix_app/app/database/db_constants.dart';
import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:auronix_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/driver_trip_remote_datasource.dart';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:rx_shared_preferences/rx_shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeEnvConfig implements EnvBaseConfig {
  _FakeEnvConfig(this.apiBaseUrl);

  @override
  final String apiBaseUrl;

  @override
  String get googleMapsApiKey => throw UnimplementedError();

  @override
  String get tokenKey => throw UnimplementedError();

  @override
  RSAPublicKey get publicKey => throw UnimplementedError();
}

class _CapturingTripServer {
  HttpServer? _server;
  HttpHeaders? lastHeaders;
  Map<String, dynamic> body = {
    'result': {'id': 1, 'estado': 'ACEPTADO'},
  };

  int get port => _server!.port;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) async {
      lastHeaders = request.headers;
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(body));
      await request.response.close();
    });
  }

  Future<void> close() async => _server?.close(force: true);
}

class _NoopAuthRepository implements AuthUnifiedRepository {
  @override
  Future<Either<Failure, void>> logout() async => const Right(null);

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) async => null;
}

class _FakeSharedPreferences implements SharedPreferences {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late _CapturingTripServer server;
  late AppDatabase db;
  late DriverTripRemoteDatasource datasource;

  setUp(() async {
    server = _CapturingTripServer();
    await server.start();
    Environment().config = _FakeEnvConfig(
      'http://127.0.0.1:${server.port}/api/v1',
    );

    db = AppDatabase.instance;
    final conn = await db.database;
    await conn.delete(DbConstants.tableUser);
    await db.upsertUserMap({
      DbConstants.colTokenAccess: 'driver-token-abc',
      DbConstants.colTokenRefresh: 'driver-refresh-abc',
      DbConstants.colRole: 'rolDriver',
      DbConstants.colFirstName: 'Test',
      DbConstants.colLastName: 'Driver',
    }, DbConstants.userTypeDriver);

    final dio = Dio();
    dio.interceptors.add(
      AuthInterceptor(
        db: db,
        dio: dio,
        authRemote: AuthRemoteDatasource(dio: Dio()),
        sessionBloc: () => SessionBloc(
          _NoopAuthRepository(),
          RxSharedPreferences(_FakeSharedPreferences()),
        ),
      ),
    );
    datasource = DriverTripRemoteDatasource(dio: dio);
  });

  tearDown(() async {
    await server.close();
  });

  test(
    'T31-C4: acceptTrip envia X-User-Id y Authorization Bearer',
    () async {
      await datasource.acceptTrip(userId: 42, tripId: 1);

      final headers = server.lastHeaders!;
      expect(headers.value('x-user-id'), '42');
      expect(headers.value('authorization'), 'Bearer driver-token-abc');
    },
  );

  test(
    'T31-C4: startTrip envia X-User-Id y Authorization Bearer',
    () async {
      server.body = {
        'result': {'id': 1, 'estado': 'EN_CURSO'},
      };

      await datasource.startTrip(userId: 42, tripId: 1);

      final headers = server.lastHeaders!;
      expect(headers.value('x-user-id'), '42');
      expect(headers.value('authorization'), 'Bearer driver-token-abc');
    },
  );

  test(
    'T31-C4: completeTrip envia X-User-Id y Authorization Bearer',
    () async {
      server.body = {
        'result': {
          'id': 1,
          'estado': 'COMPLETADO',
          'precioTotal': 5,
          'comisionMonto': 1,
          'montoConductor': 4,
        },
      };

      await datasource.completeTrip(
        userId: 42,
        tripId: 1,
        distanciaFinalKm: 3,
        duracionMinutos: 10,
      );

      final headers = server.lastHeaders!;
      expect(headers.value('x-user-id'), '42');
      expect(headers.value('authorization'), 'Bearer driver-token-abc');
    },
  );
}
