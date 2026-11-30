import 'package:auronix_app/features/trips/data/datasources/socket/driver_position_sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

Position _pos(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  group('computeDriverHeading', () {
    test('T32-C3: usa el heading del dispositivo si es fiable', () {
      final h = computeDriverHeading(
        heading: 90,
        headingAccuracy: 10,
        latitude: 1,
        longitude: 1,
        previousLatitude: 0,
        previousLongitude: 0,
      );
      expect(h, 90);
    });

    test('T32-C3: usa bearingBetween si el heading no es fiable', () {
      final h = computeDriverHeading(
        heading: -1,
        headingAccuracy: 0,
        latitude: 1,
        longitude: 0,
        previousLatitude: 0,
        previousLongitude: 0,
      );
      expect(h, closeTo(0, 0.5));
      final east = computeDriverHeading(
        heading: 10,
        headingAccuracy: 90,
        latitude: 0,
        longitude: 1,
        previousLatitude: 0,
        previousLongitude: 0,
      );
      expect(east, closeTo(90, 0.5));
    });

    test('T32-C3: omite heading sin posición previa', () {
      final h = computeDriverHeading(
        heading: -1,
        headingAccuracy: 0,
        latitude: 1,
        longitude: 1,
      );
      expect(h, isNull);
    });
  });

  group('resolveDriverPosition', () {
    test('T32-C4: prefiere la lectura fresca', () {
      final fresh = _pos(1, 1);
      expect(resolveDriverPosition(fresh: fresh, cached: _pos(2, 2)), fresh);
    });

    test('T32-C4: usa la caché si el GPS falla', () {
      final cached = _pos(2, 2);
      expect(resolveDriverPosition(cached: cached), cached);
    });

    test('T32-C4: sin GPS ni caché no hay posición', () {
      expect(resolveDriverPosition(), isNull);
    });
  });
}
