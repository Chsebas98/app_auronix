import 'dart:async';

import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements TripHistoryRepository {
  final calls = <(int, int)>[];
  late Future<Either<Failure, PaginatedTrips>> Function(int page) history;
  late Future<Either<Failure, TripDetail>> Function(int id) detail;

  @override
  Future<Either<Failure, PaginatedTrips>> getHistory({
    required int page,
    required int size,
  }) {
    calls.add((page, size));
    return history(page);
  }

  @override
  Future<Either<Failure, TripDetail>> getTripDetail(int tripId) =>
      detail(tripId);
}

TripSummary _trip(int id) => TripSummary(
  id: id,
  codigoViaje: 'V$id',
  estado: TripStatus.completado,
  fechaSolicitud: '2026-01-01',
  precioTotal: 10,
  origenDireccion: 'Origen',
  destinoDireccion: 'Destino',
);

PaginatedTrips _page(int page, int totalPages, List<TripSummary> trips) =>
    PaginatedTrips(content: trips, page: page, totalPages: totalPages);

TripDetail _detail(TripStatus status, {bool extended = false}) => TripDetail(
  id: 1,
  codigoViaje: 'V1',
  estado: status,
  fechaSolicitud: '2026-01-01',
  precioTotal: 10,
  origenDireccion: 'Origen',
  destinoDireccion: 'Destino',
  montoBase: extended ? 10 : null,
  descuento: extended ? 2 : null,
  metodoPago: extended ? 'efectivo' : null,
  calificacionComentario: extended ? 'Bien' : null,
);

