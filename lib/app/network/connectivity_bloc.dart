import 'dart:async';

import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum ConnectivityState { initial, online, offline }

class ConnectivityBloc extends Cubit<ConnectivityState> {
  ConnectivityBloc({
    required WebSocketManager webSocketManager,
    Connectivity? connectivity,
    Stream<List<ConnectivityResult>>? changes,
    Future<List<ConnectivityResult>> Function()? checkConnectivity,
  }) : _webSocketManager = webSocketManager,
       super(ConnectivityState.initial) {
    final source = connectivity ?? Connectivity();
    _subscription = (changes ?? source.onConnectivityChanged).listen(
      _onConnectivityChanged,
    );
    (checkConnectivity ?? source.checkConnectivity)()
        .then((results) {
          if (!_receivedUpdate && !isClosed) _update(results);
        })
        .catchError((Object _) {});
  }

  final WebSocketManager _webSocketManager;
  late final StreamSubscription<List<ConnectivityResult>> _subscription;
  bool _receivedUpdate = false;

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    _receivedUpdate = true;
    _update(results);
  }

  void _update(List<ConnectivityResult> results) {
    final online = results.any((result) => result != ConnectivityResult.none);
    if (online && state == ConnectivityState.offline) {
      _webSocketManager.forceReconnectNow();
    }
    emit(online ? ConnectivityState.online : ConnectivityState.offline);
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
