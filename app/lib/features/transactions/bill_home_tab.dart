import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_activity.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import 'bill_detail_sheet.dart';
import 'date_picker_sheet.dart';

/// 1:1 Figma restoration of `01 账单首页` (`3:121`), `01B 按月` (`10:2189`),
/// and `01C 按年` (`10:2413`).
class BillHomeTabView extends StatelessWidget {
  const BillHomeTabView({
    super.key,
    required this.controller,
    required this.onOpenSearch,
    required this.onOpenStats,
    required this.onOpenProfile,
    required this.onOpenLedgers,
  });

  final CashewAppController controller;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenStats;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenLedgers;

  String _datePillText() {
    switch (controller.billViewMode) {
      case BillViewMode.all:
        return '全部';
      case BillViewMode.month:
        return '${controller.billSelectedYear}/${controller.billSelectedMonth.toString().padLeft(2, '0')}';
      case BillViewMode.year:
        return '${controller.billSelectedYear}年';
    }
  }

  (String balanceLabel, String incomeLabel, String expenseLabel) _heroLabels() {
    switch (controller.billViewMode) {
      case BillViewMode.all:
        return ('总结余', '总收入', '总支出');
      case BillViewMode.month:
        return ('月结余', '月收入', '月支出');
      case BillViewMode.year:
        return ('年结余', '年收入', '年支出');
    }
  }

