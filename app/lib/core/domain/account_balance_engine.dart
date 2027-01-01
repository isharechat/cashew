/// Pure Dart account balance, net-worth, and opening-effective-date engine.
///
/// Zero UI, network, or database dependencies. Strictly implements `docs/design.md`
/// §4.2, §5.3, and `docs/contracts/fixtures/financial-truth-fixtures.json`.
class OpeningEffectiveDateViolationException implements Exception {
  const OpeningEffectiveDateViolationException(
    this.message, {
    this.errorCode = 'OPENING_EFFECTIVE_DATE_VIOLATION',
  });

  final String errorCode;
  final String message;

  @override
  String toString() =>
      'OpeningEffectiveDateViolationException($errorCode): $message';
}

class BalanceAccountInput {
  const BalanceAccountInput({
    required this.id,
    required this.accountGroup,
    required this.includeInNetWorth,
    required this.openingBalanceCent,
    this.openingEffectiveDate,
    this.archivedAt,
    this.deletedAt,
  });

  final String id;
  final String accountGroup;
  final bool includeInNetWorth;
  final int openingBalanceCent;
  final String? openingEffectiveDate; // YYYY-MM-DD or null
  final String? archivedAt;
  final String? deletedAt;
}

class BalanceTransactionInput {
  const BalanceTransactionInput({
    required this.id,
    required this.type, // 'expense' | 'income' | 'refund' | 'transfer'
    required this.amountCent,
    required this.bizDate, // YYYY-MM-DD
    this.scope = 'ledger',
    this.ledgerId,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.originalTransactionId,
    this.authorDetached = false,
    this.accountMasked = false,
    this.deletedAt,
  });

  final String id;
  final String type;
  final int amountCent;
  final String bizDate;
  final String scope;
  final String? ledgerId;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? originalTransactionId;
  final bool authorDetached;
  final bool accountMasked;
  final String? deletedAt;
}

class LedgerMonthlySummary {
  const LedgerMonthlySummary({
    required this.ledgerId,
    required this.yearMonth, // YYYY-MM
    required this.incomeCent,
    required this.expenseCent,
    required this.balanceCent,
  });

  final String ledgerId;
  final String yearMonth;
  final int incomeCent;
  final int expenseCent;
  final int balanceCent;
}

