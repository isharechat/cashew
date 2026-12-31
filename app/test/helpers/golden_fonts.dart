import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

bool _goldenFontsLoaded = false;

/// Loads bundled static `Inter` TTFs, `MaterialIcons`, and macOS CJK font
/// (`Hiragino Sans GB.ttc` registered as `'PingFang SC'`) synchronously inside
/// `setUpAll` to avoid `FakeAsync` deadlocks during `flutter test`.
Future<void> loadGoldenFonts() async {
  if (_goldenFontsLoaded) return;
  TestWidgetsFlutterBinding.ensureInitialized();

  final inter = FontLoader('Inter');
  for (final path in const [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]) {
    final file = File(path);
    if (file.existsSync()) {
      inter.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await inter.load();

  final iconFile = File(
    '/Users/kyle/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await icons.load();
  }

  const cjkCandidates = [
    '/System/Library/Fonts/Hiragino Sans GB.ttc',
    '/System/Library/Fonts/STHeiti Medium.ttc',
  ];
  for (final path in cjkCandidates) {
    final f = File(path);
    if (f.existsSync()) {
      final cjk = FontLoader('PingFang SC')
        ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await cjk.load();
      break;
    }
  }

  _goldenFontsLoaded = true;
}
