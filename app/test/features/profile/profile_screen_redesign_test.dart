import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/theme/theme.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:cashew_app/features/profile/account_security_screen.dart';
import 'package:cashew_app/features/profile/profile_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const instanceId = 'inst-profile-redesign';
  const userId = 'user-1';
  const ledgerId = 'ledger-1';
  const accId = 'acc-1';
  const catId = 'cat-1';
  const nowIso = '2026-12-30T10:00:00+08:00';

  Future<(CashewDatabase, CashewAppController)> seed({
    bool isAdmin = true,
    String nickname = '钱小满',
    String email = 'admin@example.com',
  }) async {
    final db = CashewDatabase.inMemory();
    final sessionRepo = SessionStorageRepository(db);
    await sessionRepo.saveAuthenticatedBootstrap(
      session: PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: 'https://sync.example.com',
        email: email,
        nickname: nickname,
        isAdmin: isAdmin,
        userCreatedAt: '2026-12-27T01:00:00+08:00',
        syncEpoch: '1',
        authEpoch: '1',
        protocolVersion: 1,
        minimumClientVersion: '1.0.0',
        accessToken: 'at',
        refreshToken: 'rt',
      ),
      ledgers: const [
        LedgerSummaryDto(
          ledger: LedgerDto(
            id: ledgerId,
            name: '日常账本',
            ledgerType: 'daily',
            coverKey: 'cover_electric_blue',
            isInitial: true,
            ledgerVersion: '1',
            contentEpoch: '1',
            createdAt: nowIso,
            updatedAt: nowIso,
            deletedAt: null,
          ),
          membership: LedgerMemberDto(
            ledgerId: ledgerId,
            userId: userId,
            nickname: '钱小满',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: nowIso,
          ),
        ),
      ],
      categoriesByLedger: const {
        ledgerId: [
          CategoryDto(
            id: catId,
            ledgerId: ledgerId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food',
            sort: 0,
            archivedAt: null,
            createdAt: nowIso,
            updatedAt: nowIso,
            deletedAt: null,
            lastSeq: '1',
          ),
        ],
      },
    );
    await db
        .into(db.localAccounts)
        .insert(
          LocalAccountsCompanion.insert(
            id: accId,
            instanceId: instanceId,
            userId: userId,
            accountGroup: 'fund',
            subType: 'cash',
            iconKey: 'cash',
            name: '现金',
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx-active-1',
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 2000,
            accountId: const Value(accId),
            categoryId: const Value(catId),
            bizDate: '2026-12-30',
            createdBy: userId,
            createdAt: nowIso,
            updatedAt: nowIso,
          ),
        );
    // Deleted row must not be counted in profile stats.
    await db
        .into(db.localTransactions)
        .insert(
          LocalTransactionsCompanion.insert(
            id: 'tx-deleted-1',
            instanceId: instanceId,
            userId: userId,
            scope: 'ledger',
            ownerUserId: userId,
            ledgerId: const Value(ledgerId),
            type: 'expense',
            amountCent: 1000,
            accountId: const Value(accId),
            categoryId: const Value(catId),
            bizDate: '2026-12-29',
            createdBy: userId,
            createdAt: nowIso,
            updatedAt: nowIso,
            deletedAt: const Value(nowIso),
          ),
        );

    final ctrl = CashewAppController(
      database: db,
      apiClient: CashewApiClient(),
    );
    await ctrl.initialize();
    return (db, ctrl);
  }

  testWidgets(
    'hero card is non-clickable summary with real stats and no duplicate security entry',
    (tester) async {
      final (db, ctrl) = await seed(isAdmin: true);
      addTearDown(db.close);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: CashewTheme.light(),
          home: ProfileScreen(controller: ctrl),
        ),
      );
      await tester.pumpAndSettle();

      final heroCard = find.byKey(const Key('profile_user_card'));
      expect(heroCard, findsOneWidget);
      expect(find.byKey(const Key('profile_admin_badge')), findsOneWidget);
      expect(find.text('admin@example.com'), findsOneWidget);
      expect(
        find.descendant(
          of: heroCard,
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: heroCard, matching: find.byType(InkWell)),
        findsNothing,
      );

      expect(find.byKey(const Key('profile_stat_ledgers')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('profile_stat_ledgers'))).data,
        '1',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('profile_stat_txns'))).data,
        '1',
      );

      // Tapping hero card does NOT navigate to AccountSecurityScreen.
      await tester.tap(heroCard);
      await tester.pumpAndSettle();
      expect(find.byType(AccountSecurityScreen), findsNothing);

      // Only the `账号与安全` row navigates to AccountSecurityScreen.
      await tester.tap(find.byKey(const Key('profile_row_security')));
      await tester.pumpAndSettle();
      expect(find.byType(AccountSecurityScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('security_back_btn')));
      await tester.pumpAndSettle();

      // Admin sees `注册邀请码` entry and bottom `退出登录` button.
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile_row_registration_invites')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('profile_row_registration_invites')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile_logout_btn')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('profile_logout_btn')), findsOneWidget);
    },
  );

  testWidgets(
    'handles non-admin, narrow/wide breakpoints, dark mode and large text scaling without overflow',
    (tester) async {
      final (db, ctrl) = await seed(
        isAdmin: false,
        nickname: '这是一个非常长的中文昵称用于测试防溢出布局',
        email: 'very.long.email.address.for.overflow.check@cashew.example.com',
      );
      addTearDown(db.close);
      addTearDown(ctrl.dispose);

      for (final (size, scale, dark) in [
        (const Size(360, 800), 1.0, false),
        (const Size(390, 844), 1.35, true),
        (const Size(430, 932), 1.0, false),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? CashewTheme.dark() : CashewTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: ProfileScreen(controller: ctrl),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_admin_badge')), findsNothing);
        expect(
          find.byKey(const Key('profile_row_registration_invites')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.reset);
    },
  );
}
