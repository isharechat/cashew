import 'dart:convert';
import 'dart:io';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ledger exit receipts preserve only the authorized summary fields', () {
    const base = {
      'command_id': '00000000-0000-4000-8000-000000000001',
      'ledger_id': '00000000-0000-4000-8000-000000000002',
      'idempotent_replay': true,
      'archived_transaction_count': 2,
      'detached_transfer_count': 1,
      'paused_recurring_task_count': 0,
    };
    const exit = {
      ...base,
      'target_user_id': '00000000-0000-4000-8000-000000000003',
    };
    for (final receipt in [
      exit,
      {...exit, 'ledger_version': '9'},
      {...base, 'deleted': true},
    ]) {
      final summary = LedgerExitSummary.fromJson(
        receipt,
        deletion: receipt.containsKey('deleted'),
      );
      expect(summary.toJson(), receipt);
    }
    expect(
      LedgerExitSummary.fromJson({
        ...exit,
        'ledger_version': null,
      }, deletion: false).toJson(),
      exit,
    );
    expect(
      () => LedgerExitSummary.fromJson({
        ...exit,
        'ledger_version': '-1',
      }, deletion: false),
      throwsFormatException,
    );
    expect(
      () => LedgerExitSummary.fromJson({
        ...exit,
        'archived_transaction_count': -1,
      }, deletion: false),
      throwsFormatException,
    );
  });

  group('Shared JSON serialization contract fixtures', () {
    late List<Map<String, dynamic>> samples;

    setUpAll(() {
      final fixtureFile = File(
        '../docs/contracts/fixtures/json-serialization-fixtures.json',
      );
      expect(
        fixtureFile.existsSync(),
        isTrue,
        reason: 'Shared contract fixture file must exist in monorepo',
      );
      final root =
          jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;
      final rawSamples = root['samples'] as List<dynamic>;
      samples = rawSamples
          .map((e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>))
          .toList();
    });

    test('covers every single sample in json-serialization-fixtures.json', () {
      expect(samples.length, 23);
      for (final sample in samples) {
        final id = sample['id'] as String;
        final schema = sample['schema'] as String;
        final payload = Map<String, dynamic>.from(
          sample['payload'] as Map<dynamic, dynamic>,
        );

        final roundTripped = _roundTripBySchema(schema, payload);
        expect(
          roundTripped,
          equals(payload),
          reason: 'Lossless round-trip failed for fixture "$id" ($schema)',
        );
      }
    });

    test(
      'preserves 64-bit unsigned boundary string without precision loss',
      () {
        final handshakeSample = samples.firstWhere(
          (s) => s['id'] == 'sync_handshake_response_with_64bit_boundary',
        );
        final dto = SyncHandshakeResponse.fromJson(
          Map<String, dynamic>.from(
            handshakeSample['payload'] as Map<dynamic, dynamic>,
          ),
        );

        expect(dto.userLatestSeq, '9223372036854775807');
        expect(
          Uint64String.parse(dto.userLatestSeq),
          BigInt.parse('9223372036854775807'),
        );
        expect(dto.ledgers.single.ledgerVersion, '42');
        expect(dto.revokedLedgerIds, ['22222222-2222-4222-8222-222222222299']);
      },
    );

    test(
      'distinguishes all 4 transaction forms and shared masked projection',
      () {
        final userPull = SyncPullUserResponse.fromJson(
          Map<String, dynamic>.from(
            samples.firstWhere(
                  (s) => s['id'] == 'sync_pull_user_response_form3_and_form4',
                )['payload']
                as Map<dynamic, dynamic>,
          ),
        );
        final form3 = userPull.items[0].record as TransactionDto;
        final form4 = userPull.items[1].record as TransactionDto;

        expect(form3.scope, 'user');
        expect(form3.type, 'transfer');
        expect(form3.toAccountId, isNotNull);
        expect(form3.savingPlanId, isNotNull);

        expect(form4.scope, 'user');
        expect(form4.type, 'income');
        expect(form4.ledgerId, isNull);
        expect(form4.originLedgerId, isNotNull);
        expect(form4.originTransactionId, isNotNull);
        expect(form4.detachedLedgerName, '家庭共享账本');
        expect(form4.detachedCategoryName, '工资');
        expect(form4.savingPlanId, isNotNull);

        final ledgerPull = SyncPullLedgerResponse.fromJson(
          Map<String, dynamic>.from(
            samples.firstWhere(
                  (s) =>
                      s['id'] ==
                      'sync_pull_ledger_response_form1_masked_and_form2',
                )['payload']
                as Map<dynamic, dynamic>,
          ),
        );
        final form1 = ledgerPull.items[0].record as TransactionDto;
        final masked = ledgerPull.items[1].record as TransactionDto;
        final form2 = ledgerPull.items[2].record as TransactionDto;

        expect(form1.amountCent, 99999999999);
        expect(form1.accountMasked, isFalse);
        expect(form1.authorDetached, isFalse);

        expect(masked.accountMasked, isTrue);
        expect(masked.authorDetached, isFalse);
        expect(masked.accountId, isNull);

        expect(form2.authorDetached, isTrue);
        expect(form2.accountMasked, isFalse);
        expect(form2.accountId, isNull);
      },
    );

    test(
      'parses retryable vs non-retryable ErrorResponse with typed ErrorCode',
      () {
        final nonRetryable = ErrorResponse.fromJson(
          Map<String, dynamic>.from(
            samples.firstWhere(
                  (s) => s['id'] == 'error_non_retryable_reconcile_mismatch',
                )['payload']
                as Map<dynamic, dynamic>,
          ),
        );
        expect(
          nonRetryable.errorCode,
          CashewErrorCode.accountBalanceVersionMismatch,
        );
        expect(nonRetryable.retryable, isFalse);
        expect(nonRetryable.details?['current_account_balance_version'], '6');

        final retryable = ErrorResponse.fromJson(
          Map<String, dynamic>.from(
            samples.firstWhere(
                  (s) => s['id'] == 'error_retryable_lock_timeout',
                )['payload']
                as Map<dynamic, dynamic>,
          ),
        );
        expect(retryable.errorCode, CashewErrorCode.lockTimeout);
        expect(retryable.retryable, isTrue);
        expect(retryable.details, isNull);
      },
    );

    test('validates Uint64String and SignedInt64String bounds strictly', () {
      expect(Uint64String.isValid('0'), isTrue);
      expect(Uint64String.isValid('9223372036854775807'), isTrue);
      expect(Uint64String.isValid('-1'), isFalse);
      expect(Uint64String.isValid('01'), isFalse);

      expect(SignedInt64String.isValid('0'), isTrue);
      expect(SignedInt64String.isValid('-10000'), isTrue);
      expect(SignedInt64String.isValid('9223372036854775807'), isTrue);
      expect(SignedInt64String.isValid('-9223372036854775808'), isTrue);
      expect(SignedInt64String.isValid('+10'), isFalse);
    });
  });
}

