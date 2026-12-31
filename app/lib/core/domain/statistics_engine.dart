import '../storage/cashew_database.dart';
import 'account_balance_engine.dart';

enum StatisticsPeriodMode {
  month('month', '月'),
  year('year', '年');

  const StatisticsPeriodMode(this.key, this.label);
  final String key;
  final String label;
}

enum StatisticsDatePreset {
  all('all', '全部'),
  thisMonth('this_month', '本月'),
  lastMonth('last_month', '上月'),
  thisYear('this_year', '今年'),
  lastYear('last_year', '去年'),
  recentTwoYears('recent_two_years', '近两年'),
  custom('custom', '自定义');

  const StatisticsDatePreset(this.key, this.label);
  final String key;
  final String label;
}

enum TrendSeriesMode {
  expense('expense', '支出'),
  income('income', '收入'),
  balance('balance', '结余'),
  all('all', '全部');

  const TrendSeriesMode(this.key, this.label);
  final String key;
  final String label;
}

class CategoryStatSubItem {
  const CategoryStatSubItem({
    required this.categoryId,
    required this.name,
    required this.icon,
    required this.amountCent,
    required this.isDirectToRoot,
    required this.transactions,
  });

  final String? categoryId;
  final String name;
  final String icon;
  final int amountCent;
  final bool isDirectToRoot;
  final List<LocalTransaction> transactions;
}

class CategoryStatItem {
  const CategoryStatItem({
    required this.rootCategoryId,
    required this.name,
    required this.icon,
    required this.netAmountCent,
    required this.ratio, // 0.0..1.0 against positive total
    required this.subItems,
    required this.transactions,
  });

  final String rootCategoryId;
  final String name;
  final String icon;
  final int netAmountCent;
  final double ratio;
  final List<CategoryStatSubItem> subItems;
  final List<LocalTransaction> transactions;
}

class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.yearMonth, // YYYY-MM
    required this.shortLabel, // '7月'
    required this.incomeCent,
    required this.expenseCent,
    required this.balanceCent,
  });

  final String yearMonth;
  final String shortLabel;
  final int incomeCent;
  final int expenseCent;
  final int balanceCent;
}

class StatisticsReport {
  const StatisticsReport({
    required this.totalExpenseCent,
    required this.totalIncomeCent,
    required this.positiveTotalCent,
    required this.positiveCategories,
    required this.negativeCategories,
    required this.trendPoints,
    this.refundIncomeCent = 0,
  });

  final int totalExpenseCent;
  final int totalIncomeCent;
  final int positiveTotalCent;
  final List<CategoryStatItem> positiveCategories;
  final List<CategoryStatItem> negativeCategories;
  final List<MonthlyTrendPoint> trendPoints;
  final int refundIncomeCent;
}

