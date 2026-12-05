import 'dart:convert';
import 'dart:typed_data';

import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/core/network/interceptors/auth_interceptor.dart';
import 'package:auronix_app/app/core/network/secure_storage_service.dart';
import 'package:auronix_app/app/database/app_database.dart';
import 'package:auronix_app/app/database/db_constants.dart';
import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/app/network/interceptors/logging_interceptor.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/auth/domain/models/user_role.dart';
import 'package:auronix_app/features/auth/domain/models/interfaces/authentication_credentials.dart';
import 'package:auronix_app/features/client_profile/data/datasources/profile_remote_data_source.dart';
import 'package:auronix_app/features/client_profile/data/repositories/profile_repository_impl.dart';
import 'package:auronix_app/features/client_profile/domain/entities/user_profile.dart';
import 'package:auronix_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:dartz/dartz.dart';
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
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _SecureStorage implements SecureStorageService {
  bool fail = false;

  @override
  Future<Either<Failure, String?>> getAccessToken() async => fail
      ? const Left(StorageFailure(message: 'storage error'))
      : const Right('fixture');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Database implements AppDatabase {
  String? token;
  String email = 'other@example.test';

  @override
  Future<Map<String, Object?>?> getActiveUserMap() async =>
      token == null ? null : {
        DbConstants.colTokenAccess: token,
        DbConstants.colTokenRefresh: 'legacy-refresh',
        DbConstants.colUserType: DbConstants.userTypeClient,
        DbConstants.colEmail: email,
        DbConstants.colRole: 'rolUser',
      };

  @override
  Future<void> updateTokens({
    required String tokenAccess,
    required String tokenRefresh,
    required String userType,
  }) async {
    token = tokenAccess;
  }

  @override
  Future<bool> updateTokensIfUnchanged({
    required String tokenAccess,
    required String tokenRefresh,
    required String userType,
    required String previousAccessToken,
    required String email,
  }) async {
    if (token != previousAccessToken || this.email != email) return false;
    token = tokenAccess;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote implements AuthRemoteDatasource {
  _Remote(this.adapter);
  final _Adapter adapter;
  int refreshes = 0;
  bool retrySucceeds = true;
  void Function()? onRefresh;

  @override
  Future<Map<String, dynamic>> refreshClientToken(String refreshToken) async {
    refreshes++;
    onRefresh?.call();
    if (retrySucceeds) adapter.status = 200;
    return {
      'response': true,
      'result': {
        'token_access': 'refreshed-session',
        'token_refresh': 'refreshed-refresh',
      },
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Session implements SessionBloc {
  SessionState current = const SessionAuthenticated(
    dataUser: AuthenticationCredentials(
      tokenAccess: 'fixture',
      tokenRefresh: '',
      role: Roles.rolUser,
      username: '',
      firstName: '',
      secondName: null,
      lastName: '',
      secondlastName: null,
      email: 'user@example.test',
    ),
  );
  final events = <SessionEvent>[];

  @override
  SessionState get state => current;

  @override
  void add(SessionEvent event) => events.add(event);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Adapter adapter;
  late Dio dio;
  late ProfileRepositoryImpl repository;
  late EnvBaseConfig? previousConfig;
  late _SecureStorage storage;
  late _Database db;
  late _Session session;
  late _Remote remote;

  setUp(() {
    previousConfig = Environment().config;
    Environment().config = _Config();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
    storage = _SecureStorage();
    db = _Database();
    session = _Session();
    remote = _Remote(adapter);
    dio.interceptors.add(
      AuthInterceptor(
        db: db,
        dio: dio,
        authRemote: remote,
        sessionBloc: () => session,
        secureStorage: storage,
      ),
    );
    dio.interceptors.add(LoggingInterceptor());
    repository = ProfileRepositoryImpl(remote: ProfileRemoteDataSource(dio: dio));
  });

  tearDown(() {
    dio.close(force: true);
    Environment().config = previousConfig;
  });

  test('T40-C4: obtiene y actualiza /users/me sin enviar identidad ni rol', () async {
    final profile = (await repository.getProfile())
        .getOrElse(() => throw StateError('Expected profile'));
    expect(profile.rol, UserRole.pasajero);
    expect(profile.nombre, 'Ana');
    final updated = await repository.updateProfile(profile);
    expect(updated.getOrElse(() => throw StateError('Expected profile')), profile);
    expect(adapter.requests.map((r) => r.method), ['GET', 'PUT']);
    for (final request in adapter.requests) {
      expect(request.uri.path, '/api/v1/users/me');
      expect(request.queryParameters, isEmpty);
      expect(request.headers['Authorization'], ['Bearer', 'fixture'].join(' '));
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
  });

  test('T40-C4: no usa una sesión anterior si falla el almacenamiento', () async {
    storage.fail = true;
    expect((await repository.getProfile()).isLeft(), isTrue);
    expect(adapter.requests, isEmpty);
  });

  test('T40-C4: no usa el JWT de otra sesión', () async {
    session.current = SessionAuthenticated(
      dataUser: session.current is SessionAuthenticated
          ? (session.current as SessionAuthenticated).dataUser.copyWith(
              tokenAccess: 'other-session',
            )
          : const AuthenticationCredentials.empty(),
    );
    db.token = 'different-legacy-session';
    expect((await repository.getProfile()).isLeft(), isTrue);
    expect(adapter.requests, isEmpty);
    db.token = 'other-session';
    db.email = 'user@example.test';
    expect((await repository.getProfile()).isRight(), isTrue);
    expect(
      adapter.requests.single.headers['Authorization'],
      ['Bearer', 'other-session'].join(' '),
    );
    db.token = 'refreshed-session';
    expect((await repository.getProfile()).isRight(), isTrue);
    expect(
      adapter.requests.last.headers['Authorization'],
      ['Bearer', 'refreshed-session'].join(' '),
    );
  });

  test('T40-C4: no registra datos privados en éxito ni errores', () async {
    final lines = <String>[];
    final oldPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) lines.add(message);
    };
    try {
      await repository.getProfile();
      adapter.status = 403;
      await repository.getProfile();
      expect(lines.join('\n'), isNot(contains('ana@example.test')));
      expect(lines.join('\n'), isNot(contains('5551234')));
    } finally {
      debugPrint = oldPrint;
    }
  });

  test('T40-C5: refresca la sesión legacy activa ante un 401', () async {
    session.current = SessionAuthenticated(
      dataUser: (session.current as SessionAuthenticated).dataUser.copyWith(
        tokenAccess: 'legacy-session',
      ),
    );
    db.token = 'legacy-session';
    db.email = 'user@example.test';
    adapter.status = 401;
    expect((await repository.getProfile()).isRight(), isTrue);
    expect(remote.refreshes, 1);
    expect(db.token, 'refreshed-session');
    expect(adapter.requests, hasLength(2));
    expect(session.events, isEmpty);
  });

  test('T40-C5: un segundo 401 no espera su propio refresh', () async {
    session.current = SessionAuthenticated(
      dataUser: (session.current as SessionAuthenticated).dataUser.copyWith(
        tokenAccess: 'legacy-session',
      ),
    );
    db.token = 'legacy-session';
    db.email = 'user@example.test';
    adapter.status = 401;
    remote.retrySucceeds = false;
    final result = await repository.getProfile().timeout(
      const Duration(seconds: 2),
    );
    expect(result.isLeft(), isTrue);
    expect(adapter.requests, hasLength(2));
    expect(session.events, isNotEmpty);
  });

  test('T40-C4: refresh no sobrescribe otra cuenta', () async {
    session.current = SessionAuthenticated(
      dataUser: (session.current as SessionAuthenticated).dataUser.copyWith(
        tokenAccess: 'legacy-session',
      ),
    );
    db.token = 'legacy-session';
    db.email = 'user@example.test';
    adapter.status = 401;
    remote.onRefresh = () {
      db.token = 'new-account';
      db.email = 'other@example.test';
    };
    expect((await repository.getProfile()).isLeft(), isTrue);
    expect(db.token, 'new-account');
    expect(adapter.requests, hasLength(1));
  });

  test('T40-C5: un 401 seguro no refresca con la sesión legacy', () async {
    adapter.status = 401;
    final failure = (await repository.getProfile()).swap().getOrElse(
      () => throw StateError('Expected failure'),
    );
    expect(failure, isA<AuthFailure>());
    expect(adapter.requests, hasLength(1));
    expect(session.events.single, isA<LoggoutUserEvent>());
  });

  test('T40-C5: convierte errores y rechaza respuestas inválidas', () async {
    adapter.status = 403;
    expect((await repository.getProfile()).swap().getOrElse(
      () => throw StateError('Expected failure'),
    ), isA<UnauthorizedAccessFailure>());
    adapter.offline = true;
    const profile = UserProfile(
      nombre: 'Ana',
      telefono: '5551234',
      email: 'ana@example.test',
      rol: UserRole.pasajero,
    );
    expect((await repository.updateProfile(profile)).swap().getOrElse(
      () => throw StateError('Expected failure'),
    ), isA<NetworkFailure>());
    adapter.offline = false;
    adapter.status = 200;
    adapter.body = {'rol': 'DESCONOCIDO'};
    expect((await repository.getProfile()).isLeft(), isTrue);
  });
}
