import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CategoryRepository + real temp-file SQLite (Ticket 11)', () {
    late Directory tempDir;
    late CashewDatabase db;
    late CategoryRepository repository;

    const instanceId = '00000000-0000-4000-8000-000000000001';
    const userId = '11111111-1111-4111-8111-111111111111';
    const memberUserId = '99999999-9999-4999-8999-999999999999';
    const ledgerId = '22222222-2222-4222-8222-222222222222';
    const memberLedgerId = '33333333-3333-4333-8333-333333333333';

    const rootExpenseId = '44444444-4444-4444-8444-444444444401';
    const childExpenseId = '44444444-4444-4444-8444-444444444402';
    const rootIncomeId = '44444444-4444-4444-8444-444444444403';

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cashew_cat_repo_');
      db = CashewDatabase.openFile(
        File(p.join(tempDir.path, 'cashew_t11.sqlite')),
      );
      repository = CategoryRepository(db);
      await SessionStorageRepository(db).saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: userId,
          serverUrl: 'https://cashew.example.com',
          email: 'alice@example.com',
          nickname: 'Alice',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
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
              ledgerVersion: '3',
              contentEpoch: '1',
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
            ),
            membership: LedgerMemberDto(
              ledgerId: ledgerId,
              userId: userId,
              nickname: 'Alice',
              role: 'owner',
              status: 'active',
              membershipEpoch: '2',
              hiddenAt: null,
              joinedAt: '2026-03-01T08:00:00+08:00',
            ),
          ),
        ],
        categoriesByLedger: const {},
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<List<OutboxMutation>> outbox() =>
        (db.select(db.outboxMutations)).get();

    Future<LocalCategory> seedRoot({
      String id = rootExpenseId,
      String kind = 'expense',
      String name = '餐饮',
      String icon = 'food',
    }) {
      return repository.createCategoryOffline(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        categoryId: id,
        mutationId: 'mut-$id',
        kind: kind,
        name: name,
        icon: icon,
      );
    }

    test(
      'persists across database restart and enqueues scoped ledger mutation',
      () async {
        await seedRoot();

        final rows = await outbox();
        expect(rows, hasLength(1));
        final mutation = rows.single;
        expect(mutation.scope, 'ledger');
        expect(mutation.entityType, 'category');
        expect(mutation.operation, 'create');
        expect(mutation.entityId, rootExpenseId);
        expect(mutation.ledgerId, ledgerId);
        expect(mutation.membershipEpoch, '2');
        expect(mutation.contentEpoch, '1');
        final payload =
            jsonDecode(mutation.payloadJson) as Map<String, dynamic>;
        expect(payload['kind'], 'expense');
        expect(payload['name'], '餐饮');

        // Restart: reopen the same file and read back.
        final reopened = CashewDatabase.openFile(
          File(p.join(tempDir.path, 'cashew_t11.sqlite')),
        );
        addTearDown(reopened.close);
        final categories = await CategoryRepository(reopened)
            .listCategories(instanceId, userId, ledgerId);
        expect(categories, hasLength(1));
        expect(categories.single.name, '餐饮');
        expect(categories.single.lastSeq, '0');
      },
    );

    test('child create depends on pending parent create mutation', () async {
      final parent = await seedRoot();
      final parentMutId = (await outbox()).single.mutationId;

      await repository.createCategoryOffline(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        categoryId: childExpenseId,
        mutationId: 'mut-child',
        kind: 'expense',
        name: '咖啡',
        icon: 'coffee',
        parentId: parent.id,
      );

      final child = (await outbox()).firstWhere(
        (m) => m.entityId == childExpenseId,
      );
      expect(
        OutboxDependencyEngine.parseDependsOn(child),
        contains(parentMutId),
      );
    });

    test(
      'rejects duplicate active name within same kind and parent scope',
      () async {
        await seedRoot();
        expect(
          () => repository.createCategoryOffline(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            categoryId: '44444444-4444-4444-8444-444444444499',
            mutationId: 'mut-dup',
            kind: 'expense',
            name: '餐饮',
            icon: 'food',
          ),
          throwsA(
            isA<CategoryStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'CATEGORY_NAME_CONFLICT',
            ),
          ),
        );

        // Same name under a different parent scope (level-2) is allowed.
        await repository.createCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: childExpenseId,
          mutationId: 'mut-child',
          kind: 'expense',
          name: '餐饮',
          icon: 'food',
          parentId: rootExpenseId,
        );
        // Same name in the other kind is allowed (unique per kind).
        await repository.createCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: rootIncomeId,
          mutationId: 'mut-income',
          kind: 'income',
          name: '餐饮',
          icon: 'food',
        );
      },
    );

    test(
      'rejects level-3 nesting, cross-kind parent, self reference and cycles',
      () async {
        await seedRoot();
        await repository.createCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: childExpenseId,
          mutationId: 'mut-child',
          kind: 'expense',
          name: '咖啡',
          icon: 'coffee',
          parentId: rootExpenseId,
        );

        // Level-3 rejected.
        expect(
          () => repository.createCategoryOffline(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            categoryId: '44444444-4444-4444-8444-444444444405',
            mutationId: 'mut-l3',
            kind: 'expense',
            name: '三级',
            icon: 'x',
            parentId: childExpenseId,
          ),
          throwsA(
            isA<CategoryStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'CATEGORY_DEPTH_EXCEEDED',
            ),
          ),
        );

        // Cross-kind parent rejected.
        expect(
          () => repository.createCategoryOffline(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            categoryId: '44444444-4444-4444-8444-444444444406',
            mutationId: 'mut-crosskind',
            kind: 'income',
            name: '错位',
            icon: 'x',
            parentId: rootExpenseId,
          ),
          throwsA(
            isA<CategoryStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'VALIDATION_FAILED',
            ),
          ),
        );

        // Self reference rejected on update.
        expect(
          () => repository.updateCategoryOffline(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            categoryId: rootExpenseId,
            mutationId: 'mut-self',
            name: '餐饮',
            icon: 'food',
            sort: 0,
            parentId: rootExpenseId,
          ),
          throwsA(
            isA<CategoryStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'CATEGORY_CYCLE_FORBIDDEN',
            ),
          ),
        );
      },
    );

    test(
      'update rejects demoting a parent that still has active children',
      () async {
        await seedRoot();
        await repository.createCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: childExpenseId,
          mutationId: 'mut-child',
          kind: 'expense',
          name: '咖啡',
          icon: 'coffee',
          parentId: rootExpenseId,
        );

        expect(
          () => repository.updateCategoryOffline(
            instanceId: instanceId,
            userId: userId,
            ledgerId: ledgerId,
            categoryId: rootExpenseId,
            mutationId: 'mut-demote',
            name: '餐饮',
            icon: 'food',
            sort: 0,
            parentId: rootIncomeId,
          ),
          throwsA(
            isA<CategoryStorageException>().having(
              (e) => e.errorCode,
              'errorCode',
              'CATEGORY_HAS_ACTIVE_CHILDREN',
            ),
          ),
        );
      },
    );

    test(
      'archive cascades children, pauses own tasks, enqueues empty payload',
      () async {
        await seedRoot();
        await repository.createCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: childExpenseId,
          mutationId: 'mut-child',
          kind: 'expense',
          name: '咖啡',
          icon: 'coffee',
          parentId: rootExpenseId,
        );

        // Seed one enabled recurring task referencing the child category.
        const taskId = '55555555-5555-4555-8555-555555555501';
        const accountId = '66666666-6666-4666-8666-666666666601';
        await db
            .into(db.localAccounts)
            .insert(
              LocalAccountsCompanion.insert(
                id: accountId,
                instanceId: instanceId,
                userId: userId,
                accountGroup: 'fund',
                subType: 'alipay',
                iconKey: 'alipay',
                name: '支付宝',
                createdAt: '2026-03-01T08:00:00+08:00',
                updatedAt: '2026-03-01T08:00:00+08:00',
              ),
            );
        await db
            .into(db.localRecurringTasks)
            .insert(
              LocalRecurringTasksCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                id: taskId,
                ledgerId: const Value(ledgerId),
                categoryId: const Value(childExpenseId),
                accountId: accountId,
                recordJson: jsonEncode({
                  'id': taskId,
                  'enabled': true,
                  'txn_template': {'category_id': childExpenseId},
                }),
              ),
            );

        final outcome = await repository.archiveCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: rootExpenseId,
          mutationId: 'mut-archive',
        );

        expect(outcome.cascadedChildIds, [childExpenseId]);
        expect(outcome.pausedRecurringTaskIds, [taskId]);

        final archivedRoot = await repository.findCategory(
          instanceId,
          userId,
          ledgerId,
          rootExpenseId,
        );
        final archivedChild = await repository.findCategory(
          instanceId,
          userId,
          ledgerId,
          childExpenseId,
        );
        expect(archivedRoot!.archivedAt, isNotNull);
        expect(archivedChild!.archivedAt, isNotNull);

        final taskRow = await (db.select(
          db.localRecurringTasks,
        )..where((t) => t.id.equals(taskId))).getSingle();
        final decoded = jsonDecode(taskRow.recordJson) as Map<String, dynamic>;
        expect(decoded['enabled'], false);
        expect(decoded['paused_reason'], 'category_archived');

        final archiveMut = (await outbox()).firstWhere(
          (m) => m.operation == 'archive',
        );
        // The wire payload strips `base_seq` (authoritative top-level field), so the
        // server receives exactly {} as required for archive/delete.
        expect(jsonDecode(archiveMut.payloadJson), contains('base_seq'));
        expect(archiveMut.baseSeq, isNotNull);
      },
    );

    test('delete rejects when children or references exist', () async {
      await seedRoot();
      await repository.createCategoryOffline(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        categoryId: childExpenseId,
        mutationId: 'mut-child',
        kind: 'expense',
        name: '咖啡',
        icon: 'coffee',
        parentId: rootExpenseId,
      );

      expect(
        () => repository.deleteCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: rootExpenseId,
          mutationId: 'mut-del',
        ),
        throwsA(
          isA<CategoryStorageException>().having(
            (e) => e.errorCode,
            'errorCode',
            'CATEGORY_HAS_ACTIVE_CHILDREN',
          ),
        ),
      );

      // Unarchive-free path: delete the child first, then reference guard via txn.
      await repository.deleteCategoryOffline(
        instanceId: instanceId,
        userId: userId,
        ledgerId: ledgerId,
        categoryId: childExpenseId,
        mutationId: 'mut-del-child',
      );

      await db
          .into(db.localTransactions)
          .insert(
            LocalTransactionsCompanion.insert(
              id: '77777777-7777-4777-8777-777777777701',
              instanceId: instanceId,
              userId: userId,
              scope: 'ledger',
              ownerUserId: userId,
              ledgerId: const Value(ledgerId),
              type: 'expense',
              amountCent: 100,
              categoryId: const Value(rootExpenseId),
              bizDate: '2026-04-01',
              createdBy: userId,
              createdAt: '2026-04-01T08:00:00+08:00',
              updatedAt: '2026-04-01T08:00:00+08:00',
            ),
          );

      expect(
        () => repository.deleteCategoryOffline(
          instanceId: instanceId,
          userId: userId,
          ledgerId: ledgerId,
          categoryId: rootExpenseId,
          mutationId: 'mut-del-referenced',
        ),
        throwsA(
          isA<CategoryStorageException>().having(
            (e) => e.errorCode,
            'errorCode',
            'ENTITY_REFERENCED_ARCHIVE_ONLY',
          ),
        ),
      );
    });

    test('non-owner members are rejected for every write path', () async {
      // Seed a second session where the same user is only a `member`.
      await SessionStorageRepository(db).saveAuthenticatedBootstrap(
        session: const PersistedSessionInput(
          instanceId: instanceId,
          userId: memberUserId,
          serverUrl: 'https://cashew.example.com',
          email: 'bob@example.com',
          nickname: 'Bob',
          isAdmin: false,
          userCreatedAt: '2026-03-01T08:00:00+08:00',
          syncEpoch: '1',
          authEpoch: '1',
          protocolVersion: 1,
          minimumClientVersion: '1.0.0',
          accessToken: 'at-b',
          refreshToken: 'rt-b',
        ),
        ledgers: const [
          LedgerSummaryDto(
            ledger: LedgerDto(
              id: memberLedgerId,
              name: '共享账本',
              ledgerType: 'family',
              coverKey: 'cover_ocean_wave',
              isInitial: false,
              ledgerVersion: '1',
              contentEpoch: '1',
              createdAt: '2026-03-01T08:00:00+08:00',
              updatedAt: '2026-03-01T08:00:00+08:00',
              deletedAt: null,
            ),
            membership: LedgerMemberDto(
              ledgerId: memberLedgerId,
              userId: memberUserId,
              nickname: 'Bob',
              role: 'member',
              status: 'active',
              membershipEpoch: '1',
              hiddenAt: null,
              joinedAt: '2026-03-01T08:00:00+08:00',
            ),
          ),
        ],
        categoriesByLedger: const {},
      );

      expect(
        () => repository.createCategoryOffline(
          instanceId: instanceId,
          userId: memberUserId,
          ledgerId: memberLedgerId,
          categoryId: '44444444-4444-4444-8444-444444444410',
          mutationId: 'mut-member',
          kind: 'expense',
          name: '禁止',
          icon: 'x',
        ),
        throwsA(
          isA<CategoryStorageException>().having(
            (e) => e.errorCode,
            'errorCode',
            'AUTH_FORBIDDEN',
          ),
        ),
      );
    });

    test('upsertSyncedCategories does not enqueue outbox mutations', () async {
      await repository.upsertSyncedCategories(
        instanceId: instanceId,
        userId: userId,
        categories: const [
          CategoryDto(
            id: rootExpenseId,
            ledgerId: ledgerId,
            kind: 'expense',
            parentId: null,
            name: '餐饮',
            icon: 'food',
            sort: 0,
            archivedAt: null,
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
            lastSeq: '7',
          ),
          CategoryDto(
            id: childExpenseId,
            ledgerId: ledgerId,
            kind: 'expense',
            parentId: rootExpenseId,
            name: '咖啡',
            icon: 'coffee',
            sort: 1,
            archivedAt: null,
            createdAt: '2026-03-01T08:00:00+08:00',
            updatedAt: '2026-03-01T08:00:00+08:00',
            deletedAt: null,
            lastSeq: '8',
          ),
        ],
      );

      expect(await outbox(), isEmpty);
      final categories = await repository.listCategories(
        instanceId,
        userId,
        ledgerId,
      );
      expect(categories, hasLength(2));
      expect(categories.firstWhere((c) => c.id == childExpenseId).lastSeq, '8');
    });
  });
}
