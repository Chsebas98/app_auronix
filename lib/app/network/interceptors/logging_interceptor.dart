import 'package:auronix_app/app/network/sensitive_field_keys.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Interceptor de logs que enmascara headers de autorización y campos
/// sensibles (contraseñas, tokens) antes de imprimir cualquier request,
/// response o error — el [LogInterceptor] de dio por defecto los vuelca
/// sin filtrar, y con `requestBody: true`/`responseBody: true` eso incluye
/// la contraseña de un login o los tokens de una respuesta de refresh.
class LoggingInterceptor extends Interceptor {
  static const _mask = '***';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint(
      'Dio: --> ${options.method} ${options.uri}\n'
      'Headers: ${_sanitizeHeaders(options.headers)}\n'
      'Body: ${_body(options, options.data)}',
    );
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    debugPrint(
      'Dio: <-- ${response.statusCode} ${response.requestOptions.uri}\n'
      'Body: ${_body(response.requestOptions, response.data)}',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint(
      'Dio: <-- ERROR ${err.response?.statusCode} ${err.requestOptions.uri}\n'
      'Body: ${_body(err.requestOptions, err.response?.data)}',
    );
    handler.next(err);
  }

  static Map<String, dynamic> _sanitizeHeaders(Map<String, dynamic> headers) {
    return headers.map(
      (key, value) => MapEntry(
        key,
        maskedHeaderKeys.contains(key.toLowerCase()) ? _mask : value,
      ),
    );
  }

  static dynamic _body(RequestOptions options, dynamic data) =>
      RegExp(
        r'/api/v1/(users/me|trips/(history|[0-9]+))/?$',
      ).hasMatch(options.uri.path)
      ? _mask
      : _sanitizeBody(data);

  static dynamic _sanitizeBody(dynamic data) {
    if (data is Map) {
      return data.map(
        (key, value) => MapEntry(
          key,
          maskedBodyKeys.contains(key.toString().toLowerCase())
              ? _mask
              : _sanitizeBody(value),
        ),
      );
    }
    if (data is List) {
      return data.map(_sanitizeBody).toList();
    }
    return data;
  }
}
