import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/network/network.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('CashewApiClient & protocol compatibility', () {
    test('normalizes server URLs and rejects invalid schemes', () {
      expect(
        CashewApiClient.normalizeBaseUrl(' https://cashew.example.com/// '),
        'https://cashew.example.com',
      );
      expect(
        CashewApiClient.normalizeBaseUrl('http://127.0.0.1:8080/'),
        'http://127.0.0.1:8080',
      );
      expect(
        () => CashewApiClient.normalizeBaseUrl('ftp://invalid.local'),
        throwsA(
          isA<CashewApiException>().having(
            (e) => e.kind,
            'kind',
            CashewApiErrorKind.invalidUrl,
          ),
        ),
      );
      expect(
        () => CashewApiClient.normalizeBaseUrl(''),
        throwsA(isA<CashewApiException>()),
      );
    });

    test('evaluates semver compatibility against minimum_client_version', () {
      expect(CashewApiClient.isClientVersionCompatible('1.0.0', '1.0.0'), true);
      expect(CashewApiClient.isClientVersionCompatible('1.2.0', '1.1.9'), true);
      expect(CashewApiClient.isClientVersionCompatible('2.0.0', '1.9.9'), true);
      expect(
        CashewApiClient.isClientVersionCompatible('1.0.0', '1.0.1'),
        false,
      );
      expect(
        CashewApiClient.isClientVersionCompatible('1.0.0', '2.0.0'),
        false,
      );
    });

    test(
      'fetches /api/v1/meta and validates protocol and client version',
      () async {
        final mockClient = MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.toString(), 'https://cashew.local/api/v1/meta');
          return http.Response(
            jsonEncode({
              'instance_id': 'inst-123',
              'protocol_version': 1,
              'minimum_client_version': '1.0.0',
              'sync_epoch': '1',
              'health': 'ok',
              'timezone': 'Asia/Shanghai',
              'currency': 'CNY',
              'open_registration': false,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final api = CashewApiClient(
          httpClient: mockClient,
          clientVersion: '1.0.0',
        );
        final meta = await api.testConnection('https://cashew.local/');

        expect(meta.instanceId, 'inst-123');
        expect(meta.protocolVersion, 1);
        expect(meta.openRegistration, false);
      },
    );

    test(
      'rejects server when minimum_client_version is higher than client',
      () async {
        final mockClient = MockClient((request) async {
          return http.Response(
            jsonEncode({
              'instance_id': 'inst-123',
              'protocol_version': 1,
              'minimum_client_version': '1.5.0',
              'sync_epoch': '1',
              'health': 'ok',
              'timezone': 'Asia/Shanghai',
              'currency': 'CNY',
              'open_registration': false,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final api = CashewApiClient(
          httpClient: mockClient,
          clientVersion: '1.0.0',
        );

        await expectLater(
          () => api.testConnection('https://cashew.local'),
          throwsA(
            isA<CashewApiException>().having(
              (e) => e.kind,
              'kind',
              CashewApiErrorKind.clientUpgradeRequired,
            ),
          ),
        );
      },
    );

    test('rejects server when protocol_version is unsupported', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'instance_id': 'inst-123',
            'protocol_version': 2,
            'minimum_client_version': '1.0.0',
            'sync_epoch': '1',
            'health': 'ok',
            'timezone': 'Asia/Shanghai',
            'currency': 'CNY',
            'open_registration': false,
          }),
          200,
        );
      });

      final api = CashewApiClient(
        httpClient: mockClient,
        clientVersion: '1.0.0',
      );

      for (final (protocol, issue) in [
        (1, ServerCompatibilityIssue.appUpgrade),
        (3, ServerCompatibilityIssue.serverUpgrade),
      ]) {
        final client = protocol == 1
            ? api
            : CashewApiClient(
                httpClient: mockClient,
                clientProtocolVersion: protocol,
              );
        await expectLater(
          client.testConnection('https://cashew.local'),
          throwsA(
            isA<CashewApiException>()
                .having(
                  (e) => e.kind,
                  'kind',
                  CashewApiErrorKind.protocolIncompatible,
                )
                .having(
                  (e) => e.compatibilityIssue,
                  'compatibilityIssue',
                  issue,
                ),
          ),
        );
      }
    });

    test('maps socket failures to networkUnreachable', () async {
      final mockClient = MockClient((request) async {
        throw const SocketException('Connection refused');
      });

      final api = CashewApiClient(httpClient: mockClient);

      await expectLater(
        () => api.testConnection('http://127.0.0.1:9999'),
        throwsA(
          isA<CashewApiException>().having(
            (e) => e.kind,
            'kind',
            CashewApiErrorKind.networkUnreachable,
          ),
        ),
      );
    });

    test('parses OpenAPI ErrorResponse on non-2xx auth failure', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error_code': 'AUTH_INVITE_INVALID',
            'message': '邀请码无效或已过期',
            'retryable': false,
            'request_id': 'req-400',
            'timestamp': '2026-12-26T10:00:00+08:00',
            'details': null,
          }),
          400,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = CashewApiClient(httpClient: mockClient);

      await expectLater(
        () => api.register(
          'https://cashew.local',
          const RegisterRequest(
            email: 'a@example.com',
            password: 'password123',
            nickname: '小满',
            inviteCode: 'BADCODE',
          ),
        ),
        throwsA(
          isA<CashewApiException>()
              .having((e) => e.kind, 'kind', CashewApiErrorKind.httpError)
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.errorResponse?.errorCode,
                'errorCode',
                CashewErrorCode.authInviteInvalid,
              ),
        ),
      );
    });

    test('sends Bearer token and parses /api/v1/ledgers and /categories', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer tok-abc');
        if (request.url.path == '/api/v1/ledgers') {
          return http.Response(
            jsonEncode({
              'ledgers': [
                {
                  'ledger': {
                    'id': '00000000-0000-4000-8000-000000000001',
                    'name': '日常账本',
                    'ledger_type': 'personal',
                    'cover_key': 'electric_blue',
                    'is_initial': true,
                    'ledger_version': '1',
                    'content_epoch': '1',
                    'created_at': '2026-12-26T10:00:00+08:00',
                    'updated_at': '2026-12-26T10:00:00+08:00',
                    'deleted_at': null,
                  },
                  'membership': {
                    'ledger_id': '00000000-0000-4000-8000-000000000001',
                    'user_id': '00000000-0000-4000-8000-000000000002',
                    'nickname': '小满',
                    'role': 'owner',
                    'status': 'active',
                    'membership_epoch': '1',
                    'hidden_at': null,
                    'joined_at': '2026-12-26T10:00:00+08:00',
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path ==
            '/api/v1/ledgers/00000000-0000-4000-8000-000000000001/categories') {
          return http.Response(
            jsonEncode({
              'categories': [
                {
                  'id': '00000000-0000-4000-8000-000000000010',
                  'ledger_id': '00000000-0000-4000-8000-000000000001',
                  'kind': 'expense',
                  'parent_id': null,
                  'name': '餐饮',
                  'icon': 'utensils',
                  'sort': 1,
                  'archived_at': null,
                  'created_at': '2026-12-26T10:00:00+08:00',
                  'updated_at': '2026-12-26T10:00:00+08:00',
                  'deleted_at': null,
                  'last_seq': '1',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CashewApiClient(httpClient: mockClient);
      final ledgers = await api.fetchLedgers('https://cashew.local', 'tok-abc');
      expect(ledgers, hasLength(1));
      expect(ledgers.first.ledger.name, '日常账本');

      final categories = await api.fetchCategories(
        'https://cashew.local',
        'tok-abc',
        ledgers.first.ledger.id,
      );
      expect(categories, hasLength(1));
      expect(categories.first.name, '餐饮');
    });
  });
}
