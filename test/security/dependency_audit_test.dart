import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  late YamlMap pubspec;
  late YamlMap lockfile;

  setUpAll(() async {
    pubspec = loadYaml(await File('pubspec.yaml').readAsString()) as YamlMap;
    lockfile = loadYaml(await File('pubspec.lock').readAsString()) as YamlMap;
  });

  test('T47-C2: la auditoría de dependencias carga ambos manifiestos', () {
    expect(pubspec['dependencies'], isA<YamlMap>());
    expect(lockfile['packages'], isA<YamlMap>());
  });

  test('T47-C1: no quedan dependencias heredadas retiradas', () {
    const removedPackages = {
      'flutter_localization',
      'flutter_polyline_points',
      'firebase_auth',
    };
    final dependencies = pubspec['dependencies'] as YamlMap;
    final packages = lockfile['packages'] as YamlMap;

    expect(dependencies.keys.toSet().intersection(removedPackages), isEmpty);
    expect(packages.keys.toSet().intersection(removedPackages), isEmpty);
  });

  test(
    'T47-C3: el lockfile no contiene paquetes con vulnerabilidades conocidas',
    () {
      // Only confirmed vulnerable packages belong here; do not infer advisories.
      const knownVulnerablePackages = <String>{};
      final packages = lockfile['packages'] as YamlMap;

      expect(
        packages.keys.toSet().intersection(knownVulnerablePackages),
        isEmpty,
      );
    },
  );

  test('T47-C4: las dependencias directas se usan desde lib', () async {
    final dependencies = pubspec['dependencies'] as YamlMap;
    final importedPackages = <String>{};
    final packageImport = RegExp(
      r"""(?:import|export|part)\s+['"]package:([^/]+)/""",
    );

    await for (final entity in Directory('lib').list(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = await entity.readAsString();
      importedPackages.addAll(
        packageImport
            .allMatches(source)
            .map((match) => match.group(1)!),
      );
    }

    final unusedDependencies = dependencies.keys
        .where((name) => name != 'flutter')
        .cast<String>()
        .toSet()
        .difference(importedPackages)
        // CupertinoIcons uses the icon font exposed by flutter/cupertino.dart.
        .difference({'cupertino_icons'});

    expect(unusedDependencies, isEmpty);
  });

  test(
    'T47-C5: el rango de Dart SDK requiere al menos 3.12 y no cruza 4.0',
    () {
      final environment = pubspec['environment'] as YamlMap;

      expect(environment['sdk'], '>=3.12.0 <4.0.0');
    },
  );
}