Map<String, dynamic> _roundTripBySchema(
  String schema,
  Map<String, dynamic> payload,
) {
  return switch (schema) {
    'MetaResponse' => MetaResponse.fromJson(payload).toJson(),
    'RegisterRequest' => RegisterRequest.fromJson(payload).toJson(),
    'AuthRegisterResponse' => AuthRegisterResponse.fromJson(payload).toJson(),
    'SyncHandshakeRequest' => SyncHandshakeRequest.fromJson(payload).toJson(),
    'SyncHandshakeResponse' => SyncHandshakeResponse.fromJson(payload).toJson(),
    'SyncPushRequest' => SyncPushRequest.fromJson(payload).toJson(),
    'SyncPushResponse' => SyncPushResponse.fromJson(payload).toJson(),
    'SyncRoundResponse' => SyncRoundResponse.fromJson(payload).toJson(),
    'SyncPullUserResponse' => SyncPullUserResponse.fromJson(payload).toJson(),
    'SyncPullLedgerResponse' => SyncPullLedgerResponse.fromJson(
      payload,
    ).toJson(),
    'CreateLedgerCommandRequest' => CreateLedgerCommandRequest.fromJson(
      payload,
    ).toJson(),
    'JoinLedgerCommandRequest' => JoinLedgerCommandRequest.fromJson(
      payload,
    ).toJson(),
    'UpdateLedgerCommandRequest' => UpdateLedgerCommandRequest.fromJson(
      payload,
    ).toJson(),
    'DestructiveLedgerCommandRequest' =>
      DestructiveLedgerCommandRequest.fromJson(payload).toJson(),
    'MigrateLedgerCommandRequest' => MigrateLedgerCommandRequest.fromJson(
      payload,
    ).toJson(),
    'CreateAccountAdjustmentRequest' => CreateAccountAdjustmentRequest.fromJson(
      payload,
    ).toJson(),
    'AccountAdjustmentResponse' => AccountAdjustmentResponse.fromJson(
      payload,
    ).toJson(),
    'SavingPlanDto' => SavingPlanDto.fromJson(payload).toJson(),
    'RecurringTaskDto' => RecurringTaskDto.fromJson(payload).toJson(),
    'CsvPrecheckResponse' => CsvPrecheckResponse.fromJson(payload).toJson(),
    'CsvImportResponse' => CsvImportResponse.fromJson(payload).toJson(),
    'ErrorResponse' => ErrorResponse.fromJson(payload).toJson(),
    _ => throw ArgumentError('Unhandled contract fixture schema: $schema'),
  };
}
