import 'package:cashew_app/core/domain/account_activity.dart';
import 'package:cashew_app/core/storage/cashew_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'account months include both transfer legs, refunds and personal history',
    () {
      final rows = [
        tx('salary', 'income', 10000, '2026-12-01'),
        tx('food', 'expense', 2300, '2026-12-02'),
        tx('refund', 'refund', 300, '2026-12-03'),
        tx('out', 'transfer', 2000, '2026-12-04', scope: 'user', to: 'b'),
        tx(
          'in',
          'transfer',
          900,
          '2026-12-04',
          scope: 'user',
          from: 'b',
          to: 'a',
        ),
        tx('archive', 'expense', 500, '2026-11-30', scope: 'user'),
        tx('future', 'expense', 800, '2027-01-01'),
        tx('other', 'expense', 99999, '2026-12-01', from: 'b'),
        tx('deleted', 'income', 99999, '2026-12-01', deleted: true),
        tx('masked', 'income', 99999, '2026-12-01', masked: true),
        tx('detached', 'income', 99999, '2026-12-01', detached: true),
      ];
      final months = AccountActivity.months(rows, 'a');
      expect(months.map((m) => m.yearMonth), ['2027-01', '2026-12', '2026-11']);
      expect(months[1].inflowCent, 11200);
      expect(months[1].outflowCent, 4300);
      expect(months[2].outflowCent, 500);
      expect(months[1].transactions.map((t) => t.id), [
        'out',
        'in',
        'refund',
        'food',
        'salary',
      ]);
      final other = AccountActivity.months(rows.take(5), 'b').single;
      expect(other.inflowCent, 2000);
      expect(other.outflowCent, 900);
    },
  );

  test('date ordering uses minute nulls last, creation timestamp then ID', () {
    final rows = [
      tx('a', 'expense', 100, '2024-02-29', time: null),
      tx('b', 'expense', 100, '2024-02-29', time: '00:00'),
      tx('c', 'expense', 100, '2024-02-29', time: '00:00'),
      tx('d', 'expense', 100, '2024-02-29', time: '23:59'),
    ];
    expect(
      AccountActivity.months(rows, 'a').single.transactions.map((t) => t.id),
      ['d', 'c', 'b', 'a'],
    );
    expect(AccountActivity.months(rows, 'missing'), isEmpty);
  });
}

LocalTransaction tx(
  String id,
  String type,
  int cents,
  String date, {
  String scope = 'ledger',
  String from = 'a',
  String? to,
  bool deleted = false,
  bool masked = false,
  bool detached = false,
  String? time = '12:00',
}) => LocalTransaction(
  id: id,
  instanceId: 'i',
  userId: 'u',
  scope: scope,
  ownerUserId: 'u',
  ledgerId: scope == 'ledger' ? 'l' : null,
  authorDetached: detached,
  accountMasked: masked,
  type: type,
  amountCent: cents,
  accountId: from,
  toAccountId: to,
  categoryId: null,
  originalTransactionId: null,
  recurringTaskId: null,
  plannedOccurrence: null,
  savingPlanId: null,
  originLedgerId: null,
  originTransactionId: null,
  detachedLedgerName: null,
  detachedCategoryName: null,
  detachedAt: null,
  note: null,
  source: 'manual',
  importSourceId: null,
  bizDate: date,
  bizTime: time,
  createdBy: 'u',
  createdAt: '${date}T12:00:00Z',
  updatedAt: '${date}T12:00:00Z',
  deletedAt: deleted ? '${date}T12:00:00Z' : null,
  lastSeq: '1',
);
