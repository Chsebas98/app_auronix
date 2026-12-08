import 'package:auronix_app/app/di/dependency_injection.dart';
import 'package:auronix_app/features/trips/domain/entities/trip_detail.dart';
import 'package:auronix_app/features/trips/presentation/bloc/trip_history_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class TripDetailScreen extends StatelessWidget {
  const TripDetailScreen({super.key, required this.tripId});

  final int tripId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<TripHistoryBloc>()..add(LoadTripDetail(tripId)),
      child: _TripDetailView(tripId: tripId),
    );
  }
}

class _TripDetailView extends StatelessWidget {
  const _TripDetailView({required this.tripId});

  final int tripId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle del viaje')),
    body: SafeArea(
      child: BlocBuilder<TripHistoryBloc, TripHistoryState>(
        builder: (context, state) {
          if (state is TripHistoryError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(state.message),
                  TextButton(
                    onPressed: () => context.read<TripHistoryBloc>().add(
                      LoadTripDetail(tripId),
                    ),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          if (state is! TripDetailLoaded) {
            return const Center(child: CircularProgressIndicator());
          }
          return _DetailContent(detail: state.detail);
        },
      ),
    ),
  );
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({required this.detail});

  final TripDetail detail;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      ListTile(title: const Text('ID'), subtitle: Text('${detail.id}')),
      ListTile(title: const Text('Viaje'), subtitle: Text(detail.codigoViaje)),
      ListTile(
        title: const Text('Estado'),
        subtitle: Text(detail.estado.toBackendValue()),
      ),
      ListTile(
        title: const Text('Fecha'),
        subtitle: Text(detail.fechaSolicitud),
      ),
      ListTile(
        title: const Text('Origen'),
        subtitle: Text(detail.origenDireccion),
      ),
      ListTile(
        title: const Text('Destino'),
        subtitle: Text(detail.destinoDireccion),
      ),
      if (detail.montoBase != null)
        ListTile(
          title: const Text('Monto base'),
          subtitle: Text(detail.montoBase!.toStringAsFixed(2)),
        ),
      if (detail.descuento != null)
        ListTile(
          title: const Text('Descuento'),
          subtitle: Text(detail.descuento!.toStringAsFixed(2)),
        ),
      ListTile(
        title: const Text('Total'),
        subtitle: Text(detail.precioTotal.toStringAsFixed(2)),
      ),
      if (detail.metodoPago != null && detail.metodoPago!.isNotEmpty)
        ListTile(
          title: const Text('Método de pago'),
          subtitle: Text(detail.metodoPago!),
        ),
      if (detail.calificacion != null)
        ListTile(
          title: const Text('Calificación'),
          subtitle: Text('${detail.calificacion} de 5 estrellas'),
          leading: const Icon(Icons.star),
        ),
      if (detail.calificacionComentario != null &&
          detail.calificacionComentario!.isNotEmpty)
        ListTile(
          title: const Text('Comentario'),
          subtitle: Text(detail.calificacionComentario!),
        ),
    ],
  );
}
