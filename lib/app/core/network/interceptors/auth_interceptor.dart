import 'dart:async';

import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/core/network/secure_storage_service.dart';
import 'package:auronix_app/app/core/network/types/request_extras.dart';
import 'package:auronix_app/app/database/app_database.dart';
import 'package:auronix_app/app/database/db_constants.dart';
import 'package:auronix_app/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class AuthInterceptor extends Interceptor {
  final AppDatabase _db;
  final AuthRemoteDatasource _authRemote;
  final Dio _dio;
  final SecureStorageService? _secureStorage;
  static const _privateSession = 'privateSession';
  static const _secureSession = 'secureSession';
  static const _privateRetry = 'privateRetry';
  // Closure, no la instancia directa: SessionBloc se registra en GetIt
  // DESPUES de que este interceptor se construye (ver dependency_injection.dart).
  final SessionBloc Function() _sessionBloc;

  bool _isRefreshing = false;

  // Completer por request — cada uno espera su resolución
  final List<Completer<String>> _refreshQueue = [];

  AuthInterceptor({
    required AppDatabase db,
    required AuthRemoteDatasource authRemote,
    required Dio dio,
    required SessionBloc Function() sessionBloc,
    SecureStorageService? secureStorage,
  }) : _db = db,
       _authRemote = authRemote,
       _dio = dio,
       _secureStorage = secureStorage,
       _sessionBloc = sessionBloc;

  // ── onRequest ────────────────────────────────────────────────────

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isPublicRoute(options.path)) return handler.next(options);

    if (options.extra[RequestExtras.privateUserData] == true &&
        _secureStorage != null) {
      final session = _sessionBloc().state;
      if (session is! SessionAuthenticated ||
          session.dataUser.tokenAccess.isEmpty) {
        return handler.reject(
          DioException(requestOptions: options, type: DioExceptionType.unknown),
        );
      }
      final previousSession = options.extra[_privateSession];
      if (previousSession != null && !identical(previousSession, session)) {
        return handler.reject(
          DioException(requestOptions: options, type: DioExceptionType.unknown),
        );
      }
      options.extra[_privateSession] = session;
      final result = await _secureStorage.getAccessToken();
      if (result.isLeft()) {
        return handler.reject(
          DioException(requestOptions: options, type: DioExceptionType.unknown),
        );
      }
      final token = result.fold((_) => null, (value) => value);
      if (!identical(_sessionBloc().state, session)) {
        return handler.reject(
          DioException(requestOptions: options, type: DioExceptionType.unknown),
        );
      }
      if (token != null && token == session.dataUser.tokenAccess) {
        options.headers['Authorization'] = ['Bearer', token].join(' ');
        options.extra[_secureSession] = true;
        return handler.next(options);
      }
      final activeUser = await _db.getActiveUserMap();
      final legacyToken = activeUser?[DbConstants.colTokenAccess] as String?;
      if (legacyToken != null &&
          legacyToken.isNotEmpty &&
          session.dataUser.email.isNotEmpty &&
          activeUser?[DbConstants.colEmail] == session.dataUser.email &&
          activeUser?[DbConstants.colRole] == session.dataUser.role.name &&
          identical(_sessionBloc().state, session)) {
        options.headers['Authorization'] = ['Bearer', legacyToken].join(' ');
        return handler.next(options);
      }
      return handler.reject(
        DioException(requestOptions: options, type: DioExceptionType.unknown),
      );
    }

    final activeUser = await _db.getActiveUserMap();
    final accessToken = activeUser?[DbConstants.colTokenAccess] as String?;

    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }

    handler.next(options);
  }

  // ── onError ──────────────────────────────────────────────────────

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode != 401) return handler.next(err);

    final requestSession = err.requestOptions.extra[_privateSession];
    if (requestSession != null &&
        !identical(_sessionBloc().state, requestSession)) {
      return handler.next(err);
    }
    if (err.requestOptions.extra[_privateRetry] == true) {
      _sessionBloc().add(const LoggoutUserEvent());
      return handler.next(err);
    }
    if (err.requestOptions.extra[_secureSession] == true) {
      _sessionBloc().add(const LoggoutUserEvent());
      return handler.next(err);
    }

    debugPrint('401 en: ${err.requestOptions.path}');

    //Si ya hay un refresh en curso — encolar con Completer y esperar
    if (_isRefreshing) {
      debugPrint('⏳ Refresh en progreso, encolando...');
      final completer = Completer<String>();
      _refreshQueue.add(completer);

      try {
        // Esperar a que el refresh termine y recibir el nuevo token
        final newToken = await completer.future;
        final retryOptions = err.requestOptions;
        retryOptions.headers['Authorization'] = 'Bearer $newToken';
        if (requestSession != null) retryOptions.extra[_privateRetry] = true;
        final response = await _dio.fetch(retryOptions); // usa _dio configurado
        return handler.resolve(response);
      } catch (e) {
        return handler.next(err);
      }
    }

    // ── Ejecutar refresh ─────────────────────────────────────────

    _isRefreshing = true;

    try {
      final activeUser = await _db.getActiveUserMap();
      final userType = activeUser?[DbConstants.colUserType] as String?;
      final refreshToken = activeUser?[DbConstants.colTokenRefresh] as String?;
      final previousAccessToken =
          activeUser?[DbConstants.colTokenAccess] as String?;

      if (refreshToken == null || refreshToken.isEmpty || userType == null) {
        debugPrint('Sin refresh token — notificando expiración de sesión');
        _resolveQueue(null); // notificar a encolados que falló
        // T6-C5: notificar al bus de eventos de sesión en vez de limpiar la
        // DB aqui directo — SessionBloc.logout() ya limpia cliente/conductor
        // y emite SessionUnauthenticated (el router ya redirige con eso).
        if (requestSession == null ||
            identical(_sessionBloc().state, requestSession)) {
          _sessionBloc().add(const LoggoutUserEvent());
        }
        return handler.next(err);
      }

      // Llamar al endpoint de refresh según userType
      final response = userType == DbConstants.userTypeClient
          ? await _authRemote.refreshClientToken(refreshToken)
          : await _authRemote.refreshDriverToken(refreshToken);

      if (!response['response']) {
        debugPrint('Refresh falló: ${response['message']}');
        _resolveQueue(null);
        if (requestSession == null ||
            identical(_sessionBloc().state, requestSession)) {
          _sessionBloc().add(const LoggoutUserEvent());
        }
        return handler.next(err);
      }

      final result = response['result'] as Map<String, dynamic>;
      final newAccessToken = result['token_access'] as String;
      final newRefreshToken = result['token_refresh'] as String;

      if (requestSession != null &&
          !identical(_sessionBloc().state, requestSession)) {
        _resolveQueue(null);
        return handler.next(err);
      }
      if (requestSession is SessionAuthenticated) {
        if (previousAccessToken == null ||
            !await _db.updateTokensIfUnchanged(
              tokenAccess: newAccessToken,
              tokenRefresh: newRefreshToken,
              userType: userType,
              previousAccessToken: previousAccessToken,
              email: requestSession.dataUser.email,
            )) {
          _resolveQueue(null);
          return handler.next(err);
        }
      } else {
        await _db.updateTokens(
          tokenAccess: newAccessToken,
          tokenRefresh: newRefreshToken,
          userType: userType,
        );
      }

      debugPrint('Tokens refrescados');

      // Notificar a todos los encolados con el nuevo token
      _resolveQueue(newAccessToken);

      // Reintentar el request original
      final retryOptions = err.requestOptions;
      retryOptions.headers['Authorization'] = 'Bearer $newAccessToken';
      if (requestSession != null) retryOptions.extra[_privateRetry] = true;
      final retryResponse = await _dio.fetch(
        retryOptions,
      ); // usa _dio configurado
      return handler.resolve(retryResponse);
    } catch (e) {
      debugPrint('Error en refresh: $e');
      _resolveQueue(null);
      if (err.requestOptions.extra[_privateRetry] != true &&
          (requestSession == null ||
              identical(_sessionBloc().state, requestSession))) {
        _sessionBloc().add(const LoggoutUserEvent());
      }
      return handler.next(err);
    } finally {
      _isRefreshing = false;
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────

  /// Resuelve o rechaza todos los Completers encolados
  void _resolveQueue(String? newToken) {
    for (final completer in _refreshQueue) {
      if (newToken != null) {
        completer.complete(newToken); // éxito → reciben el token
      } else {
        completer.completeError('Refresh failed'); // fallo → se manejan
      }
    }
    _refreshQueue.clear();
  }

  bool _isPublicRoute(String path) {
    const publicRoutes = [
      '/auth/clients/login',
      '/auth/clients/register',
      '/auth/clients/google-login',
      '/auth/clients/verify-register',
      '/auth/clients/refresh-token',
      '/auth/drivers/login',
      '/auth/drivers/register',
      '/auth/drivers/refresh-token',
      '/auth/logout',
    ];
    return publicRoutes.any(path.contains);
  }
}
