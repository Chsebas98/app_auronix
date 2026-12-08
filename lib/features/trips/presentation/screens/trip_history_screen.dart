import 'package:auronix_app/app/core/bloc/session-bloc/session_bloc.dart';
import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/app/router/client/client_routes_path.dart';
import 'package:auronix_app/app/router/driver/conductor_routes_path.dart';
import 'package:auronix_app/core/core.dart';
import 'package:auronix_app/features/trips/domain/entities/paginated_trips.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class TripHistoryScreen extends StatelessWidget {
  const TripHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<TripHistoryBloc>()..add(const LoadTripHistory()),
      child: const _TripHistoryView(),
    );
  }
}

class _TripHistoryView extends StatelessWidget {
  const _TripHistoryView();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionBloc>().state;
    final role = session is SessionAuthenticated ? session.dataUser.role : null;
    final base = switch (role) {
      Roles.rolUser => ClientRoutesPath.base,
      Roles.rolDriver => ConductorRoutesPath.base,
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de viajes')),
      body: SafeArea(
        child: BlocBuilder<TripHistoryBloc, TripHistoryState>(
          builder: (context, state) {
            if (state is TripHistoryError && state.history == null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.message),
                    TextButton(
                      onPressed: () => context.read<TripHistoryBloc>().add(
                        const LoadTripHistory(),
                      ),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              );
            }
            final history = switch (state) {
              TripHistoryLoaded(:final history) => history,
              TripHistoryError(:final history) => history,
              _ => null,
            };
            if (history == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return _HistoryList(
              history: history,
              base: base,
              error: state is TripHistoryError ? state.message : null,
            );
          },
        ),
      ),
    );
  }
}

class _HistoryList extends StatefulWidget {
  const _HistoryList({required this.history, required this.base, this.error});

  final PaginatedTrips history;
  final String? base;
  final String? error;

  @override
  State<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<_HistoryList> {
  // Si una petición automática falla, history.hasNextPage sigue en true (la
  // página no avanzó); como el bloc puede liberar su candado de
  // superposición antes de que este widget vuelva a reconstruirse con el
  // nuevo error, una notificación de scroll posterior -de ese mismo gesto-
  // alcanza a disparar otro intento automático duplicado para la misma
  // página. Solo se permite una petición automática por página; el botón
  // "Reintentar" no pasa por este guard.
  int? _autoRequestedForPage;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final base = widget.base;
    final error = widget.error;
    return Column(
      children: [
        if (error != null)
          MaterialBanner(
            content: Text(error),
            actions: [
              TextButton(
                onPressed: () =>
                    context.read<TripHistoryBloc>().add(const LoadMoreTrips()),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              final bloc = context.read<TripHistoryBloc>();
              final completed = bloc.stream.firstWhere(
                (state) =>
                    state is TripHistoryLoaded || state is TripHistoryError,
              );
              bloc.add(const RefreshTripHistory());
              await completed;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0 &&
                    history.content.isNotEmpty &&
                    notification.metrics.extentAfter < 200 &&
                    history.hasNextPage &&
                    error == null &&
                    _autoRequestedForPage != history.page) {
                  _autoRequestedForPage = history.page;
                  context.read<TripHistoryBloc>().add(const LoadMoreTrips());
                }
                return false;
              },
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: history.content.isEmpty ? 1 : history.content.length,
                itemBuilder: (context, index) {
                  if (history.content.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                        child: Text('Aún no tienes viajes registrados.'),
                      ),
                    );
                  }
                  final trip = history.content[index];
                  return _TripSummaryCard(trip: trip, base: base);
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TripSummaryCard extends StatelessWidget {
  const _TripSummaryCard({required this.trip, required this.base});

  final TripSummary trip;
  final String? base;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(trip.codigoViaje),
      subtitle: Text(
        '${trip.origenDireccion} → ${trip.destinoDireccion}\n'
        '${trip.fechaSolicitud} · ${trip.estado.toBackendValue()}',
      ),
      isThreeLine: true,
      trailing: Text(trip.precioTotal.toStringAsFixed(2)),
      onTap: base == null ? null : () => context.push('$base/trips/${trip.id}'),
    ),
  );
}
