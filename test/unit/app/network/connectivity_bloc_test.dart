import 'dart:async';

import 'package:auronix_app/app/network/connectivity_bloc.dart';
import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeWebSocketManager extends WebSocketManager {
  _FakeWebSocketManager() : super(wsBaseUrl: 'ws://localhost');

  int reconnects = 0;

  @override
  void forceReconnectNow() => reconnects++;
}

void main() {
  late StreamController<List<ConnectivityResult>> changes;
  late _FakeWebSocketManager socket;
  late Completer<List<ConnectivityResult>> initial;

  setUp(() {
    changes = StreamController<List<ConnectivityResult>>.broadcast();
    socket = _FakeWebSocketManager();
    initial = Completer<List<ConnectivityResult>>();
  });

  tearDown(() async {
    await changes.close();
  });

  ConnectivityBloc buildBloc() => ConnectivityBloc(
    webSocketManager: socket,
    changes: changes.stream,
    checkConnectivity: () => initial.future,
  );

  blocTest<ConnectivityBloc, ConnectivityState>(
    'T49-C1 T49-C3 T49-C4: loss and recovery trigger one reconnect',
    build: buildBloc,
    act: (bloc) async {
      changes.add([ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);
      changes.add([ConnectivityResult.none]);
      changes.add([ConnectivityResult.none, ConnectivityResult.wifi]);
      await Future<void>.delayed(Duration.zero);
      changes.add([ConnectivityResult.mobile]);
    },
    expect: () => [ConnectivityState.offline, ConnectivityState.online],
    verify: (_) => expect(socket.reconnects, 1),
  );

  test(
    'T49-C1: a late initial check cannot overwrite a newer update',
    () async {
      final bloc = buildBloc();
      changes.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(Duration.zero);
      initial.complete([ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state, ConnectivityState.online);
      expect(socket.reconnects, 0);
      await bloc.close();
    },
  );

  test('T49-C4: initial offline is detected without a stream event', () async {
    final bloc = buildBloc();
    initial.complete([ConnectivityResult.none]);
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state, ConnectivityState.offline);
    await bloc.close();
  });
}
