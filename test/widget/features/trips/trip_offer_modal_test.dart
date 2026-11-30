import 'package:auronix_app/app/design/theme/app_theme.dart';
import 'package:auronix_app/features/trips/domain/models/request/trip_request.dart';
import 'package:auronix_app/features/trips/presentation/molecules/driver/trip_request_bottom_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

TripRequest _request(String id) => TripRequest(
  id: id,
  clientName: 'Cliente',
  clientRating: 4.5,
  distanceKm: 2,
  originAddress: 'Origen',
  originEta: '5 min',
  destinationAddress: 'Destino',
  destinationEta: '10 min',
  estimatedFare: 5,
  latitude: 0,
  longitude: 0,
);

Widget _card({
  String id = '1',
  required VoidCallback onAccept,
  required VoidCallback onReject,
}) {
  return ScreenUtilInit(
    designSize: const Size(390, 844),
    builder: (context, _) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: TripRequestBottomCard(
          request: _request(id),
          timeout: const Duration(milliseconds: 200),
          onAccept: onAccept,
          onReject: onReject,
        ),
      ),
    ),
  );
}

void main() {
  for (final label in ['ACEPTAR', 'RECHAZAR']) {
    testWidgets('T35-C3 T35-C4: $label llama una vez y cancela el contador', (
      tester,
    ) async {
      var accepted = 0;
      var rejected = 0;
      await tester.pumpWidget(
        _card(onAccept: () => accepted++, onReject: () => rejected++),
      );
      await tester.pump();

      final button = find.byType(
        label == 'ACEPTAR' ? FilledButton : OutlinedButton,
      );
      final size = tester.getSize(button);
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));

      await tester.tap(find.text(label));
      await tester.pump();
      expect(accepted, label == 'ACEPTAR' ? 1 : 0);
      expect(rejected, label == 'RECHAZAR' ? 1 : 0);

      await tester.pump(const Duration(milliseconds: 300));
      expect(accepted, label == 'ACEPTAR' ? 1 : 0);
      expect(rejected, label == 'RECHAZAR' ? 1 : 0);
    });
  }

  testWidgets('T35-C4: el contador decrece y rechaza al expirar', (
    tester,
  ) async {
    var rejected = 0;
    await tester.pumpWidget(_card(onAccept: () {}, onReject: () => rejected++));
    await tester.pump();

    double progress() => tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .value!;

    expect(progress(), 1);
    await tester.pump(const Duration(milliseconds: 100));
    expect(progress(), greaterThan(0));
    expect(progress(), lessThan(1));
    expect(rejected, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(progress(), 0);
    expect(rejected, 1);
    await tester.pump(const Duration(milliseconds: 300));
    expect(rejected, 1);
  });

  testWidgets('T35-C4: una oferta nueva reinicia el contador', (tester) async {
    var rejected = 0;
    Widget card(String id) =>
        _card(id: id, onAccept: () {}, onReject: () => rejected++);

    await tester.pumpWidget(card('1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(card('2'));
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      1,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(rejected, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(rejected, 1);
  });

  testWidgets('T35-C4: dispose cancela el rechazo automatico', (tester) async {
    var rejected = 0;
    await tester.pumpWidget(_card(onAccept: () {}, onReject: () => rejected++));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 300));
    expect(rejected, 0);
    expect(tester.takeException(), isNull);
  });
}
