import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quds_codepush_flutter/quds_codepush_flutter.dart';

void main() {
  test(
      'v2.17.0 dynamic .qapp font loader derives families & keeps Player agnostic',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    QudsPackageFontLoader.resetCacheForTesting();

    // 1. Quds Player itself must NOT hardcode package-specific fonts like AmiriQuran.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('AmiriQuran'), isFalse);

    // 2. Family name derivation covers single & multi-weight .ttf / .otf files.
    expect(
      QudsPackageFontLoader.deriveFamilyNames(
          'assets/fonts/AmiriQuran-Regular.ttf'),
      ['AmiriQuran', 'AmiriQuran-Regular'],
    );
    expect(
      QudsPackageFontLoader.deriveFamilyNames('assets/fonts/Cairo.ttf'),
      ['Cairo'],
    );
    expect(
      QudsPackageFontLoader.deriveFamilyNames('assets/fonts/Pixel-Bold.otf'),
      ['Pixel', 'Pixel-Bold'],
    );
    expect(
      QudsPackageFontLoader.deriveFamilyNames('assets/art/banner.jpg'),
      isEmpty,
    );

    // 3. Dynamically loads real TTF bytes from .qapp binaryAssets & caches duplicates.
    final cairoBytes = File('assets/fonts/Cairo.ttf').readAsBytesSync();
    final loaded = await registerQappBundledFonts(<String, Uint8List>{
      'assets/fonts/CustomDemo-Regular.ttf': cairoBytes,
      'assets/art/ignore.png': Uint8List.fromList([1, 2, 3]),
    });

    expect(loaded, containsAll(['CustomDemo', 'CustomDemo-Regular']));
    expect(
      QudsPackageFontLoader.loadedFamilies,
      containsAll(['CustomDemo', 'CustomDemo-Regular']),
    );

    // Calling again with identical bytes hits cache without error.
    final loadedAgain = await registerQappBundledFonts(<String, Uint8List>{
      'assets/fonts/CustomDemo-Regular.ttf': cairoBytes,
    });
    expect(loadedAgain, containsAll(['CustomDemo', 'CustomDemo-Regular']));
  });
}
