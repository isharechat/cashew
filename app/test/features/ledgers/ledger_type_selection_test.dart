import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/core/widgets/widgets.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/ledgers/ledger_edit_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const instanceId = 'inst-type-style';
  const userId = 'user-owner';
  const ledgerId = 'ledger-daily';
  const nowIso = '2026-12-30T10:00:00+08:00';

  Future<(CashewDatabase, CashewAppController)> seed() async {
    final db = CashewDatabase.inMemory();
    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(),
    );
    await db
        .into(db.serverSessions)
        .insert(
          ServerSessionsCompanion.insert(
            instanceId: instanceId,
            userId: userId,
            serverUrl: 'http://127.0.0.1:8080',
            email: 'owner@example.com',
            nickname: '测试用户',
            accessToken: 'tok',
            refreshToken: 'ref',
            syncEpoch: '1',
            authEpoch: '1',
            protocolVersion: 1,
            minimumClientVersion: '1.0.0',
            isActive: const Value(true),
            userCreatedAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localLedgers)
        .insert(
          LocalLedgersCompanion.insert(
            id: ledgerId,
            instanceId: instanceId,
            userId: userId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_electric_blue',
            role: 'owner',
            membershipStatus: 'active',
            membershipEpoch: '1',
            ledgerVersion: '1',
            contentEpoch: '1',
            joinedAt: nowIso,
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await ctrl.initialize();
    return (db, ctrl);
  }

  for (final dark in [false, true]) {
    testWidgets(
      'LedgerFormScreen right-aligns type value and uses unified radio option tile (dark=$dark)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final (db, ctrl) = await seed();
        addTearDown(db.close);
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? CashewTheme.dark() : CashewTheme.light(),
            home: LedgerFormScreen(controller: ctrl, ledgerId: ledgerId),
          ),
        );
        await tester.pumpAndSettle();

        // Both the 类型 value and the 名称 TextField align right to the same edge.
        final typeTexts = find.text('日常账本');
        expect(typeTexts, findsNWidgets(2));
        final typeRect = tester.getRect(typeTexts.first);
        final nameFieldRect = tester.getRect(
          find.byKey(const Key('ledger_form_name_field')),
        );
        expect(
          (typeRect.right - nameFieldRect.right).abs(),
          lessThanOrEqualTo(1.0),
        );

        // Open 账本类型 picker sheet
        await tester.tap(find.text('类型'));
        await tester.pumpAndSettle();

        expect(find.text('选择账本类型'), findsOneWidget);
        expect(find.byType(CashewSelectOptionTile), findsNWidgets(5));
        expect(find.byType(CashewRadioIndicator), findsNWidgets(5));
        // No bare checkmark icons inside the type picker options
        expect(
          find.descendant(
            of: find.byType(CashewSelectOptionTile),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsNothing,
        );

        final dailyTile = tester.widget<CashewSelectOptionTile>(
          find.byKey(const Key('ledger_type_option_daily')),
        );
        final travelTile = tester.widget<CashewSelectOptionTile>(
          find.byKey(const Key('ledger_type_option_travel')),
        );
        expect(dailyTile.selected, isTrue);
        expect(travelTile.selected, isFalse);

        // Selecting another type updates the form value right-aligned
        await tester.tap(find.byKey(const Key('ledger_type_option_travel')));
        await tester.pumpAndSettle();
        expect(find.text('旅行账本'), findsOneWidget);
      },
    );
  }
}