class BalanceAdjustmentInput {
  const BalanceAdjustmentInput({
    required this.id,
    required this.accountId,
    required this.deltaCent,
    required this.effectiveDate, // YYYY-MM-DD
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final int deltaCent;
  final String effectiveDate;
  final String? deletedAt;
}

/// Investment-account market-value re-estimation (`docs/design.md` §5.8).
class BalanceValuationInput {
  const BalanceValuationInput({
    required this.id,
    required this.accountId,
    required this.deltaCent,
    required this.effectiveDate,
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final int deltaCent;
  final String effectiveDate;
  final String? deletedAt;
}

/// Derived investment P&L for a statistics range (§5.3, §12).
class InvestmentPeriodSummary {
  const InvestmentPeriodSummary({
    required this.openingMarketValueCent,
    required this.closingMarketValueCent,
    required this.buyCent,
    required this.sellCent,
    required this.pnlCent,
    required this.accountCount,
    this.hasFutureRecords = false,
  });

  final int openingMarketValueCent;
  final int closingMarketValueCent;
  final int buyCent;
  final int sellCent;
  final int pnlCent;
  final int accountCount;
  final bool hasFutureRecords;
}

class AccountBalanceOverflow extends RangeError {
  AccountBalanceOverflow() : super('金额超出可汇总范围');

  static int checkedCents(BigInt value) {
    if (!value.isValidInt) throw AccountBalanceOverflow();
    return value.toInt();
  }
}

class NetWorthOverview {
  const NetWorthOverview._(
    this._totalAssetsCent,
    this._totalLiabilitiesCent, {
    required this.asOfDate,
    required this.balanceCentByAccountId,
    required this.futureTransactionIds,
  });

  final String asOfDate;
  final Map<String, int> balanceCentByAccountId;
  final BigInt _totalAssetsCent;
  final BigInt _totalLiabilitiesCent;
  final List<String> futureTransactionIds;

  BigInt get _netWorthCent => _totalAssetsCent + _totalLiabilitiesCent;
  int get totalAssetsCent =>
      AccountBalanceOverflow.checkedCents(_totalAssetsCent);
  int get totalLiabilitiesCent =>
      AccountBalanceOverflow.checkedCents(_totalLiabilitiesCent);
  int get netWorthCent => AccountBalanceOverflow.checkedCents(_netWorthCent);

  int netWorthChangeSince(NetWorthOverview opening) =>
      AccountBalanceOverflow.checkedCents(
        _netWorthCent - opening._netWorthCent,
      );
}

/// Opening, closing, and net balance change across a set of own accounts for
/// a statistics time interval (`docs/design.md` §12).
class PeriodBalanceSummary {
  const PeriodBalanceSummary({
    required this.openingBalanceCent,
    required this.closingBalanceCent,
    required this.deltaCent,
    required this.accountCount,
    this.effectiveStartDate,
    this.effectiveEndDate,
    this.hasFutureRecords = false,
  });

  final int openingBalanceCent;
  final int closingBalanceCent;
  final int deltaCent;
  final int accountCount;
  final String? effectiveStartDate;
  final String? effectiveEndDate;
  final bool hasFutureRecords;
}

/// Before/after review model when shifting `opening_effective_date` earlier
/// to accommodate backfilled/imported transactions (§5.3).
class OpeningDateShiftPreview {
  const OpeningDateShiftPreview({
    required this.previousOpeningEffectiveDate,
    required this.proposedOpeningEffectiveDate,
    required this.previousOpeningBalanceCent,
    required this.suggestedOpeningBalanceCent,
    required this.balanceBeforeShiftCent,
    required this.balanceIfKeepOpeningCent,
    required this.balanceWithSuggestedOpeningCent,
    required this.backfillNetImpactCent,
  });

  final String? previousOpeningEffectiveDate;
  final String proposedOpeningEffectiveDate;
  final int previousOpeningBalanceCent;
  final int suggestedOpeningBalanceCent;
  final int balanceBeforeShiftCent;
  final int balanceIfKeepOpeningCent;
  final int balanceWithSuggestedOpeningCent;
  final int backfillNetImpactCent;
}

abstract final class AccountBalanceEngine {
  /// Returns `true` when [bizDate] is strictly earlier than [account.openingEffectiveDate].
  /// Always `false` when `openingEffectiveDate == null` (e.g., 0-balance accounts).
  static bool isDateBeforeOpeningEffectiveDate({
    required BalanceAccountInput account,
    required String bizDate,
  }) {
    final effective = account.openingEffectiveDate;
    if (effective == null || effective.isEmpty) return false;
    return bizDate.compareTo(effective) < 0;
  }

  /// Validates that [proposedOpeningEffectiveDate] is not later than [earliestExistingEffectiveDate].
  static void validateOpeningEffectiveDateChange({
    required String? proposedOpeningEffectiveDate,
    required String? earliestExistingEffectiveDate,
  }) {
    if (proposedOpeningEffectiveDate == null ||
        earliestExistingEffectiveDate == null) {
      return;
    }
    if (proposedOpeningEffectiveDate.compareTo(earliestExistingEffectiveDate) >
        0) {
      throw OpeningEffectiveDateViolationException(
        '期初生效日（$proposedOpeningEffectiveDate）不能晚于已有流水或调整的最早日期（$earliestExistingEffectiveDate）',
      );
    }
  }

  /// Computes a single account's exact signed net balance in integer cents as of [asOfDate].
  static int computeAccountBalanceAsOf({
    required BalanceAccountInput account,
    required List<BalanceTransactionInput> transactions,
    required List<BalanceAdjustmentInput> adjustments,
    List<BalanceValuationInput> valuations = const [],
    required String asOfDate,
  }) {
    final effectiveStart = account.openingEffectiveDate;
    if (isDateBeforeOpeningEffectiveDate(account: account, bizDate: asOfDate)) {
      return 0;
    }
    var balance = BigInt.from(account.openingBalanceCent);

    for (final tx in transactions) {
      if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
        continue;
      }
      if (tx.bizDate.compareTo(asOfDate) > 0) {
        continue;
      }
      if (effectiveStart != null && tx.bizDate.compareTo(effectiveStart) < 0) {
        continue;
      }
      final impact = _signedImpactForAccount(tx, account.id);
      if (impact != 0) balance += BigInt.from(impact);
    }

    for (final adj in adjustments) {
      if (adj.deletedAt != null || adj.accountId != account.id) {
        continue;
      }
      if (adj.effectiveDate.compareTo(asOfDate) > 0) {
        continue;
      }
      if (effectiveStart != null &&
          adj.effectiveDate.compareTo(effectiveStart) < 0) {
        continue;
      }
      balance += BigInt.from(adj.deltaCent);
    }

    for (final val in valuations) {
      if (val.deletedAt != null || val.accountId != account.id) {
        continue;
      }
      if (val.effectiveDate.compareTo(asOfDate) > 0) {
        continue;
      }
      if (effectiveStart != null &&
          val.effectiveDate.compareTo(effectiveStart) < 0) {
        continue;
      }
      balance += BigInt.from(val.deltaCent);
    }

    return AccountBalanceOverflow.checkedCents(balance);
  }

  /// Computes per-account balances, Total Assets (> 0 incl. credit overpayments),
  /// Total Liabilities (< 0), Net Worth (only `includeInNetWorth == true`, incl. archived),
  /// and future-dated transaction IDs excluded from today's balance.
  static NetWorthOverview computeNetWorthOverview({
    required List<BalanceAccountInput> accounts,
    required List<BalanceTransactionInput> transactions,
    required List<BalanceAdjustmentInput> adjustments,
    List<BalanceValuationInput> valuations = const [],
    required String asOfDate,
  }) {
    final activeAccounts = accounts.where((a) => a.deletedAt == null).toList();
    final activeAccountIds = activeAccounts.map((a) => a.id).toSet();

    final futureIds = <String>[];
    for (final tx in transactions) {
      if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
        continue;
      }
      final touchesActiveAccount =
          (tx.accountId != null && activeAccountIds.contains(tx.accountId)) ||
          (tx.toAccountId != null && activeAccountIds.contains(tx.toAccountId));
      if (touchesActiveAccount && tx.bizDate.compareTo(asOfDate) > 0) {
        futureIds.add(tx.id);
      }
    }
    for (final val in valuations) {
      if (val.deletedAt != null) continue;
      if (!activeAccountIds.contains(val.accountId)) continue;
      if (val.effectiveDate.compareTo(asOfDate) > 0) {
        futureIds.add(val.id);
      }
    }

    final balances = <String, int>{};
    var totalAssets = BigInt.zero;
    var totalLiabilities = BigInt.zero;

    for (final account in activeAccounts) {
      final bal = computeAccountBalanceAsOf(
        account: account,
        transactions: transactions,
        adjustments: adjustments,
        valuations: valuations,
        asOfDate: asOfDate,
      );
      balances[account.id] = bal;

      if (account.includeInNetWorth) {
        if (bal > 0) {
          totalAssets += BigInt.from(bal);
        } else if (bal < 0) {
          totalLiabilities += BigInt.from(bal);
        }
      }
    }

    return NetWorthOverview._(
      totalAssets,
      totalLiabilities,
      asOfDate: asOfDate,
      balanceCentByAccountId: balances,
      futureTransactionIds: futureIds,
    );
  }

  /// Computes period opening balance, closing balance, and net delta across
  /// [accounts] for `[startDate, endDate]` (`docs/design.md` §12).
  ///
  /// - Opening balance is computed as of `startDate - 1 day`, or equals the sum
  ///   of each account's `openingBalanceCent` when [startDate] is null.
  /// - Closing balance is computed as of [endDate], [todayBizDate] (when only
  ///   [startDate] is given), or `max(todayBizDate, latestRecordDate)` when
  ///   both bounds are null (`全部`).
  /// - Strictly reuses [computeAccountBalanceAsOf], so transfers, actual-date
  ///   refunds, reconciliation adjustments, and `openingEffectiveDate` rules
  ///   remain identical to Asset Overview / Account Detail.
  /// - Returns `null` when no non-deleted accounts are in scope or when
  ///   `startDate > endDate`.
  static PeriodBalanceSummary? computePeriodBalanceSummary({
    required List<BalanceAccountInput> accounts,
    required List<BalanceTransactionInput> transactions,
    required List<BalanceAdjustmentInput> adjustments,
    List<BalanceValuationInput> valuations = const [],
    required String todayBizDate,
    String? startDate,
    String? endDate,
  }) {
    final activeAccounts = accounts.where((a) => a.deletedAt == null).toList();
    if (activeAccounts.isEmpty) return null;
    if (startDate != null &&
        endDate != null &&
        startDate.compareTo(endDate) > 0) {
      return null;
    }

    final accountById = {for (final a in activeAccounts) a.id: a};

    bool countsForAccount(BalanceAccountInput acc, String date) {
      final effectiveStart = acc.openingEffectiveDate;
      return effectiveStart == null || date.compareTo(effectiveStart) >= 0;
    }

    String? latestEffectiveRecordDate() {
      String? latest;
      void consider(String date) {
        if (latest == null || date.compareTo(latest!) > 0) {
          latest = date;
        }
      }

      for (final tx in transactions) {
        if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
          continue;
        }
        final fromAcc = tx.accountId != null ? accountById[tx.accountId] : null;
        final toAcc = tx.toAccountId != null
            ? accountById[tx.toAccountId]
            : null;
        if ((fromAcc != null && countsForAccount(fromAcc, tx.bizDate)) ||
            (toAcc != null && countsForAccount(toAcc, tx.bizDate))) {
          consider(tx.bizDate);
        }
      }
      for (final adj in adjustments) {
        if (adj.deletedAt != null) continue;
        final acc = accountById[adj.accountId];
        if (acc != null && countsForAccount(acc, adj.effectiveDate)) {
          consider(adj.effectiveDate);
        }
      }
      return latest;
    }

    final String effectiveEndDate;
    if (endDate != null) {
      effectiveEndDate = endDate;
    } else if (startDate != null) {
      effectiveEndDate = todayBizDate;
    } else {
      final latest = latestEffectiveRecordDate();
      effectiveEndDate = (latest != null && latest.compareTo(todayBizDate) > 0)
          ? latest
          : todayBizDate;
    }

    final String? openingAsOfDate = startDate != null
        ? _previousDayIso(startDate)
        : null;

    var openingTotal = BigInt.zero;
    var closingTotal = BigInt.zero;
    for (final account in activeAccounts) {
      final openingBal = openingAsOfDate == null
          ? (isDateBeforeOpeningEffectiveDate(
                  account: account,
                  bizDate: effectiveEndDate,
                )
                ? 0
                : account.openingBalanceCent)
          : computeAccountBalanceAsOf(
              account: account,
              transactions: transactions,
              adjustments: adjustments,
              valuations: valuations,
              asOfDate: openingAsOfDate,
            );
      openingTotal += BigInt.from(openingBal);
      closingTotal += BigInt.from(
        computeAccountBalanceAsOf(
          account: account,
          transactions: transactions,
          adjustments: adjustments,
          valuations: valuations,
          asOfDate: effectiveEndDate,
        ),
      );
    }

    var hasFutureRecords = false;
    if (effectiveEndDate.compareTo(todayBizDate) > 0) {
      bool isFutureInWindow(BalanceAccountInput acc, String date) {
        if (!countsForAccount(acc, date)) return false;
        if (date.compareTo(todayBizDate) <= 0) return false;
        if (date.compareTo(effectiveEndDate) > 0) return false;
        if (startDate != null && date.compareTo(startDate) < 0) return false;
        return true;
      }

      for (final tx in transactions) {
        if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
          continue;
        }
        final fromAcc = tx.accountId != null ? accountById[tx.accountId] : null;
        final toAcc = tx.toAccountId != null
            ? accountById[tx.toAccountId]
            : null;
        if ((fromAcc != null && isFutureInWindow(fromAcc, tx.bizDate)) ||
            (toAcc != null && isFutureInWindow(toAcc, tx.bizDate))) {
          hasFutureRecords = true;
          break;
        }
      }
      if (!hasFutureRecords) {
        for (final adj in adjustments) {
          if (adj.deletedAt != null) continue;
          final acc = accountById[adj.accountId];
          if (acc != null && isFutureInWindow(acc, adj.effectiveDate)) {
            hasFutureRecords = true;
            break;
          }
        }
      }
      if (!hasFutureRecords) {
        for (final val in valuations) {
          if (val.deletedAt != null) continue;
          final acc = accountById[val.accountId];
          if (acc != null && isFutureInWindow(acc, val.effectiveDate)) {
            hasFutureRecords = true;
            break;
          }
        }
      }
    }

    return PeriodBalanceSummary(
      openingBalanceCent: AccountBalanceOverflow.checkedCents(openingTotal),
      closingBalanceCent: AccountBalanceOverflow.checkedCents(closingTotal),
      deltaCent: AccountBalanceOverflow.checkedCents(
        closingTotal - openingTotal,
      ),
      accountCount: activeAccounts.length,
      effectiveStartDate: startDate,
      effectiveEndDate: effectiveEndDate,
      hasFutureRecords: hasFutureRecords,
    );
  }

