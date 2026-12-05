import 'dart:convert';

import 'package:auronix_app/app/core/network/interceptors/auth_interceptor.dart';
import 'package:auronix_app/app/database/app_database.dart';
import 'package:auronix_app/app/database/db_constants.dart';
import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/app/network/interceptors/logging_interceptor.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/client_profile/data/datasources/profile_remote_data_source.dart';
import 'package:auronix_app/features/client_profile/data/repositories/profile_repository_impl.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';

class _Config implements EnvBaseConfig {
  @override
  String get apiBaseUrl => 'https://example.test/api/v1';
  @override
  String get googleMapsApiKey => '';
  @override
  String get tokenKey => '';
  @override
  RSAPublicKey get publicKey => throw UnimplementedError();
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  Object body = {
    'nombre': 'Ana',
    'telefono': '5551234',
    'email': 'ana@example.test',
    'rol': 'PASAJERO',
    'avatarUrl': null,
  };
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Database implements AppDatabase {
  @override
  Future<Map<String, Object?>?> getActiveUserMap() async => {
    DbConstants.colTokenAccess: 'fixture',
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Adapter adapter;
  late Dio dio;
  late ProfileRepositoryImpl repository;
  late EnvBaseConfig? previousConfig;

  setUp(() {
    previousConfig = Environment().config;
    Environment().config = _Config();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        db: _Database(),
        dio: dio,
        authRemote: AuthRemoteDatasource(dio: dio),
        sessionBloc: () => throw StateError('Unexpected logout'),
      ),
    );
    dio.interceptors.add(LoggingInterceptor());
    repository = ProfileRepositoryImpl(
      remote: ProfileRemoteDataSource(dio: dio),
    );
  });

  tearDown(() {
    dio.close(force: true);
    Environment().config = previousConfig;
  });

  test(
    'T40-C4: obtiene y actualiza /users/me sin enviar identidad ni rol',
    () async {
      final profile = (await repository.getProfile()).getOrElse(
        () => throw StateError('Expected profile'),
      );
      expect(profile.rol, UserRole.pasajero);
      expect(profile.nombre, 'Ana');
      final updated = await repository.updateProfile(profile);
      expect(
        updated.getOrElse(() => throw StateError('Expected profile')),
        profile,
      );
      expect(adapter.requests.map((r) => r.method), ['GET', 'PUT']);
      for (final request in adapter.requests) {
        expect(request.uri.path, '/api/v1/users/me');
        expect(request.queryParameters, isEmpty);
        expect(
          request.headers['Authorization'],
          ['Bearer', 'fixture'].join(' '),
        );
        expect(request.headers.containsKey('X-User-Id'), isFalse);
      }
      final data = adapter.requests.last.data;
      final payload = data is String ? jsonDecode(data) : data;
      expect(payload, {
        'nombre': 'Ana',
        'telefono': '5551234',
        'email': 'ana@example.test',
        'avatarUrl': null,
      });
    },
  );

  test('T40-C4: no registra datos privados en éxito ni errores', () async {
    final lines = <String>[];
    final oldPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) lines.add(message);
    };
    try {
      final profile = (await repository.getProfile()).getOrElse(
        () => throw StateError('Expected profile'),
      );
      await repository.updateProfile(profile);
      adapter.status = 403;
      await repository.getProfile();
      expect(lines, isNotEmpty);
      expect(lines.join('\n'), isNot(contains('ana@example.test')));
      expect(lines.join('\n'), isNot(contains('5551234')));
    } finally {
      debugPrint = oldPrint;
    }
  });

  test('T40-C5: convierte errores y rechaza respuestas inválidas', () async {
    adapter.status = 403;
    expect(
      (await repository.getProfile()).swap().getOrElse(
        () => throw StateError('Expected failure'),
      ),
      isA<UnauthorizedAccessFailure>(),
    );
    adapter.offline = true;
    const profile = UserProfile(
      nombre: 'Ana',
      telefono: '5551234',
      email: 'ana@example.test',
      rol: UserRole.pasajero,
    );
    expect(
      (await repository.updateProfile(
        profile,
      )).swap().getOrElse(() => throw StateError('Expected failure')),
      isA<NetworkFailure>(),
    );
    adapter.offline = false;
    adapter.status = 200;
    adapter.body = {'rol': 'DESCONOCIDO'};
    expect((await repository.getProfile()).isLeft(), isTrue);
  });
}
