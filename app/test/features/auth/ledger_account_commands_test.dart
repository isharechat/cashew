import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const instanceId = '00000000-0000-4000-8000-000000000001';
  const userId = '11111111-1111-4111-8111-111111111111';
  const ledgerId = '22222222-2222-4222-8222-222222222222';
  const accountId = '33333333-3333-4333-8333-333333333333';
  const now = '2026-12-29T10:00:00+08:00';
  const bound = LedgerBoundAccountDto(
    ledgerId: ledgerId,
    accountId: accountId,
    ownerUserId: userId,
    ownerNickname: 'Alice',
    boundByUserId: userId,
    accountGroup: 'fund',
    subType: 'cash',
    iconKey: 'cash',
    name: '现金',
    currentBalanceCent: 10000,
    createdAt: now,
  );

  LedgerDto ledger(String version) => LedgerDto(
    id: ledgerId,
    name: '日常账本',
    ledgerType: 'daily',
    coverKey: 'cover_electric_blue',
    isInitial: true,
    ledgerVersion: version,
    contentEpoch: '1',
    createdAt: now,
    updatedAt: now,
    deletedAt: null,
  );

  late Directory tempDir;
  late CashewDatabase db;
  late CashewAppController controller;
  late http.Client client;
  late int serverVersion;
  late bool serverBound;
  late List<Map<String, dynamic>> commands;
  CashewErrorCode? rejection;
  var keepChangingVersion = false;

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  setUp(() async {
    serverVersion = 7;
    serverBound = false;
    commands = [];
    rejection = null;
    keepChangingVersion = false;
    tempDir = await Directory.systemTemp.createTemp('cashew_binding_');
    db = CashewDatabase.openFile(File('${tempDir.path}/binding.sqlite'));
    await SessionStorageRepository(db).saveAuthenticatedBootstrap(
      session: const PersistedSessionInput(
        instanceId: instanceId,
        userId: userId,
        serverUrl: 'https://cashew.example.com',
        email: 'alice@example.com',
        nickname: 'Alice',
        isAdmin: false,
        userCreatedAt: now,
        syncEpoch: '1',
        authEpoch: '1',
        protocolVersion: 1,
        minimumClientVersion: '1.0.0',
        accessToken: 'test-access',
        refreshToken: 'test-refresh',
      ),
      ledgers: [
        LedgerSummaryDto(
          ledger: ledger('1'),
          membership: const LedgerMemberDto(
            ledgerId: ledgerId,
            userId: userId,
            nickname: 'Alice',
            role: 'owner',
            status: 'active',
            membershipEpoch: '1',
            hiddenAt: null,
            joinedAt: now,
          ),
        ),
      ],
      categoriesByLedger: const {},
    );
    client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/ledgers/$ledgerId/accounts') {
        return jsonResponse({
          'ledger_id': ledgerId,
          'ledger_version': '$serverVersion',
          'accounts': [if (serverBound) bound.toJson()],
        });
      }
      if (request.method == 'POST' &&
          (request.url.path == '/api/v1/ledgers/$ledgerId/accounts' ||
              request.url.path ==
                  '/api/v1/ledgers/$ledgerId/accounts/$accountId/unbind')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        commands.add(body);
        if (keepChangingVersion) serverVersion++;
        final code =
            rejection ??
            (body['expected_ledger_version'] != '$serverVersion'
                ? CashewErrorCode.ledgerVersionMismatch
                : null);
        if (code != null) {
          return jsonResponse(
            ErrorResponse(
              errorCode: code,
              message: code.wireValue,
              retryable: false,
              requestId: 'binding-test',
              timestamp: now,
            ).toJson(),
            409,
          );
        }
        serverBound = !request.url.path.endsWith('/unbind');
        serverVersion++;
        return jsonResponse({
          'command_id': body['command_id'],
          'idempotent_replay': false,
          'ledger': ledger('$serverVersion').toJson(),
          'accounts': [if (serverBound) bound.toJson()],
        });
      }
      fail('Unexpected request: ${request.method} ${request.url.path}');
    });
    controller = CashewAppController(
      database: db,
      apiClient: CashewApiClient(httpClient: client),
    );
    await controller.initialize();
  });

  tearDown(() async {
    controller.dispose();
    client.close();
    await db.close();
    await tempDir.delete(recursive: true);
  });

  for (final unbind in [false, true]) {
    final action = unbind ? 'unbind' : 'bind';
    Future<void> submit() => unbind
        ? controller.unbindAccountFromLedger(
            ledgerId: ledgerId,
            accountId: accountId,
          )
        : controller.bindAccountToLedger(
            ledgerId: ledgerId,
            accountId: accountId,
          );

    test(
      '$action uses the version returned by the accounts screen refresh',
      () async {
        serverBound = unbind;
        await controller.refreshLedgerBoundAccounts(ledgerId);
        await submit();

        expect(commands.single['expected_ledger_version'], '7');
        expect(controller.ledgers.single.ledgerVersion, '8');
        expect(
          controller.boundAccountsForLedger(ledgerId),
          hasLength(unbind ? 0 : 1),
        );
        final stored = await SessionStorageRepository(db)
            .listLedgersForSession(instanceId, userId);
        expect(stored.single.ledgerVersion, '8');
      },
    );

    test(
      '$action refreshes and retries once when another member changes the ledger',
      () async {
        serverBound = unbind;
        await controller.refreshLedgerBoundAccounts(ledgerId);
        serverVersion++;
        await submit();

        expect(commands.map((c) => c['expected_ledger_version']), ['7', '8']);
        expect(commands.map((c) => c['command_id']).toSet(), hasLength(1));
        expect(controller.ledgers.single.ledgerVersion, '9');
        expect(
          controller.boundAccountsForLedger(ledgerId),
          hasLength(unbind ? 0 : 1),
        );
      },
    );

    test('$action does not retry membership changes', () async {
      rejection = CashewErrorCode.membershipEpochMismatch;
      await expectLater(submit(), throwsA(isA<CashewApiException>()));
      expect(commands, hasLength(1));
    });

    test('$action stops after a second version conflict', () async {
      keepChangingVersion = true;
      await expectLater(submit(), throwsA(isA<CashewApiException>()));
      expect(commands, hasLength(2));
    });
  }
}
