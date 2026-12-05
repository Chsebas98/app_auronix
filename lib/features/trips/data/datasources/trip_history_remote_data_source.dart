import 'package:auronix_app/app/network/api_v1_url.dart';
import 'package:auronix_app/app/core/network/types/request_extras.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:dio/dio.dart';

class TripHistoryRemoteDataSource {
  TripHistoryRemoteDataSource({required Dio dio}) : _dio = dio;

  final Dio _dio;
  String get _baseUrl => apiV1BaseUrl;

  Future<PaginatedTrips> getHistory({
    required int page,
    required int size,
  }) async {
    // Pendiente en micro-auronix: GET /trips/history.
    final response = await _dio.get(
      '$_baseUrl/trips/history',
      queryParameters: {'page': page, 'size': size},
      options: Options(extra: {RequestExtras.privateUserData: true}),
    );
    final json = response.data as Map<String, dynamic>;
    final data = (json['result'] ?? json) as Map<String, dynamic>;
    return PaginatedTrips(
      content: (data['content'] as List<dynamic>)
          .map((item) => _summary(item as Map<String, dynamic>))
          .toList(),
      page: data['page'] as int,
      totalPages: data['totalPages'] as int,
    );
  }

  Future<TripDetail> getTripDetail(int tripId) async {
    final response = await _dio.get(
      '$_baseUrl/trips/$tripId',
      options: Options(extra: {RequestExtras.privateUserData: true}),
    );
    final json = response.data as Map<String, dynamic>;
    final data = (json['result'] ?? json) as Map<String, dynamic>;
    final summary = _summary(data);
    return TripDetail(
      id: summary.id,
      codigoViaje: summary.codigoViaje,
      estado: summary.estado,
      fechaSolicitud: summary.fechaSolicitud,
      precioTotal: summary.precioTotal,
      origenDireccion: summary.origenDireccion,
      destinoDireccion: summary.destinoDireccion,
      calificacion: summary.calificacion,
      montoBase: (data['montoBase'] as num?)?.toDouble(),
      descuento: (data['descuento'] as num?)?.toDouble(),
      metodoPago: data['metodoPago'] as String?,
      calificacionComentario: data['calificacionComentario'] as String?,
    );
  }

  TripSummary _summary(Map<String, dynamic> json) {
    final rating = json['calificacion'] as int?;
    if (rating != null && (rating < 1 || rating > 5)) {
      throw const FormatException('Calificación inválida');
    }
    return TripSummary(
      id: json['id'] as int,
      codigoViaje: json['codigoViaje'] as String? ?? '',
      estado: TripStatus.fromBackendValue(json['estado'] as String),
      fechaSolicitud: json['fechaSolicitud'] as String? ?? '',
      precioTotal: (json['precioTotal'] as num?)?.toDouble() ?? 0,
      origenDireccion: json['origenDireccion'] as String? ?? '',
      destinoDireccion: json['destinoDireccion'] as String? ?? '',
      calificacion: rating,
    );
  }
}
