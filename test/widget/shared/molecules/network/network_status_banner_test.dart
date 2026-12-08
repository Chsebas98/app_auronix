import 'dart:async';

import 'package:auronix_app/app/network/connectivity_bloc.dart';
import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:auronix_app/shared/molecules/network/network_status_banner.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('T49-C2 T49-C4 T49-C5: shows loss and hides recovery', (
    tester,
  ) async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    final initial = Completer<List<ConnectivityResult>>();
    final bloc = ConnectivityBloc(
      webSocketManager: WebSocketManager(wsBaseUrl: 'ws://localhost'),
      changes: changes.stream,
      checkConnectivity: () => initial.future,
    );
    addTearDown(() async {
      await bloc.close();
      await changes.close();
    });

    var taps = 0;
    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: MaterialApp(
          builder: (context, child) => ExcludeSemantics(child: child),
          home: NetworkStatusBanner(
            child: Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('Continuar'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    changes.add([ConnectivityResult.none]);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión a internet'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    expect(taps, 1);

    changes.add([ConnectivityResult.wifi]);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Conexión restablecida'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Conexión restablecida'), findsNothing);
    expect(find.text('Sin conexión a internet'), findsNothing);
  });
}
