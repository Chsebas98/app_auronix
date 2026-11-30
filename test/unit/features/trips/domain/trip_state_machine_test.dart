import 'package:auronix_app/features/trips/domain/models/interfaces/trip_status.dart';
import 'package:auronix_app/features/trips/domain/trip_state_machine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('T33-C3: acepta solo las transiciones del grafo', () {
    const allowed = <TripStatus, Set<TripStatus>>{
      TripStatus.solicitado: {
        TripStatus.ofertado,
        TripStatus.aceptado,
        TripStatus.cancelado,
      },
      TripStatus.ofertado: {
        TripStatus.aceptado,
        TripStatus.solicitado,
        TripStatus.cancelado,
      },
      TripStatus.aceptado: {TripStatus.enCurso, TripStatus.cancelado},
      TripStatus.enCurso: {TripStatus.completado, TripStatus.cancelado},
      TripStatus.completado: {},
      TripStatus.cancelado: {},
    };

    for (final from in TripStatus.values) {
      for (final to in TripStatus.values) {
        expect(
          TripStateMachine.canTransition(from, to),
          allowed[from]!.contains(to),
          reason: '$from → $to',
        );
      }
    }
  });
}
