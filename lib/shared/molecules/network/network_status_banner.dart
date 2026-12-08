import 'dart:async';

import 'package:auronix_app/app/network/connectivity_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class NetworkStatusBanner extends StatefulWidget {
  const NetworkStatusBanner({super.key, required this.child});

  final Widget child;

  @override
  State<NetworkStatusBanner> createState() => _NetworkStatusBannerState();
}

class _NetworkStatusBannerState extends State<NetworkStatusBanner> {
  Timer? _timer;
  bool _showRestored = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ConnectivityBloc, ConnectivityState>(
      listener: (context, state) {
        _timer?.cancel();
        if (state == ConnectivityState.online) {
          setState(() => _showRestored = true);
          _timer = Timer(const Duration(seconds: 3), () {
            if (mounted) setState(() => _showRestored = false);
          });
        } else {
          setState(() => _showRestored = false);
        }
      },
      listenWhen: (previous, current) =>
          current == ConnectivityState.offline ||
          (previous == ConnectivityState.offline &&
              current == ConnectivityState.online),
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: SafeArea(
                bottom: false,
                child: BlocBuilder<ConnectivityBloc, ConnectivityState>(
                  builder: (context, state) {
                    final offline = state == ConnectivityState.offline;
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: offline || _showRestored
                          ? Material(
                              key: ValueKey(offline),
                              color: offline
                                  ? Colors.red.shade800
                                  : Colors.green.shade800,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  offline
                                      ? 'Sin conexión a internet'
                                      : 'Conexión restablecida',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