void main() {
  late _Repository repository;
  late Completer<Either<Failure, PaginatedTrips>> pendingPage;

  setUp(() => repository = _Repository());

  blocTest<TripHistoryBloc, TripHistoryState>(
    'T41-C4: carga la primera página',
    setUp: () =>
        repository.history = (_) async => Right(_page(0, 1, [_trip(1)])),
    build: () => TripHistoryBloc(repository: repository),
    act: (bloc) => bloc.add(const LoadTripHistory()),
    expect: () => [
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 1, [_trip(1)])),
    ],
    verify: (_) => expect(repository.calls, [(0, 20)]),
  );

  blocTest<TripHistoryBloc, TripHistoryState>(
    'T41-C5: concatena sin duplicados y no pide páginas agotadas',
    setUp: () => repository.history = (page) async => Right(
      page == 0
          ? _page(0, 2, [_trip(1), _trip(2)])
          : _page(1, 2, [_trip(2), _trip(3), _trip(3)]),
    ),
    build: () => TripHistoryBloc(repository: repository, pageSize: 2),
    act: (bloc) async {
      bloc.add(const LoadTripHistory());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
    },
    expect: () => [
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 2, [_trip(1), _trip(2)])),
      TripHistoryLoaded(_page(1, 2, [_trip(1), _trip(2), _trip(3)])),
    ],
    verify: (_) => expect(repository.calls, [(0, 2), (1, 2)]),
  );

  blocTest<TripHistoryBloc, TripHistoryState>(
    'T41-C5: ignora cargas de página superpuestas',
    setUp: () {
      final next = Completer<Either<Failure, PaginatedTrips>>();
      repository.history = (page) async {
        if (page == 0) return Right(_page(0, 3, [_trip(1)]));
        return next.future;
      };
      pendingPage = next;
    },
    build: () => TripHistoryBloc(repository: repository),
    act: (bloc) async {
      bloc.add(const LoadTripHistory());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
      bloc.add(const LoadMoreTrips());
      await pumpEventQueue();
      pendingPage.complete(Right(_page(1, 3, [_trip(2)])));
    },
    expect: () => [
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 3, [_trip(1)])),
      TripHistoryLoaded(_page(1, 3, [_trip(1), _trip(2)])),
    ],
    verify: (_) => expect(repository.calls, [(0, 20), (1, 20)]),
  );

  blocTest<TripHistoryBloc, TripHistoryState>(
    'un error de paginación conserva el historial y permite reintentar',
    setUp: () {
      var attempts = 0;
      repository.history = (page) async {
        if (page == 0) return Right(_page(0, 2, [_trip(1)]));
        if (attempts++ == 0) {
          return const Left(NetworkFailure(message: 'Sin conexión.'));
        }
        return Right(_page(1, 2, [_trip(2)]));
      };
    },
    build: () => TripHistoryBloc(repository: repository),
    act: (bloc) async {
      bloc.add(const LoadTripHistory());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
    },
    expect: () => [
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 2, [_trip(1)])),
      TripHistoryError('Sin conexión.', history: _page(0, 2, [_trip(1)])),
      TripHistoryLoaded(_page(1, 2, [_trip(1), _trip(2)])),
    ],
    verify: (_) => expect(repository.calls, [(0, 20), (1, 20), (1, 20)]),
  );

  for (final failure in [
    const NetworkFailure(message: 'Sin conexión.'),
    const ServerFailure(message: 'Error del servidor.'),
    const UnauthorizedAccessFailure(),
    const TripNotFoundFailure(),
    const UnexpectedFailure(message: '', detail: 'Detalle del error.'),
  ]) {
    blocTest<TripHistoryBloc, TripHistoryState>(
      'emite un mensaje legible para ${failure.runtimeType}',
      setUp: () => repository.history = (_) async => Left(failure),
      build: () => TripHistoryBloc(repository: repository),
      act: (bloc) => bloc.add(const LoadTripHistory()),
      expect: () => [
        const TripHistoryLoading(),
        TripHistoryError(
          failure.message.isEmpty ? failure.detail! : failure.message,
        ),
      ],
    );
  }

  for (final detail in [
    _detail(TripStatus.completado, extended: true),
    _detail(TripStatus.cancelado),
  ]) {
    blocTest<TripHistoryBloc, TripHistoryState>(
      'T41-C6: carga detalle ${detail.estado}',
      setUp: () => repository.detail = (id) async {
        expect(id, 1);
        return Right(detail);
      },
      build: () => TripHistoryBloc(repository: repository),
      act: (bloc) => bloc.add(const LoadTripDetail(1)),
      expect: () => [const TripDetailLoading(), TripDetailLoaded(detail)],
    );
  }

  blocTest<TripHistoryBloc, TripHistoryState>(
    'detalle inexistente emite error',
    setUp: () =>
        repository.detail = (_) async => const Left(TripNotFoundFailure()),
    build: () => TripHistoryBloc(repository: repository),
    act: (bloc) => bloc.add(const LoadTripDetail(1)),
    expect: () => [
      const TripDetailLoading(),
      const TripHistoryError('No se encontró el viaje.'),
    ],
  );

  blocTest<TripHistoryBloc, TripHistoryState>(
    'refresh reemplaza la lista y descarta respuestas anteriores',
    setUp: () {
      var first = true;
      repository.history = (page) async {
        if (page == 1) return pendingPage.future;
        if (first) {
          first = false;
          return Right(_page(0, 2, [_trip(1)]));
        }
        return Right(_page(0, 1, [_trip(3)]));
      };
      pendingPage = Completer<Either<Failure, PaginatedTrips>>();
    },
    build: () => TripHistoryBloc(repository: repository),
    act: (bloc) async {
      bloc.add(const LoadTripHistory());
      await pumpEventQueue();
      bloc.add(const LoadMoreTrips());
      await pumpEventQueue();
      bloc.add(const RefreshTripHistory());
      await pumpEventQueue();
      pendingPage.complete(Right(_page(1, 2, [_trip(2)])));
    },
    expect: () => [
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 2, [_trip(1)])),
      const TripHistoryLoading(),
      TripHistoryLoaded(_page(0, 1, [_trip(3)])),
    ],
    verify: (_) => expect(repository.calls, [(0, 20), (1, 20), (0, 20)]),
  );
}