  /// Derived investment P&L summary for a statistics range (§5.3, §12).
  ///
  /// `pnl = (closing - opening) - (buy - sell)`, which mathematically equals
  /// the sum of `account_valuation.delta_cent` inside the range.
  static InvestmentPeriodSummary? computeInvestmentPeriodSummary({
    required List<BalanceAccountInput> accounts,
    required List<BalanceTransactionInput> transactions,
    List<BalanceValuationInput> valuations = const [],
    required String todayBizDate,
    String? startDate,
    String? endDate,
  }) {
    final investAccounts = accounts
        .where((a) => a.deletedAt == null && a.accountGroup == 'investment')
        .toList(growable: false);
    if (investAccounts.isEmpty) return null;

    final base = computePeriodBalanceSummary(
      accounts: investAccounts,
      transactions: transactions,
      adjustments: const [],
      valuations: valuations,
      todayBizDate: todayBizDate,
      startDate: startDate,
      endDate: endDate,
    );
    if (base == null) return null;

    final ids = investAccounts.map((a) => a.id).toSet();
    final rangeStart = base.effectiveStartDate;
    final rangeEnd = base.effectiveEndDate;
    var buy = BigInt.zero;
    var sell = BigInt.zero;
    for (final tx in transactions) {
      if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
        continue;
      }
      if (tx.type != 'transfer') continue;
      if (rangeEnd != null && tx.bizDate.compareTo(rangeEnd) > 0) continue;
      if (rangeStart != null && tx.bizDate.compareTo(rangeStart) < 0) {
        continue;
      }
      if (tx.toAccountId != null && ids.contains(tx.toAccountId)) {
        buy += BigInt.from(tx.amountCent);
      }
      if (tx.accountId != null && ids.contains(tx.accountId)) {
        sell += BigInt.from(tx.amountCent);
      }
    }
    final pnl =
        BigInt.from(base.closingBalanceCent) -
        BigInt.from(base.openingBalanceCent) -
        (buy - sell);
    return InvestmentPeriodSummary(
      openingMarketValueCent: base.openingBalanceCent,
      closingMarketValueCent: base.closingBalanceCent,
      buyCent: AccountBalanceOverflow.checkedCents(buy),
      sellCent: AccountBalanceOverflow.checkedCents(sell),
      pnlCent: AccountBalanceOverflow.checkedCents(pnl),
      accountCount: investAccounts.length,
      hasFutureRecords: base.hasFutureRecords,
    );
  }

  static String _previousDayIso(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) return isoDate;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return isoDate;
    final prev = DateTime.utc(y, m, d).subtract(const Duration(days: 1));
    final py = prev.year.toString().padLeft(4, '0');
    final pm = prev.month.toString().padLeft(2, '0');
    final pd = prev.day.toString().padLeft(2, '0');
    return '$py-$pm-$pd';
  }

  /// Computes a single ledger's monthly income, net expense, and balance
  /// (`income - expense`) for [yearMonth] (`YYYY-MM`) using Qianji semantics:
  /// - Linked active refunds offset their original expense on the ORIGINAL
  ///   expense's `bizDate` (even for cross-month refunds).
  /// - Over-refunded surplus (`refunded > original`) becomes refund income on
  ///   the original expense's `bizDate`.
  /// - Refund rows themselves are not counted directly in income/expense.
  ///
  /// Strictly excludes personal `transfer` records (`scope='user'`, `type='transfer'`)
  /// and soft-deleted records per `docs/design.md` §4.1 and §8.3.
  static LedgerMonthlySummary computeLedgerMonthlySummary({
    required String ledgerId,
    required String yearMonth,
    required List<BalanceTransactionInput> transactions,
  }) {
    final refundedByOrig = <String, BigInt>{};
    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger') continue;
      if (tx.ledgerId != ledgerId) continue;
      if (tx.type == 'refund' && tx.originalTransactionId != null) {
        refundedByOrig[tx.originalTransactionId!] =
            (refundedByOrig[tx.originalTransactionId!] ?? BigInt.zero) +
            BigInt.from(tx.amountCent);
      }
    }

    var income = BigInt.zero;
    var expense = BigInt.zero;
    final prefix = '$yearMonth-';

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger') continue;
      if (tx.ledgerId != ledgerId) continue;
      if (!tx.bizDate.startsWith(prefix)) continue;

      switch (tx.type) {
        case 'income':
          income += BigInt.from(tx.amountCent);
        case 'expense':
          final net =
              BigInt.from(tx.amountCent) -
              (refundedByOrig[tx.id] ?? BigInt.zero);
          if (net > BigInt.zero) {
            expense += net;
          } else if (net < BigInt.zero) {
            income += -net;
          }
        case 'refund':
        case 'transfer':
          // Refunds are folded into their original expense; transfers excluded.
          break;
      }
    }

    return LedgerMonthlySummary(
      ledgerId: ledgerId,
      yearMonth: yearMonth,
      incomeCent: AccountBalanceOverflow.checkedCents(income),
      expenseCent: AccountBalanceOverflow.checkedCents(expense),
      balanceCent: AccountBalanceOverflow.checkedCents(income - expense),
    );
  }

  /// Computes per-category net expense cents for [ledgerId] in [yearMonth] (`YYYY-MM`).
  ///
  /// Uses Qianji semantics (`docs/design.md` §5.4 & §8.3):
  /// - Each `expense` contributes `max(0, amountCent - sum(linked active refunds))`
  ///   to its own current `categoryId` on its `bizDate`.
  /// - Over-refunds (`net < 0`) become refund income rather than negative expense.
  static Map<String, int> computeLedgerCategoryNetExpenses({
    required String ledgerId,
    required String yearMonth,
    required List<BalanceTransactionInput> transactions,
  }) {
    final refundedByOrig = <String, BigInt>{};
    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger') continue;
      if (tx.ledgerId != ledgerId) continue;
      if (tx.type == 'refund' && tx.originalTransactionId != null) {
        refundedByOrig[tx.originalTransactionId!] =
            (refundedByOrig[tx.originalTransactionId!] ?? BigInt.zero) +
            BigInt.from(tx.amountCent);
      }
    }

    final prefix = '$yearMonth-';
    final byCategory = <String, BigInt>{};

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger') continue;
      if (tx.ledgerId != ledgerId) continue;
      if (!tx.bizDate.startsWith(prefix)) continue;

      if (tx.type == 'expense' && tx.categoryId != null) {
        final net =
            BigInt.from(tx.amountCent) -
            (refundedByOrig[tx.id] ?? BigInt.zero);
        if (net > BigInt.zero) {
          byCategory[tx.categoryId!] =
              (byCategory[tx.categoryId!] ?? BigInt.zero) + net;
        }
      }
    }

    return {
      for (final e in byCategory.entries)
        e.key: AccountBalanceOverflow.checkedCents(e.value),
    };
  }

  /// Builds the guided before/after review when shifting `opening_effective_date` earlier
  /// to backfill/import or edit transactions older than the current opening effective date (§5.3).
  ///
  /// When editing an existing transaction, pass ALL current transactions (INCLUDING the original
  /// version) in [existingTransactions], pass the edited transaction's ID in
  /// [replacingTransactionId], and pass the proposed edited version in [backfillTransactions].
  /// That guarantees `balanceBeforeShift` includes the original transaction's effect while
  /// `balanceIfKeepOpening` replaces it with the new version, so `suggestedOpening` preserves
  /// the exact real balance.
  static OpeningDateShiftPreview buildOpeningDateShiftPreview({
    required BalanceAccountInput account,
    required List<BalanceTransactionInput> existingTransactions,
    required List<BalanceAdjustmentInput> existingAdjustments,
    required List<BalanceTransactionInput> backfillTransactions,
    required String proposedOpeningEffectiveDate,
    required String asOfDate,
    String? replacingTransactionId,
  }) {
    final allAfterTxns = replacingTransactionId == null
        ? [...existingTransactions, ...backfillTransactions]
        : [
            for (final tx in existingTransactions)
              if (tx.id != replacingTransactionId) tx,
            ...backfillTransactions,
          ];
    String? earliestDate;
    for (final tx in allAfterTxns) {
      if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
        continue;
      }
      if (tx.accountId != account.id && tx.toAccountId != account.id) {
        continue;
      }
      if (earliestDate == null || tx.bizDate.compareTo(earliestDate) < 0) {
        earliestDate = tx.bizDate;
      }
    }
    for (final adj in existingAdjustments) {
      if (adj.deletedAt != null || adj.accountId != account.id) continue;
      if (earliestDate == null ||
          adj.effectiveDate.compareTo(earliestDate) < 0) {
        earliestDate = adj.effectiveDate;
      }
    }
    validateOpeningEffectiveDateChange(
      proposedOpeningEffectiveDate: proposedOpeningEffectiveDate,
      earliestExistingEffectiveDate: earliestDate,
    );

    final balanceBeforeShift = computeAccountBalanceAsOf(
      account: account,
      transactions: existingTransactions,
      adjustments: existingAdjustments,
      asOfDate: asOfDate,
    );

    final shiftedKeepOpening = BalanceAccountInput(
      id: account.id,
      accountGroup: account.accountGroup,
      includeInNetWorth: account.includeInNetWorth,
      openingBalanceCent: account.openingBalanceCent,
      openingEffectiveDate: proposedOpeningEffectiveDate,
      archivedAt: account.archivedAt,
      deletedAt: account.deletedAt,
    );
    final balanceIfKeepOpening = computeAccountBalanceAsOf(
      account: shiftedKeepOpening,
      transactions: allAfterTxns,
      adjustments: existingAdjustments,
      asOfDate: asOfDate,
    );

    // Exact net delta between keeping the old opening balance under the new state
    // and the true current balance before the shift/edit.
    final netImpact = AccountBalanceOverflow.checkedCents(
      BigInt.from(balanceIfKeepOpening) - BigInt.from(balanceBeforeShift),
    );

    // Suggested new opening balance offsets the net delta so today's real balance stays unchanged.
    final suggestedOpening = AccountBalanceOverflow.checkedCents(
      BigInt.from(account.openingBalanceCent) - BigInt.from(netImpact),
    );
    final shiftedWithSuggested = BalanceAccountInput(
      id: account.id,
      accountGroup: account.accountGroup,
      includeInNetWorth: account.includeInNetWorth,
      openingBalanceCent: suggestedOpening,
      openingEffectiveDate: proposedOpeningEffectiveDate,
      archivedAt: account.archivedAt,
      deletedAt: account.deletedAt,
    );
    final balanceWithSuggested = computeAccountBalanceAsOf(
      account: shiftedWithSuggested,
      transactions: allAfterTxns,
      adjustments: existingAdjustments,
      asOfDate: asOfDate,
    );

    return OpeningDateShiftPreview(
      previousOpeningEffectiveDate: account.openingEffectiveDate,
      proposedOpeningEffectiveDate: proposedOpeningEffectiveDate,
      previousOpeningBalanceCent: account.openingBalanceCent,
      suggestedOpeningBalanceCent: suggestedOpening,
      balanceBeforeShiftCent: balanceBeforeShift,
      balanceIfKeepOpeningCent: balanceIfKeepOpening,
      balanceWithSuggestedOpeningCent: balanceWithSuggested,
      backfillNetImpactCent: netImpact,
    );
  }

  static int _signedImpactForAccount(
    BalanceTransactionInput tx,
    String accountId,
  ) {
    switch (tx.type) {
      case 'expense':
        return tx.accountId == accountId ? -tx.amountCent : 0;
      case 'income':
      case 'refund':
        return tx.accountId == accountId ? tx.amountCent : 0;
      case 'transfer':
        var delta = 0;
        if (tx.accountId == accountId) delta -= tx.amountCent;
        if (tx.toAccountId == accountId) delta += tx.amountCent;
        return delta;
      default:
        return 0;
    }
  }
}
