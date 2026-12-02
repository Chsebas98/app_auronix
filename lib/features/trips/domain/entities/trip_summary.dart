import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:equatable/equatable.dart';

class TripSummary extends Equatable {
  const TripSummary({
    required this.id,
    required this.codigoViaje,
    required this.estado,
    required this.fechaSolicitud,
    required this.precioTotal,
    required this.origenDireccion,
    required this.destinoDireccion,
    this.calificacion,
  }) : assert(
         calificacion == null || (calificacion >= 1 && calificacion <= 5),
       );

  final int id;
  final String codigoViaje;
  final TripStatus estado;
  final String fechaSolicitud;
  final double precioTotal;
  final String origenDireccion;
  final String destinoDireccion;
  final int? calificacion;

  @override
  List<Object?> get props => [
    id,
    codigoViaje,
    estado,
    fechaSolicitud,
    precioTotal,
    origenDireccion,
    destinoDireccion,
    calificacion,
  ];
}
