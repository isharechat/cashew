import '../storage/cashew_database.dart';
import 'account_balance_engine.dart';
import 'money_format.dart';

enum SearchTimePreset {
  all('all', '全部'),
  thisMonth('this_month', '本月'),
  lastMonth('last_month', '上月'),
  thisYear('this_year', '今年'),
  lastYear('last_year', '去年'),
  custom('custom', '自定义');

  const SearchTimePreset(this.key, this.label);
  final String key;
  final String label;
}

enum SearchBillType {
  all('all', '全部'),
  expense('expense', '支出'),
  income('income', '收入'),
  transfer('transfer', '转账'),
  refund('refund', '退款');

  const SearchBillType(this.key, this.label);
  final String key;
  final String label;
}

class BillSearchFilter {
  const BillSearchFilter({
    this.keyword = '',
    this.timePreset = SearchTimePreset.all,
    this.customStartDate,
    this.customEndDate,
    this.ledgerIds = const {},
    this.includePersonalRecords = false,
    this.accountIds = const {},
    this.categoryIds = const {},
    this.minAmountCent,
    this.maxAmountCent,
    this.billType = SearchBillType.all,
  });

  final String keyword;
  final SearchTimePreset timePreset;
  final String? customStartDate; // YYYY-MM-DD
  final String? customEndDate; // YYYY-MM-DD
  final Set<String> ledgerIds;
  final bool includePersonalRecords;
  final Set<String> accountIds;
  final Set<String> categoryIds;
  final int? minAmountCent;
  final int? maxAmountCent;
  final SearchBillType billType;

  bool get hasAdvancedFilter =>
      accountIds.isNotEmpty ||
      categoryIds.isNotEmpty ||
      minAmountCent != null ||
      maxAmountCent != null ||
      billType != SearchBillType.all;

  BillSearchFilter copyWith({
    String? keyword,
    SearchTimePreset? timePreset,
    String? Function()? customStartDate,
    String? Function()? customEndDate,
    Set<String>? ledgerIds,
    bool? includePersonalRecords,
    Set<String>? accountIds,
    Set<String>? categoryIds,
    int? Function()? minAmountCent,
    int? Function()? maxAmountCent,
    SearchBillType? billType,
  }) {
    return BillSearchFilter(
      keyword: keyword ?? this.keyword,
      timePreset: timePreset ?? this.timePreset,
      customStartDate: customStartDate != null
          ? customStartDate()
          : this.customStartDate,
      customEndDate: customEndDate != null
          ? customEndDate()
          : this.customEndDate,
      ledgerIds: ledgerIds ?? this.ledgerIds,
      includePersonalRecords:
          includePersonalRecords ?? this.includePersonalRecords,
      accountIds: accountIds ?? this.accountIds,
      categoryIds: categoryIds ?? this.categoryIds,
      minAmountCent: minAmountCent != null
          ? minAmountCent()
          : this.minAmountCent,
      maxAmountCent: maxAmountCent != null
          ? maxAmountCent()
          : this.maxAmountCent,
      billType: billType ?? this.billType,
    );
  }
}

class SearchMonthGroup {
  const SearchMonthGroup({
    required this.yearMonthLabel, // YYYY/MM
    required this.incomeCent,
    required this.expenseCent,
    required this.transactions,
  });

  final String yearMonthLabel;
  final int incomeCent;
  final int expenseCent;
  final List<LocalTransaction> transactions;
}

