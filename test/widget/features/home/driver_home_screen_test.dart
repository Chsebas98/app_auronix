// T34-C3: el switch refleja isAvailable y dispara el toggle.
// T34-C4: se muestra el nombre de la cooperativa.
import 'package:auronix_app/features/home/presentation/molecules/driver/driver_availability_switch.dart';
import 'package:auronix_app/features/trips/domain/models/interfaces/driver_cooperative_info.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(bool available, void Function(bool) cb) => MaterialApp(
    home: Scaffold(
      body: DriverAvailabilitySwitch(
        isAvailable: available,
        cooperativeName: DriverCooperativeInfo.placeholder().nombre,
        onChanged: cb,
      ),
    ),
  );

  testWidgets('T34-C3: refleja el estado y dispara el evento al tocar', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(host(false, (_) => calls++));
    expect(find.text('No disponible'), findsOneWidget);
    await tester.tap(find.byKey(const Key('driver_availability_switch')));
    expect(calls, 1);
    await tester.pumpWidget(host(true, (_) => calls++));
    expect(find.text('Disponible'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('T34-C4: muestra el nombre de la cooperativa', (tester) async {
    await tester.pumpWidget(host(true, (_) {}));
    expect(find.text('Cooperativa Demo'), findsOneWidget);
  });
}
