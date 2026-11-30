import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';

class TripStateMachine {
  static bool canTransition(TripStatus from, TripStatus to) {
    return switch (from) {
      TripStatus.solicitado => {
        TripStatus.ofertado,
        TripStatus.aceptado,
        TripStatus.cancelado,
      }.contains(to),
      TripStatus.ofertado => {
        TripStatus.aceptado,
        TripStatus.solicitado,
        TripStatus.cancelado,
      }.contains(to),
      TripStatus.aceptado => {
        TripStatus.enCurso,
        TripStatus.cancelado,
      }.contains(to),
      TripStatus.enCurso => {
        TripStatus.completado,
        TripStatus.cancelado,
      }.contains(to),
      TripStatus.completado || TripStatus.cancelado => false,
    };
  }
}