/// Offline multi-dimensional bill search engine (`docs/design.md` §11).
abstract final class BillSearchEngine {
  static List<SearchMonthGroup> search({
    required List<LocalTransaction> allTransactions,
    required List<LocalCategory> allCategories,
    required BillSearchFilter filter,
    required String todayBizDate,
  }) {
    if (filter.ledgerIds.isEmpty && !filter.includePersonalRecords) {
      return const [];
    }
    // Transfer + specific category AND filter always returns empty per §11
    if (filter.billType == SearchBillType.transfer &&
        filter.categoryIds.isNotEmpty) {
      return const [];
    }

    late final categoryById = {for (final c in allCategories) c.id: c};
    late final knownCategoryLedgerIds = {
      for (final c in allCategories) c.ledgerId,
    };
    late final txById = {for (final t in allTransactions) t.id: t};

    // Expand selected root categories to include all their child categories,
    // and collect (ledgerId, categoryName) pairs so archived `detachedCategoryName`
    // only matches snapshots originating from the same ledger (§11).
    final expandedCategoryIds = <String>{...filter.categoryIds};
    final selectedScopedCategoryKeys = <String>{};
    final selectedCategoryNames = <String>{};
    if (filter.categoryIds.isNotEmpty) {
      for (final c in allCategories) {
        if (filter.categoryIds.contains(c.id)) {
          selectedCategoryNames.add(c.name);
          selectedScopedCategoryKeys.add('${c.ledgerId}|${c.name}');
        }
        if (c.parentId != null && filter.categoryIds.contains(c.parentId)) {
          expandedCategoryIds.add(c.id);
          selectedCategoryNames.add(c.name);
          selectedScopedCategoryKeys.add('${c.ledgerId}|${c.name}');
        }
      }
    }

    final (startDate, endDate) = _resolveDateRange(filter, todayBizDate);
    // Reject reversed custom range cleanly with empty result
    if (startDate != null &&
        endDate != null &&
        startDate.compareTo(endDate) > 0) {
      return const [];
    }
    if (filter.minAmountCent != null &&
        filter.maxAmountCent != null &&
        filter.minAmountCent! > filter.maxAmountCent!) {
      return const [];
    }
    final kw = filter.keyword.trim().toLowerCase();

    final rawMatches = <LocalTransaction>[];
    for (final tx in allTransactions) {
      if (tx.deletedAt != null) continue;

      // 1. Ledger + Personal Records scope filter (§11):
      final isPersonalUnlinked =
          tx.scope == 'user' &&
          (tx.ledgerId == null || tx.originTransactionId != null);
      if (isPersonalUnlinked) {
        if (!filter.includePersonalRecords) continue;
      } else {
        if (filter.ledgerIds.isEmpty) {
          continue;
        } else if (tx.ledgerId == null ||
            !filter.ledgerIds.contains(tx.ledgerId)) {
          continue;
        }
      }

      // 2. Date range filter
      if (startDate != null && tx.bizDate.compareTo(startDate) < 0) continue;
      if (endDate != null && tx.bizDate.compareTo(endDate) > 0) continue;

      // 3. Bill type filter
      if (filter.billType != SearchBillType.all &&
          tx.type != filter.billType.key) {
        continue;
      }

      // 4. Amount range filter
      if (filter.minAmountCent != null &&
          tx.amountCent < filter.minAmountCent!) {
        continue;
      }
      if (filter.maxAmountCent != null &&
          tx.amountCent > filter.maxAmountCent!) {
        continue;
      }

      // 5. Account filter (matches accountId or toAccountId)
      if (filter.accountIds.isNotEmpty) {
        final hitFrom =
            tx.accountId != null && filter.accountIds.contains(tx.accountId);
        final hitTo =
            tx.toAccountId != null &&
            filter.accountIds.contains(tx.toAccountId);
        if (!hitFrom && !hitTo) continue;
      }

      // 6. Category filter (refund inherits original expense's category; detached archive matches scoped detachedCategoryName)
      late final effectiveCategoryId =
          tx.type == 'refund' && tx.originalTransactionId != null
          ? txById[tx.originalTransactionId]?.categoryId
          : tx.categoryId;
      if (expandedCategoryIds.isNotEmpty) {
        if (tx.type == 'transfer') continue;
        final hitId =
            effectiveCategoryId != null &&
            expandedCategoryIds.contains(effectiveCategoryId);
        final hitDetached =
            tx.detachedCategoryName != null &&
            (tx.originLedgerId != null &&
                    knownCategoryLedgerIds.contains(tx.originLedgerId)
                ? selectedScopedCategoryKeys.contains(
                    '${tx.originLedgerId}|${tx.detachedCategoryName}',
                  )
                : selectedCategoryNames.contains(tx.detachedCategoryName));
        if (!hitId && !hitDetached) continue;
      }

      // 7. Keyword fuzzy match (category name, parent name, detachedCategoryName, note, amount)
      if (kw.isNotEmpty) {
        final cat = effectiveCategoryId != null
            ? categoryById[effectiveCategoryId]
            : null;
        final parentCat = cat?.parentId != null
            ? categoryById[cat!.parentId!]
            : null;
        final amtPlain = CashewMoneyFormat.formatCents(
          tx.amountCent,
          includeCurrencySymbol: false,
          useGrouping: false,
        );
        final amtGrouped = CashewMoneyFormat.formatCents(
          tx.amountCent,
          includeCurrencySymbol: true,
          useGrouping: true,
        );
        final hay = [
          cat?.name ?? '',
          parentCat?.name ?? '',
          tx.detachedCategoryName ?? '',
          tx.note ?? '',
          amtPlain,
          amtGrouped,
          tx.type == 'refund' ? '退款' : '',
          tx.type == 'transfer' ? '转账' : '',
        ].join(' ').toLowerCase();
        if (!hay.contains(kw)) continue;
      }

      rawMatches.add(tx);
    }

    // Rejoin deduplication (§11): if both Form 4 (personal archive with origin_ledger_id &
    // origin_transaction_id) and Form 2 (author_detached in ledger) are present, keep Form 4 only!
    final archivedOriginKeys = <String>{};
    for (final tx in rawMatches) {
      if (tx.scope == 'user' &&
          tx.originLedgerId != null &&
          tx.originTransactionId != null) {
        archivedOriginKeys.add(
          '${tx.originLedgerId}:${tx.originTransactionId}',
        );
      }
    }

    if (archivedOriginKeys.isNotEmpty) {
      rawMatches.removeWhere(
        (tx) =>
            tx.scope == 'ledger' &&
            tx.authorDetached &&
            tx.ledgerId != null &&
            archivedOriginKeys.contains('${tx.ledgerId}:${tx.id}'),
      );
    }

    // Sort newest first: (biz_date DESC, biz_time DESC NULLS LAST, created_at DESC, id DESC)
    rawMatches.sort((a, b) {
      final d = b.bizDate.compareTo(a.bizDate);
      if (d != 0) return d;
      final tA = a.bizTime ?? '';
      final tB = b.bizTime ?? '';
      final t = tB.compareTo(tA);
      if (t != 0) return t;
      final pa = DateTime.tryParse(a.createdAt);
      final pb = DateTime.tryParse(b.createdAt);
      final c = (pa != null && pb != null)
          ? pb.toUtc().compareTo(pa.toUtc())
          : b.createdAt.compareTo(a.createdAt);
      if (c != 0) return c;
      return b.id.compareTo(a.id);
    });

    // Group by YYYY/MM
    final map = <String, List<LocalTransaction>>{};
    for (final tx in rawMatches) {
      final ym = tx.bizDate.length >= 7
          ? '${tx.bizDate.substring(0, 4)}/${tx.bizDate.substring(5, 7)}'
          : tx.bizDate;
      map.putIfAbsent(ym, () => []).add(tx);
    }

    final groups = <SearchMonthGroup>[];
    for (final entry in map.entries) {
      var inc = BigInt.zero;
      var exp = BigInt.zero;
      for (final tx in entry.value) {
        switch (tx.type) {
          case 'income':
            inc += BigInt.from(tx.amountCent);
          case 'expense':
            exp += BigInt.from(tx.amountCent);
          case 'refund':
            exp -= BigInt.from(tx.amountCent);
          case 'transfer':
            break;
        }
      }
      groups.add(
        SearchMonthGroup(
          yearMonthLabel: entry.key,
          incomeCent: AccountBalanceOverflow.checkedCents(inc),
          expenseCent: AccountBalanceOverflow.checkedCents(exp),
          transactions: entry.value,
        ),
      );
    }

    return groups;
  }

  static (String?, String?) _resolveDateRange(
    BillSearchFilter filter,
    String todayBizDate,
  ) {
    final parts = todayBizDate.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);

    String fmt(int yr, int mo, int dy) =>
        '${yr.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${dy.toString().padLeft(2, '0')}';

    switch (filter.timePreset) {
      case SearchTimePreset.all:
        return (null, null);
      case SearchTimePreset.thisMonth:
        final lastDay = DateTime.utc(y, m + 1, 0).day;
        return (fmt(y, m, 1), fmt(y, m, lastDay));
      case SearchTimePreset.lastMonth:
        final prevY = m == 1 ? y - 1 : y;
        final prevM = m == 1 ? 12 : m - 1;
        final lastDay = DateTime.utc(prevY, prevM + 1, 0).day;
        return (fmt(prevY, prevM, 1), fmt(prevY, prevM, lastDay));
      case SearchTimePreset.thisYear:
        return (fmt(y, 1, 1), fmt(y, 12, 31));
      case SearchTimePreset.lastYear:
        return (fmt(y - 1, 1, 1), fmt(y - 1, 12, 31));
      case SearchTimePreset.custom:
        return (filter.customStartDate, filter.customEndDate);
    }
  }
}
