import 'dart:convert';

import 'package:quds/interpreter_isolate.dart';
import 'package:test/test.dart';

void main() {
  group('QudsPubRegistryClient & Quds Compatibility Analyzer', () {
    tearDown(() {
      QudsPubRegistryClient.testHttpGetter = null;
    });

    test(
        'Classifies pure Dart 3, Flutter-only, FFI, legacy SDK, and retracted versions accurately',
        () {
      // 1. Pure Dart 3 -> qappFull
      final pure = QudsPubRegistryClient.evaluatePubspecCompatibility({
        'name': 'quds_formula_parser',
        'environment': {'sdk': '>=3.0.0 <4.0.0'},
        'dependencies': {'collection': '^1.18.0'},
      });
      expect(pure.tier, QudsPubCompatibilityTier.qappFull);

      // 2. Flutter MethodChannel package with Quds Host Shim -> qappShimmed
      final shimmed = QudsPubRegistryClient.evaluatePubspecCompatibility({
        'name': 'flutter_secure_storage',
        'environment': {'sdk': '^3.3.0'},
        'dependencies': {
          'flutter': {'sdk': 'flutter'},
        },
        'flutter': {'plugin': {}},
      });
      expect(shimmed.tier, QudsPubCompatibilityTier.qappShimmed);
      expect(shimmed.requiredHostCapabilities, equals(['keystore']));

      // 3. Flutter plugin without Host Shim -> compiledFlutter
      final flt = QudsPubRegistryClient.evaluatePubspecCompatibility({
        'name': 'camera',
        'environment': {'sdk': '^3.3.0'},
        'dependencies': {
          'flutter': {'sdk': 'flutter'},
        },
        'flutter': {'plugin': {}},
      });
      expect(flt.tier, QudsPubCompatibilityTier.compiledFlutter);

      // 4. Native FFI -> compiledFlutter
      final ffiPkg = QudsPubRegistryClient.evaluatePubspecCompatibility({
        'name': 'sqlite3',
        'environment': {'sdk': '^3.4.0'},
        'dependencies': {'ffi': '^2.1.0'},
      });
      expect(ffiPkg.tier, QudsPubCompatibilityTier.compiledFlutter);

      // 5. Legacy Dart 2 (<3.0.0) -> incompatible
      final legacy = QudsPubRegistryClient.evaluatePubspecCompatibility({
        'name': 'old_pkg',
        'environment': {'sdk': '>=2.12.0 <3.0.0'},
      });
      expect(legacy.tier, QudsPubCompatibilityTier.incompatible);

      // 6. Retracted -> incompatible
      final retracted = QudsPubRegistryClient.evaluatePubspecCompatibility(
        {
          'name': 'bad_ver',
          'environment': {'sdk': '^3.2.0'},
        },
        retracted: true,
      );
      expect(retracted.tier, QudsPubCompatibilityTier.incompatible);
    });

    test(
        'searchPackages & fetchPackageDetails return enriched descriptions, versions, and recommended Quds version',
        () async {
      QudsPubRegistryClient.testHttpGetter = (Uri uri) async {
        final p = uri.path;
        if (p.endsWith('/api/search')) {
          return jsonEncode({
            'packages': [
              {'package': 'quds_formula_parser'},
              {'package': 'camera'},
            ],
          });
        }
        if (p.endsWith('/api/packages/quds_formula_parser')) {
          return jsonEncode({
            'name': 'quds_formula_parser',
            'latest': {
              'version': '0.2.0',
              'pubspec': {
                'name': 'quds_formula_parser',
                'description':
                    'Fast pure-Dart mathematical expression parser for Quds & Dart.',
                'environment': {'sdk': '>=3.0.0 <4.0.0'},
              },
            },
            'versions': [
              {
                'version': '0.0.9',
                'published': '2022-05-01T00:00:00Z',
                'pubspec': {
                  'environment': {'sdk': '>=2.12.0 <3.0.0'},
                },
              },
              {
                'version': '0.1.0',
                'published': '2025-11-10T00:00:00Z',
                'pubspec': {
                  'environment': {'sdk': '>=3.0.0 <4.0.0'},
                },
              },
              {
                'version': '0.2.0',
                'published': '2026-01-15T00:00:00Z',
                'pubspec': {
                  'environment': {'sdk': '^3.3.0'},
                },
              },
            ],
          });
        }
        if (p.endsWith('/api/packages/quds_formula_parser/score')) {
          return jsonEncode({
            'likeCount': 84,
            'grantedPoints': 160,
            'maxPoints': 160,
            'downloadCount30Days': 4200,
            'tags': ['publisher:quds.dev'],
          });
        }
        if (p.endsWith('/api/packages/camera')) {
          return jsonEncode({
            'name': 'camera',
            'latest': {
              'version': '0.11.0',
              'pubspec': {
                'name': 'camera',
                'description':
                    'Flutter plugin for getting information about and controlling the camera.',
                'environment': {'sdk': '^3.4.0'},
                'dependencies': {
                  'flutter': {'sdk': 'flutter'},
                },
              },
            },
            'versions': [
              {
                'version': '0.11.0',
                'published': '2026-02-01T00:00:00Z',
                'pubspec': {
                  'environment': {'sdk': '^3.4.0'},
                  'dependencies': {
                    'flutter': {'sdk': 'flutter'},
                  },
                },
              },
            ],
          });
        }
        if (p.endsWith('/api/packages/camera/score')) {
          return jsonEncode({
            'likeCount': 3100,
            'grantedPoints': 160,
            'maxPoints': 160,
          });
        }
        return null;
      };

      final hits = await QudsPubRegistryClient.searchPackages('quds');
      expect(hits, hasLength(2));
      expect(hits[0].name, 'quds_formula_parser');
      expect(hits[0].compatibility, QudsPubCompatibilityTier.qappFull);
      expect(hits[1].name, 'camera');
      expect(hits[1].compatibility, QudsPubCompatibilityTier.compiledFlutter);

      final details = await QudsPubRegistryClient.fetchPackageDetails(
          'quds_formula_parser');
      expect(details, isNotNull);
      expect(details!.publisher, 'quds.dev');
      expect(details.recommendedQappVersion, '0.2.0');
      expect(details.versions, hasLength(3));
      expect(details.versions[0].version, '0.2.0');
      expect(details.versions[0].isQappCompatible, isTrue);
      expect(details.versions[2].version, '0.0.9');
      expect(details.versions[2].compatibility,
          QudsPubCompatibilityTier.incompatible);
      expect(details.qappCompatibleCount, 2);
    });
  });
}
