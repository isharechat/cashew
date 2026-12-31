import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cashew_app/core/network/app_update_service.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/profile/app_update_sheet.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/golden_fonts.dart';

void main() {
  setUpAll(loadGoldenFonts);
  for (final brightness in Brightness.values) {
    testWidgets(
      '$brightness shows available builds and fits supported layouts',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        for (final (size, scale) in [
          (const Size(390, 844), 1.0),
          (const Size(360, 800), 1.6),
          (const Size(430, 932), 1.0),
        ]) {
          tester.view.physicalSize = size;
          final check = Completer<AppUpdateResult>();
          final capture = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: capture,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: brightness == Brightness.light
                    ? CashewTheme.light()
                    : CashewTheme.dark(),
                home: Scaffold(
                  body: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AppUpdateSheet(
                        installedLabel: '1.0.0+41',
                        check: () => check.future,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(find.text('1.0.0+41'), findsOneWidget);
          await tester.tap(find.text('检查更新'));
          await tester.pump();
          expect(find.text('正在检查…'), findsOneWidget);
          check.complete(
            AppUpdateResult(
              AppUpdateStatus.available,
              latest: const InstalledAppVersion(
                version: '1.1.0',
                buildNumber: '42',
              ),
              releasePage: Uri.https('release.example', '/v1.1.0'),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('发现新版本 1.1.0（构建 42）'), findsOneWidget);
          expect(find.text('前往发布页'), findsOneWidget);
          expect(tester.takeException(), isNull);
          final evidence = Platform.environment['CASHEW_VISUAL_EVIDENCE'];
          if (evidence != null && scale == 1 && size.width == 390) {
            await tester.runAsync(() async {
              final image =
                  await (capture.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File('$evidence/flutter-actual-${brightness.name}.png')
                  .writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  }

  testWidgets('retries a failed check and displays the channel result', (
    tester,
  ) async {
    var checks = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: CashewTheme.light(),
        home: Scaffold(
          body: AppUpdateSheet(
            installedLabel: '1.0.0+41',
            checkImmediately: true,
            check: () async => AppUpdateResult(
              ++checks == 1
                  ? AppUpdateStatus.failed
                  : AppUpdateStatus.noRelease,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('检查更新失败，请重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('当前渠道暂无可用发布'), findsOneWidget);
    expect(checks, 2);
  });
}
