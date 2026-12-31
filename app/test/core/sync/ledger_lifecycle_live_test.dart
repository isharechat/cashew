import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

Future<void> _killDuringCommit(File file) async {
  final child = await Process.start('dart', [
    'run',
    'test/core/sync/lifecycle_crash_child.dart',
    file.path,
  ]);
  final errors = child.stderr.transform(utf8.decoder).join();
  try {
    final ready = await child.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .contains('before-commit')
        .timeout(const Duration(seconds: 45));
    if (!ready) fail('Child exited before commit hook ${await errors}');
    expect(child.kill(ProcessSignal.sigkill), isTrue);
    expect(await child.exitCode, -ProcessSignal.sigkill.signalNumber);
  } finally {
    child.kill(ProcessSignal.sigkill);
  }
}

void main() {
  final url = Platform.environment['CASHEW_LIFECYCLE_TEST_URL'];
  test(
    'two users preserve balances through exit, SIGKILL, rejoin, removal and deletion',
    () async {
      final server = url!;
      const uuid = Uuid();
      final dir = await Directory.systemTemp.createTemp('cashew_lifecycle_');
      addTearDown(() => dir.delete(recursive: true));
      final api = CashewApiClient();
      addTearDown(api.close);
      final ownerFile = File(p.join(dir.path, 'owner.sqlite'));
      var ownerDb = CashewDatabase.openFile(ownerFile);
      final memberFile = File(p.join(dir.path, 'member.sqlite'));
      var memberDb = CashewDatabase.openFile(memberFile);
      addTearDown(() => ownerDb.close());
      addTearDown(() => memberDb.close());
      var a = CashewAppController(database: ownerDb, apiClient: api);
      var b = CashewAppController(database: memberDb, apiClient: api);
      for (final client in [a, b]) {
        await client.initialize();
        expect(await client.testServerConnection(server), isTrue);
        expect(
          await client.register(
            email: '${uuid.v4()}@example.com',
            password: 'Test-${uuid.v4()}!',
            nickname: client == a ? '账本创建人' : '共享成员',
          ),
          isTrue,
          reason: client.authError,
        );
      }
      final ledger = a.selectedLedger!.id;
      final tokenA = a.activeSession!.accessToken;
      final tokenB = b.activeSession!.accessToken;
      final member = b.activeSession!.userId;
      Future<void> sync(CashewAppController client) async {
        final result = await client.syncNow();
        expect(result.succeeded, isTrue, reason: result.errorMessage);
        expect(result.isolatedCount, 0);
      }

      Future<StandardLedgerCommandBase> command(String token) async {
        final summary = (await api.fetchLedgers(
          server,
          token,
        )).singleWhere((l) => l.ledger.id == ledger);
        return StandardLedgerCommandBase(
          commandId: uuid.v4(),
          syncEpoch: a.activeSession!.syncEpoch,
          membershipEpoch: summary.membership.membershipEpoch,
          expectedLedgerVersion: summary.ledger.ledgerVersion,
        );
      }

      final invite = await api.createLedgerInvite(
        server,
        tokenA,
        ledger,
        CreateLedgerInviteCommandRequest.fromJson(
          (await command(tokenA)).toJson(),
        ),
      );
      Future<void> join(String epoch) async {
        final result = await api.joinLedger(
          server,
          tokenB,
          JoinLedgerCommandRequest(
            syncEpoch: b.activeSession!.syncEpoch,
            commandId: uuid.v4(),
            inviteCode: invite.invite.code,
          ),
        );
        expect(result.membership.membershipEpoch, epoch);
        await sync(b);
        await b.selectLedger(ledger);
      }

      Future<LocalAccount> account(
        CashewAppController client,
        String name,
        int opening,
      ) => client.createAccountOffline(
        accountGroup: 'fund',
        subType: 'bank_card',
        iconKey: 'bank_cmb',
        name: name,
        includeInNetWorth: true,
        openingBalanceCent: opening,
        clientCreatedBizDate: '2026-01-01',
      );
      final expenseCategory = a.categories.firstWhere(
        (c) => c.kind == 'expense' && c.parentId == null,
      );
      final incomeCategory = a.categories.firstWhere(
        (c) => c.kind == 'income' && c.parentId == null,
      );
      final ownerAccount = await account(a, 'A', 0);
      final expense = await a.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 10000,
        accountId: ownerAccount.id,
        categoryId: expenseCategory.id,
        bizDate: '2026-04-01',
      );
      await sync(a);
      await join('1');
      final first = await account(b, 'B1', 100000);
      final second = await account(b, 'B2', 0);
      final income = await b.createLedgerTransactionOffline(
        type: 'income',
        amountCent: 30000,
        accountId: first.id,
        categoryId: incomeCategory.id,
        bizDate: '2026-04-02',
      );
      final refund = await b.createRefundOffline(
        originalTransactionId: expense.id,
        amountCent: 3000,
        accountId: first.id,
        bizDate: '2026-04-03',
      );
      await b.createPersonalTransferOffline(
        amountCent: 10000,
        fromAccountId: first.id,
        toAccountId: second.id,
        ledgerId: ledger,
        bizDate: '2026-04-04',
      );
      await sync(b);
      Future<void> check(String stage, int count, int other) async {
        final balances = b.netWorthOverview.balanceCentByAccountId;
        expect(balances[first.id], 123000, reason: stage);
        expect(balances[second.id], other, reason: stage);
        final archives = b.allTransactions.where(
          (tx) => tx.originLedgerId == ledger,
        );
        expect(archives, hasLength(count));
        expect(
          archives.map((tx) => tx.originTransactionId).toSet(),
          hasLength(count),
        );
        if (count > 0) {
          expect(
            archives
                .singleWhere((tx) => tx.originTransactionId == income.id)
                .amountCent,
            30000,
          );
          final archivedRefund = archives.singleWhere(
            (tx) => tx.originTransactionId == refund.id,
          );
          expect(archivedRefund.detachedCategoryName, expenseCategory.name);
          expect(archivedRefund.originalTransactionId, isNull);
          expect(
            b.allTransactions
                .singleWhere((tx) => tx.type == 'transfer')
                .ledgerId,
            isNull,
          );
        }
        expect(
          await memberDb.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        stdout.writeln(
          '$stage B1=123000 B2=$other archives=$count foreign_key_check=0',
        );
      }

      await check('joined', 0, 10000);
      final transfer = await api.transferLedgerOwnership(
        server,
        tokenA,
        ledger,
        member,
        await command(tokenA),
      );
      expect(transfer.membership.role, 'member');
      await sync(a);
      await sync(b);
      expect(a.selectedLedger!.role, 'member');
      expect(b.selectedLedger!.role, 'owner');
      await api.transferLedgerOwnership(
        server,
        tokenB,
        ledger,
        a.activeSession!.userId,
        await command(tokenB),
      );
      final request = await command(tokenB);
      final exit = await api.leaveLedger(server, tokenB, ledger, request);
      expect(exit.archivedTransactionCount, 2);
      expect(exit.detachedTransferCount, 1);
      expect(
        (await api.leaveLedger(
          server,
          tokenB,
          ledger,
          request,
        )).idempotentReplay,
        isTrue,
      );
      await memberDb.close();
      await _killDuringCommit(memberFile);
      memberDb = CashewDatabase.openFile(memberFile);
      b = CashewAppController(database: memberDb, apiClient: api);
      await b.initialize();
      await check('SIGKILL rollback', 0, 10000);
      await sync(b);
      await check('exit recovered', 2, 10000);
      expect(b.ledgers.any((l) => l.id == ledger), isFalse);
      await sync(a);
      expect(a.allTransactions.where((t) => t.authorDetached), hasLength(2));
      await join('2');
      await check('rejoined', 2, 10000);
      await b.createLedgerTransactionOffline(
        type: 'expense',
        amountCent: 5000,
        accountId: second.id,
        categoryId: expenseCategory.id,
        bizDate: '2026-04-05',
      );
      await sync(b);
      final removal = await api.removeLedgerMember(
        server,
        tokenA,
        ledger,
        member,
        await command(tokenA),
      );
      expect(removal.archivedTransactionCount, 1);
      await sync(b);
      await check('removed', 3, 5000);
      final deletion = DestructiveLedgerCommandRequest.fromJson({
        ...(await command(tokenA)).toJson(),
        'content_epoch': a.selectedLedger!.contentEpoch,
      });
      expect(
        (await api.deleteLedger(server, tokenA, ledger, deletion)).deleted,
        isTrue,
      );
      expect(
        (await api.deleteLedger(
          server,
          tokenA,
          ledger,
          deletion,
        )).idempotentReplay,
        isTrue,
      );
      await ownerDb.close();
      await _killDuringCommit(ownerFile);
      ownerDb = CashewDatabase.openFile(ownerFile);
      a = CashewAppController(database: ownerDb, apiClient: api);
      await a.initialize();
      expect(a.ledgers.single.id, ledger);
      expect(
        a.netWorthOverview.balanceCentByAccountId[ownerAccount.id],
        -10000,
      );
      expect(
        a.allTransactions.any((tx) => tx.originLedgerId == ledger),
        isFalse,
      );
      expect(
        await ownerDb.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
      stdout.writeln(
        'delete SIGKILL rollback A=-10000 archives=0 foreign_key_check=0',
      );
      await sync(a);
      expect(
        a.netWorthOverview.balanceCentByAccountId[ownerAccount.id],
        -10000,
      );
      expect(a.allTransactions.single.originTransactionId, expense.id);
      stdout.writeln('delete recovered A=-10000 archives=1');
      await sync(b);
      await check('deleted', 3, 5000);
      expect(a.ledgers, isEmpty);
      expect(
        await ownerDb.customSelect('PRAGMA foreign_key_check').get(),
        isEmpty,
      );
    },
    skip: url == null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