/// Offline local statistics engine (`docs/design.md` §12).
abstract final class StatisticsEngine {
  static StatisticsReport compute({
    required List<LocalTransaction> allTransactions,
    required List<LocalCategory> allCategories,
    required StatisticsPeriodMode periodMode,
    required int year,
    required int month,
    required String kind, // 'expense' | 'income'
    Set<String> ledgerIds = const {},
    Set<String> accountIds = const {},
    Set<String> categoryIds = const {},
    bool isAllRange = false,
    String? startDate, // YYYY-MM-DD inclusive
    String? endDate, // YYYY-MM-DD inclusive
  }) {
    final categoryById = {for (final c in allCategories) c.id: c};
    final txById = {for (final t in allTransactions) t.id: t};

    // Rejoin deduplication: if both Form 4 (personal archive with originLedgerId &
    // originTransactionId) and Form 2 (authorDetached in ledger) are present, skip Form 2
    // when ledgerIds is empty (all-scope personal statistics).
    final archivedOriginKeys = <String>{};
    if (ledgerIds.isEmpty) {
      for (final tx in allTransactions) {
        if (tx.deletedAt == null &&
            tx.scope == 'user' &&
            tx.originLedgerId != null &&
            tx.originTransactionId != null) {
          archivedOriginKeys.add(
            '${tx.originLedgerId}:${tx.originTransactionId}',
          );
        }
      }
    }

    bool isIncludedForm4(LocalTransaction tx) =>
        ledgerIds.isEmpty &&
        tx.scope == 'user' &&
        tx.originTransactionId != null &&
        tx.type != 'transfer';

    bool isDuplicateForm2(LocalTransaction tx) =>
        archivedOriginKeys.isNotEmpty &&
        tx.scope == 'ledger' &&
        tx.authorDetached &&
        tx.ledgerId != null &&
        archivedOriginKeys.contains('${tx.ledgerId}:${tx.id}');

    // Qianji mode: fold all active refunds onto their original expense by ID,
    // regardless of the refund's own biz_date.
    final refundedByOriginalId = <String, BigInt>{};
    final refundsByOriginalId = <String, List<LocalTransaction>>{};
    for (final tx in allTransactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger' && !isIncludedForm4(tx)) continue;
      if (isDuplicateForm2(tx)) continue;
      if (tx.type == 'refund' && tx.originalTransactionId != null) {
        refundedByOriginalId[tx.originalTransactionId!] =
            (refundedByOriginalId[tx.originalTransactionId!] ?? BigInt.zero) +
            BigInt.from(tx.amountCent);
        refundsByOriginalId
            .putIfAbsent(tx.originalTransactionId!, () => [])
            .add(tx);
      }
    }

    // Expand selected root categories to include all their child categories.
    final expandedCategoryIds = <String>{...categoryIds};
    if (categoryIds.isNotEmpty) {
      for (final c in allCategories) {
        if (c.parentId != null && categoryIds.contains(c.parentId)) {
          expandedCategoryIds.add(c.id);
        }
      }
    }

    String? effectiveCategoryId(LocalTransaction tx) {
      if (tx.type == 'refund') {
        return tx.originalTransactionId != null
            ? txById[tx.originalTransactionId!]?.categoryId
            : null;
      }
      return tx.categoryId;
    }

    bool matchesScope(LocalTransaction tx) {
      if (tx.deletedAt != null) return false;
      if (isDuplicateForm2(tx)) return false;
      final isForm4 = isIncludedForm4(tx);
      if (tx.scope != 'ledger' && !isForm4) return false;
      if (ledgerIds.isNotEmpty &&
          (tx.ledgerId == null || !ledgerIds.contains(tx.ledgerId))) {
        return false;
      }
      if (accountIds.isNotEmpty &&
          (tx.accountId == null || !accountIds.contains(tx.accountId))) {
        return false;
      }
      return true;
    }

    bool matchesCategoryFilter(LocalTransaction tx) {
      if (expandedCategoryIds.isEmpty) return true;
      if (tx.type == 'transfer') return false;
      final catId = effectiveCategoryId(tx);
      return catId != null && expandedCategoryIds.contains(catId);
    }

    final hasCustomBounds = startDate != null || endDate != null;
    final reversedRange =
        startDate != null &&
        endDate != null &&
        startDate.compareTo(endDate) > 0;
    final periodPrefix = periodMode == StatisticsPeriodMode.month
        ? '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-'
        : '${year.toString().padLeft(4, '0')}-';

    bool matchesPeriod(LocalTransaction tx) {
      if (reversedRange) return false;
      if (hasCustomBounds) {
        if (startDate != null && tx.bizDate.compareTo(startDate) < 0) {
          return false;
        }
        if (endDate != null && tx.bizDate.compareTo(endDate) > 0) {
          return false;
        }
        return true;
      }
      if (isAllRange) return true;
      return tx.bizDate.startsWith(periodPrefix);
    }

    var totalExpense = BigInt.zero;
    var totalIncome = BigInt.zero;
    var refundIncome = BigInt.zero;

    // rootId -> { subKey -> (amount, list) }
    final rootTotals = <String, BigInt>{};
    final rootTxns = <String, List<LocalTransaction>>{};
    final rootSubTotals = <String, Map<String, BigInt>>{};
    final rootSubTxns = <String, Map<String, List<LocalTransaction>>>{};

    final matchedYearMonths = <String>{};

    for (final tx in allTransactions) {
      if (!matchesScope(tx)) continue;
      if (!matchesCategoryFilter(tx)) continue;
      if (!matchesPeriod(tx)) continue;
      if (tx.type == 'refund') {
        // Standalone Form 4 refund archive (whose original expense is not present locally)
        if (isIncludedForm4(tx) &&
            (tx.originalTransactionId == null ||
                !txById.containsKey(tx.originalTransactionId))) {
          if (tx.bizDate.length >= 7) {
            matchedYearMonths.add(tx.bizDate.substring(0, 7));
          }
          final amt = BigInt.from(tx.amountCent);
          refundIncome += amt;
          totalIncome += amt;
        }
        continue;
      }

      if (tx.bizDate.length >= 7) {
        matchedYearMonths.add(tx.bizDate.substring(0, 7));
      }

      if (tx.type == 'income') {
        final amt = BigInt.from(tx.amountCent);
        totalIncome += amt;
        if (kind == 'income') {
          _accumulateCategory(
            effectiveCatId: tx.categoryId,
            delta: amt,
            tx: tx,
            linkedRefunds: const [],
            categoryById: categoryById,
            rootTotals: rootTotals,
            rootTxns: rootTxns,
            rootSubTotals: rootSubTotals,
            rootSubTxns: rootSubTxns,
          );
        }
      } else if (tx.type == 'expense') {
        final netCent =
            BigInt.from(tx.amountCent) -
            (refundedByOriginalId[tx.id] ?? BigInt.zero);
        if (netCent > BigInt.zero) {
          totalExpense += netCent;
          if (kind == 'expense') {
            _accumulateCategory(
              effectiveCatId: tx.categoryId,
              delta: netCent,
              tx: tx,
              linkedRefunds: refundsByOriginalId[tx.id] ?? const [],
              categoryById: categoryById,
              rootTotals: rootTotals,
              rootTxns: rootTxns,
              rootSubTotals: rootSubTotals,
              rootSubTxns: rootSubTxns,
            );
          }
        } else if (netCent < BigInt.zero) {
          final surplus = -netCent;
          refundIncome += surplus;
          totalIncome += surplus;
        }
      }
    }

    var positiveTotal = BigInt.zero;
    for (final v in rootTotals.values) {
      if (v > BigInt.zero) positiveTotal += v;
    }
    final positiveTotalInt = AccountBalanceOverflow.checkedCents(positiveTotal);

    final positiveItems = <CategoryStatItem>[];
    final negativeItems = <CategoryStatItem>[];

    for (final entry in rootTotals.entries) {
      final rootId = entry.key;
      final netBig = entry.value;
      if (netBig == BigInt.zero) continue;
      final net = AccountBalanceOverflow.checkedCents(netBig);
      final rootCat = categoryById[rootId];
      final name = rootCat?.name ?? '其他';
      final icon = rootCat?.icon ?? 'other';

      final subMap = rootSubTotals[rootId] ?? const {};
      final subTxMap = rootSubTxns[rootId] ?? const {};
      final subItems = <CategoryStatSubItem>[];
      for (final subEntry in subMap.entries) {
        final subKey = subEntry.key;
        final isDirect = subKey == '__direct__';
        final subCat = isDirect ? null : categoryById[subKey];
        subItems.add(
          CategoryStatSubItem(
            categoryId: isDirect ? null : subKey,
            name: isDirect ? '直接记入' : (subCat?.name ?? '其他'),
            icon: isDirect ? icon : (subCat?.icon ?? icon),
            amountCent: AccountBalanceOverflow.checkedCents(subEntry.value),
            isDirectToRoot: isDirect,
            transactions: subTxMap[subKey] ?? const [],
          ),
        );
      }
      subItems.sort((a, b) => b.amountCent.compareTo(a.amountCent));

      final item = CategoryStatItem(
        rootCategoryId: rootId,
        name: name,
        icon: icon,
        netAmountCent: net,
        ratio: (net > 0 && positiveTotalInt > 0)
            ? net / positiveTotalInt
            : 0.0,
        subItems: subItems,
        transactions: rootTxns[rootId] ?? const [],
      );
      if (net > 0) {
        positiveItems.add(item);
      } else {
        negativeItems.add(item);
      }
    }

    positiveItems.sort((a, b) => b.netAmountCent.compareTo(a.netAmountCent));
    negativeItems.sort((a, b) => a.netAmountCent.compareTo(b.netAmountCent));

    final trendMonths = _resolveTrendMonths(
      periodMode: periodMode,
      year: year,
      month: month,
      isAllRange: isAllRange,
      startDate: startDate,
      endDate: endDate,
      reversedRange: reversedRange,
      matchedYearMonths: matchedYearMonths,
    );

    final monthIncome = <String, BigInt>{};
    final monthExpense = <String, BigInt>{};
    final targetYmSet = {
      for (final (y, m) in trendMonths)
        '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}',
    };

    for (final tx in allTransactions) {
      if (!matchesScope(tx)) continue;
      if (!matchesCategoryFilter(tx)) continue;
      if (tx.bizDate.length < 7) continue;
      if (reversedRange) continue;
      if (hasCustomBounds) {
        if (startDate != null && tx.bizDate.compareTo(startDate) < 0) continue;
        if (endDate != null && tx.bizDate.compareTo(endDate) > 0) continue;
      }
      final ym = tx.bizDate.substring(0, 7);
      if (!targetYmSet.contains(ym)) continue;
      if (tx.type == 'income') {
        monthIncome[ym] =
            (monthIncome[ym] ?? BigInt.zero) + BigInt.from(tx.amountCent);
      } else if (tx.type == 'expense') {
        final netCent =
            BigInt.from(tx.amountCent) -
            (refundedByOriginalId[tx.id] ?? BigInt.zero);
        if (netCent > BigInt.zero) {
          monthExpense[ym] = (monthExpense[ym] ?? BigInt.zero) + netCent;
        } else if (netCent < BigInt.zero) {
          monthIncome[ym] = (monthIncome[ym] ?? BigInt.zero) + (-netCent);
        }
      } else if (tx.type == 'refund' &&
          isIncludedForm4(tx) &&
          (tx.originalTransactionId == null ||
              !txById.containsKey(tx.originalTransactionId))) {
        monthIncome[ym] =
            (monthIncome[ym] ?? BigInt.zero) + BigInt.from(tx.amountCent);
      }
    }

    final trendPoints = <MonthlyTrendPoint>[];
    for (final (y, m) in trendMonths) {
      final ym =
          '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}';
      final inc = monthIncome[ym] ?? BigInt.zero;
      final exp = monthExpense[ym] ?? BigInt.zero;
      trendPoints.add(
        MonthlyTrendPoint(
          yearMonth: ym,
          shortLabel: '$m月',
          incomeCent: AccountBalanceOverflow.checkedCents(inc),
          expenseCent: AccountBalanceOverflow.checkedCents(exp),
          balanceCent: AccountBalanceOverflow.checkedCents(inc - exp),
        ),
      );
    }

    return StatisticsReport(
      totalExpenseCent: AccountBalanceOverflow.checkedCents(totalExpense),
      totalIncomeCent: AccountBalanceOverflow.checkedCents(totalIncome),
      positiveTotalCent: positiveTotalInt,
      positiveCategories: positiveItems,
      negativeCategories: negativeItems,
      trendPoints: trendPoints,
      refundIncomeCent: AccountBalanceOverflow.checkedCents(refundIncome),
    );
  }

