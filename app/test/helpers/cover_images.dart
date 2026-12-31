import 'package:cashew_app/core/domain/account_catalog.dart';
import 'package:cashew_app/features/ledgers/ledger_cover_art.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Decoding bundled artwork runs outside the widget test's fake clock.
Future<void> loadCoverImages(
  WidgetTester tester, {
  bool includeIcons = false,
}) async {
  final context = tester.element(find.byType(Navigator).first);
  await tester.runAsync(() async {
    if (includeIcons) {
      for (final path in [
        'assets/date_picker/ledger.png',
        'assets/profile/cashew.png',
        for (final bank in AccountCatalog.bankIcons)
          'assets/accounts/${bank.iconKey}.png',
        for (final type in AccountCatalog.allSubTypes)
          'assets/accounts/${type.key}.png',
      ]) {
        await precacheImage(AssetImage(path), context);
      }
    }
    for (final cover in kCashewCoverPresets) {
      await precacheImage(
        AssetImage('assets/covers/${cover.key}.png'),
        context,
      );
    }
  });
  await tester.pumpAndSettle();
}
