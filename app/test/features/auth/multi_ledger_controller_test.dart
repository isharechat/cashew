import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:cashew_app/core/storage/storage.dart';
import 'package:cashew_app/core/sync/sync.dart';
import 'package:cashew_app/features/auth/cashew_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CashewAppController multi-ledger visibility (Ticket 11)', () {
    late Directory tempDir;
    late CashewDatabase db;

    const instanceId = '00000000-0000-4000-8000-000000000001';
    const userId = '11111111-1111-4111-8111-111111111111';
    const initialLedgerId = '22222222-2222-4222-8222-222222222222';
    const travelLedgerId = '22222222-2222-4222-8222-222222222233';
    const familyLedgerId = '22222222-2222-4222-8222-222222222244';
    const now = '2026-03-01T08:00:00+08:00';

    LedgerSummaryDto summary(
      String id,
      String name, {
      required bool isInitial,
      required String type,
      String? hiddenAt,
      String ledgerVersion = '1',
      String membershipEpoch = '1',
    }) {
      return LedgerSummaryDto(
        ledger: LedgerDto(
          id: id,
          name: name,
          ledgerType: type,
          coverKey: 'cover_electric_blue',
          isInitial: isInitial,
          ledgerVersion: ledgerVersion,
          contentEpoch: '1',
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
        ),
        membership: LedgerMemberDto(
          ledgerId: id,
          userId: userId,
          nickname: 'Alice',
          role: 'owner',
          status: 'active',
          membershipEpoch: membershipEpoch,
          hiddenAt: hiddenAt,
          joinedAt: now,
        ),
      );
    }

    Future<CashewAppController> buildController({
      required List<LedgerSummaryDto> ledgers,
      http.Client Function()? clientBuilder,
    }) async {
      db = CashewDatabase.openFile(
        File(p.join(tempDir.path, 'cashew_t11_ctrl.sqlite')),
      );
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
          accessToken: 'at',
          refreshToken: 'rt',
        ),
        ledgers: ledgers,
        categoriesByLedger: const {},
      );
      final controller = CashewAppController(
        database: db,
        apiClient: CashewApiClient(
          httpClient:
              clientBuilder?.call() ??
              MockClient((_) async => http.Response('{}', 200)),
        ),
        syncEngine: SyncEngine(
          database: db,
          apiClient: CashewApiClient(
            httpClient:
                clientBuilder?.call() ??
                MockClient((_) async => http.Response('{}', 200)),
          ),
        ),
      );
      await controller.initialize();
      return controller;
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cashew_t11_ctrl_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('zero ledgers yields clean empty state with null selection', () async {
      final controller = await buildController(ledgers: const []);
      expect(controller.ledgers, isEmpty);
      expect(controller.visibleLedgers, isEmpty);
      expect(controller.hiddenLedgers, isEmpty);
      expect(controller.selectedLedger, isNull);
      expect(controller.selectedLedgerId, isNull);
    });

    test('hidden ledger folds out of visible list but keeps balances intact', () async {
      final controller = await buildController(
        ledgers: [
          summary(initialLedgerId, '日常账本', isInitial: true, type: 'daily'),
          summary(
            travelLedgerId,
            '旅行账本',
            isInitial: false,
            type: 'travel',
            hiddenAt: '2026-04-01T08:00:00+08:00',
          ),
        ],
      );

      expect(controller.visibleLedgers, hasLength(1));
      expect(controller.hiddenLedgers, hasLength(1));
      expect(controller.hiddenLedgers.single.id, travelLedgerId);
      // Hiding is a personal member-record change: the ledger itself remains.
      expect(controller.ledgers, hasLength(2));
      // Net worth computation is ledger-independent; hidden filtering must not
      // remove transactions from the global picture.
      expect(controller.netWorthOverview, isNotNull);
    });

    test(
      'selection falls back to first visible ledger when selected is hidden',
      () async {
        final controller = await buildController(
          ledgers: [
            summary(initialLedgerId, '日常账本', isInitial: true, type: 'daily'),
            summary(
              travelLedgerId,
              '旅行账本',
              isInitial: false,
              type: 'travel',
              hiddenAt: '2026-04-01T08:00:00+08:00',
            ),
          ],
        );
        await controller.selectLedger(travelLedgerId);
        // selectedLedger getter projects hidden ledgers away even if the stored
        // selection points at one.
        expect(controller.selectedLedger?.id, initialLedgerId);
      },
    );

    test(
      'all-hidden state keeps ledgers but null selection (not zero state)',
      () async {
        final controller = await buildController(
          ledgers: [
            summary(
              initialLedgerId,
              '日常账本',
              isInitial: true,
              type: 'daily',
              hiddenAt: '2026-04-01T08:00:00+08:00',
            ),
            summary(
              familyLedgerId,
              '家庭账本',
              isInitial: false,
              type: 'family',
              hiddenAt: '2026-04-01T08:00:00+08:00',
            ),
          ],
        );
        expect(controller.ledgers, hasLength(2));
        expect(controller.visibleLedgers, isEmpty);
        expect(controller.hiddenLedgers, hasLength(2));
        expect(controller.selectedLedger, isNull);
        // Distinguishable from the true 0-ledger empty state.
        expect(controller.ledgers.isNotEmpty, isTrue);
      },
    );

    test(
      'setLedgerHidden posts hide command and refreshes local projection',
      () async {
        final seenBodies = <Map<String, dynamic>>[];
        final controller = await buildController(
          ledgers: [
            summary(initialLedgerId, '日常账本', isInitial: true, type: 'daily'),
            summary(
              travelLedgerId,
              '旅行账本',
              isInitial: false,
              type: 'travel',
              membershipEpoch: '3',
              ledgerVersion: '7',
            ),
          ],
          clientBuilder: () => MockClient((req) async {
            if (req.method == 'POST' && req.url.path.endsWith('/hide')) {
              seenBodies.add(jsonDecode(req.body) as Map<String, dynamic>);
              return http.Response(
                jsonEncode({
                  'command_id': jsonDecode(req.body)['command_id'],
                  'idempotent_replay': false,
                  'ledger': {
                    'id': travelLedgerId,
                    'name': '旅行账本',
                    'ledger_type': 'travel',
                    'cover_key': 'cover_ocean_wave',
                    'is_initial': false,
                    'ledger_version': '8',
                    'content_epoch': '1',
                    'created_at': now,
                    'updated_at': now,
                    'deleted_at': null,
                  },
                  'membership': {
                    'ledger_id': travelLedgerId,
                    'user_id': userId,
                    'nickname': 'Alice',
                    'role': 'owner',
                    'status': 'active',
                    'membership_epoch': '3',
                    'hidden_at': '2026-04-12T10:00:00+08:00',
                    'joined_at': now,
                  },
                }),
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            if (req.method == 'GET' && req.url.path == '/api/v1/ledgers') {
              return http.Response(
                jsonEncode({
                  'ledgers': [
                    {
                      'ledger': {
                        'id': initialLedgerId,
                        'name': '日常账本',
                        'ledger_type': 'daily',
                        'cover_key': 'cover_electric_blue',
                        'is_initial': true,
                        'ledger_version': '1',
                        'content_epoch': '1',
                        'created_at': now,
                        'updated_at': now,
                        'deleted_at': null,
                      },
                      'membership': {
                        'ledger_id': initialLedgerId,
                        'user_id': userId,
                        'nickname': 'Alice',
                        'role': 'owner',
                        'status': 'active',
                        'membership_epoch': '1',
                        'hidden_at': null,
                        'joined_at': now,
                      },
                    },
                    {
                      'ledger': {
                        'id': travelLedgerId,
                        'name': '旅行账本',
                        'ledger_type': 'travel',
                        'cover_key': 'cover_ocean_wave',
                        'is_initial': false,
                        'ledger_version': '8',
                        'content_epoch': '1',
                        'created_at': now,
                        'updated_at': now,
                        'deleted_at': null,
                      },
                      'membership': {
                        'ledger_id': travelLedgerId,
                        'user_id': userId,
                        'nickname': 'Alice',
                        'role': 'owner',
                        'status': 'active',
                        'membership_epoch': '3',
                        'hidden_at': '2026-04-12T10:00:00+08:00',
                        'joined_at': now,
                      },
                    },
                  ],
                }),
                200,
                headers: const {'content-type': 'application/json'},
              );
            }
            return http.Response(
              '{"categories":[]}',
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );

        await controller.setLedgerHidden(
          ledgerId: travelLedgerId,
          hidden: true,
        );

        expect(seenBodies, hasLength(1));
        final body = seenBodies.single;
        expect(body['membership_epoch'], '3');
        expect(body['expected_ledger_version'], '7');
        expect(body['hidden'], true);
        expect(body['command_id'], isA<String>());

        expect(controller.hiddenLedgers, hasLength(1));
        expect(controller.hiddenLedgers.single.id, travelLedgerId);
        expect(controller.visibleLedgers, hasLength(1));
      },
    );

    test(
      'createLedgerCommand reuses the same command_id on transient retry',
      () async {
        final commandIds = <String>[];
        var attempts = 0;
        final controller = await buildController(
          ledgers: [
            summary(initialLedgerId, '日常账本', isInitial: true, type: 'daily'),
          ],
          clientBuilder: () => MockClient((req) async {
            if (req.method == 'POST' && req.url.path == '/api/v1/ledgers') {
              attempts++;
              commandIds.add(
                (jsonDecode(req.body) as Map<String, dynamic>)['command_id']
                    as String,
              );
              if (attempts == 1) {
                return http.Response(
                  jsonEncode({
                    'error_code': 'LOCK_TIMEOUT',
                    'message': 'busy',
                    'retryable': true,
                    'request_id': 'req-1',
                    'timestamp': now,
                  }),
                  503,
                  headers: const {'content-type': 'application/json'},
                );
              }
              return http.Response(
                jsonEncode({
                  'command_id': commandIds.first,
                  'idempotent_replay': false,
                  'ledger': {
                    'id': familyLedgerId,
                    'name': '家庭账本',
                    'ledger_type': 'family',
                    'cover_key': 'cover_sunset_glass',
                    'is_initial': false,
                    'ledger_version': '1',
                    'content_epoch': '1',
                    'created_at': now,
                    'updated_at': now,
                    'deleted_at': null,
                  },
                  'membership': {
                    'ledger_id': familyLedgerId,
                    'user_id': userId,
                    'nickname': 'Alice',
                    'role': 'owner',
                    'status': 'active',
                    'membership_epoch': '1',
                    'hidden_at': null,
                    'joined_at': now,
                  },
                }),
                201,
                headers: const {'content-type': 'application/json'},
              );
            }
            return http.Response(
              '{}',
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );

        final response = await controller.createLedgerCommand(
          name: '家庭账本',
          ledgerType: 'family',
          coverKey: 'cover_sunset_glass',
        );
        expect(attempts, 2);
        expect(commandIds, hasLength(2));
        expect(
          commandIds[0],
          commandIds[1],
          reason: 'retry must reuse the identical command_id',
        );
        expect(response.ledger.id, familyLedgerId);
      },
    );
  });
}
