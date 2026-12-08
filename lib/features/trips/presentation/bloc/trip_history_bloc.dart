import 'package:auronix_app/core/errors/failure.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/domain/repositories/trip_history_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

sealed class TripHistoryEvent extends Equatable {
  const TripHistoryEvent();

  @override
  List<Object?> get props => [];
}

class LoadTripHistory extends TripHistoryEvent {
  const LoadTripHistory();
}

class LoadMoreTrips extends TripHistoryEvent {
  const LoadMoreTrips();
}

class RefreshTripHistory extends TripHistoryEvent {
  const RefreshTripHistory();
}

class LoadTripDetail extends TripHistoryEvent {
  const LoadTripDetail(this.tripId);

  final int tripId;

  @override
  List<Object?> get props => [tripId];
}

sealed class TripHistoryState extends Equatable {
  const TripHistoryState();

  @override
  List<Object?> get props => [];
}

class TripHistoryInitial extends TripHistoryState {
  const TripHistoryInitial();
}

class TripHistoryLoading extends TripHistoryState {
  const TripHistoryLoading();
}

class TripHistoryLoaded extends TripHistoryState {
  const TripHistoryLoaded(this.history);

  final PaginatedTrips history;

  @override
  List<Object?> get props => [history];
}

class TripHistoryError extends TripHistoryState {
  const TripHistoryError(this.message, {this.history});

  final String message;
  final PaginatedTrips? history;

  @override
  List<Object?> get props => [message, history];
}

class TripDetailLoading extends TripHistoryState {
  const TripDetailLoading();
}

class TripDetailLoaded extends TripHistoryState {
  const TripDetailLoaded(this.detail);

  final TripDetail detail;

  @override
  List<Object?> get props => [detail];
}

class TripHistoryBloc extends Bloc<TripHistoryEvent, TripHistoryState> {
  TripHistoryBloc({
    required TripHistoryRepository repository,
    this.pageSize = 20,
  }) : assert(pageSize > 0),
       _repository = repository,
       super(const TripHistoryInitial()) {
    on<LoadTripHistory>((event, emit) => _loadHistory(emit));
    on<RefreshTripHistory>((event, emit) => _loadHistory(emit));
    on<LoadMoreTrips>(_loadMore);
    on<LoadTripDetail>(_loadDetail);
  }

  final TripHistoryRepository _repository;
  final int pageSize;
  int _generation = 0;
  bool _loadMorePending = false;

  // Un solo gesto de scroll dispara varias ScrollNotification seguidas
  // (update/overscroll/end/userScroll), cada una despachando su propio
  // LoadMoreTrips() antes de que termine de procesarse la anterior.
  // asyncExpand (el transformer por defecto) pausa la suscripción al
  // stream de eventos mientras procesa uno, así que un LoadMoreTrips
  // despachado durante esa pausa no llega a su handler hasta que el
  // anterior ya terminó -momento en el que el guard interno ya se
  // reseteó-, y acaba reintentando la misma página. Hay que cortarlo
  // aquí, en add(), antes de que el evento entre al stream.
  @override
  void add(TripHistoryEvent event) {
    if (event is LoadMoreTrips) {
      if (_loadMorePending) return;
      _loadMorePending = true;
    }
    super.add(event);
  }

  Future<void> _loadHistory(Emitter<TripHistoryState> emit) async {
    final generation = ++_generation;
    emit(const TripHistoryLoading());
    final result = await _repository.getHistory(page: 0, size: pageSize);
    if (generation != _generation || emit.isDone) return;
    result.fold(
      (failure) => emit(TripHistoryError(_message(failure))),
      (history) => emit(TripHistoryLoaded(history)),
    );
  }

  Future<void> _loadMore(
    LoadMoreTrips event,
    Emitter<TripHistoryState> emit,
  ) async {
    try {
      final current = switch (state) {
        TripHistoryLoaded(:final history) => history,
        TripHistoryError(:final history) => history,
        _ => null,
      };
      if (current == null || !current.hasNextPage) return;
      final generation = _generation;
      final result = await _repository.getHistory(
        page: current.page + 1,
        size: pageSize,
      );
      if (generation != _generation || emit.isDone) return;
      result.fold(
        (failure) =>
            emit(TripHistoryError(_message(failure), history: current)),
        (next) {
          final ids = <int>{};
          final trips = <TripSummary>[
            for (final trip in [...current.content, ...next.content])
              if (ids.add(trip.id)) trip,
          ];
          emit(
            TripHistoryLoaded(
              PaginatedTrips(
                content: trips,
                page: next.page,
                totalPages: next.totalPages,
              ),
            ),
          );
        },
      );
    } finally {
      _loadMorePending = false;
    }
  }

  Future<void> _loadDetail(
    LoadTripDetail event,
    Emitter<TripHistoryState> emit,
  ) async {
    final generation = ++_generation;
    emit(const TripDetailLoading());
    final result = await _repository.getTripDetail(event.tripId);
    if (generation != _generation || emit.isDone) return;
    result.fold(
      (failure) => emit(TripHistoryError(_message(failure))),
      (detail) => emit(TripDetailLoaded(detail)),
    );
  }

  String _message(Failure failure) {
    if (failure.message.trim().isNotEmpty) return failure.message;
    if (failure.detail != null && failure.detail!.trim().isNotEmpty) {
      return failure.detail!;
    }
    return 'No se pudo cargar la información del viaje.';
  }
}
