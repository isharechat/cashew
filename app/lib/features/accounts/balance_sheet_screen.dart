import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/money_format.dart';
import '../../core/storage/storage.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';

class BalanceSheetScreen extends StatefulWidget {
  const BalanceSheetScreen({super.key, required this.controller});

  final CashewAppController controller;

  @override
  State<BalanceSheetScreen> createState() => _BalanceSheetScreenState();
}

class _BalanceSheetScreenState extends State<BalanceSheetScreen> {
  DateTime? _selectedMonth;
  (String, String)? _customRange;

  CashewAppController get _controller => widget.controller;

  String _amount(int cents, {bool signed = false}) => _controller.privacyMasked
      ? '****'
      : CashewMoneyFormat.formatCents(cents, showPlusSign: signed);

  Future<void> _pickMonth(DateTime month) async {
    final selected = await CashewWheelDatePickerSheet.show(
      context,
      title: '选择月份',
      initialIso: DateTime.utc(month.year, month.month).toIso8601String(),
      monthOnly: true,
      validate: (iso) =>
          iso.compareTo(_controller.todayBizDate) > 0 ? '请选择当前月或更早的月份' : null,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _selectedMonth = DateTime.parse(selected);
      _customRange = null;
    });
  }

  Future<void> _pickRange(String start, String end) async {
    final picked = await showCashewBottomSheet<(String, String)>(
      context: context,
      builder: (_) => _BalanceSheetRangeSheet(
        start: start,
        end: end,
        today: _controller.todayBizDate,
      ),
    );
    if (picked != null && mounted) setState(() => _customRange = picked);
  }

  String _isoDate(DateTime day) => day.toIso8601String().split('T').first;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final colors = context.cashewColors;
      final month = _selectedMonth ?? DateTime.parse(_controller.todayBizDate);
      final today = _controller.todayBizDate;
      final monthEnd = _isoDate(DateTime.utc(month.year, month.month + 1, 0));
      final (start, end) =
          _customRange ??
          (
            _isoDate(DateTime.utc(month.year, month.month)),
            monthEnd.compareTo(today) < 0 ? monthEnd : today,
          );

      return CashewTaskPage(
        title: '资产负债表',
        backKey: const Key('balance_sheet_back'),
        trailing: CashewHeaderIconButton(
          key: const Key('balance_sheet_filter'),
          icon: Icons.filter_alt_outlined,
          iconColor: _customRange == null ? colors.ink : colors.brandText,
          tooltip: '筛选日期范围',
          onTap: () => _pickRange(start, end),
        ),
        child: CashewPullToRefresh(
          controller: _controller,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Center(
                child: TextButton.icon(
                  key: const Key('balance_sheet_month'),
                  onPressed: () => _pickMonth(month),
                  icon: Icon(
                    Icons.calendar_today_outlined,
                    color: colors.ink2,
                    size: 16,
                  ),
                  label: Text(
                    _customRange == null
                        ? '${month.year}年${month.month}月'
                        : '$start 至 $end',
                    textAlign: TextAlign.center,
                    style: CashewTypography.body(color: colors.ink2),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ..._report(context, start, end),
            ],
          ),
        ),
      );
    },
  );

  List<Widget> _report(BuildContext context, String start, String end) {
    final colors = context.cashewColors;
    try {
      final startDay = DateTime.parse(start);
      final beforeStart = DateTime.utc(
        startDay.year,
        startDay.month,
        startDay.day - 1,
      );
      final opening = _controller.netWorthOverviewAsOf(_isoDate(beforeStart));
      final closing = _controller.netWorthOverviewAsOf(end);
      final investmentSummary = _controller.investmentPeriodSummary(
        startDate: start,
        endDate: end,
      );
      final assets = <(LocalAccount, int)>[];
      final liabilities = <(LocalAccount, int)>[];
      for (final account in _controller.accounts) {
        if (!account.includeInNetWorth) continue;
        final balance = closing.balanceCentByAccountId[account.id] ?? 0;
        if (balance > 0) {
          assets.add((account, balance));
        } else if (balance < 0) {
          liabilities.add((account, balance));
        }
      }
      return [
        CashewGlassCard(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
          child: Column(
            children: [
              Semantics(
                label: _controller.privacyMasked ? '显示金额' : '隐藏金额',
                button: true,
                child: InkWell(
                  key: const Key('balance_sheet_privacy'),
                  borderRadius: BorderRadius.circular(CashewRadius.pill),
                  onTap: _controller.togglePrivacyMasked,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '净资产',
                          style: CashewTypography.caption(color: colors.ink3),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          _controller.privacyMasked
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                          color: colors.ink3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _amount(closing.netWorthCent),
                  key: const Key('balance_sheet_net_worth'),
                  style: CashewTypography.heroBalance(color: colors.ink),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '截至 ${closing.asOfDate}',
                style: CashewTypography.caption(color: colors.ink3),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: colors.divider),
              CashewFormRow(
                label: '期初净资产',
                child: Text(
                  _amount(opening.netWorthCent),
                  style: CashewTypography.billAmount(color: colors.ink),
                ),
              ),
              CashewFormRow(
                label: '期间净变动',
                child: Text(
                  _amount(closing.netWorthChangeSince(opening), signed: true),
                  style: CashewTypography.billAmount(color: colors.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _section(context, '总资产', closing.totalAssetsCent, assets),
        if (investmentSummary != null) ...[
          const SizedBox(height: 12),
          _investmentSection(context, investmentSummary, closing),
        ],
        const SizedBox(height: 12),
        _section(context, '总负债', closing.totalLiabilitiesCent, liabilities),
      ];
    } on AccountBalanceOverflow {
      return [const CashewGlassCard(child: Text('金额超出可汇总范围'))];
    }
  }

  Widget _investmentSection(
    BuildContext context,
    InvestmentPeriodSummary summary,
    NetWorthOverview closing,
  ) {
    final colors = context.cashewColors;
    final pnlColor = summary.pnlCent > 0
        ? colors.income
        : (summary.pnlCent < 0 ? colors.expense : colors.ink2);
    final investAccounts = _controller.accounts
        .where((a) => a.deletedAt == null && a.accountGroup == 'investment')
        .toList(growable: false);
    return CashewFormCard(
      key: const Key('balance_sheet_investment_card'),
      children: [
        CashewFormRow(
          label: '投资理财',
          child: Text(
            _amount(summary.pnlCent, signed: true),
            key: const Key('balance_sheet_investment_pnl'),
            style: CashewTypography.billAmount(color: pnlColor),
          ),
        ),
        CashewFormRow(
          label: '期初市值',
          child: Text(
            _amount(summary.openingMarketValueCent),
            key: const Key('balance_sheet_investment_opening'),
            style: CashewTypography.billAmount(color: colors.ink),
          ),
        ),
        CashewFormRow(
          label: '期间买入',
          child: Text(
            _amount(summary.buyCent),
            key: const Key('balance_sheet_investment_buy'),
            style: CashewTypography.billAmount(color: colors.ink),
          ),
        ),
        CashewFormRow(
          label: '期间卖出',
          child: Text(
            _amount(summary.sellCent),
            key: const Key('balance_sheet_investment_sell'),
            style: CashewTypography.billAmount(color: colors.ink),
          ),
        ),
        CashewFormRow(
          label: '期末市值',
          child: Text(
            _amount(summary.closingMarketValueCent),
            key: const Key('balance_sheet_investment_closing'),
            style: CashewTypography.billAmount(color: colors.ink),
          ),
        ),
        for (final account in investAccounts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                CashewAccountIcon(
                  iconKey: account.iconKey,
                  subType: account.subType,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    account.name,
                    style: CashewTypography.body(color: colors.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      _amount(
                        closing.balanceCentByAccountId[account.id] ?? 0,
                      ),
                      style: CashewTypography.billAmount(color: colors.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    int total,
    List<(LocalAccount, int)> accounts,
  ) {
    final colors = context.cashewColors;
    return CashewFormCard(
      children: [
        CashewFormRow(
          label: title,
          child: Text(
            _amount(total),
            style: CashewTypography.billAmount(color: colors.ink),
          ),
        ),
        if (accounts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              title == '总资产' ? '期末无资产余额' : '期末无负债余额',
              style: CashewTypography.caption(color: colors.ink3),
            ),
          ),
        for (final (account, balance) in accounts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                CashewAccountIcon(
                  iconKey: account.iconKey,
                  subType: account.subType,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    account.name,
                    style: CashewTypography.body(color: colors.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      _amount(balance),
                      style: CashewTypography.billAmount(color: colors.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BalanceSheetRangeSheet extends StatefulWidget {
  const _BalanceSheetRangeSheet({
    required this.start,
    required this.end,
    required this.today,
  });

  final String start;
  final String end;
  final String today;

  @override
  State<_BalanceSheetRangeSheet> createState() =>
      _BalanceSheetRangeSheetState();
}

class _BalanceSheetRangeSheetState extends State<_BalanceSheetRangeSheet> {
  late String _start = widget.start;
  late String _end = widget.end;
  String? _error;

  Future<void> _pickDate(bool start) async {
    final title = start ? '开始日期' : '截止日期';
    final picked = await CashewWheelDatePickerSheet.show(
      context,
      initialIso: start ? _start : _end,
      title: '选择$title',
      validate: (iso) =>
          iso.compareTo(widget.today) > 0 ? '$title不能晚于今天' : null,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _error = null;
    });
  }

  void _apply() {
    if (_start.compareTo(_end) > 0) {
      setState(() => _error = '开始日期不能晚于截止日期');
      return;
    }
    Navigator.of(context).pop((_start, _end));
  }

  @override
  Widget build(BuildContext context) => CashewBottomSheetShell(
    title: '筛选日期范围',
    onClose: () => Navigator.of(context).pop(),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CashewFormCard(
            children: [
              CashewFormRow(
                key: const Key('balance_sheet_start_date'),
                label: '开始日期',
                onTap: () => _pickDate(true),
                child: Text(_start),
              ),
              CashewFormRow(
                key: const Key('balance_sheet_end_date'),
                label: '截止日期',
                onTap: () => _pickDate(false),
                child: Text(_end),
              ),
            ],
          ),
          if (_error case final message?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                message,
                style: CashewTypography.caption(
                  color: context.cashewColors.expense,
                ),
              ),
            ),
          const SizedBox(height: 12),
          CashewPrimaryButton(label: '确定', onPressed: _apply, fullWidth: true),
        ],
      ),
    ),
  );
}
