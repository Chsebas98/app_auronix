import 'dart:async';

import 'package:auronix_app/app/network/websocket_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Envía la posición del conductor cada 5s por STOMP
/// (`/app/driver.location.update`, ver `WebSocketManager`).
class DriverPositionSender {
  DriverPositionSender({required WebSocketManager wsManager})
    : _wsManager = wsManager;

  final WebSocketManager _wsManager;
  Timer? _timer;
  Position? _lastPosition;

  void start(int driverId) {
    stop();
    unawaited(_wsManager.connect());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      _sendCurrentPosition();
    });
    _sendCurrentPosition();
  }

  Future<void> _sendCurrentPosition() async {
    try {
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        );
      } catch (_) {
        try {
          pos = await Geolocator.getLastKnownPosition();
        } catch (_) {
          pos = null;
        }
      }

      final previous = _lastPosition;
      final resolved = resolveDriverPosition(fresh: pos, cached: previous);
      if (resolved == null) return;
      _lastPosition = resolved;

      _wsManager.sendDriverLocation(
        latitude: resolved.latitude,
        longitude: resolved.longitude,
        heading: computeDriverHeading(
          heading: resolved.heading,
          headingAccuracy: resolved.headingAccuracy,
          previousLatitude: previous?.latitude,
          previousLongitude: previous?.longitude,
          latitude: resolved.latitude,
          longitude: resolved.longitude,
        ),
      );
      debugPrint(
        '[DriverPosition] sent: ${resolved.latitude}, ${resolved.longitude}',
      );
    } catch (e) {
      debugPrint('[DriverPosition] send error: $e');
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Máxima imprecisión (grados) de la brújula para confiar en `heading`.
const double kMaxHeadingAccuracy = 60;

/// Devuelve la lectura fresca de GPS, o la última conocida como respaldo.
@visibleForTesting
Position? resolveDriverPosition({Position? fresh, Position? cached}) =>
    fresh ?? cached;

/// Heading en grados: el del dispositivo si es fiable; si no, el rumbo desde
/// la posición previa; si tampoco existe, `null` (se omite del payload).
@visibleForTesting
double? computeDriverHeading({
  required double heading,
  required double headingAccuracy,
  required double latitude,
  required double longitude,
  double? previousLatitude,
  double? previousLongitude,
}) {
  if (heading >= 0 && headingAccuracy < kMaxHeadingAccuracy) return heading;
  if (previousLatitude == null || previousLongitude == null) return null;
  if (previousLatitude == latitude && previousLongitude == longitude) {
    return null;
  }
  final bearing = Geolocator.bearingBetween(
    previousLatitude,
    previousLongitude,
    latitude,
    longitude,
  );
  return (bearing + 360) % 360;
}
