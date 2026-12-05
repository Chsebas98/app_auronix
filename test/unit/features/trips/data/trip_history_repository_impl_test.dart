import 'dart:convert';

import 'package:auronix_app/app/environments/environment.dart';
import 'package:auronix_app/app/environments/flavors/env_base_config.dart';
import 'package:auronix_app/app/network/interceptors/logging_interceptor.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/data/datasources/trip_history_remote_data_source.dart';
import 'package:auronix_app/features/trips/data/repositories/trip_history_repository_impl.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';

class _Config implements EnvBaseConfig {
  _Config([this.baseUrl = 'https://example.test/api/v1']);

  final String baseUrl;

  @override
  String get apiBaseUrl => baseUrl;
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
  Object body = {};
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

Map<String, dynamic> _trip() => {
  'id': 21,
  'codigoViaje': 'VJ-21',
  'estado': 'COMPLETADO',
  'fechaSolicitud': '2026-11-30T09:15:00Z',
  'precioTotal': 125.5,
  'origenDireccion': 'Origen',
  'destinoDireccion': 'Destino',
  'calificacion': 5,
};

void main() {
  late _Adapter adapter;
  late Dio dio;
  late TripHistoryRepositoryImpl repository;
  late EnvBaseConfig? previousConfig;

  setUp(() {
    previousConfig = Environment().config;
    Environment().config = _Config();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['Authorization'] = ['Bearer', 'fixture'].join(' ');
          handler.next(options);
        },
      ),
    );
    repository = TripHistoryRepositoryImpl(
      remote: TripHistoryRemoteDataSource(dio: dio),
    );
  });

  tearDown(() {
    dio.close(force: true);
    Environment().config = previousConfig;
  });

  test(
    'T40-C3: envía paginación con la sesión y convierte el historial',
    () async {
      adapter.body = {
        'content': [_trip()],
        'page': 1,
        'totalPages': 3,
      };
      final result = await repository.getHistory(page: 1, size: 10);
      final history = result.getOrElse(
        () => throw StateError('Expected history'),
      );
      expect(history.page, 1);
      expect(history.totalPages, 3);
      expect(history.content.single.estado, TripStatus.completado);
      expect(history.content.single.calificacion, 5);
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.uri.path, '/api/v1/trips/history');
      expect(request.queryParameters, {'page': 1, 'size': 10});
      expect(request.headers['Authorization'], ['Bearer', 'fixture'].join(' '));
      expect(request.headers.containsKey('X-User-Id'), isFalse);
    },
  );

  test('T40-C3: soporta la URL base /api del ambiente', () async {
    Environment().config = _Config('https://example.test/api/');
    adapter.body = {'content': [], 'page': 0, 'totalPages': 0};
    expect((await repository.getHistory(page: 0, size: 10)).isRight(), isTrue);
    expect(adapter.requests.single.uri.path, '/api/v1/trips/history');
  });

  test('T40-C3: no registra datos del historial ni del detalle', () async {
    final lines = <String>[];
    final oldPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) lines.add(message);
    };
    dio.interceptors.add(LoggingInterceptor());
    try {
      adapter.body = {
        'content': [_trip()],
        'page': 0,
        'totalPages': 1,
      };
      await repository.getHistory(page: 0, size: 10);
      adapter.body = _trip();
      await repository.getTripDetail(21);
      adapter.status = 403;
      await repository.getTripDetail(21);
      expect(lines, isNotEmpty);
      expect(lines.join('\n'), isNot(contains('Origen')));
      expect(lines.join('\n'), isNot(contains('Destino')));
    } finally {
      debugPrint = oldPrint;
    }
  });

  test(
    'T40-C3: detalle real sin desglose no inventa datos financieros',
    () async {
      adapter.body = _trip();
      final result = await repository.getTripDetail(21);
      final detail = result.getOrElse(
        () => throw StateError('Expected detail'),
      );
      expect(adapter.requests.single.uri.path, '/api/v1/trips/21');
      expect(detail.montoBase, isNull);
      expect(detail.descuento, isNull);
      expect(detail.metodoPago, isNull);
      adapter.body = {
        ..._trip(),
        'montoBase': 140,
        'descuento': 14.5,
        'metodoPago': 'tarjeta',
        'calificacionComentario': 'Bien',
      };
      final full = (await repository.getTripDetail(
        21,
      )).getOrElse(() => throw StateError('Expected detail'));
      expect(full.montoBase, 140);
      expect(full.descuento, 14.5);
      expect(full.metodoPago, 'tarjeta');
      expect(full.calificacionComentario, 'Bien');
    },
  );

  test('T40-C5: convierte 403, 404 y errores de red', () async {
    adapter.status = 403;
    expect(
      (await repository.getHistory(
        page: 0,
        size: 10,
      )).swap().getOrElse(() => throw StateError('Expected failure')),
      isA<UnauthorizedAccessFailure>(),
    );
    adapter.status = 404;
    expect(
      (await repository.getTripDetail(
        21,
      )).swap().getOrElse(() => throw StateError('Expected failure')),
      isA<TripNotFoundFailure>(),
    );
    adapter.offline = true;
    expect(
      (await repository.getHistory(
        page: 0,
        size: 10,
      )).swap().getOrElse(() => throw StateError('Expected failure')),
      isA<NetworkFailure>(),
    );
  });

  test('T40-C3: rechaza paginación y calificaciones inválidas', () async {
    expect((await repository.getHistory(page: -1, size: 10)).isLeft(), isTrue);
    expect((await repository.getHistory(page: 0, size: 0)).isLeft(), isTrue);
    expect(adapter.requests, isEmpty);
    adapter.body = {
      'content': [
        {..._trip(), 'calificacion': 6},
      ],
      'page': 0,
      'totalPages': 1,
    };
    expect((await repository.getHistory(page: 0, size: 10)).isLeft(), isTrue);
  });
}
