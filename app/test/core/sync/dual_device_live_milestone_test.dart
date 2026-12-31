import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

/// First Mandatory Milestone E2E Test (§16 Phase 2 · Ticket 06):
/// Runs against a REAL Docker Compose backend (`server + postgres:16`) using
/// TWO independent file-backed SQLite Flutter client instances.
///
/// Enable by setting:
///   CASHEW_LIVE_SERVER_URL=http://127.0.0.1:8080
void main() {
  final liveServerUrl = Platform.environment['CASHEW_LIVE_SERVER_URL'];
  final inviteCode = Platform.environment['CASHEW_LIVE_INVITE_CODE'];

  test(
    'Two independent file-SQLite clients diverge offline and converge 100% identically against real Docker Compose server',
    () async {
      final serverUrl = liveServerUrl!;
      final tempDir = await Directory.systemTemp.createTemp(
        'cashew_dual_device_milestone_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final db1File = File('${tempDir.path}/device1.sqlite');
      final db2File = File('${tempDir.path}/device2.sqlite');
      final db1 = CashewDatabase.openFile(db1File);
      var db2 = CashewDatabase.openFile(db2File);
      final api1 = CashewApiClient();
      final api2 = CashewApiClient();
      addTearDown(() async {
        api1.close();
        api2.close();
        await db1.close();
        await db2.close();
      });

      final ctrl1 = CashewAppController(database: db1, apiClient: api1);
      final ctrl2 = CashewAppController(database: db2, apiClient: api2);
      await ctrl1.initialize();
      await ctrl2.initialize();

      // 1. Device 1 registers a fresh user & bootstraps initial ledger/categories
      final suffix = const Uuid().v4().substring(0, 8);
      final email = 'milestone_$suffix@example.com';
      const password = 'MilestonePass123!';

      expect(await ctrl1.testServerConnection(serverUrl), isTrue);
      final regOk = await ctrl1.register(
        email: email,
        password: password,
        nickname: '双机里程碑用户',
        inviteCode: inviteCode,
      );
      expect(regOk, isTrue, reason: 'Register error: ${ctrl1.authError}');

      // 2. Device 2 logs into the SAME account on its own independent SQLite file
      expect(await ctrl2.testServerConnection(serverUrl), isTrue);
      final loginOk = await ctrl2.login(email: email, password: password);
      expect(loginOk, isTrue, reason: 'Login error: ${ctrl2.authError}');

      final dailyLedgerId = ctrl1.selectedLedger!.id;
      expect(ctrl2.selectedLedger!.id, dailyLedgerId);

      final expCat = ctrl1.categories.firstWhere(
        (c) => c.kind == 'expense' && c.parentId == null,
      );
      final incCat = ctrl1.categories.firstWhere(
        (c) => c.kind == 'income' && c.parentId == null,
      );

      // 3. Offline divergence on Device 1 (no network calls)
      final accA = await ctrl1.createAccountOffline(
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: '招行储蓄卡',
        includeInNetWorth: true,
        openingBalanceCent: 50000,
        clientCreatedBizDate: '2026-03-01',
      );
      final accB = await ctrl1.createAccountOffline(
        accountGroup: 'fund',
        subType: 'alipay',
        iconKey: 'alipay',
        name: '支付宝',
        includeInNetWorth: true,
        openingBalanceCent: 20000,
        clientCreatedBizDate: '2026-03-01',
      );
      await ctrl1.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 12000,
        accountId: accA.id,
        categoryId: expCat.id,
        bizDate: '2026-03-10',
        bizTime: '12:00',
        note: '设备1午餐',
      );
      await ctrl1.createLedgerTransactionOffline(
        type: 'income',
        amountCent: 30000,
        accountId: accA.id,
        categoryId: incCat.id,
        bizDate: '2026-03-11',
        bizTime: '09:30',
        note: '设备1兼职收入',
      );
      await ctrl1.createPersonalTransferOffline(
        amountCent: 5000,
        fromAccountId: accA.id,
        toAccountId: accB.id,
        ledgerId: dailyLedgerId,
        bizDate: '2026-03-12',
        bizTime: '18:00',
        note: '设备1互转',
      );

      // 4. Offline divergence on Device 2 (cross-domain DAG: create C -> spend C -> archive C!)
      final accC = await ctrl2.createAccountOffline(
        accountGroup: 'fund',
        subType: 'wechat',
        iconKey: 'wechat',
        name: '微信零钱',
        includeInNetWorth: true,
        openingBalanceCent: 10000,
        clientCreatedBizDate: '2026-03-01',
      );
      await ctrl2.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 3500,
        accountId: accC.id,
        categoryId: expCat.id,
        bizDate: '2026-03-12',
        bizTime: '20:15',
        note: '设备2晚餐后归档',
      );
      await ctrl2.archiveAccountOffline(accC.id);

      // 5. Sequential online sync: Device 1 -> Device 2 -> Device 1
      final sync1a = await ctrl1.syncNow();
      expect(sync1a.succeeded, isTrue, reason: sync1a.errorMessage);
      expect(sync1a.pushedCount, 5);

      final sync2a = await ctrl2.syncNow();
      expect(sync2a.succeeded, isTrue, reason: sync2a.errorMessage);
      expect(sync2a.pushedCount, 3);

      final sync1b = await ctrl1.syncNow();
      expect(sync1b.succeeded, isTrue, reason: sync1b.errorMessage);
      expect(sync1b.pushedCount, 0); // Zero post-pull re-enqueue loop!

      final sync2b = await ctrl2.syncNow();
      expect(sync2b.succeeded, isTrue, reason: sync2b.errorMessage);
      expect(sync2b.pushedCount, 0);

      // 6. Assert 100% identical accounts, account_balance_versions, balances & transactions!
      final nw1 = ctrl1.netWorthOverview;
      final nw2 = ctrl2.netWorthOverview;

      expect(nw1.balanceCentByAccountId[accA.id], 63000);
      expect(nw1.balanceCentByAccountId[accB.id], 25000);
      expect(nw1.balanceCentByAccountId[accC.id], 6500);
      expect(nw1.netWorthCent, 94500);

      expect(nw2.balanceCentByAccountId, nw1.balanceCentByAccountId);
      expect(nw2.netWorthCent, nw1.netWorthCent);

      final accMap1 = {
        for (final a in ctrl1.accounts)
          a.id: (a.name, a.accountBalanceVersion, a.archivedAt != null),
      };
      final accMap2 = {
        for (final a in ctrl2.accounts)
          a.id: (a.name, a.accountBalanceVersion, a.archivedAt != null),
      };
      expect(accMap2, accMap1);
      expect(accMap1[accC.id]!.$3, isTrue); // C is archived on both devices

      final txSet1 = ctrl1.allTransactions
          .map(
            (t) => (
              t.id,
              t.scope,
              t.type,
              t.amountCent,
              t.accountId,
              t.toAccountId,
              t.lastSeq,
            ),
          )
          .toSet();
      final txSet2 = ctrl2.allTransactions
          .map(
            (t) => (
              t.id,
              t.scope,
              t.type,
              t.amountCent,
              t.accountId,
              t.toAccountId,
              t.lastSeq,
            ),
          )
          .toSet();
      expect(txSet1.length, 4);
      expect(txSet2, txSet1);

      expect(ctrl1.pendingOutboxCount, 0);
      expect(ctrl2.pendingOutboxCount, 0);
      expect(await db1.runForeignKeyCheck(), isEmpty);
      expect(await db2.runForeignKeyCheck(), isEmpty);

      // 7. Live lost-receipt idempotency check + interrupted pagination recovery
      final accD = await ctrl1.createAccountOffline(
        accountGroup: 'fund',
        subType: 'cash',
        iconKey: 'cash',
        name: '现金备用',
        includeInNetWorth: true,
        openingBalanceCent: 8000,
        clientCreatedBizDate: '2026-03-01',
      );
      // Simulate server committing push while HTTP response was lost on Device 1:
      final pendingD = (await OutboxDependencyEngine(db1).listReadyToPush(
        ctrl1.activeSession!.instanceId,
        ctrl1.activeSession!.userId,
      )).single;
      final prePushRes = await api1.syncPush(
        serverUrl,
        ctrl1.activeSession!.accessToken,
        SyncPushRequest(
          instanceId: ctrl1.activeSession!.instanceId,
          syncEpoch: ctrl1.activeSession!.syncEpoch,
          mutations: [
            SyncMutationItem(
              mutationId: pendingD.mutationId,
              scope: 'user',
              entityType: 'account',
              operation: 'create',
              entityId: accD.id,
              payload: {
                'account_group': 'fund',
                'sub_type': 'cash',
                'icon_key': 'cash',
                'name': '现金备用',
                'note': null,
                'include_in_net_worth': true,
                'opening_balance_cent': 8000,
                'opening_effective_date': '2026-03-01',
                'sort': accD.sort,
                'credit_limit_cent': null,
                'statement_day': null,
                'due_day_rule': null,
                'statement_day_inclusion': null,
              },
            ),
          ],
        ),
      );
      expect(prePushRes.results.single.status, 'accepted');
      // Now Device 1 runs syncNow() — its outbox still has pendingD -> server returns idempotent_replay!
      final idempotentSync = await ctrl1.syncNow();
      expect(
        idempotentSync.succeeded,
        isTrue,
        reason: idempotentSync.errorMessage,
      );
      expect(ctrl1.pendingOutboxCount, 0);

      // Simulate interrupted pagination on Device 2 (pageSize=1, crash on page 1) -> reopen -> recover cleanly
      await (db2.delete(db2.syncCursors))
          .go(); // Force full pull across multiple pages
      final crashingEngine2 = SyncEngine(
        database: db2,
        apiClient: api2,
        pageSize: 1,
        onPagePulledForTest: (scope, pageIdx) async {
          if (scope == 'user' && pageIdx == 2) {
            throw StateError('SIMULATED_LIVE_PAGINATION_CRASH');
          }
        },
      );
      await expectLater(crashingEngine2.syncNow(), throwsA(isA<StateError>()));

      // Reopen device2.sqlite and finish sync cleanly
      await db2.close();
      db2 = CashewDatabase.openFile(db2File);
      final recoveredCtrl2 = CashewAppController(
        database: db2,
        apiClient: api2,
      );
      await recoveredCtrl2.initialize();
      final finalSync2 = await recoveredCtrl2.syncNow();
      expect(finalSync2.succeeded, isTrue, reason: finalSync2.errorMessage);
      expect(
        recoveredCtrl2.netWorthOverview.balanceCentByAccountId[accD.id],
        8000,
      );
      expect(recoveredCtrl2.netWorthOverview.netWorthCent, 102500);
      expect(ctrl1.netWorthOverview.netWorthCent, 102500);
      expect(await db2.runForeignKeyCheck(), isEmpty);
    },
    skip: liveServerUrl == null || liveServerUrl.isEmpty
        ? 'Set CASHEW_LIVE_SERVER_URL to run live dual-device Docker Compose milestone test'
        : false,
  );
}