  static List<(int, int)> _resolveTrendMonths({
    required StatisticsPeriodMode periodMode,
    required int year,
    required int month,
    required bool isAllRange,
    required String? startDate,
    required String? endDate,
    required bool reversedRange,
    required Set<String> matchedYearMonths,
  }) {
    List<(int, int)> trailingMonths(int endY, int endM, int count) => [
      for (var i = count - 1; i >= 0; i--)
        (
          (endY * 12 + (endM - 1) - i) ~/ 12,
          ((endY * 12 + (endM - 1) - i) % 12) + 1,
        ),
    ];

    (int, int)? parseYm(String? iso) {
      if (iso == null || iso.length < 7) return null;
      final y = int.tryParse(iso.substring(0, 4));
      final m = int.tryParse(iso.substring(5, 7));
      if (y == null || m == null || m < 1 || m > 12) return null;
      return (y, m);
    }

    List<(int, int)> spanMonths((int, int) start, (int, int) end) {
      final startTotal = start.$1 * 12 + (start.$2 - 1);
      final endTotal = end.$1 * 12 + (end.$2 - 1);
      if (startTotal > endTotal) return const [];
      final clampedStart = (endTotal - startTotal + 1) > 12
          ? endTotal - 11
          : startTotal;
      return [
        for (var t = clampedStart; t <= endTotal; t++) (t ~/ 12, (t % 12) + 1),
      ];
    }

    if (reversedRange) return trailingMonths(year, month, 6);

    final startYm = parseYm(startDate);
    final endYm = parseYm(endDate);
    if (startYm != null && endYm != null) {
      return spanMonths(startYm, endYm);
    }
    if (endYm != null) {
      return trailingMonths(endYm.$1, endYm.$2, 6);
    }
    if (startYm != null) {
      final endCandidate = (year * 12 + month) >= (startYm.$1 * 12 + startYm.$2)
          ? (year, month)
          : startYm;
      return spanMonths(startYm, endCandidate);
    }
    if (isAllRange) {
      if (matchedYearMonths.isEmpty) {
        return trailingMonths(year, month, 6);
      }
      final sorted = matchedYearMonths.toList()..sort();
      final first = parseYm(sorted.first);
      final last = parseYm(sorted.last);
      if (first != null && last != null) {
        final span = spanMonths(first, last);
        return span.length < 6 ? trailingMonths(last.$1, last.$2, 6) : span;
      }
    }

    if (periodMode == StatisticsPeriodMode.month) {
      return trailingMonths(year, month, 6);
    }
    return [for (var m = 1; m <= 12; m++) (year, m)];
  }

