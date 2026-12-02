import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

class _TripHistoryRepository implements TripHistoryRepository {
  @override
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int userId,
    required int page,
    required int size,
  }) async => Right(
    PaginatedTrips(content: [_summary()], page: page, totalPages: 1),
  );

  @override
  Future<Either<Failure, TripDetail>> getTripDetail(int tripId) async =>
      Right(
        TripDetail(
          id: tripId,
          codigoViaje: 'VJ-2026-0021',
          estado: TripStatus.completado,
          fechaSolicitud: '2026-11-30T09:15:00Z',
          precioTotal: 125.5,
          origenDireccion: 'Av. Central 100',
          destinoDireccion: 'Calle Norte 25',
          montoBase: 140,
          descuento: 14.5,
          metodoPago: 'tarjeta',
        ),
      );
}

TripSummary _summary({
  TripStatus estado = TripStatus.completado,
  int? calificacion = 5,
}) =>
    TripSummary(
      id: 21,
      codigoViaje: 'VJ-2026-0021',
      estado: estado,
      fechaSolicitud: '2026-11-30T09:15:00Z',
      precioTotal: 125.5,
      origenDireccion: 'Av. Central 100',
      destinoDireccion: 'Calle Norte 25',
      calificacion: calificacion,
    );

void main() {
  group('T39-C3: entidades de historial de viajes', () {
    test('T39-C3: construye viajes terminales y compara sus valores', () {
      final completed = _summary();
      final canceled = _summary(estado: TripStatus.cancelado);

      expect(completed.estado, TripStatus.completado);
      expect(canceled.estado, TripStatus.cancelado);
      expect(completed, _summary());
      expect(completed, isNot(canceled));
    });

    test('T39-C3: limita la calificación al rango de 1 a 5', () {
      expect(() => _summary(calificacion: 0), throwsAssertionError);
      expect(() => _summary(calificacion: 6), throwsAssertionError);
    });

    test('T39-C3: incluye desglose financiero y comentario de calificación', () {
      final detail = TripDetail(
        id: 21,
        codigoViaje: 'VJ-2026-0021',
        estado: TripStatus.completado,
        fechaSolicitud: '2026-11-30T09:15:00Z',
        precioTotal: 125.5,
        origenDireccion: 'Av. Central 100',
        destinoDireccion: 'Calle Norte 25',
        calificacion: 5,
        montoBase: 140,
        descuento: 14.5,
        metodoPago: 'tarjeta',
        calificacionComentario: 'Buen servicio',
      );

      expect(detail, isA<TripSummary>());
      expect(detail.montoBase - detail.descuento, detail.precioTotal);
      expect(detail.metodoPago, 'tarjeta');
      expect(detail.calificacionComentario, 'Buen servicio');
    });

    test('T39-C3: pagina desde cero y mantiene content inmutable', () {
      final summaries = [_summary()];
      final page = PaginatedTrips(
        content: summaries,
        page: 0,
        totalPages: 2,
      );

      summaries.clear();
      expect(page.content, hasLength(1));
      expect(page.hasNextPage, isTrue);
      expect(
        () => page.content.add(_summary()),
        throwsUnsupportedError,
      );
      expect(
        PaginatedTrips(content: const [], page: 1, totalPages: 2).hasNextPage,
        isFalse,
      );
    });
  });

  test(
    'T39-C4: contrato de repositorio expone historial paginado y detalle',
    () async {
      final repository = _TripHistoryRepository();

      final history = await repository.getHistory(
        userId: 7,
        page: 0,
        size: 10,
      );
      final detail = await repository.getTripDetail(21);

      expect(history.isRight(), isTrue);
      expect(detail.isRight(), isTrue);
    },
  );
}
