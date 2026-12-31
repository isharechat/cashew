import '../storage/cashew_database.dart';
import 'account_balance_engine.dart';

/// Account cash flow is distinct from income/expense statistics: transfers and
/// refunds contribute to the appropriate side, including personal history.
class AccountMonthActivity {
  AccountMonthActivity({
    required this.yearMonth,
    required List<LocalTransaction> transactions,
    required String accountId,
  }) : transactions = List.unmodifiable(transactions),
       inflowCent = AccountBalanceOverflow.checkedCents(
         transactions.fold<BigInt>(BigInt.zero, (sum, tx) {
           final delta = AccountActivity.signedImpact(tx, accountId);
           return sum + (delta > 0 ? BigInt.from(delta) : BigInt.zero);
         }),
       ),
       outflowCent = AccountBalanceOverflow.checkedCents(
         transactions.fold<BigInt>(BigInt.zero, (sum, tx) {
           final delta = AccountActivity.signedImpact(tx, accountId);
           return sum + (delta < 0 ? BigInt.from(-delta) : BigInt.zero);
         }),
       );

  final String yearMonth;
  final List<LocalTransaction> transactions;
  final int inflowCent;
  final int outflowCent;
}

abstract final class AccountActivity {
  static int signedImpact(LocalTransaction tx, String accountId) {
    if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) return 0;
    if (tx.type == 'transfer') {
      if (tx.toAccountId == accountId) return tx.amountCent;
      if (tx.accountId == accountId) return -tx.amountCent;
      return 0;
    }
    if (tx.accountId != accountId) return 0;
    return switch (tx.type) {
      'income' || 'refund' => tx.amountCent,
      'expense' => -tx.amountCent,
      _ => 0,
    };
  }

  /// All transaction months, newest first. Opening balances and adjustments
  /// belong to the balance calculation, not transaction cash-flow totals.
  /// Future dates remain visible here and are marked by the shared bill rows.
  static List<AccountMonthActivity> months(
    Iterable<LocalTransaction> transactions,
    String accountId,
  ) {
    final matching =
        transactions.where((tx) => signedImpact(tx, accountId) != 0).toList()
          ..sort(_newestFirst);
    final grouped = <String, List<LocalTransaction>>{};
    for (final tx in matching) {
      (grouped[tx.bizDate.substring(0, 7)] ??= []).add(tx);
    }
    return [
      for (final entry in grouped.entries)
        AccountMonthActivity(
          yearMonth: entry.key,
          transactions: entry.value,
          accountId: accountId,
        ),
    ];
  }

  static int _newestFirst(LocalTransaction a, LocalTransaction b) {
    var result = b.bizDate.compareTo(a.bizDate);
    if (result != 0) return result;
    if (a.bizTime == null && b.bizTime != null) return 1;
    if (b.bizTime == null && a.bizTime != null) return -1;
    result = (b.bizTime ?? '').compareTo(a.bizTime ?? '');
    if (result != 0) return result;
    final pa = DateTime.tryParse(a.createdAt);
    final pb = DateTime.tryParse(b.createdAt);
    result = (pa != null && pb != null)
        ? pb.toUtc().compareTo(pa.toUtc())
        : b.createdAt.compareTo(a.createdAt);
    return result != 0 ? result : b.id.compareTo(a.id);
  }
}
