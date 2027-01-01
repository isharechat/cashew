import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_activity.dart';
import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/credit_card_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/network/network.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import '../stats/statistics_screen.dart';
import '../transactions/bill_home_tab.dart';
import 'add_asset_flow.dart';

/// Figma `31:5624`: balance, statistics/edit actions, newest-first month cards.
class AssetDetailScreen extends StatelessWidget {
  const AssetDetailScreen({
    super.key,
    required this.controller,
    required this.accountId,
  });
  final CashewAppController controller;
  final String accountId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final account = controller.accounts
            .where((a) => a.id == accountId && a.deletedAt == null)
            .firstOrNull;
        final colors = context.cashewColors;
        if (account == null) {
          return _AccountPage(
            controller: controller,
            title: '账户详情',
            children: const [Center(child: Text('账户不存在'))],
          );
        }
        final int balance;
        final List<AccountMonthActivity> months;
        try {
          balance =
              controller.netWorthOverview.balanceCentByAccountId[accountId] ??
              account.openingBalanceCent;
          months = AccountActivity.months(
            controller.allTransactions,
            accountId,
          );
        } on AccountBalanceOverflow {
          return _AccountPage(
            controller: controller,
            title: account.name,
            children: const [CashewGlassCard(child: Text('金额超出可汇总范围'))],
          );
        }
        final creditMetrics = account.accountGroup == 'credit'
            ? controller.creditCardMetricsById[accountId]
            : null;
        final showStatementCard =
            creditMetrics != null && creditMetrics.hasCycleConfig;
        final headerWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: colors.surfaceCard,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
                    child: Column(
                      children: [
                        Text(
                          account.accountGroup == 'investment' ? '市值' : '余额',
                          style: CashewTypography.body(color: colors.ink3),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 40,
                          width: double.infinity,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              CashewMoneyFormat.formatCents(balance),
                              key: const Key('asset_detail_balance_value'),
                              style: CashewTypography.displaySpecimen(
                                color: colors.ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, thickness: 1, color: colors.divider),
                  IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _SummaryAction(
                            key: const Key('asset_detail_stats_btn'),
                            label: '统计',
                            icon: Icons.pie_chart_outline_rounded,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => StatisticsScreen(
                                  controller: controller,
                                  initialAccountId: accountId,
                                ),
                              ),
                            ),
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          thickness: 1,
                          color: colors.divider,
                        ),
                        Expanded(
                          child: _SummaryAction(
                            key: const Key('asset_detail_edit_btn'),
                            label: '编辑',
                            icon: Icons.edit_outlined,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AddEditAccountScreen(
                                  controller: controller,
                                  accountGroup: account.accountGroup,
                                  subType: account.subType,
                                  initialIconKey: account.iconKey,
                                  existing: account,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (showStatementCard) ...[
              _CreditStatementCard(
                controller: controller,
                account: account,
                metrics: creditMetrics,
              ),
              const SizedBox(height: 14),
            ],
            if (months.isEmpty) _EmptyActivity(colors: colors),
          ],
        );
        return _AccountPage(
          controller: controller,
          title: account.name,
          sliver: SliverList.builder(
            itemCount: 1 + months.length,
            itemBuilder: (context, index) {
              if (index == 0) return headerWidget;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildMonthSection(context, colors, months[index - 1]),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildMonthSection(
    BuildContext context,
    CashewColors colors,
    AccountMonthActivity month,
  ) {
    return Material(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('asset_month_${month.yearMonth}'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                _AccountMonthScreen(controller, accountId, month.yearMonth),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Text(
                month.yearMonth.replaceAll('-', '/'),
                style: CashewTypography.numeric(
                  fontSize: 16,
                  color: colors.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '流入: ${CashewMoneyFormat.formatCents(month.inflowCent)}',
                          style: CashewTypography.numeric(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: colors.ink2,
                          ),
                        ),
                        Text(
                          '流出: ${CashewMoneyFormat.formatCents(month.outflowCent)}',
                          style: CashewTypography.numeric(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            color: colors.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: colors.ink3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Figma 03B (31:5807). Re-read the month after a bill is changed or deleted.
class _CreditStatementCard extends StatelessWidget {
  const _CreditStatementCard({
    required this.controller,
    required this.account,
    required this.metrics,
  });

  final CashewAppController controller;
  final LocalAccount account;
  final CreditCardDerivedMetrics metrics;

  Future<void> _openSplitSheet(BuildContext context) async {
    final baselineDate = metrics.statementDate ?? controller.todayBizDate;
    final confirmed = await showCashewBottomSheet<bool>(
      context: context,
      builder: (_) => _CreditOpeningSplitSheet(
        controller: controller,
        account: account,
        baselineStatementDate: baselineDate,
      ),
    );
    if (confirmed == true && context.mounted) {
      showCashewToast(context, '已确认本期已出账欠款基线', tone: CashewToastTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final dueShort = metrics.dueDate?.substring(5).replaceAll('-', '/');
    final period =
        (metrics.statementDate != null && account.statementDay != null)
        ? CreditCardEngine.statementPeriod(
            metrics.statementDate!,
            account.statementDay!,
            inclusion: account.statementDayInclusion,
          )
        : null;
    final periodText = period == null
        ? null
        : '${period.startDate.substring(5).replaceAll('-', '.')}–${period.endDate.substring(5).replaceAll('-', '.')}';
    final rightMeta = [
      if (dueShort != null) '$dueShort 还款',
      if (periodText != null) '账期 $periodText',
    ].join(' · ');

    final isPending = metrics.isPendingSplit;
    final dueCent = metrics.statementDueCent ?? 0;
    final paidCent = metrics.cashRepaidCent;
    final remCent = metrics.remainingDueCent ?? 0;
    final hasExtraOffset =
        metrics.incomeOffsetCent > 0 || metrics.adjReducedCent > 0;
    final offsetNotes = <String>[
      if (metrics.incomeOffsetCent > 0)
        '含收入抵扣 ${CashewMoneyFormat.formatCents(metrics.incomeOffsetCent)}',
      if (metrics.adjReducedCent > 0)
        '含对账调减 ${CashewMoneyFormat.formatCents(metrics.adjReducedCent)}',
    ];

    return Container(
      key: const Key('asset_detail_statement_card'),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '本期账单',
                style: CashewTypography.cjk(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.ink,
                ),
              ),
              const SizedBox(width: 8),
              if (rightMeta.isNotEmpty)
                Expanded(
                  child: Text(
                    rightMeta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: CashewTypography.numeric(
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                      color: colors.ink3,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, thickness: 1, color: colors.divider),
          const SizedBox(height: 12),
          if (isPending)
            Column(
              children: [
                Text(
                  '待确认本期已出账',
                  key: const Key('asset_detail_statement_pending'),
                  style: CashewTypography.body(color: colors.pending),
                ),
                const SizedBox(height: 6),
                TextButton(
                  key: const Key('asset_detail_confirm_split_btn'),
                  onPressed: () => _openSplitSheet(context),
                  child: const Text('补录已出账欠款'),
                ),
              ],
            )
          else
            Row(
              children: [
                _StatementMetricCol(
                  key: const Key('asset_detail_statement_due'),
                  label: '本期应还',
                  value: CashewMoneyFormat.formatCents(dueCent),
                  valueColor: colors.ink,
                ),
                _StatementMetricCol(
                  key: const Key('asset_detail_statement_paid'),
                  label: '本期已还',
                  value: CashewMoneyFormat.formatCents(paidCent),
                  valueColor: colors.income,
                ),
                _StatementMetricCol(
                  key: const Key('asset_detail_statement_remaining'),
                  label: '剩余应还',
                  value: CashewMoneyFormat.formatCents(remCent),
                  valueColor: remCent > 0 ? colors.expense : colors.ink,
                ),
              ],
            ),
          if (!isPending && hasExtraOffset) ...[
            const SizedBox(height: 8),
            Text(
              offsetNotes.join(' · '),
              key: const Key('asset_detail_statement_offsets'),
              textAlign: TextAlign.center,
              style: CashewTypography.caption(color: colors.ink3),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatementMetricCol extends StatelessWidget {
  const _StatementMetricCol({
    super.key,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: CashewTypography.cjk(fontSize: 11, color: colors.ink3),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: CashewTypography.numeric(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountMonthScreen extends StatelessWidget {
  const _AccountMonthScreen(this.controller, this.accountId, this.yearMonth);
  final CashewAppController controller;
  final String accountId;
  final String yearMonth;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final account = controller.accounts
          .where((a) => a.id == accountId && a.deletedAt == null)
          .firstOrNull;
      final colors = context.cashewColors;
      final month = account == null
          ? null
          : AccountActivity.months(
              controller.allTransactions.where(
                (t) => t.bizDate.startsWith('$yearMonth-'),
              ),
              accountId,
            ).firstOrNull;
      return _AccountPage(
        controller: controller,
        title: '${account?.name ?? '账户详情'} · ${yearMonth.replaceAll('-', '/')}',
        backKey: const Key('asset_month_back_btn'),
        sliver: BillDaySliver(
          key: ValueKey('asset_month_detail_$yearMonth'),
          controller: controller,
          accountId: accountId,
          transactions: month?.transactions ?? const [],
          header: month == null
              ? _EmptyActivity(colors: colors)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: CashewGlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        _total(colors, '流入', month.inflowCent),
                        const SizedBox(width: 20),
                        _total(colors, '流出', month.outflowCent),
                      ],
                    ),
                  ),
                ),
        ),
      );
    },
  );

  Widget _total(CashewColors colors, String label, int cents) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: CashewTypography.cjk(fontSize: 13, color: colors.ink3),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            CashewMoneyFormat.formatCents(cents),
            style: CashewTypography.numeric(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: colors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({
    required this.controller,
    required this.title,
    this.children = const [],
    this.sliver,
    this.backKey = const Key('asset_detail_back_btn'),
  });
  final CashewAppController controller;
  final Widget? sliver;
  final Key backKey;

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: CashewBackTitleRow(
                backKey: backKey,
                title: title,
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: CashewPullToRefresh(
                controller: controller,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: sliver ?? SliverList.list(children: children),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryAction extends StatelessWidget {
  const _SummaryAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: context.cashewColors.ink),
          const SizedBox(width: 6),
          Text(
            label,
            style: CashewTypography.cjk(
              fontSize: 16,
              color: context.cashewColors.ink,
            ),
          ),
        ],
      ),
    ),
  );
}

class _EmptyActivity extends StatelessWidget {
  const _EmptyActivity({required this.colors});
  final CashewColors colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Center(
      child: Text('暂无账户流水', style: CashewTypography.body(color: colors.ink3)),
    ),
  );
}

class _CreditOpeningSplitSheet extends StatefulWidget {
  const _CreditOpeningSplitSheet({
    required this.controller,
    required this.account,
    required this.baselineStatementDate,
  });

  final CashewAppController controller;
  final LocalAccount account;
  final String baselineStatementDate;

  @override
  State<_CreditOpeningSplitSheet> createState() =>
      _CreditOpeningSplitSheetState();
}

class _CreditOpeningSplitSheetState extends State<_CreditOpeningSplitSheet> {
  int? _amountCent;
  bool _submitting = false;
  String? _error;

  int get _maxDebtCent => widget.account.openingBalanceCent < 0
      ? -widget.account.openingBalanceCent
      : 0;

  Future<void> _pickAmount() async {
    final picked = await CashewAmountKeypadSheet.show(
      context,
      title: '已出账欠款（元）',
      initialCent: _amountCent,
      allowZero: true,
      maxCent: _maxDebtCent,
      overflowMessage:
          '已出账欠款不可超过 ${CashewMoneyFormat.formatCents(_maxDebtCent)}',
      sheetKey: const Key('credit_split_keypad_sheet'),
      confirmKey: const Key('credit_split_keypad_confirm_btn'),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _amountCent = picked.cents;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final cents = _amountCent ?? 0;
    if (cents < 0 || cents > _maxDebtCent) {
      setState(
        () => _error =
            '请输入 ¥0.00 至 ${CashewMoneyFormat.formatCents(_maxDebtCent)} 之间的已出账欠款',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.confirmCreditCardOpeningSplit(
        accountId: widget.account.id,
        baselineStatementDate: widget.baselineStatementDate,
        openingBilledDebtCent: cents,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AccountStorageException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on CashewApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return CashewBottomSheetShell(
      title: '补录已出账欠款',
      onClose: _submitting ? null : () => Navigator.of(context).pop(),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.segmentedTrack,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '账单日 ${widget.baselineStatementDate}',
                    style: CashewTypography.captionMedium(color: colors.ink2),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '开卡总欠款 ${CashewMoneyFormat.formatCents(_maxDebtCent)}',
                    style: CashewTypography.caption(color: colors.ink3),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '请填写其中已出账部分：',
              style: CashewTypography.caption(color: colors.ink2),
            ),
            const SizedBox(height: 8),
            InkWell(
              key: const Key('credit_split_billed_input'),
              borderRadius: BorderRadius.circular(14),
              onTap: _pickAmount,
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: colors.inputFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _error != null
                        ? colors.expense
                        : colors.borderSubtle,
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '¥',
                      style: CashewTypography.numeric(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.ink2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _amountCent == null
                            ? '点击使用自定义键盘输入'
                            : CashewMoneyFormat.formatCents(
                                _amountCent!,
                                includeCurrencySymbol: false,
                              ),
                        style: _amountCent == null
                            ? CashewTypography.numeric(
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                color: colors.inputPlaceholderOnWhite,
                              )
                            : CashewTypography.numeric(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: colors.ink,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: CashewTypography.captionMedium(color: colors.expense),
              ),
            ],
            const SizedBox(height: 16),
            CashewPrimaryButton(
              key: const Key('credit_split_confirm_btn'),
              label: '确认',
              fullWidth: true,
              borderRadius: 14,
              minHeight: 46,
              isLoading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
