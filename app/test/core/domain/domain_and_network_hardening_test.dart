import 'dart:convert';
import 'dart:typed_data';

import 'package:cashew_app/core/contracts/contracts.dart';
import 'package:cashew_app/core/domain/account_balance_engine.dart';
import 'package:cashew_app/core/domain/bill_search_engine.dart';
import 'package:cashew_app/core/domain/calculator_engine.dart';
import 'package:cashew_app/core/domain/category_icon_catalog.dart';
import 'package:cashew_app/core/domain/credit_card_engine.dart';
import 'package:cashew_app/core/domain/csv_codec_engine.dart';
import 'package:cashew_app/core/domain/saving_plan_engine.dart';
import 'package:cashew_app/core/domain/statistics_engine.dart';
import 'package:cashew_app/core/network/app_update_service.dart';
import 'package:cashew_app/core/network/cashew_api_client.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

LocalTransaction _tx({
  required String id,
  String scope = 'ledger',
  String? ledgerId = 'l1',
  required String type,
  required int amountCent,
  required String bizDate,
  String? bizTime,
  String? accountId = 'acc1',
  String? toAccountId,
  String? categoryId = 'cat1',
  String? originalTransactionId,
  String? savingPlanId,
  String? originLedgerId,
  String? originTransactionId,
  String? detachedCategoryName,
  bool authorDetached = false,
  bool accountMasked = false,
  String createdBy = 'u1',
  String createdAt = '2026-03-01T10:00:00+08:00',
}) {
  return LocalTransaction(
    id: id,
    instanceId: 'inst-1',
    userId: 'u1',
    scope: scope,
    ownerUserId: createdBy,
    ledgerId: ledgerId,
    authorDetached: authorDetached,
    accountMasked: accountMasked,
    type: type,
    amountCent: amountCent,
    accountId: accountId,
    toAccountId: toAccountId,
    categoryId: categoryId,
    originalTransactionId: originalTransactionId,
    savingPlanId: savingPlanId,
    originLedgerId: originLedgerId,
    originTransactionId: originTransactionId,
    detachedCategoryName: detachedCategoryName,
    source: 'manual',
    bizDate: bizDate,
    bizTime: bizTime,
    createdBy: createdBy,
    createdAt: createdAt,
    updatedAt: createdAt,
    lastSeq: '1',
  );
}