  static void _accumulateCategory({
    required String? effectiveCatId,
    required BigInt delta,
    required LocalTransaction tx,
    required List<LocalTransaction> linkedRefunds,
    required Map<String, LocalCategory> categoryById,
    required Map<String, BigInt> rootTotals,
    required Map<String, List<LocalTransaction>> rootTxns,
    required Map<String, Map<String, BigInt>> rootSubTotals,
    required Map<String, Map<String, List<LocalTransaction>>> rootSubTxns,
  }) {
    final cat = effectiveCatId != null ? categoryById[effectiveCatId] : null;
    final rootId = cat?.parentId ?? cat?.id ?? '__uncategorized__';
    final subKey = (cat != null && cat.parentId != null)
        ? cat.id
        : '__direct__';

    rootTotals[rootId] = (rootTotals[rootId] ?? BigInt.zero) + delta;
    final rootList = rootTxns.putIfAbsent(rootId, () => []);
    rootList.add(tx);
    if (linkedRefunds.isNotEmpty) rootList.addAll(linkedRefunds);
    final subMap = rootSubTotals.putIfAbsent(rootId, () => {});
    subMap[subKey] = (subMap[subKey] ?? BigInt.zero) + delta;
    final subList = rootSubTxns
        .putIfAbsent(rootId, () => {})
        .putIfAbsent(subKey, () => []);
    subList.add(tx);
    if (linkedRefunds.isNotEmpty) subList.addAll(linkedRefunds);
  }
}
