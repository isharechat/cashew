import 'account_balance_engine.dart';
import 'money_format.dart';

/// Pure Dart credit card statement cycle, derived metrics, event-stream replay,
/// and "今日免息" recommendation engine (`docs/design.md` §8.1).
class CreditCardAccountInput {
  const CreditCardAccountInput({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.openingBalanceCent,
    this.openingEffectiveDate,
    this.creditLimitCent,
    this.statementDay,
    this.dueDayRuleType, // 'fixed_day' | 'days_after_statement'
    this.dueDayRuleValue,
    this.statementDayInclusion, // 'previous_cycle' | 'next_cycle'
    this.debtBaselineState, // 'pending_split' | 'confirmed'
    this.baselineStatementDate,
    this.openingBilledDebtCent,
    this.archivedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String iconKey;
  final int openingBalanceCent;
  final String? openingEffectiveDate;
  final int? creditLimitCent;
  final int? statementDay;
  final String? dueDayRuleType;
  final int? dueDayRuleValue;
  final String? statementDayInclusion;
  final String? debtBaselineState;
  final String? baselineStatementDate;
  final int? openingBilledDebtCent;
  final String? archivedAt;
  final String? deletedAt;

  bool get hasCycleConfig =>
      statementDay != null &&
      statementDay! >= 1 &&
      statementDay! <= 31 &&
      dueDayRuleType != null &&
      dueDayRuleValue != null;
}

class CreditCardTxEvent {
  const CreditCardTxEvent({
    required this.id,
    required this.type, // 'expense' | 'income' | 'refund' | 'transfer'
    required this.amountCent,
    required this.bizDate,
    this.bizTime,
    required this.createdAt,
    this.accountId,
    this.toAccountId,
    this.authorDetached = false,
    this.accountMasked = false,
    this.deletedAt,
  });

  final String id;
  final String type;
  final int amountCent;
  final String bizDate;
  final String? bizTime;
  final String createdAt;
  final String? accountId;
  final String? toAccountId;
  final bool authorDetached;
  final bool accountMasked;
  final String? deletedAt;
}

class CreditCardAdjEvent {
  const CreditCardAdjEvent({
    required this.id,
    required this.accountId,
    required this.deltaCent,
    required this.effectiveDate,
    required this.createdAt,
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final int deltaCent;
  final String effectiveDate;
  final String createdAt;
  final String? deletedAt;
}

class CreditCardDerivedMetrics {
  const CreditCardDerivedMetrics({
    required this.accountId,
    required this.signedBalanceCent,
    required this.currentDebtCent,
    required this.overpaymentCent,
    required this.creditLimitCent,
    required this.availableCreditCent,
    required this.usageRatio,
    required this.isOverLimit,
    required this.hasCycleConfig,
    required this.isPendingSplit,
    required this.statementDate,
    required this.dueDate,
    required this.statementDueCent,
    required this.cashRepaidCent,
    required this.incomeOffsetCent,
    required this.adjReducedCent,
    required this.remainingDueCent,
    required this.daysUntilDue,
    required this.overdueDays,
    required this.interestFreeDaysToday,
    required this.maxInterestFreeDays,
  });

  final String accountId;
  final int signedBalanceCent;
  final int currentDebtCent;
  final int overpaymentCent;
  final int? creditLimitCent;
  final int? availableCreditCent;
  final double usageRatio;
  final bool isOverLimit;
  final bool hasCycleConfig;
  final bool isPendingSplit;
  final String? statementDate;
  final String? dueDate;
  final int? statementDueCent;
  final int cashRepaidCent;
  final int incomeOffsetCent;
  final int adjReducedCent;
  final int? remainingDueCent;
  final int? daysUntilDue;
  final int overdueDays;
  final int? interestFreeDaysToday;
  final int? maxInterestFreeDays;

  bool get isPaymentUrgent =>
      (remainingDueCent ?? 0) > 0 &&
      (overdueDays > 0 || (daysUntilDue != null && daysUntilDue! <= 7));

  String? get statusBadgeText => statementStatusText();

  String? statementStatusText({bool maskAmounts = false}) {
    if (isPendingSplit) return '待确认本期已出账';
    if (!hasCycleConfig || dueDate == null || statementDueCent == null) {
      return isOverLimit ? '已超额' : (overpaymentCent > 0 ? '溢缴' : null);
    }
    if (statementDueCent! <= 0) return null;
    final remaining = remainingDueCent!;
    if (remaining == 0) return '本期已还';
    final amount = maskAmounts
        ? '****'
        : CashewMoneyFormat.formatCents(remaining);
    if (overdueDays > 0) return '已逾期 · 剩 $amount';
    final date = dueDate!.substring(5).replaceAll('-', '/');
    return '$date ${remaining < statementDueCent! ? '剩' : '应还'} $amount';
  }
}

class InterestFreeRankingItem {
  const InterestFreeRankingItem({
    required this.accountId,
    required this.accountName,
    required this.iconKey,
    required this.interestFreeDaysToday,
    required this.maxInterestFreeDays,
    required this.creditLimitCent,
    required this.statementDay,
    required this.dueDate,
  });

  final String accountId;
  final String accountName;
  final String iconKey;
  final int interestFreeDaysToday;
  final int maxInterestFreeDays;
  final int? creditLimitCent;
  final int statementDay;
  final String dueDate;
}

class _ReplayItem {
  const _ReplayItem({
    required this.effectiveDate,
    required this.eventTime,
    required this.createdAt,
    required this.id,
    required this.kind,
    required this.deltaCent,
  });

  final String effectiveDate;
  final String eventTime;
  final String createdAt;
  final String id;
  final String kind; // 'cash_repay' | 'income' | 'adj_reduce' | 'other'
  final int deltaCent;
}

abstract final class CreditCardEngine {
  static DateTime _parseDate(String iso) {
    final p = iso.split('-');
    return DateTime.utc(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  static String _fmtDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static DateTime _clampDay(int year, int month, int day) {
    final lastDay = DateTime.utc(year, month + 1, 0).day;
    return DateTime.utc(year, month, day > lastDay ? lastDay : day);
  }

  static DateTime _addMonths(DateTime base, int deltaMonths, int anchorDay) {
    final totalMonths = base.year * 12 + (base.month - 1) + deltaMonths;
    final y = totalMonths ~/ 12;
    final m = (totalMonths % 12) + 1;
    return _clampDay(y, m, anchorDay);
  }

  static bool _includeOnStatementDay(String? inclusion) {
    // Default: statement day belongs to previous/current statement cycle unless explicitly 'next_cycle' / 'next'
    return inclusion != 'next_cycle' && inclusion != 'next';
  }

  /// Most recent statement date <= asOfDate.
  /// Statement issuance occurs on `statementDay` regardless of `inclusion`;
  /// `inclusion` only decides whether same-day transactions belong to this cycle or next.
  static DateTime latestStatementDateOnOrBefore(
    DateTime asOf,
    int statementDay, {
    String? inclusion,
  }) {
    final thisMonthStmt = _clampDay(asOf.year, asOf.month, statementDay);
    if (!thisMonthStmt.isAfter(asOf)) {
      return thisMonthStmt;
    }
    return _addMonths(thisMonthStmt, -1, statementDay);
  }

  /// Statement date for a spend occurring on [spendDate].
  static DateTime statementDateForSpend(
    DateTime spendDate,
    int statementDay, {
    String? inclusion,
  }) {
    final includeSameDay = _includeOnStatementDay(inclusion);
    final thisMonthStmt = _clampDay(
      spendDate.year,
      spendDate.month,
      statementDay,
    );
    if (includeSameDay
        ? !spendDate.isAfter(thisMonthStmt)
        : spendDate.isBefore(thisMonthStmt)) {
      return thisMonthStmt;
    }
    return _addMonths(thisMonthStmt, 1, statementDay);
  }

  /// Computes due date for a given statement date per §8.1.
  static DateTime computeDueDate(
    DateTime statementDate, {
    required String ruleType,
    required int ruleValue,
  }) {
    if (ruleType == 'days_after_statement' || ruleType == 'offset_days') {
      final n = ruleValue.clamp(1, 28);
      return statementDate.add(Duration(days: n));
    }
    // Fixed day of month: first occurrence strictly after statementDate
    final sameMonth = _clampDay(
      statementDate.year,
      statementDate.month,
      ruleValue.clamp(1, 31),
    );
    if (sameMonth.isAfter(statementDate)) {
      return sameMonth;
    }
    return _addMonths(statementDate, 1, ruleValue.clamp(1, 31));
  }

  static ({String startDate, String endDate}) statementPeriod(
    String statementDate,
    int statementDay, {
    String? inclusion,
  }) {
    final end = _parseDate(statementDate);
    final previous = _addMonths(end, -1, statementDay);
    final includesDay = _includeOnStatementDay(inclusion);
    return (
      startDate: _fmtDate(
        includesDay ? previous.add(const Duration(days: 1)) : previous,
      ),
      endDate: _fmtDate(
        includesDay ? end : end.subtract(const Duration(days: 1)),
      ),
    );
  }

  static CreditCardDerivedMetrics computeMetrics({
    required CreditCardAccountInput account,
    required List<CreditCardTxEvent> transactions,
    required List<CreditCardAdjEvent> adjustments,
    required String asOfDate,
  }) {
    final balanceInputs = transactions
        .map(
          (t) => BalanceTransactionInput(
            id: t.id,
            type: t.type,
            amountCent: t.amountCent,
            bizDate: t.bizDate,
            accountId: t.accountId,
            toAccountId: t.toAccountId,
            authorDetached: t.authorDetached,
            accountMasked: t.accountMasked,
            deletedAt: t.deletedAt,
          ),
        )
        .toList(growable: false);
    final adjInputs = adjustments
        .map(
          (a) => BalanceAdjustmentInput(
            id: a.id,
            accountId: a.accountId,
            deltaCent: a.deltaCent,
            effectiveDate: a.effectiveDate,
            deletedAt: a.deletedAt,
          ),
        )
        .toList(growable: false);
    final balAcc = BalanceAccountInput(
      id: account.id,
      accountGroup: 'credit',
      includeInNetWorth: true,
      openingBalanceCent: account.openingBalanceCent,
      openingEffectiveDate: account.openingEffectiveDate,
      archivedAt: account.archivedAt,
      deletedAt: account.deletedAt,
    );

    final signedBalance = AccountBalanceEngine.computeAccountBalanceAsOf(
      account: balAcc,
      transactions: balanceInputs,
      adjustments: adjInputs,
      asOfDate: asOfDate,
    );
    final currentDebt = signedBalance < 0 ? -signedBalance : 0;
    final overpayment = signedBalance > 0 ? signedBalance : 0;

    final limit = account.creditLimitCent;
    int? available;
    double usageRatio = 0;
    bool isOverLimit = false;
    if (limit != null) {
      final rawAvail = limit - currentDebt;
      available = rawAvail < 0 ? 0 : rawAvail;
      if (limit <= 0) {
        usageRatio = 0;
        isOverLimit = currentDebt > 0;
      } else if (currentDebt > limit) {
        usageRatio = 1.0;
        isOverLimit = true;
      } else if (currentDebt > 0) {
        usageRatio = currentDebt / limit;
      }
    }

    if (!account.hasCycleConfig) {
      return CreditCardDerivedMetrics(
        accountId: account.id,
        signedBalanceCent: signedBalance,
        currentDebtCent: currentDebt,
        overpaymentCent: overpayment,
        creditLimitCent: limit,
        availableCreditCent: available,
        usageRatio: usageRatio,
        isOverLimit: isOverLimit,
        hasCycleConfig: false,
        isPendingSplit: account.debtBaselineState == 'pending_split',
        statementDate: null,
        dueDate: null,
        statementDueCent: null,
        cashRepaidCent: 0,
        incomeOffsetCent: 0,
        adjReducedCent: 0,
        remainingDueCent: null,
        daysUntilDue: null,
        overdueDays: 0,
        interestFreeDaysToday: null,
        maxInterestFreeDays: null,
      );
    }

    final asOf = _parseDate(asOfDate);
    final stmtDay = account.statementDay!;
    final stmtDt = latestStatementDateOnOrBefore(
      asOf,
      stmtDay,
      inclusion: account.statementDayInclusion,
    );
    final stmtDateStr = _fmtDate(stmtDt);
    final dueDt = computeDueDate(
      stmtDt,
      ruleType: account.dueDayRuleType!,
      ruleValue: account.dueDayRuleValue!,
    );
    final dueDateStr = _fmtDate(dueDt);

    // Interest-free days for spending today
    final todaySpendStmt = statementDateForSpend(
      asOf,
      stmtDay,
      inclusion: account.statementDayInclusion,
    );
    final todaySpendDue = computeDueDate(
      todaySpendStmt,
      ruleType: account.dueDayRuleType!,
      ruleValue: account.dueDayRuleValue!,
    );
    final interestFreeToday = todaySpendDue.difference(asOf).inDays;

    // Max interest-free days = new cycle first day to that cycle's due date
    final includeSameDay = _includeOnStatementDay(
      account.statementDayInclusion,
    );
    final newCycleFirstDay = includeSameDay
        ? stmtDt.add(const Duration(days: 1))
        : stmtDt;
    final nextCycleStmt = statementDateForSpend(
      newCycleFirstDay,
      stmtDay,
      inclusion: account.statementDayInclusion,
    );
    final nextCycleDue = computeDueDate(
      nextCycleStmt,
      ruleType: account.dueDayRuleType!,
      ruleValue: account.dueDayRuleValue!,
    );
    final maxInterestFree = nextCycleDue.difference(newCycleFirstDay).inDays;

    // Check first-cycle split baseline (§8.1):
    // - If baselineStatementDate is set and equals current stmtDateStr -> in baseline cycle.
    // - If baselineStatementDate is null and debtBaselineState == 'pending_split', the account
    //   remains pending split until the FIRST statement date on/after openingEffectiveDate passes
    //   (i.e. whenever stmtDateStr <= firstStatementOnOrAfter(openingEffectiveDate)).
    final bool inBaselineCycle;
    if (account.baselineStatementDate != null) {
      inBaselineCycle = account.baselineStatementDate == stmtDateStr;
    } else if (account.debtBaselineState == 'pending_split' &&
        account.openingEffectiveDate != null) {
      final openDt = _parseDate(account.openingEffectiveDate!);
      final thisMonthOpenStmt = _clampDay(openDt.year, openDt.month, stmtDay);
      final firstStmtAfterOpen = thisMonthOpenStmt.isAfter(openDt)
          ? thisMonthOpenStmt
          : _addMonths(thisMonthOpenStmt, 1, stmtDay);
      inBaselineCycle = stmtDt.isBefore(firstStmtAfterOpen);
    } else {
      inBaselineCycle = false;
    }

    if (inBaselineCycle && account.debtBaselineState == 'pending_split') {
      return CreditCardDerivedMetrics(
        accountId: account.id,
        signedBalanceCent: signedBalance,
        currentDebtCent: currentDebt,
        overpaymentCent: overpayment,
        creditLimitCent: limit,
        availableCreditCent: available,
        usageRatio: usageRatio,
        isOverLimit: isOverLimit,
        hasCycleConfig: true,
        isPendingSplit: true,
        statementDate: stmtDateStr,
        dueDate: dueDateStr,
        statementDueCent: null,
        cashRepaidCent: 0,
        incomeOffsetCent: 0,
        adjReducedCent: 0,
        remainingDueCent: null,
        daysUntilDue: dueDt.difference(asOf).inDays,
        overdueDays: 0,
        interestFreeDaysToday: interestFreeToday,
        maxInterestFreeDays: maxInterestFree,
      );
    }

    final replayItems = <_ReplayItem>[];
    final effectiveStart = account.openingEffectiveDate;

    for (final tx in transactions) {
      if (tx.deletedAt != null || tx.authorDetached || tx.accountMasked) {
        continue;
      }
      if (tx.bizDate.compareTo(asOfDate) > 0) continue;
      if (effectiveStart != null && tx.bizDate.compareTo(effectiveStart) < 0) {
        continue;
      }

      final evTime = (tx.bizTime != null && tx.bizTime!.isNotEmpty)
          ? '${tx.bizTime}:00'
          : '00:00:00';

      if (tx.type == 'transfer' && tx.toAccountId == account.id) {
        replayItems.add(
          _ReplayItem(
            effectiveDate: tx.bizDate,
            eventTime: evTime,
            createdAt: tx.createdAt,
            id: tx.id,
            kind: 'cash_repay',
            deltaCent: tx.amountCent,
          ),
        );
      } else if (tx.type == 'refund' && tx.accountId == account.id) {
        replayItems.add(
          _ReplayItem(
            effectiveDate: tx.bizDate,
            eventTime: evTime,
            createdAt: tx.createdAt,
            id: tx.id,
            kind: 'cash_repay',
            deltaCent: tx.amountCent,
          ),
        );
      } else if (tx.type == 'income' && tx.accountId == account.id) {
        replayItems.add(
          _ReplayItem(
            effectiveDate: tx.bizDate,
            eventTime: evTime,
            createdAt: tx.createdAt,
            id: tx.id,
            kind: 'income',
            deltaCent: tx.amountCent,
          ),
        );
      } else if ((tx.type == 'expense' || tx.type == 'transfer') &&
          tx.accountId == account.id) {
        replayItems.add(
          _ReplayItem(
            effectiveDate: tx.bizDate,
            eventTime: evTime,
            createdAt: tx.createdAt,
            id: tx.id,
            kind: 'other',
            deltaCent: -tx.amountCent,
          ),
        );
      }
    }

    for (final adj in adjustments) {
      if (adj.deletedAt != null || adj.accountId != account.id) continue;
      if (adj.effectiveDate.compareTo(asOfDate) > 0) continue;
      if (effectiveStart != null &&
          adj.effectiveDate.compareTo(effectiveStart) < 0) {
        continue;
      }

      final evTime = _adjustmentEventTime(adj.effectiveDate, adj.createdAt);
      replayItems.add(
        _ReplayItem(
          effectiveDate: adj.effectiveDate,
          eventTime: evTime,
          createdAt: adj.createdAt,
          id: adj.id,
          kind: adj.deltaCent > 0 ? 'adj_reduce' : 'other',
          deltaCent: adj.deltaCent,
        ),
      );
    }

    replayItems.sort((a, b) {
      final d = a.effectiveDate.compareTo(b.effectiveDate);
      if (d != 0) return d;
      final t = a.eventTime.compareTo(b.eventTime);
      if (t != 0) return t;
      final c = _compareCreatedAt(a.createdAt, b.createdAt);
      if (c != 0) return c;
      return a.id.compareTo(b.id);
    });

    // A confirmed split changes the billed portion, never the running account balance.
    // Replay statements from the same chronological stream, including late repayments.
    ({int due, int remaining, int paid, int income, int adjusted}) replay(
      DateTime statement,
    ) {
      if (effectiveStart != null && asOfDate.compareTo(effectiveStart) < 0) {
        return (due: 0, remaining: 0, paid: 0, income: 0, adjusted: 0);
      }
      final date = _fmtDate(statement);
      final cutoff = includeSameDay
          ? date
          : _fmtDate(statement.subtract(const Duration(days: 1)));
      final previousDue = computeDueDate(
        _previousStatementDate(statement, stmtDay),
        ruleType: account.dueDayRuleType!,
        ruleValue: account.dueDayRuleValue!,
      );
      bool isClosingPayment(_ReplayItem event) =>
          !includeSameDay &&
          previousDue == statement &&
          event.effectiveDate == date &&
          event.kind == 'cash_repay';
      final closingPayments = replayItems
          .where(isClosingPayment)
          .fold<int>(0, (sum, ev) => sum + ev.deltaCent);
      final cutoffBeforeOpening =
          effectiveStart != null && cutoff.compareTo(effectiveStart) < 0;
      final balanceAtStmt =
          AccountBalanceEngine.computeAccountBalanceAsOf(
            account: balAcc,
            transactions: balanceInputs,
            adjustments: adjInputs,
            asOfDate: cutoff,
          ) +
          closingPayments;
      final split =
          account.debtBaselineState == 'confirmed' &&
          account.baselineStatementDate == date &&
          account.openingBilledDebtCent != null;
      final billedBalance = split
          ? (cutoffBeforeOpening
                ? -account.openingBilledDebtCent! + closingPayments
                : balanceAtStmt -
                      account.openingBalanceCent -
                      account.openingBilledDebtCent!)
          : balanceAtStmt;
      final statementDue = billedBalance < 0 ? -billedBalance : 0;
      var runningBalance = cutoffBeforeOpening
          ? account.openingBalanceCent + closingPayments
          : balanceAtStmt;
      var rem = statementDue;
      var cashRepaid = 0;
      var incomeOffset = 0;
      var adjReduced = 0;

      for (final item in replayItems) {
        if (item.effectiveDate.compareTo(cutoff) <= 0 ||
            isClosingPayment(item)) {
          continue;
        }
        runningBalance += item.deltaCent;
        final debtAfter = runningBalance < 0 ? -runningBalance : 0;

        switch (item.kind) {
          case 'cash_repay':
            final d = rem < item.deltaCent ? rem : item.deltaCent;
            rem -= d;
            cashRepaid += d;
            if (rem > debtAfter) {
              adjReduced += rem - debtAfter;
              rem = debtAfter;
            }
          case 'income':
            if (rem > debtAfter) {
              incomeOffset += rem - debtAfter;
              rem = debtAfter;
            }
          case 'adj_reduce':
            if (rem > debtAfter) {
              adjReduced += rem - debtAfter;
              rem = debtAfter;
            }
          default:
            // New spending or debt-increasing adjustment never increases rem
            break;
        }
      }

      return (
        due: statementDue,
        remaining: rem,
        paid: cashRepaid,
        income: incomeOffset,
        adjusted: adjReduced,
      );
    }

    final current = replay(stmtDt);
    final daysUntilDue = dueDt.difference(asOf).inDays;
    var overdueDays = current.remaining > 0 && daysUntilDue < 0
        ? -daysUntilDue
        : 0;
    if (current.remaining > 0) {
      var probe = _previousStatementDate(stmtDt, stmtDay);
      for (var step = 0; step < 24; step++) {
        final probeStr = _fmtDate(probe);
        if (effectiveStart != null &&
            probeStr.compareTo(effectiveStart) < 0 &&
            account.baselineStatementDate != probeStr) {
          break;
        }
        final probeDue = computeDueDate(
          probe,
          ruleType: account.dueDayRuleType!,
          ruleValue: account.dueDayRuleValue!,
        );
        if (asOf.isAfter(probeDue) && replay(probe).remaining > 0) {
          final days = asOf.difference(probeDue).inDays;
          if (days > overdueDays) {
            overdueDays = days;
          }
          probe = _previousStatementDate(probe, stmtDay);
        } else {
          break;
        }
      }
    }

    return CreditCardDerivedMetrics(
      accountId: account.id,
      signedBalanceCent: signedBalance,
      currentDebtCent: currentDebt,
      overpaymentCent: overpayment,
      creditLimitCent: limit,
      availableCreditCent: available,
      usageRatio: usageRatio,
      isOverLimit: isOverLimit,
      hasCycleConfig: true,
      isPendingSplit: false,
      statementDate: stmtDateStr,
      dueDate: dueDateStr,
      statementDueCent: current.due,
      cashRepaidCent: current.paid,
      incomeOffsetCent: current.income,
      adjReducedCent: current.adjusted,
      remainingDueCent: current.remaining,
      daysUntilDue: daysUntilDue,
      overdueDays: overdueDays,
      interestFreeDaysToday: interestFreeToday,
      maxInterestFreeDays: maxInterestFree,
    );
  }

  static DateTime _previousStatementDate(DateTime currentStmtDt, int stmtDay) {
    final prevYear = currentStmtDt.month == 1
        ? currentStmtDt.year - 1
        : currentStmtDt.year;
    final prevMonth = currentStmtDt.month == 1 ? 12 : currentStmtDt.month - 1;
    final lastDay = DateTime.utc(prevYear, prevMonth + 1, 0).day;
    return DateTime.utc(
      prevYear,
      prevMonth,
      stmtDay > lastDay ? lastDay : stmtDay,
    );
  }

  /// Ranks all active credit cards with statement cycles by longest interest-free days today.
  /// Tie-breaker per §8.1: credit limit DESC, then account name ASC.
  static List<InterestFreeRankingItem> rankInterestFreeToday({
    required List<CreditCardAccountInput> accounts,
    required String asOfDate,
  }) {
    final asOf = _parseDate(asOfDate);
    final items = <InterestFreeRankingItem>[];

    for (final acc in accounts) {
      if (acc.deletedAt != null || acc.archivedAt != null) continue;
      if (!acc.hasCycleConfig) continue;

      final stmtDay = acc.statementDay!;
      final spendStmt = statementDateForSpend(
        asOf,
        stmtDay,
        inclusion: acc.statementDayInclusion,
      );
      final spendDue = computeDueDate(
        spendStmt,
        ruleType: acc.dueDayRuleType!,
        ruleValue: acc.dueDayRuleValue!,
      );
      final daysToday = spendDue.difference(asOf).inDays;

      final includeSameDay = _includeOnStatementDay(acc.statementDayInclusion);
      final stmtDt = latestStatementDateOnOrBefore(
        asOf,
        stmtDay,
        inclusion: acc.statementDayInclusion,
      );
      final firstDay = includeSameDay
          ? stmtDt.add(const Duration(days: 1))
          : stmtDt;
      final nextStmt = statementDateForSpend(
        firstDay,
        stmtDay,
        inclusion: acc.statementDayInclusion,
      );
      final nextDue = computeDueDate(
        nextStmt,
        ruleType: acc.dueDayRuleType!,
        ruleValue: acc.dueDayRuleValue!,
      );
      final maxDays = nextDue.difference(firstDay).inDays;

      items.add(
        InterestFreeRankingItem(
          accountId: acc.id,
          accountName: acc.name,
          iconKey: acc.iconKey,
          interestFreeDaysToday: daysToday,
          maxInterestFreeDays: maxDays,
          creditLimitCent: acc.creditLimitCent,
          statementDay: stmtDay,
          dueDate: _fmtDate(spendDue),
        ),
      );
    }

    items.sort((a, b) {
      final d = b.interestFreeDaysToday.compareTo(a.interestFreeDaysToday);
      if (d != 0) return d;
      final limitA = a.creditLimitCent ?? -1;
      final limitB = b.creditLimitCent ?? -1;
      final l = limitB.compareTo(limitA);
      if (l != 0) return l;
      return a.accountName.compareTo(b.accountName);
    });

    return items;
  }

  static int _compareCreatedAt(String a, String b) {
    final pa = DateTime.tryParse(a);
    final pb = DateTime.tryParse(b);
    if (pa != null && pb != null) {
      return pa.toUtc().compareTo(pb.toUtc());
    }
    return a.compareTo(b);
  }

  static String _adjustmentEventTime(String effectiveDate, String createdAt) {
    // Convert createdAt to Asia/Shanghai (+08:00)
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return '23:59:59';
    final shanghai = parsed.toUtc().add(const Duration(hours: 8));
    final createdLocalDate = _fmtDate(shanghai);
    if (effectiveDate == createdLocalDate) {
      final hh = shanghai.hour.toString().padLeft(2, '0');
      final mm = shanghai.minute.toString().padLeft(2, '0');
      final ss = shanghai.second.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '23:59:59';
  }
}