void main() {
  group('CreditCardEngine hardening', () {
    test('confirmed opening split works when cutoff < openingEffectiveDate', () {
      const card = CreditCardAccountInput(
        id: 'cc1',
        name: '招商信用卡',
        iconKey: 'bank_cmb',
        openingBalanceCent: -100000,
        openingEffectiveDate: '2026-03-06',
        creditLimitCent: 500000,
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
        statementDayInclusion: 'previous_cycle',
        debtBaselineState: 'confirmed',
        baselineStatementDate: '2026-03-05',
        openingBilledDebtCent: 30000,
      );

      final m = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [
          CreditCardTxEvent(
            id: 'inc1',
            type: 'income',
            amountCent: 80000,
            bizDate: '2026-03-10',
            createdAt: '2026-03-10T10:00:00+08:00',
            accountId: 'cc1',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-03-15',
      );
      expect(m.statementDueCent, 30000);
      expect(m.currentDebtCent, 20000);
      expect(m.incomeOffsetCent, 10000);
      expect(m.remainingDueCent, 20000);
    });

    test('pending_split graduates on first statement strictly after opening', () {
      const card = CreditCardAccountInput(
        id: 'cc1',
        name: '招行',
        iconKey: 'bank_cmb',
        openingBalanceCent: -50000,
        openingEffectiveDate: '2026-03-06',
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
        debtBaselineState: 'pending_split',
      );
      final beforeGrad = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [],
        adjustments: const [],
        asOfDate: '2026-03-20',
      );
      expect(beforeGrad.isPendingSplit, isTrue);

      final onGrad = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [],
        adjustments: const [],
        asOfDate: '2026-04-05',
      );
      expect(onGrad.isPendingSplit, isFalse);
      expect(onGrad.statementDueCent, 50000);
    });

    test('next_cycle issues statement on statementDay itself', () {
      const card = CreditCardAccountInput(
        id: 'cc_next',
        name: '工行',
        iconKey: 'bank_icbc',
        openingBalanceCent: -10000,
        openingEffectiveDate: '2026-01-01',
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
        statementDayInclusion: 'next_cycle',
      );
      final m = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [],
        adjustments: const [],
        asOfDate: '2026-03-05',
      );
      expect(m.statementDate, '2026-03-05');
    });

    test('multi-cycle overdue lookback reports oldest unpaid cycle overdue days', () {
      const card = CreditCardAccountInput(
        id: 'cc_od',
        name: '交行',
        iconKey: 'bank_bocom',
        openingBalanceCent: -50000,
        openingEffectiveDate: '2026-01-01',
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 20,
      );
      // Unpaid since 2026-01-05 (due 2026-01-20), checked on 2026-03-10 -> 49 days overdue
      final m = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [],
        adjustments: const [],
        asOfDate: '2026-03-10',
      );
      expect(m.overdueDays, 49);
      expect(m.isPaymentUrgent, isTrue);
    });

    test('replay orders mixed timezone createdAt by actual UTC instant', () {
      const card = CreditCardAccountInput(
        id: 'cc_tz',
        name: '招行',
        iconKey: 'bank_cmb',
        openingBalanceCent: -10000,
        openingEffectiveDate: '2026-01-01',
        statementDay: 5,
        dueDayRuleType: 'fixed_day',
        dueDayRuleValue: 25,
      );
      // 2026-03-10T01:00:00Z == 09:00+08:00 (EARLIER) vs 2026-03-10T10:00:00+08:00 (LATER)
      // Lexicographically '01:00:00Z' < '10:00:00+08:00' happens to match, so test inverted case:
      // 2026-03-10T09:00:00+08:00 (UTC 01:00) vs 2026-03-10T02:00:00Z (UTC 02:00)!
      // Lexicographically '02:00:00Z' < '09:00:00+08:00', but UTC 01:00 < UTC 02:00!
      final m = CreditCardEngine.computeMetrics(
        account: card,
        transactions: const [
          CreditCardTxEvent(
            id: 'later_spend',
            type: 'expense',
            amountCent: 3000,
            bizDate: '2026-03-10',
            bizTime: '09:00',
            createdAt: '2026-03-10T02:00:00Z', // 10:00 Shanghai
            accountId: 'cc_tz',
          ),
          CreditCardTxEvent(
            id: 'earlier_inc',
            type: 'income',
            amountCent: 10000,
            bizDate: '2026-03-10',
            bizTime: '09:00',
            createdAt: '2026-03-10T09:00:00+08:00', // 09:00 Shanghai
            accountId: 'cc_tz',
          ),
        ],
        adjustments: const [],
        asOfDate: '2026-03-15',
      );
      // Earlier income clears debt to 0 before later spend of 3000 -> rem == 0!
      expect(m.remainingDueCent, 0);
      expect(m.incomeOffsetCent, 10000);
    });
  });

  group('AccountBalance, Statistics, SavingPlan, BillSearch, Calculator hardening', () {
    test('computePeriodBalanceSummary returns 0 opening when endDate < openingEffectiveDate', () {
      final summary = AccountBalanceEngine.computePeriodBalanceSummary(
        accounts: const [
          BalanceAccountInput(
            id: 'a1',
            accountGroup: 'fund',
            includeInNetWorth: true,
            openingBalanceCent: 50000,
            openingEffectiveDate: '2026-06-01',
          ),
        ],
        transactions: const [],
        adjustments: const [],
        todayBizDate: '2026-07-01',
        startDate: null,
        endDate: '2026-05-31',
      );
      expect(summary, isNotNull);
      expect(summary!.openingBalanceCent, 0);
      expect(summary.closingBalanceCent, 0);
      expect(summary.deltaCent, 0);
    });

    test('StatisticsEngine includes Form 4 archives without Form 2 double count and includes linked refunds in drilldown', () {
      const cat = LocalCategory(
        id: 'cat1',
        instanceId: 'inst-1',
        userId: 'u1',
        ledgerId: 'l1',
        kind: 'expense',
        name: '餐饮',
        icon: 'food_dining',
        sort: 0,
        createdAt: '2026-01-01T00:00:00Z',
        updatedAt: '2026-01-01T00:00:00Z',
        lastSeq: '1',
      );
      final report = StatisticsEngine.compute(
        allTransactions: [
          _tx(id: 'e1', type: 'expense', amountCent: 10000, bizDate: '2026-03-05'),
          _tx(
            id: 'r1',
            type: 'refund',
            amountCent: 2000,
            bizDate: '2026-03-08',
            categoryId: null,
            originalTransactionId: 'e1',
          ),
          // Form 2 + Form 4 duplicate pair -> count once (5000)
          _tx(
            id: 'orig_old',
            scope: 'ledger',
            ledgerId: 'l_old',
            type: 'expense',
            amountCent: 5000,
            bizDate: '2026-03-06',
            authorDetached: true,
          ),
          _tx(
            id: 'form4_copy',
            scope: 'user',
            ledgerId: null,
            type: 'expense',
            amountCent: 5000,
            bizDate: '2026-03-06',
            originLedgerId: 'l_old',
            originTransactionId: 'orig_old',
            detachedCategoryName: '餐饮',
            categoryId: null,
          ),
        ],
        allCategories: [cat],
        periodMode: StatisticsPeriodMode.month,
        year: 2026,
        month: 3,
        kind: 'expense',
      );
      expect(report.totalExpenseCent, 13000); // (10000 - 2000) + 5000
      final dining = report.positiveCategories.firstWhere((c) => c.rootCategoryId == 'cat1');
      expect(dining.transactions.map((t) => t.id), containsAll(['e1', 'r1']));
    });

    test('SavingPlanEngine never displays 100% before plan is achieved', () {
      final overview = SavingPlanEngine.compute(
        plans: const [
          SavingPlanInput(
            id: 'p1',
            name: '基金',
            icon: 'sprout',
            targetAmountCent: 10000,
            startDate: '2026-01-01',
            status: 'active',
          ),
        ],
        allTransactions: [
          _tx(
            id: 't1',
            type: 'income',
            amountCent: 9960,
            bizDate: '2026-03-01',
            savingPlanId: 'p1',
          ),
        ],
        todayBizDate: '2026-03-10',
      );
      final p = overview.progressByPlanId['p1']!;
      expect(p.isAchieved, isFalse);
      expect(p.percentDisplay, 99);
      expect(overview.overallProgressPercent, 99);
    });

    test('BillSearchEngine compares mixed timezone createdAt instants accurately', () {
      final groups = BillSearchEngine.search(
        allTransactions: [
          _tx(
            id: 'earlier',
            type: 'expense',
            amountCent: 1000,
            bizDate: '2026-03-10',
            bizTime: '09:00',
            createdAt: '2026-03-10T09:00:00+08:00',
          ),
          _tx(
            id: 'later',
            type: 'expense',
            amountCent: 2000,
            bizDate: '2026-03-10',
            bizTime: '09:00',
            createdAt: '2026-03-10T02:00:00Z',
          ),
        ],
        allCategories: const [],
        filter: const BillSearchFilter(ledgerIds: {'l1'}),
        todayBizDate: '2026-03-15',
      );
      expect(groups.single.transactions.map((t) => t.id).toList(), [
        'later',
        'earlier',
      ]);
    });

    test('CalculatorEngine replaces trailing ASCII minus when pressing operator', () {
      final calc = CalculatorEngine(initialText: '12-');
      calc.pressKey('+');
      expect(calc.rawExpression, '12+');
    });

    test('CategoryIconCatalog rejects oversized raw byte uploads', () {
      final huge = Uint8List(CategoryIconCatalog.maxCustomIconInputBytes + 1);
      expect(
        () => CategoryIconCatalog.encodeCustomIconBytes(huge),
        throwsFormatException,
      );
    });
  });

  group('CsvCodecEngine hardening', () {
    final header = CsvCodecEngine.headers.join(',');

    test('strict decodeCategoryPath rejects bad escapes, empty segments and 3 levels', () {
      expect(() => CsvCodecEngine.decodeCategoryPath(r'餐饮\x外卖'), throwsFormatException);
      expect(() => CsvCodecEngine.decodeCategoryPath(r'餐饮\'), throwsFormatException);
      expect(() => CsvCodecEngine.decodeCategoryPath('餐饮/午餐/加餐'), throwsFormatException);
      expect(() => CsvCodecEngine.decodeCategoryPath('/午餐'), throwsFormatException);
      expect(CsvCodecEngine.decodeCategoryPath(r'a\/b/c\\d'), ('a/b', r'c\d'));
    });

    test('formula guard handles newline and leading spaces symmetrically', () {
      for (final sample in ['  =CMD()', '\n+1+1', "'  =CMD()"]) {
        final guarded = CsvCodecEngine.guardFormula(sample);
        expect(guarded.startsWith("'"), isTrue);
        expect(CsvCodecEngine.unguardFormula(guarded), sample);
      }
    });

    test('preflightCsv rejects bad header, overflow cents, fake dates, bad quotes and dup mismatch', () {
      final badHeader = CsvCodecEngine.preflightCsv(
        csvText: 'a,b,c\n1,2,3\n',
        knownAccountNames: const {'现金'},
        knownCategoryPaths: const {'餐饮'},
        existingEffectiveKeys: const {},
      );
      expect(badHeader.canCommit, isFalse);

      final badRows = CsvCodecEngine.preflightCsv(
        csvText: [
          header,
          '99999999999999999999.00,2026-03-01,,支出,现金,,,,餐饮,,,overflow,manual,k1',
          '10.00,2026-02-31,,支出,现金,,,,餐饮,,,fake-date,manual,k2',
          '10.00,2026-03-01,25:99,支出,现金,,,,餐饮,,,bad-time,manual,k3',
          '10.00,2026-03-01,,转账,现金,现金,,,,,,same-acc,manual,k4',
          '10.00,2026-03-01,,退款,现金,,,,,,,missing-ref,manual,k5',
          '10.00,2026-03-01,,支出,现金,,,,餐饮,,,v1,manual,dup1',
          '20.00,2026-03-01,,支出,现金,,,,餐饮,,,v2,manual,dup1',
        ].join('\n'),
        knownAccountNames: const {'现金'},
        knownCategoryPaths: const {'餐饮'},
        existingEffectiveKeys: const {},
      );
      expect(badRows.issues.length, 6);
      expect(badRows.validRows.length, 1);

      final badQuote = CsvCodecEngine.preflightCsv(
        csvText: '$header\n10.00,2026-03-01,,支出,现金,,,,餐饮,,,bad"quote,manual,k1\n',
        knownAccountNames: const {'现金'},
        knownCategoryPaths: const {'餐饮'},
        existingEffectiveKeys: const {},
      );
      expect(badQuote.canCommit, isFalse);
      expect(badQuote.issues.single.lineNumber, 2);
    });
  });

  group('Contracts & Network hardening', () {
    test('unknown wire error code maps to CashewErrorCode.unknown without throwing', () {
      expect(
        CashewErrorCode.fromWire('FUTURE_SERVER_CODE_2027'),
        CashewErrorCode.unknown,
      );
    });

    test('CashewApiClient rejects userInfo/query/fragment URLs and enforces SemVer prerelease', () {
      expect(
        () => CashewApiClient.normalizeBaseUrl('https://user:pass@example.com'),
        throwsA(isA<CashewApiException>()),
      );
      expect(
        () => CashewApiClient.normalizeBaseUrl('https://example.com?x=1'),
        throwsA(isA<CashewApiException>()),
      );
      expect(
        () => CashewApiClient.normalizeBaseUrl('https://example.com#frag'),
        throwsA(isA<CashewApiException>()),
      );
      expect(
        CashewApiClient.isClientVersionCompatible('1.0.0-alpha.1', '1.0.0'),
        isFalse,
      );
      expect(
        CashewApiClient.isClientVersionCompatible('1.0.0', '1.0.0-alpha.1'),
        isTrue,
      );
    });

    test('CashewApiClient disables redirects, encodes path segments and parses exportCsv errors', () async {
      late http.BaseRequest captured;
      final client = CashewApiClient(
        httpClient: MockClient((req) async {
          captured = req;
          if (req.url.path.contains('/csv/export')) {
            return http.Response(
              jsonEncode({
                'error_code': 'AUTH_TOKEN_EXPIRED',
                'message': 'Token expired',
                'retryable': false,
                'request_id': 'req-1',
                'timestamp': '2026-04-10T10:00:00+08:00',
              }),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('', 302, headers: {'location': 'https://evil.example'});
        }),
      );

      await expectLater(
        () => client.fetchProfile('https://good.example', 'secret-token'),
        throwsA(
          isA<CashewApiException>().having((e) => e.statusCode, 'status', 302),
        ),
      );
      expect(captured.followRedirects, isFalse);

      await expectLater(
        () => client.exportCsv(
          'https://good.example',
          'secret-token',
          ledgerId: 'id/with/slash',
        ),
        throwsA(
          isA<CashewApiException>().having(
            (e) => e.errorResponse?.errorCode,
            'errorCode',
            CashewErrorCode.authTokenExpired,
          ),
        ),
      );
      expect(captured.url.toString(), contains('id%2Fwith%2Fslash'));
    });

    test('AppUpdateService prevents SemVer downgrade and enforces 64 KiB raw byte limit', () async {
      final downgradeClient = MockClient((req) async {
        return http.Response(
          jsonEncode({
            'channels': {
              'stable': {
                'android': {
                  'version': '0.9.0',
                  'build_number': 999,
                  'release_url': 'https://releases.example.com/v0.9.0',
                },
              },
            },
          }),
          200,
        );
      });
      final res = await AppUpdateService(
        installed: const InstalledAppVersion(version: '1.0.0', buildNumber: '1'),
        platform: 'android',
        manifestUrl: 'https://releases.example.com/manifest.json',
        httpClient: downgradeClient,
      ).check();
      expect(res.status, AppUpdateStatus.current);

      // Oversized UTF-8 stream (> 64 KiB bytes even with < 64k chars using 3-byte CJK chars)
      final bigClient = MockClient((req) async {
        final cjk = '中' * 30000; // 30,000 chars == 90,000 UTF-8 bytes > 64 KiB
        return http.Response.bytes(utf8.encode('{"pad":"$cjk"}'), 200);
      });
      final bigRes = await AppUpdateService(
        installed: const InstalledAppVersion(version: '1.0.0', buildNumber: '1'),
        platform: 'android',
        manifestUrl: 'https://releases.example.com/manifest.json',
        httpClient: bigClient,
      ).check();
      expect(bigRes.status, AppUpdateStatus.failed);
    });
  });
}