  Future<void> _openDatePicker(BuildContext context) async {
    final result = await BillDatePickerSheet.show(
      context,
      initialMode: controller.billViewMode,
      initialYear: controller.billSelectedYear,
      initialMonth: controller.billSelectedMonth,
    );
    if (result != null) {
      await controller.setBillViewPeriod(
        mode: result.mode,
        year: result.year,
        month: result.month,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ledger = controller.selectedLedger;
    final txns = controller.filteredLedgerTransactions;
    final summary = controller.periodSummary(txns);
    final (balLabel, incLabel, expLabel) = _heroLabels();
    final hasLedgers = controller.visibleLedgers.isNotEmpty;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerPillBorder = isDark
        ? Border.all(color: colors.borderHairline, width: 1)
        : null;

    return BillDaySliver(
      controller: controller,
      transactions: hasLedgers ? txns : const [],
      enableSwipeActions: true,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header Bar: [全部 ▾] ... [🔍 | 📊]  [👤]
          Row(
            children: [
              InkWell(
                key: const Key('bill_date_pill'),
                onTap: () => _openDatePicker(context),
                borderRadius: BorderRadius.circular(CashewRadius.pill),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(CashewRadius.pill),
                    border: headerPillBorder,
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadowAmbient,
                        offset: const Offset(0, 2),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _datePillText(),
                        style: CashewTypography.cjk(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: colors.ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 22,
                        color: colors.ink,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              // Search + Stats combined glass pill
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: colors.surfaceCard,
                  borderRadius: BorderRadius.circular(CashewRadius.pill),
                  border: headerPillBorder,
                  boxShadow: [
                    BoxShadow(
                      color: colors.shadowAmbient,
                      offset: const Offset(0, 2),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      key: const Key('bill_search_button'),
                      onTap: onOpenSearch,
                      borderRadius: BorderRadius.circular(21),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          size: 22,
                          color: colors.ink,
                        ),
                      ),
                    ),
                    InkWell(
                      key: const Key('bill_stats_button'),
                      onTap: onOpenStats,
                      borderRadius: BorderRadius.circular(21),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        child: Icon(
                          Icons.bar_chart_rounded,
                          size: 22,
                          color: colors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Profile avatar button -> `08 我的`
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CashewHeaderIconButton(
                    key: const Key('bill_profile_button'),
                    icon: Icons.person_outline_rounded,
                    iconSize: 22,
                    tooltip: '我的',
                    onTap: onOpenProfile,
                  ),
                  if (controller.pendingAttentionCount > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: IgnorePointer(
                        child: Container(
                          key: const Key('shell_pending_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.pending,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${controller.pendingAttentionCount}',
                            style: CashewTypography.numeric(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (!hasLedgers)
            _ZeroLedgerCard(onOpenLedgers: onOpenLedgers)
          else ...[
            // Electric Blue Hero Summary Card
            CashewHeroCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        balLabel,
                        style: CashewTypography.cjk(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: InkWell(
                              key: const Key('bill_hero_ledger_pill'),
                              onTap: onOpenLedgers,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.pill,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  // High-contrast dark-blue translucent pill ensuring WCAG AA >= 6.5:1 for white text
                                  color: const Color(0x4D001947),
                                  borderRadius: BorderRadius.circular(
                                    CashewRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.42),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        ledger?.name ?? '日常账本',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: CashewTypography.cjk(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      CashewMoneyFormat.formatCents(summary.balanceCent),
                      key: const Key('bill_month_balance_value'),
                      style: CashewTypography.heroBalance(color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 20,
                    runSpacing: 4,
                    children: [
                      Text(
                        '$incLabel: ${CashewMoneyFormat.formatCents(summary.incomeCent)}',
                        key: const Key('bill_month_income_value'),
                        style: CashewTypography.numeric(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '$expLabel: ${CashewMoneyFormat.formatCents(summary.expenseCent)}',
                        key: const Key('bill_month_expense_value'),
                        style: CashewTypography.numeric(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Day-grouped Transaction Cards
            if (txns.isEmpty)
              CashewGlassCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 34,
                  horizontal: 20,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 38,
                      color: colors.ink3,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '当前时间范围暂无账单',
                      style: CashewTypography.billTitle(color: colors.ink2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '点击底部「+」按钮记一笔吧',
                      style: CashewTypography.caption(color: colors.ink3),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Transactions arrive in reverse business-date order. Keep just the day
/// boundaries and create cards as they enter the viewport.
class BillDaySliver extends StatefulWidget {
  const BillDaySliver({
    super.key,
    required this.controller,
    required this.transactions,
    required this.header,
    this.accountId,
    this.enableSwipeActions = false,
  });
  final CashewAppController controller;
  final List<LocalTransaction> transactions;
  final Widget header;
  final String? accountId;
  final bool enableSwipeActions;

  @override
  State<BillDaySliver> createState() => _BillDaySliverState();
}

class _BillDaySliverState extends State<BillDaySliver> {
  String? _openTxId;
  ScrollPosition? _scrollPosition;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (nextPosition != _scrollPosition) {
      _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
      _scrollPosition = nextPosition;
      _scrollPosition?.isScrollingNotifier.addListener(_onScrollChanged);
    }
  }

  @override
  void dispose() {
    _scrollPosition?.isScrollingNotifier.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _onScrollChanged() {
    if ((_scrollPosition?.isScrollingNotifier.value ?? false) &&
        _openTxId != null) {
      setState(() => _openTxId = null);
    }
  }

  void _setOpenTx(String txId, bool open) {
    if (open) {
      if (_openTxId != txId) setState(() => _openTxId = txId);
    } else if (_openTxId == txId) {
      setState(() => _openTxId = null);
    }
  }

  String _formatDayHeader(String bizDate, String todayBizDate) =>
      BillDayGroupCard.formatDayHeader(bizDate, todayBizDate);

  @override
  Widget build(BuildContext context) {
    final transactions = widget.transactions;
    final controller = widget.controller;
    final starts = <int>[
      for (var i = 0; i < transactions.length; i++)
        if (i == 0 || transactions[i].bizDate != transactions[i - 1].bizDate) i,
      transactions.length,
    ];
    final today = controller.todayBizDate;
    final categories = {for (final c in controller.allCategories) c.id: c};
    final accounts = {for (final a in controller.accounts) a.id: a};
    late final originals = {
      for (final t in controller.allTransactions) t.id: t,
    };
    final refundedByOriginalId = {
      for (final entry in controller.refundStatsByOriginalId.entries)
        entry.key: entry.value.refundedCent,
    };
    return SliverList.builder(
      itemCount: starts.length,
      itemBuilder: (context, index) {
        if (index == 0) return widget.header;
        final day = transactions.sublist(starts[index - 1], starts[index]);
        final dayBizDate = day.first.bizDate;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: BillDayGroupCard(
            dayLabel: _formatDayHeader(dayBizDate, today),
            transactions: day,
            categoryById: categories,
            accountById: accounts,
            resolveAccountName: controller.displayAccountName,
            txById: day.any((tx) => tx.originalTransactionId != null)
                ? originals
                : const {},
            refundedByOriginalId: refundedByOriginalId,
            todayBizDate: today,
            accountId: widget.accountId,
            actionController: widget.enableSwipeActions ? controller : null,
            openTxId: widget.enableSwipeActions ? _openTxId : null,
            onOpenTxChanged: widget.enableSwipeActions ? _setOpenTx : null,
            onTapTransaction: (tx) => BillDetailSheet.show(
              context,
              controller: controller,
              transaction: tx,
            ),
          ),
        );
      },
    );
  }
}

class BillDayGroupCard extends StatelessWidget {
  static String formatDayHeader(String bizDate, String todayBizDate) {
    final dotted = bizDate.replaceAll('-', '.');
    final dt = DateTime.tryParse(bizDate);
    final today = DateTime.tryParse(todayBizDate);
    if (dt == null || today == null) return dotted;
    final diff = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(dt.year, dt.month, dt.day)).inDays;
    final suffix = switch (diff) {
      0 => '今天',
      1 => '昨天',
      2 => '前天',
      _ => const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][dt.weekday - 1],
    };
    return '$dotted $suffix';
  }

  static Map<String, int> computeRefundedTotals(
    Iterable<LocalTransaction> transactions,
  ) {
    final map = <String, int>{};
    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.scope != 'ledger') continue;
      if (tx.type == 'refund' && tx.originalTransactionId != null) {
        map[tx.originalTransactionId!] =
            (map[tx.originalTransactionId!] ?? 0) + tx.amountCent;
      }
    }
    return map;
  }

  const BillDayGroupCard({
    super.key,
    required this.dayLabel,
    required this.transactions,
    required this.categoryById,
    required this.accountById,
    this.resolveAccountName,
    required this.txById,
    this.refundedByOriginalId = const {},
    required this.todayBizDate,
    required this.onTapTransaction,
    this.accountId,
    this.actionController,
    this.openTxId,
    this.onOpenTxChanged,
  });

  final String dayLabel;
  final List<LocalTransaction> transactions;
  final Map<String, LocalCategory> categoryById;
  final Map<String, LocalAccount> accountById;
  final String? Function(String? accountId, {String? ledgerId})?
      resolveAccountName;
  final Map<String, LocalTransaction> txById;
  final Map<String, int> refundedByOriginalId;
  final String todayBizDate;
  final ValueChanged<LocalTransaction> onTapTransaction;
  final String? accountId;
  final CashewAppController? actionController;
  final String? openTxId;
  final void Function(String txId, bool open)? onOpenTxChanged;

  List<CashewSwipeAction> _buildSwipeActions(
    BuildContext context,
    LocalTransaction tx,
  ) {
    final ctrl = actionController;
    if (ctrl == null) return const [];
    final colors = context.cashewColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final permissions = BillDetailSheet.computeActions(ctrl, tx);
    return [
      if (permissions.canRefund)
        CashewSwipeAction(
          key: Key('bill_swipe_refund_${tx.id}'),
          icon: Icons.undo_rounded,
          label: '退款',
          backgroundColor: isDark ? const Color(0xFF475569) : colors.refund,
          onTap: () => BillDetailSheet.openRefund(
            context,
            controller: ctrl,
            transaction: tx,
            remainingRefundableCent: permissions.remainingRefundableCent,
          ),
        ),
      if (permissions.canEdit)
        CashewSwipeAction(
          key: Key('bill_swipe_edit_${tx.id}'),
          icon: Icons.edit_outlined,
          label: '修改',
          backgroundColor: isDark ? const Color(0xFF2563EB) : colors.brandText,
          onTap: () => BillDetailSheet.openEdit(
            context,
            controller: ctrl,
            transaction: tx,
          ),
        ),
      if (permissions.canDelete)
        CashewSwipeAction(
          key: Key('bill_swipe_delete_${tx.id}'),
          icon: Icons.delete_outline_rounded,
          label: '删除',
          backgroundColor: isDark ? const Color(0xFFDC2626) : colors.expense,
          onTap: () => BillDetailSheet.confirmAndDelete(
            context,
            controller: ctrl,
            transaction: tx,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    var dayIncome = 0;
    var dayExpense = 0;
    for (final tx in transactions) {
      if (accountId != null) {
        final impact = AccountActivity.signedImpact(tx, accountId!);
        if (impact > 0) dayIncome += impact;
        if (impact < 0) dayExpense -= impact;
        continue;
      }
      if (tx.scope != 'ledger') continue;
      if (tx.type == 'income') {
        dayIncome += tx.amountCent;
      } else if (tx.type == 'expense') {
        final net = tx.amountCent - (refundedByOriginalId[tx.id] ?? 0);
        if (net > 0) {
          dayExpense += net;
        } else if (net < 0) {
          dayIncome += -net;
        }
      }
    }

    final summaryParts = <String>[
      if (dayIncome > 0)
        '${accountId == null ? '收' : '流入'}:${CashewMoneyFormat.formatCents(dayIncome)}',
      if (dayExpense != 0)
        '${accountId == null ? '支' : '流出'}:${CashewMoneyFormat.formatCents(dayExpense)}',
    ];

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(CashewRadius.dayCard),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(CashewRadius.dayCard),
        child: Column(
          children: [
            // Day Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Text(
                    dayLabel,
                    style: CashewTypography.numeric(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (summaryParts.isNotEmpty)
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            summaryParts.join('  '),
                            maxLines: 1,
                            style: CashewTypography.numeric(
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: colors.ink3,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(height: 1, color: colors.divider),
            ),
            for (var i = 0; i < transactions.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 66, right: 16),
                  child: Container(height: 1, color: colors.divider),
                ),
              Builder(
                builder: (context) {
                  final tx = transactions[i];
                  final isLast = i == transactions.length - 1;
                  final row = BillTransactionRow(
                    tx: tx,
                    categoryById: categoryById,
                    accountById: accountById,
                    resolveAccountName: resolveAccountName,
                    txById: txById,
                    refundedCent: accountId == null
                        ? (refundedByOriginalId[tx.id] ?? 0)
                        : 0,
                    isFuture: tx.bizDate.compareTo(todayBizDate) > 0,
                    onTap: () => onTapTransaction(tx),
                    accountId: accountId,
                    padding: EdgeInsets.fromLTRB(16, 11, 16, isLast ? 14 : 11),
                  );
                  final actions = _buildSwipeActions(context, tx);
                  if (actions.isEmpty) return row;
                  return CashewSwipeActionRow(
                    actionWidth: 64,
                    isOpen: openTxId == tx.id,
                    onOpenChanged: (open) => onOpenTxChanged?.call(tx.id, open),
                    actions: actions,
                    child: row,
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BillTransactionRow extends StatelessWidget {
  const BillTransactionRow({
    super.key,
    required this.tx,
    required this.categoryById,
    required this.accountById,
    this.resolveAccountName,
    this.txById = const {},
    this.refundedCent = 0,
    this.searchResult = false,
    this.isFuture = false,
    required this.onTap,
    this.accountId,
    this.padding,
  });

  final String? accountId;
  final LocalTransaction tx;
  final Map<String, LocalCategory> categoryById;
  final Map<String, LocalAccount> accountById;
  final String? Function(String? accountId, {String? ledgerId})?
      resolveAccountName;
  final Map<String, LocalTransaction> txById;
  final int refundedCent;
  final bool isFuture;
  final bool searchResult;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final cat = tx.categoryId != null ? categoryById[tx.categoryId!] : null;

    final hasRefundOffset =
        accountId == null && tx.type == 'expense' && refundedCent > 0;
    final netExpenseCent = hasRefundOffset
        ? tx.amountCent - refundedCent
        : tx.amountCent;
    final displayAmountCent = hasRefundOffset
        ? netExpenseCent.abs()
        : tx.amountCent;

    final origTx = tx.originalTransactionId != null
        ? txById[tx.originalTransactionId!]
        : null;
    final originalCategory = origTx != null
        ? (origTx.categoryId != null
              ? categoryById[origTx.categoryId!]?.name
              : origTx.detachedCategoryName)
        : null;

    final (
      title,
      icon,
      iconBg,
      baseAmountColor,
      baseAmountPrefix,
    ) = switch (tx.type) {
      'transfer' => (
        '转账',
        Icons.swap_horiz_rounded,
        colors.transferSoftBg,
        colors.transfer,
        accountId == null ? '' : (tx.toAccountId == accountId ? '+' : '-'),
      ),
      'refund' => (
        (originalCategory != null && originalCategory.isNotEmpty)
            ? '退款-$originalCategory'
            : '退款',
        Icons.undo_rounded,
        colors.surfaceMuted,
        colors.refund,
        '',
      ),
      'income' => (
        cat?.name ?? tx.detachedCategoryName ?? '收入',
        null,
        colors.incomeSoftBg,
        colors.income,
        '+',
      ),
      _ => (
        cat?.name ?? tx.detachedCategoryName ?? '支出',
        null,
        colors.expenseSoftBg,
        colors.expense,
        '-',
      ),
    };
    final amountColor = hasRefundOffset
        ? (netExpenseCent > 0
              ? colors.expense
              : (netExpenseCent < 0 ? colors.income : colors.ink3))
        : baseAmountColor;
    final amountPrefix = hasRefundOffset
        ? (netExpenseCent > 0 ? '-' : (netExpenseCent < 0 ? '+' : ''))
        : baseAmountPrefix;
    final from =
        resolveAccountName?.call(tx.accountId, ledgerId: tx.ledgerId) ??
        accountById[tx.accountId]?.name;
    final to =
        resolveAccountName?.call(tx.toAccountId, ledgerId: tx.ledgerId) ??
        accountById[tx.toAccountId]?.name;
    final accountSubtitle = switch (tx.type) {
      _ when tx.accountMasked => '他人账户',
      _ when tx.authorDetached => '已退出',
      'transfer' => '${from ?? '账户'} → ${to ?? '账户'}',
      'refund' when tx.accountId == null => originalCategory,
      _ => from,
    };
    final refundStatusText = hasRefundOffset
        ? '${refundedCent < tx.amountCent ? '部分退款' : (refundedCent == tx.amountCent ? '全部退款' : '超额退款')} ${CashewMoneyFormat.formatCents(refundedCent)}'
        : null;

    final rawNote = tx.note?.trim();
    String? leftNote;
    if (tx.type == 'refund') {
      leftNote = (rawNote != null && rawNote.isNotEmpty && rawNote != '退款')
          ? rawNote
          : null;
    } else {
      leftNote = (rawNote != null && rawNote.isNotEmpty)
          ? rawNote
          : originalCategory;
    }
    final noteParts = <String>[
      if (searchResult) tx.bizDate,
      if (leftNote != null && leftNote.isNotEmpty) leftNote,
    ];
    final noteText = noteParts.join(' · ');
    final diameter = searchResult ? 36.0 : 38.0;
    return InkWell(
      key: Key('bill_tx_row_${tx.id}'),
      onTap: onTap,
      child: Padding(
        padding:
            padding ?? EdgeInsets.symmetric(vertical: searchResult ? 10 : 11),
        child: Row(
          children: [
            if (icon != null)
              Container(
                width: diameter,
                height: diameter,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: diameter / 2, color: amountColor),
              )
            else
              CashewCategoryIcon(
                icon: cat?.icon,
                name: title,
                diameter: diameter,
                size: diameter / 2,
                background: iconBg,
                color: amountColor,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.billTitle(color: colors.ink),
                      ),
                      if (isFuture) ...[
                        Container(
                          key: Key('bill_tx_future_badge_${tx.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.pendingSoftBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '未来日期',
                            style: CashewTypography.cjk(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: colors.pending,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (noteText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      noteText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CashewTypography.caption(color: colors.ink3),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    MediaQuery.sizeOf(context).width *
                    (refundStatusText != null ? .56 : .42),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$amountPrefix${CashewMoneyFormat.formatCents(displayAmountCent)}',
                      style: CashewTypography.billAmount(color: amountColor),
                    ),
                  ),
                  if ((accountSubtitle != null && accountSubtitle.isNotEmpty) ||
                      refundStatusText != null) ...[
                    const SizedBox(height: 2),
                    if (refundStatusText != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (accountSubtitle != null &&
                              accountSubtitle.isNotEmpty) ...[
                            Flexible(
                              child: Text(
                                accountSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.caption(
                                  color: colors.ink3,
                                ),
                              ),
                            ),
                            Text(
                              ' · ',
                              style: CashewTypography.caption(
                                color: colors.ink3,
                              ),
                            ),
                          ],
                          Text(
                            refundStatusText,
                            maxLines: 1,
                            softWrap: false,
                            style: CashewTypography.caption(
                              color: colors.refund,
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        accountSubtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZeroLedgerCard extends StatelessWidget {
  const _ZeroLedgerCard({required this.onOpenLedgers});

  final VoidCallback onOpenLedgers;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewGlassCard(
      child: Column(
        children: [
          const SizedBox(height: 8),
          Icon(Icons.bookmarks_outlined, size: 40, color: colors.ink3),
          const SizedBox(height: 10),
          Text(
            '还没有任何账本',
            style: CashewTypography.sectionTitle(color: colors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            '新建一个账本开始记账，或通过邀请码加入他人共享的账本',
            textAlign: TextAlign.center,
            style: CashewTypography.caption(color: colors.ink3),
          ),
          const SizedBox(height: 16),
          CashewPrimaryButton(
            key: const Key('shell_zero_ledger_create'),
            label: '新建账本',
            fullWidth: true,
            borderRadius: 14,
            minHeight: 46,
            onPressed: onOpenLedgers,
          ),
          const SizedBox(height: 8),
          CashewSecondaryButton(
            key: const Key('shell_zero_ledger_join'),
            label: '通过邀请码加入账本',
            fullWidth: true,
            borderRadius: 14,
            minHeight: 46,
            onPressed: onOpenLedgers,
          ),
        ],
      ),
    );
  }
}
