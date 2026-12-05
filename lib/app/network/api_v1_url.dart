import 'package:auronix_app/app/environments/environment.dart';

String get apiV1BaseUrl {
  final base = Environment().config!.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
  if (base.endsWith('/api/v1')) return base;
  if (base.endsWith('/api')) return '$base/v1';
  return '$base/api/v1';
}
