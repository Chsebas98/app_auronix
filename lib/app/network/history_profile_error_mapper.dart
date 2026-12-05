import 'package:auronix_app/app/network/error_mapper.dart';
import 'package:auronix_app/core/errors/failure.dart';
import 'package:dio/dio.dart';

Failure historyProfileError(DioException error, {bool tripDetail = false}) {
  if (error.response?.statusCode == 403) {
    return const UnauthorizedAccessFailure();
  }
  if (tripDetail && error.response?.statusCode == 404) {
    return const TripNotFoundFailure();
  }
  return ErrorMapper.fromDioException(error);
}
