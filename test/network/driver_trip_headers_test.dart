// Prueba T31-C4: las transiciones REST del conductor (accept/start/complete)
// envian tanto el id de conductor (X-User-Id, propio del datasource) como
// el token (Authorization: Bearer, agregado por AuthInterceptor sobre el
// Dio compartido — ver dependency_injection.dart, DriverTripRemoteDatasource
// usa sl<Dio>()).
//
// Deliberadamente NO se reusa el AuthInterceptor real + AppDatabase.instance
// aqui: AppDatabase.instance abre un archivo sqlite fisico compartido por
// ruta fija (ver AppDatabase._openDb/getDatabasesPath), y en CI flutter test
// corre los archivos de test en paralelo — otro archivo que tambien usa
// AppDatabase.instance (p. ej. dio_interceptors_test.dart) puede limpiar o
// reescribir tb_users a mitad de este test y producir un Authorization
// distinto al esperado (flaky solo en CI, nunca en una corrida local
// aislada). La correctitud de AuthInterceptor ya esta cubierta por
// dio_interceptors_test.dart; aqui solo interesa que el Dio compartido por
// DriverTripRemoteDatasource lleve ambos headers a la vez, asi que se usa
// un interceptor minimo equivalente, desacoplado de esa base de datos.
import 'dart:convert';
import 'dart:io';

import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/features/trips/data/datasources/remote/driver_trip_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';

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

void main() {
  late _CapturingTripServer server;
  late DriverTripRemoteDatasource datasource;

  setUp(() async {
    server = _CapturingTripServer();
    await server.start();
    Environment().config = _FakeEnvConfig(
      'http://127.0.0.1:${server.port}/api/v1',
    );

    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['Authorization'] = 'Bearer driver-token-abc';
          handler.next(options);
        },
      ),
    );
    datasource = DriverTripRemoteDatasource(dio: dio);
  });

  tearDown(() async {
    await server.close();
  });

  test('T31-C4: acceptTrip envia X-User-Id y Authorization Bearer', () async {
    await datasource.acceptTrip(userId: 42, tripId: 1);

    final headers = server.lastHeaders!;
    expect(headers.value('x-user-id'), '42');
    expect(headers.value('authorization'), 'Bearer driver-token-abc');
  });

  test('T31-C4: startTrip envia X-User-Id y Authorization Bearer', () async {
    server.body = {
      'result': {'id': 1, 'estado': 'EN_CURSO'},
    };

    await datasource.startTrip(userId: 42, tripId: 1);

    final headers = server.lastHeaders!;
    expect(headers.value('x-user-id'), '42');
    expect(headers.value('authorization'), 'Bearer driver-token-abc');
  });

  test('T31-C4: completeTrip envia X-User-Id y Authorization Bearer', () async {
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
  });
}
