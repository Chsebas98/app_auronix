import 'package:auronix_app/features/trips/domain/entities/trip_summary.dart';

class TripDetail extends TripSummary {
  const TripDetail({
    required super.id,
    required super.codigoViaje,
    required super.estado,
    required super.fechaSolicitud,
    required super.precioTotal,
    required super.origenDireccion,
    required super.destinoDireccion,
    super.calificacion,
    this.montoBase,
    this.descuento,
    this.metodoPago,
    this.calificacionComentario,
  });

  final double? montoBase;
  final double? descuento;
  final String? metodoPago;
  final String? calificacionComentario;

  @override
  List<Object?> get props => [
    ...super.props,
    montoBase,
    descuento,
    metodoPago,
    calificacionComentario,
  ];
}
