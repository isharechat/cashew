import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/domain/account_balance_engine.dart';
import '../../core/domain/category_icon_catalog.dart';
import '../../core/domain/money_format.dart';
import '../../core/domain/statistics_engine.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../shell/pull_to_refresh_sync.dart';
import 'category_donut_chart.dart';
import 'statistics_filter_screen.dart';
import 'subcategory_stats_sheet.dart';

/// 1:1 Figma restoration of `04 统计报表` (`3:595`) per `docs/design.md` §12.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.controller,
    this.initialAccountId,
  });

  final CashewAppController controller;
  final String? initialAccountId;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  StatisticsPeriodMode _periodMode = StatisticsPeriodMode.month;
  late int _year;
  late int _month;
  String _kind = 'expense'; // 'expense' | 'income'
  TrendSeriesMode _trendMode = TrendSeriesMode.all;
  StatisticsDatePreset? _datePreset;
  String? _customStartDate;
  String? _customEndDate;
  Set<String> _selectedLedgerIds = {};
  Set<String> _selectedAccountIds = {};
  Set<String> _selectedCategoryIds = {};

  Object? _cachedReportKey;
  StatisticsReport? _cachedReport;
  Object? _cachedBalanceKey;
  PeriodBalanceSummary? _cachedPeriodBalance;
  Object? _cachedInvestmentKey;
  InvestmentPeriodSummary? _cachedInvestmentSummary;

  static String _sortedSetKey(Set<String> values) {
    if (values.isEmpty) return '';
    final list = values.toList()..sort();
    return list.join(',');
  }

  @override
  void initState() {
    super.initState();
    _year = widget.controller.billSelectedYear;
    _month = widget.controller.billSelectedMonth;
    final accountId = widget.initialAccountId;
    if (accountId != null) {
      _selectedAccountIds = {accountId};
    } else {
      final currentLedger = widget.controller.selectedLedger?.id;
      if (currentLedger != null) _selectedLedgerIds = {currentLedger};
    }
  }

  (int, int) get _todayYearMonth {
    final parts = widget.controller.todayBizDate.split('-');
    final y = int.tryParse(parts.first) ?? _year;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? _month) : _month;
    return (y, m);
  }

  bool get _hasActiveFilter =>
      _datePreset != null ||
      _selectedCategoryIds.isNotEmpty ||
      _selectedAccountIds.isNotEmpty ||
      _selectedLedgerIds.length != 1;

  String _periodLabel() {
    if (_datePreset == StatisticsDatePreset.all) {
      return '全部';
    }
    if (_datePreset == StatisticsDatePreset.recentTwoYears) {
      final (todayY, _) = _todayYearMonth;
      return '${todayY - 1} ~ $todayY';
    }
    if (_datePreset == StatisticsDatePreset.custom) {
      final start = _customStartDate;
      final end = _customEndDate;
      if (start != null && end != null) return '$start ~ $end';
      if (start != null) return '$start 起';
      if (end != null) return '截至 $end';
      return '自定义';
    }
    if (_periodMode == StatisticsPeriodMode.month) {
      return '$_year-${_month.toString().padLeft(2, '0')}';
    }
    return '$_year';
  }

  void _stepPeriod(int delta) {
    setState(() {
      if (_periodMode == StatisticsPeriodMode.month) {
        final totalM = _year * 12 + (_month - 1) + delta;
        _year = totalM ~/ 12;
        _month = (totalM % 12) + 1;
      } else {
        _year += delta;
      }
    });
  }

  Future<void> _openScopeFilterScreen() async {
    final result = await Navigator.of(context).push<StatisticsFilterState>(
      MaterialPageRoute<StatisticsFilterState>(
        builder: (_) => StatisticsFilterScreen(
          controller: widget.controller,
          referenceYear: _year,
          referenceMonth: _month,
          initialState: StatisticsFilterState(
            datePreset: _datePreset,
            customStartDate: _customStartDate,
            customEndDate: _customEndDate,
            ledgerIds: _selectedLedgerIds,
            accountIds: _selectedAccountIds,
            categoryIds: _selectedCategoryIds,
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final (todayY, todayM) = _todayYearMonth;
    setState(() {
      _selectedLedgerIds = {...result.ledgerIds};
      _selectedAccountIds = {...result.accountIds};
      _selectedCategoryIds = {...result.categoryIds};
      switch (result.datePreset) {
        case StatisticsDatePreset.thisMonth:
          _datePreset = null;
          _customStartDate = null;
          _customEndDate = null;
          _periodMode = StatisticsPeriodMode.month;
          _year = todayY;
          _month = todayM;
        case StatisticsDatePreset.lastMonth:
          _datePreset = null;
          _customStartDate = null;
          _customEndDate = null;
          _periodMode = StatisticsPeriodMode.month;
          _year = todayM == 1 ? todayY - 1 : todayY;
          _month = todayM == 1 ? 12 : todayM - 1;
        case StatisticsDatePreset.thisYear:
          _datePreset = null;
          _customStartDate = null;
          _customEndDate = null;
          _periodMode = StatisticsPeriodMode.year;
          _year = todayY;
        case StatisticsDatePreset.lastYear:
          _datePreset = null;
          _customStartDate = null;
          _customEndDate = null;
          _periodMode = StatisticsPeriodMode.year;
          _year = todayY - 1;
        case StatisticsDatePreset.all:
        case StatisticsDatePreset.recentTwoYears:
        case StatisticsDatePreset.custom:
        case null:
          _datePreset = result.datePreset;
          _customStartDate = result.customStartDate;
          _customEndDate = result.customEndDate;
      }
    });
  }

  void _openPeriodPickerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (ctx) {
        var draftYear = _year;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final colors = ctx.cashewColors;
            return CashewBottomSheetShell(
              title: _periodMode == StatisticsPeriodMode.month
                  ? '选择月份'
                  : '选择年份',
              onClose: () => Navigator.of(ctx).pop(),
              child: _periodMode == StatisticsPeriodMode.month
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: () =>
                                  setSheetState(() => draftYear -= 1),
                              tooltip: '上一年',
                              iconSize: 28,
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Text(
                              '$draftYear年',
                              style: CashewTypography.drawerTitle(
                                color: colors.ink,
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  setSheetState(() => draftYear += 1),
                              tooltip: '下一年',
                              iconSize: 28,
                              icon: const Icon(Icons.chevron_right_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: 12,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 4,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 2.0,
                              ),
                          itemBuilder: (_, idx) {
                            final m = idx + 1;
                            final active = draftYear == _year && m == _month;
                            return InkWell(
                              key: Key('stats_pick_month_$m'),
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                setState(() {
                                  _year = draftYear;
                                  _month = m;
                                });
                                Navigator.of(ctx).pop();
                              },
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: active
                                      ? colors.brandSoftBg
                                      : colors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$m月',
                                  style: CashewTypography.cjk(
                                    fontSize: 14,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: active
                                        ? colors.brandText
                                        : colors.ink,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    )
                  : GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 16,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 2.0,
                          ),
                      itemBuilder: (_, idx) {
                        final y = (_year - 4).clamp(2000, 2084) + idx;
                        final active = y == _year;
                        return InkWell(
                          key: Key('stats_pick_year_$y'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() => _year = y);
                            Navigator.of(ctx).pop();
                          },
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active
                                  ? colors.brandSoftBg
                                  : colors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$y',
                              style: CashewTypography.numeric(
                                fontSize: 14,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: active ? colors.brandText : colors.ink,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            );
          },
        );
      },
    );
  }

  void _openCategoryDrillDown(CategoryStatItem item) {
    SubcategoryStatsSheet.show(
      context,
      controller: widget.controller,
      item: item,
      periodLabel: _periodLabel(),
      kind: _kind,
    );
  }

  void _openInvestmentHelpSheet() {
    showCashewHelpSheet(
      context: context,
      title: '投资理财说明',
      items: const [
        CashewHelpItem(
          icon: Icons.account_balance_wallet_outlined,
          title: '统计范围：仅本人投资理财账户',
          description: '仅统计账户分组为「投资理财」的本人账户（股票、基金、黄金、其他理财），含已归档与不计入总资产账户。账本/账户筛选范围与「账户余额变动」一致；选择具体分类时自动隐藏本卡片。',
        ),
        CashewHelpItem(
          icon: Icons.swap_horiz_rounded,
          title: '买入 / 卖出是资金流，不计入收支',
          description: '买入为区间内转入投资理财账户的个人转账金额合计，卖出为转出金额合计；两者只改变账户市值，不计入下方分类统计与收支结余。',
        ),
        CashewHelpItem(
          icon: Icons.show_chart_rounded,
          title: '投资损益口径',
          description: '投资损益 = (期末市值 − 期初市值) − (买入 − 卖出)，数学上恒等于区间内投资账户市值重估合计；正为浮盈/已实现盈利，负为浮亏/已实现亏损。',
        ),
        CashewHelpItem(
          icon: Icons.calendar_today_outlined,
          title: '未来日期',
          description: '选择包含未来日期的区间时，会纳入预记转账与市值重估，并在存在未来记录时标记「含未来」。',
        ),
      ],
    );
  }

  void _openPeriodBalanceHelpSheet() {
    showCashewHelpSheet(
      context: context,
      title: '账户余额变动说明',
      items: const [
        CashewHelpItem(
          icon: Icons.account_balance_wallet_outlined,
          title: '统计范围：仅本人账户',
          description: '筛选了关联账户时按所选本人账户汇总；未筛选账户时按所选账本下本人已绑定账户汇总（含已归档与不计入总资产账户，不含他人账户）。选择具体分类时自动隐藏本卡片。',
        ),
        CashewHelpItem(
          icon: Icons.swap_horiz_rounded,
          title: '含转账与对账调整',
          description:
              '期初金额取区间开始前一日的账户真实余额，期末金额取区间结束日余额；期间变动 = 期末 − 期初，包含收支、转账及余额对账调整。',
        ),
        CashewHelpItem(
          icon: Icons.undo_rounded,
          title: '与下方收支结余可能不同',
          description: '退款按实际到账日影响账户余额，而下方分类统计按钱迹模式回溯冲减原支出单所属日期；因此存在跨月退款时，期间变动与下方收支结余会有差异。',
        ),
        CashewHelpItem(
          icon: Icons.calendar_today_outlined,
          title: '期初生效日与未来日期',
          description:
              '早于账户期初生效日的日期沿用期初余额基线。选择包含未来日期的区间时，会纳入预记流水与调整，并在存在未来记录时标记「含未来」。',
        ),
      ],
    );
  }

  (String?, String?) _resolveBalanceBounds(int todayY) {
    if (_datePreset == StatisticsDatePreset.all) {
      return (null, null);
    }
    if (_datePreset == StatisticsDatePreset.recentTwoYears) {
      return ('${todayY - 1}-01-01', '$todayY-12-31');
    }
    if (_datePreset == StatisticsDatePreset.custom) {
      return (_customStartDate, _customEndDate);
    }
    final yStr = _year.toString().padLeft(4, '0');
    if (_periodMode == StatisticsPeriodMode.year) {
      return ('$yStr-01-01', '$yStr-12-31');
    }
    final mStr = _month.toString().padLeft(2, '0');
    final lastDay = DateTime.utc(_year, _month + 1, 0).day;
    return (
      '$yStr-$mStr-01',
      '$yStr-$mStr-${lastDay.toString().padLeft(2, '0')}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final (todayY, _) = _todayYearMonth;
              final isAllRange = _datePreset == StatisticsDatePreset.all;
              final String? startDate;
              final String? endDate;
              if (_datePreset == StatisticsDatePreset.recentTwoYears) {
                startDate = '${todayY - 1}-01-01';
                endDate = '$todayY-12-31';
              } else if (_datePreset == StatisticsDatePreset.custom) {
                startDate = _customStartDate;
                endDate = _customEndDate;
              } else {
                startDate = null;
                endDate = null;
              }
              final freshness = ctrl.syncFreshnessForLedgers(
                _selectedLedgerIds.isEmpty
                    ? ctrl.ledgers.map((l) => l.id).toSet()
                    : _selectedLedgerIds,
              );
              final ledgerKey = _sortedSetKey(_selectedLedgerIds);
              final accountKey = _sortedSetKey(_selectedAccountIds);
              final categoryKey = _sortedSetKey(_selectedCategoryIds);
              final reportKey = (
                ctrl.dataRevision,
                _periodMode,
                _year,
                _month,
                _kind,
                ledgerKey,
                accountKey,
                categoryKey,
                isAllRange,
                startDate,
                endDate,
              );
              final StatisticsReport report;
              if (_cachedReportKey == reportKey && _cachedReport != null) {
                report = _cachedReport!;
              } else {
                report = StatisticsEngine.compute(
                  allTransactions: ctrl.allTransactions,
                  allCategories: ctrl.allCategories,
                  periodMode: _periodMode,
                  year: _year,
                  month: _month,
                  kind: _kind,
                  ledgerIds: _selectedLedgerIds,
                  accountIds: _selectedAccountIds,
                  categoryIds: _selectedCategoryIds,
                  isAllRange: isAllRange,
                  startDate: startDate,
                  endDate: endDate,
                );
                _cachedReportKey = reportKey;
                _cachedReport = report;
              }
              final (balStart, balEnd) = _resolveBalanceBounds(todayY);
              final balanceKey = (
                ctrl.dataRevision,
                ctrl.todayBizDate,
                ledgerKey,
                accountKey,
                _selectedCategoryIds.isNotEmpty,
                balStart,
                balEnd,
              );
              final PeriodBalanceSummary? periodBalance;
              if (_cachedBalanceKey == balanceKey) {
                periodBalance = _cachedPeriodBalance;
              } else {
                periodBalance = _selectedCategoryIds.isNotEmpty
                    ? null
                    : ctrl.periodBalanceSummary(
                        ledgerIds: _selectedLedgerIds,
                        accountIds: _selectedAccountIds,
                        startDate: balStart,
                        endDate: balEnd,
                      );
                _cachedBalanceKey = balanceKey;
                _cachedPeriodBalance = periodBalance;
              }
              final InvestmentPeriodSummary? investmentSummary;
              if (_cachedInvestmentKey == balanceKey) {
                investmentSummary = _cachedInvestmentSummary;
              } else {
                investmentSummary = _selectedCategoryIds.isNotEmpty
                    ? null
                    : ctrl.investmentPeriodSummary(
                        ledgerIds: _selectedLedgerIds,
                        accountIds: _selectedAccountIds,
                        startDate: balStart,
                        endDate: balEnd,
                      );
                _cachedInvestmentKey = balanceKey;
                _cachedInvestmentSummary = investmentSummary;
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child:
                        // Header: < 统计  |  [月 | 年] (strictly centered)  |  Filter icon
                        SizedBox(
                          height: 44,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CashewHeaderIconButton.back(
                                      key: const Key('stats_back_btn'),
                                      onTap: () =>
                                          Navigator.of(context).maybePop(),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '统计',
                                      style: CashewTypography.navTitle(
                                        color: colors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                height: 40,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: colors.segmentedTrack,
                                  borderRadius: BorderRadius.circular(
                                    CashewRadius.pill,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final mode
                                        in StatisticsPeriodMode.values)
                                      GestureDetector(
                                        key: Key('stats_period_${mode.key}'),
                                        onTap: () => setState(() {
                                          _periodMode = mode;
                                          _datePreset = null;
                                          _customStartDate = null;
                                          _customEndDate = null;
                                        }),
                                        child: Container(
                                          width: 54,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color:
                                                _datePreset == null &&
                                                    _periodMode == mode
                                                ? colors.surfaceCard
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              CashewRadius.pill,
                                            ),
                                            boxShadow:
                                                _datePreset == null &&
                                                    _periodMode == mode
                                                ? [
                                                    BoxShadow(
                                                      color:
                                                          colors.shadowAmbient,
                                                      blurRadius: 4,
                                                      offset: const Offset(
                                                        0,
                                                        1,
                                                      ),
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                          child: Text(
                                            mode.label,
                                            style: CashewTypography.labelMedium(
                                              color:
                                                  _datePreset == null &&
                                                      _periodMode == mode
                                                  ? colors.ink
                                                  : colors.ink2,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: CashewHeaderIconButton.custom(
                                  key: const Key('stats_filter_btn'),
                                  tooltip: '自定义筛选',
                                  onTap: _openScopeFilterScreen,
                                  child: CustomPaint(
                                    size: const Size(22, 22),
                                    painter: _FilterFunnelPainter(
                                      color: _hasActiveFilter
                                          ? colors.brandText
                                          : colors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ),
                  Expanded(
                    child: CashewPullToRefresh(
                      controller: ctrl,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                        children: [
                          // Period Switcher Row: centered `<  [calendar] 2026-12  >`
                          if (_datePreset == null)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CashewHeaderIconButton(
                                  key: const Key('stats_prev_period'),
                                  icon: Icons.chevron_left_rounded,
                                  iconSize: 27,
                                  tooltip:
                                      _periodMode == StatisticsPeriodMode.month
                                      ? '上个月'
                                      : '上一年',
                                  onTap: () => _stepPeriod(-1),
                                ),
                                const SizedBox(width: 14),
                                InkWell(
                                  key: const Key('stats_period_picker_btn'),
                                  onTap: _openPeriodPickerSheet,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CustomPaint(
                                          size: const Size(20, 20),
                                          painter: _CalendarCheckPainter(
                                            color: colors.ink,
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          _periodLabel(),
                                          key: const Key('stats_period_label'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CashewTypography.numeric(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: colors.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                CashewHeaderIconButton(
                                  key: const Key('stats_next_period'),
                                  icon: Icons.chevron_right_rounded,
                                  iconSize: 27,
                                  tooltip:
                                      _periodMode == StatisticsPeriodMode.month
                                      ? '下个月'
                                      : '下一年',
                                  onTap: () => _stepPeriod(1),
                                ),
                              ],
                            )
                          else
                            Center(
                              child: InkWell(
                                key: const Key('stats_period_picker_btn'),
                                onTap: _openScopeFilterScreen,
                                borderRadius: BorderRadius.circular(10),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CustomPaint(
                                        size: const Size(20, 20),
                                        painter: _CalendarCheckPainter(
                                          color: colors.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          _periodLabel(),
                                          key: const Key('stats_period_label'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CashewTypography.numeric(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w500,
                                            color: colors.ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (freshness.hasWarning) ...[
                            const SizedBox(height: 6),
                            Text(
                              '⚠ 同步未完成',
                              key: const Key('stats_sync_freshness'),
                              textAlign: TextAlign.center,
                              style: CashewTypography.meta(
                                color: colors.pending,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),

                          if (periodBalance != null) ...[
                            _PeriodBalanceCard(
                              summary: periodBalance,
                              onHelpTap: _openPeriodBalanceHelpSheet,
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (investmentSummary != null) ...[
                            _InvestmentSummaryCard(
                              summary: investmentSummary,
                              onHelpTap: _openInvestmentHelpSheet,
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Card 1: 分类统计 (Donut Chart + 支出/收入 + Ranked Progress Bars)
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowAmbient,
                                  offset: const Offset(0, 4),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '分类统计',
                                  style: CashewTypography.drawerTitle(
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(height: 14),

                                // Donut Chart with outer category percentage callout labels matching Figma `04_statistics.png`
                                CategoryDonutChart(
                                  key: const Key('stats_category_donut'),
                                  slices: [
                                    for (
                                      var i = 0;
                                      i < report.positiveCategories.length;
                                      i++
                                    )
                                      CategoryDonutSlice(
                                        name: report.positiveCategories[i].name,
                                        ratio:
                                            report.positiveCategories[i].ratio,
                                        color: CategoryIconCatalog.chartColorAt(
                                          i,
                                        ),
                                      ),
                                  ],
                                  centerLabel: _kind == 'expense'
                                      ? '总支出'
                                      : '总收入',
                                  centerValue: CashewMoneyFormat.formatCents(
                                    _kind == 'expense'
                                        ? report.totalExpenseCent
                                        : report.totalIncomeCent,
                                  ),
                                  centerValueKey: const Key(
                                    'stats_center_total',
                                  ),
                                  onSliceTap: (index) => _openCategoryDrillDown(
                                    report.positiveCategories[index],
                                  ),
                                ),
                                const SizedBox(height: 12),

                                // 支出 / 收入 Toggle Pill
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: colors.segmentedTrack,
                                      borderRadius: BorderRadius.circular(
                                        CashewRadius.pill,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final entry in const [
                                          ('expense', '支出'),
                                          ('income', '收入'),
                                        ])
                                          GestureDetector(
                                            key: Key('stats_kind_${entry.$1}'),
                                            onTap: () => setState(
                                              () => _kind = entry.$1,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 20,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _kind == entry.$1
                                                    ? colors.surfaceCard
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      CashewRadius.pill,
                                                    ),
                                              ),
                                              child: Text(
                                                entry.$2,
                                                style:
                                                    CashewTypography.labelMedium(
                                                      color: _kind == entry.$1
                                                          ? colors.ink
                                                          : colors.ink2,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),

                                // Category Ranking Bars
                                if (report.positiveCategories.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      '当前期间暂无正向分类数据',
                                      textAlign: TextAlign.center,
                                      style: CashewTypography.caption(
                                        color: colors.ink3,
                                      ),
                                    ),
                                  )
                                else
                                  for (
                                    var i = 0;
                                    i < report.positiveCategories.length;
                                    i++
                                  )
                                    _CategoryRankBar(
                                      item: report.positiveCategories[i],
                                      color: CategoryIconCatalog.chartColorAt(
                                        i,
                                      ),
                                      onTap: () => _openCategoryDrillDown(
                                        report.positiveCategories[i],
                                      ),
                                    ),

                                // Over-refund surplus shown under income tab without mixing into donut slices (Qianji mode)
                                if (_kind == 'income' &&
                                    report.refundIncomeCent > 0) ...[
                                  Divider(height: 22, color: colors.divider),
                                  ListTile(
                                    key: const Key('stats_refund_income_row'),
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    title: Text(
                                      '退款收入（不计入收入分类占比）',
                                      style: CashewTypography.billTitle(
                                        color: colors.ink,
                                      ),
                                    ),
                                    trailing: Text(
                                      '+${CashewMoneyFormat.formatCents(report.refundIncomeCent)}',
                                      style: CashewTypography.billAmount(
                                        color: colors.income,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Card 2: 月度收支趋势 (Bar Chart + 4-state pill)
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: colors.surfaceCard,
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadowAmbient,
                                  offset: const Offset(0, 4),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '月度收支趋势',
                                  style: CashewTypography.drawerTitle(
                                    color: colors.ink,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  height: 160,
                                  child: _MonthlyTrendChart(
                                    points: report.trendPoints,
                                    mode: _trendMode,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: colors.segmentedTrack,
                                      borderRadius: BorderRadius.circular(
                                        CashewRadius.pill,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final m in TrendSeriesMode.values)
                                          GestureDetector(
                                            key: Key('stats_trend_${m.key}'),
                                            onTap: () =>
                                                setState(() => _trendMode = m),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: _trendMode == m
                                                    ? colors.surfaceCard
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      CashewRadius.pill,
                                                    ),
                                              ),
                                              child: Text(
                                                m.label,
                                                style:
                                                    CashewTypography.captionMedium(
                                                      color: _trendMode == m
                                                          ? colors.ink
                                                          : colors.ink2,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PeriodBalanceCard extends StatelessWidget {
  const _PeriodBalanceCard({required this.summary, required this.onHelpTap});

  final PeriodBalanceSummary summary;
  final VoidCallback onHelpTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final deltaColor = summary.deltaCent > 0
        ? colors.income
        : (summary.deltaCent < 0 ? colors.expense : colors.ink2);
    final deltaText = CashewMoneyFormat.formatCents(
      summary.deltaCent,
      showPlusSign: true,
    );

    return Container(
      key: const Key('stats_period_balance_card'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(CashewRadius.card),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '账户余额变动',
                style: CashewTypography.drawerTitle(color: colors.ink),
              ),
              if (summary.hasFutureRecords) ...[
                const SizedBox(width: 8),
                Container(
                  key: const Key('stats_period_balance_future_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.pendingSoftBg,
                    borderRadius: BorderRadius.circular(CashewRadius.pill),
                  ),
                  child: Text(
                    '含未来',
                    style: CashewTypography.cjk(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: colors.pending,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                key: const Key('stats_period_balance_help_btn'),
                onTap: onHelpTap,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.question_mark_rounded,
                    size: 14,
                    color: colors.ink2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _BalanceMetricColumn(
                  label: '期初金额',
                  value: CashewMoneyFormat.formatCents(
                    summary.openingBalanceCent,
                  ),
                  valueKey: const Key('stats_period_opening_balance'),
                  valueColor: colors.ink,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
              Container(width: 1, height: 28, color: colors.divider),
              Expanded(
                child: _BalanceMetricColumn(
                  label: '期末金额',
                  value: CashewMoneyFormat.formatCents(
                    summary.closingBalanceCent,
                  ),
                  valueKey: const Key('stats_period_closing_balance'),
                  valueColor: colors.ink,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
              Container(width: 1, height: 28, color: colors.divider),
              Expanded(
                child: _BalanceMetricColumn(
                  label: '期间变动',
                  value: deltaText,
                  valueKey: const Key('stats_period_delta_balance'),
                  valueColor: deltaColor,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InvestmentSummaryCard extends StatelessWidget {
  const _InvestmentSummaryCard({
    required this.summary,
    required this.onHelpTap,
  });

  final InvestmentPeriodSummary summary;
  final VoidCallback onHelpTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final pnlColor = summary.pnlCent > 0
        ? colors.income
        : (summary.pnlCent < 0 ? colors.expense : colors.ink2);
    final pnlText = CashewMoneyFormat.formatCents(
      summary.pnlCent,
      showPlusSign: true,
    );

    return Container(
      key: const Key('stats_investment_card'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(CashewRadius.card),
        boxShadow: [
          BoxShadow(
            color: colors.shadowAmbient,
            offset: const Offset(0, 4),
            blurRadius: 14,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '投资理财',
                style: CashewTypography.drawerTitle(color: colors.ink),
              ),
              if (summary.hasFutureRecords) ...[
                const SizedBox(width: 8),
                Container(
                  key: const Key('stats_investment_future_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.pendingSoftBg,
                    borderRadius: BorderRadius.circular(CashewRadius.pill),
                  ),
                  child: Text(
                    '含未来',
                    style: CashewTypography.cjk(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: colors.pending,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                key: const Key('stats_investment_help_btn'),
                onTap: onHelpTap,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.question_mark_rounded,
                    size: 14,
                    color: colors.ink2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _BalanceMetricColumn(
                  label: '买入',
                  value: CashewMoneyFormat.formatCents(summary.buyCent),
                  valueKey: const Key('stats_investment_buy'),
                  valueColor: colors.ink,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
              Container(width: 1, height: 28, color: colors.divider),
              Expanded(
                child: _BalanceMetricColumn(
                  label: '卖出',
                  value: CashewMoneyFormat.formatCents(summary.sellCent),
                  valueKey: const Key('stats_investment_sell'),
                  valueColor: colors.ink,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
              Container(width: 1, height: 28, color: colors.divider),
              Expanded(
                child: _BalanceMetricColumn(
                  label: '投资损益',
                  value: pnlText,
                  valueKey: const Key('stats_investment_pnl'),
                  valueColor: pnlColor,
                  alignment: CrossAxisAlignment.center,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceMetricColumn extends StatelessWidget {
  const _BalanceMetricColumn({
    required this.label,
    required this.value,
    required this.valueKey,
    required this.valueColor,
    required this.alignment,
  });

  final String label;
  final String value;
  final Key valueKey;
  final Color valueColor;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final align = switch (alignment) {
      CrossAxisAlignment.start => Alignment.centerLeft,
      CrossAxisAlignment.end => Alignment.centerRight,
      _ => Alignment.center,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          Text(
            label,
            style: CashewTypography.cjk(fontSize: 11.5, color: colors.ink3),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: align,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                key: valueKey,
                maxLines: 1,
                style: CashewTypography.numeric(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: valueColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRankBar extends StatelessWidget {
  const _CategoryRankBar({
    required this.item,
    required this.color,
    required this.onTap,
  });

  final CategoryStatItem item;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final pctStr = '${(item.ratio * 100).toStringAsFixed(1)}%';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                item.name.isEmpty ? '' : item.name.characters.take(1).toString(),
                style: CashewTypography.captionMedium(color: Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        item.name,
                        style: CashewTypography.billTitle(color: colors.ink),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pctStr,
                        style: CashewTypography.caption(color: colors.ink3),
                      ),
                      const Spacer(),
                      Text(
                        CashewMoneyFormat.formatCents(item.netAmountCent),
                        style: CashewTypography.billAmount(color: colors.ink),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 6,
                      child: Stack(
                        children: [
                          Container(color: colors.surfaceMuted),
                          FractionallySizedBox(
                            widthFactor: item.ratio.clamp(0.03, 1.0),
                            child: Container(color: color),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyTrendChart extends StatelessWidget {
  const _MonthlyTrendChart({required this.points, required this.mode});

  final List<MonthlyTrendPoint> points;
  final TrendSeriesMode mode;

  String _formatAxisVal(int cents) {
    final sign = cents < 0 ? '-' : '';
    final yuan = cents.abs() / 100.0;
    if (yuan >= 1000) {
      final k = yuan / 1000.0;
      return '$sign${k == k.roundToDouble() ? '${k.toInt()}k' : '${k.toStringAsFixed(1)}k'}';
    }
    return '$sign${yuan.round()}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    var maxPos = 0;
    var minNeg = 0;
    for (final p in points) {
      if (mode == TrendSeriesMode.all || mode == TrendSeriesMode.expense) {
        if (p.expenseCent > maxPos) maxPos = p.expenseCent;
        if (p.expenseCent < minNeg) minNeg = p.expenseCent;
      }
      if (mode == TrendSeriesMode.all || mode == TrendSeriesMode.income) {
        if (p.incomeCent > maxPos) maxPos = p.incomeCent;
        if (p.incomeCent < minNeg) minNeg = p.incomeCent;
      }
      if (mode == TrendSeriesMode.balance) {
        if (p.balanceCent > maxPos) maxPos = p.balanceCent;
        if (p.balanceCent < minNeg) minNeg = p.balanceCent;
      }
    }
    if (maxPos == 0 && minNeg == 0) {
      maxPos = 100;
    }
    final hasNegative = minNeg < 0;
    final totalSpan = (maxPos - minNeg).toDouble();
    final zeroRatioFromTop = totalSpan > 0 ? maxPos / totalSpan : 1.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        const labelAreaHeight = 24.0;
        final plotHeight = math.max(
          60.0,
          constraints.maxHeight - labelAreaHeight,
        );
        final zeroY = plotHeight * zeroRatioFromTop;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Signed Y-axis ticks aligned with real zero line
            SizedBox(
              width: 38,
              child: Padding(
                padding: const EdgeInsets.only(bottom: labelAreaHeight),
                child: hasNegative
                    ? Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Text(
                              _formatAxisVal(maxPos),
                              style: CashewTypography.numeric(
                                fontSize: 10,
                                fontWeight: FontWeight.w400,
                                color: colors.ink3,
                              ),
                            ),
                          ),
                          Positioned(
                            top: (zeroY - 7).clamp(0.0, plotHeight - 14),
                            right: 0,
                            child: Text(
                              '0',
                              style: CashewTypography.numeric(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colors.ink2,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Text(
                              _formatAxisVal(minNeg),
                              style: CashewTypography.numeric(
                                fontSize: 10,
                                fontWeight: FontWeight.w400,
                                color: colors.ink3,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatAxisVal(maxPos),
                            style: CashewTypography.numeric(
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: colors.ink3,
                            ),
                          ),
                          Text(
                            _formatAxisVal((maxPos * 2) ~/ 3),
                            style: CashewTypography.numeric(
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: colors.ink3,
                            ),
                          ),
                          Text(
                            _formatAxisVal(maxPos ~/ 3),
                            style: CashewTypography.numeric(
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: colors.ink3,
                            ),
                          ),
                          Text(
                            '0',
                            style: CashewTypography.numeric(
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: colors.ink3,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Stack(
                children: [
                  // Subtle horizontal grid lines & real zero axis
                  Positioned.fill(
                    bottom: labelAreaHeight,
                    child: hasNegative
                        ? Stack(
                            children: [
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: Container(
                                  height: 1,
                                  color: colors.divider.withValues(alpha: 0.45),
                                ),
                              ),
                              Positioned(
                                top: zeroY.clamp(0.0, plotHeight - 1),
                                left: 0,
                                right: 0,
                                child: Container(
                                  key: const Key('stats_trend_zero_axis'),
                                  height: 1.2,
                                  color: colors.ink3.withValues(alpha: 0.65),
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: Container(
                                  height: 1,
                                  color: colors.divider.withValues(alpha: 0.45),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (var i = 0; i < 4; i++)
                                Container(
                                  key: i == 3
                                      ? const Key('stats_trend_zero_axis')
                                      : null,
                                  height: 1,
                                  color: colors.divider.withValues(
                                    alpha: i == 3 ? 0.9 : 0.45,
                                  ),
                                ),
                            ],
                          ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final p in points)
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (mode == TrendSeriesMode.all ||
                                        mode == TrendSeriesMode.expense)
                                      _SignedTrendBar(
                                        valueCent: p.expenseCent,
                                        totalSpan: totalSpan,
                                        zeroY: zeroY,
                                        plotHeight: plotHeight,
                                        color: p.expenseCent >= 0
                                            ? const Color(0xFFFB5A5A)
                                            : colors.transfer,
                                        width: points.length > 6 ? 6 : 11,
                                      ),
                                    if (mode == TrendSeriesMode.all)
                                      const SizedBox(width: 3),
                                    if (mode == TrendSeriesMode.all ||
                                        mode == TrendSeriesMode.income)
                                      _SignedTrendBar(
                                        valueCent: p.incomeCent,
                                        totalSpan: totalSpan,
                                        zeroY: zeroY,
                                        plotHeight: plotHeight,
                                        color: const Color(0xFF10B981),
                                        width: points.length > 6 ? 6 : 11,
                                      ),
                                    if (mode == TrendSeriesMode.balance)
                                      _SignedTrendBar(
                                        valueCent: p.balanceCent,
                                        totalSpan: totalSpan,
                                        zeroY: zeroY,
                                        plotHeight: plotHeight,
                                        color: p.balanceCent >= 0
                                            ? colors.brandText
                                            : colors.expense,
                                        width: points.length > 6 ? 8 : 14,
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: labelAreaHeight - 8,
                                child: Text(
                                  p.shortLabel,
                                  style: CashewTypography.cjk(
                                    fontSize: points.length > 6 ? 10 : 11.5,
                                    color: colors.ink3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SignedTrendBar extends StatelessWidget {
  const _SignedTrendBar({
    required this.valueCent,
    required this.totalSpan,
    required this.zeroY,
    required this.plotHeight,
    required this.color,
    required this.width,
  });

  final int valueCent;
  final double totalSpan;
  final double zeroY;
  final double plotHeight;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    if (valueCent == 0 || totalSpan <= 0) {
      return SizedBox(width: width);
    }
    final rawH = (valueCent.abs() / totalSpan) * plotHeight;
    final barH = rawH.clamp(3.0, plotHeight);
    final isPositive = valueCent > 0;
    final top = isPositive
        ? (zeroY - barH).clamp(0.0, plotHeight)
        : zeroY.clamp(0.0, plotHeight);
    final clampedH = isPositive
        ? math.min(barH, zeroY)
        : math.min(barH, math.max(0.0, plotHeight - zeroY));

    return SizedBox(
      width: width,
      height: plotHeight,
      child: Stack(
        children: [
          Positioned(
            top: top,
            left: 0,
            right: 0,
            height: clampedH,
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: isPositive
                    ? const BorderRadius.vertical(top: Radius.circular(5))
                    : const BorderRadius.vertical(bottom: Radius.circular(5)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Outline funnel icon with three short horizontal lines on the bottom-right.
class _FilterFunnelPainter extends CustomPainter {
  const _FilterFunnelPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final path = Path()
      ..moveTo(2.6 * sx, 4.2 * sy)
      ..lineTo(19.6 * sx, 4.2 * sy)
      ..lineTo(12.8 * sx, 12.2 * sy)
      ..lineTo(12.8 * sx, 18.2 * sy)
      ..lineTo(9.4 * sx, 20.4 * sy)
      ..lineTo(9.4 * sx, 12.2 * sy)
      ..close();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85 * sx
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);

    // Three short horizontal filter lines beside the lower spout
    canvas.drawLine(
      Offset(16.2 * sx, 13.0 * sy),
      Offset(20.6 * sx, 13.0 * sy),
      paint,
    );
    canvas.drawLine(
      Offset(16.2 * sx, 16.3 * sy),
      Offset(20.6 * sx, 16.3 * sy),
      paint,
    );
    canvas.drawLine(
      Offset(16.2 * sx, 19.6 * sy),
      Offset(20.6 * sx, 19.6 * sy),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _FilterFunnelPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Minimalist rounded calendar outline with a centered check mark matching the
/// period selector icon in the approved statistics design.
class _CalendarCheckPainter extends CustomPainter {
  const _CalendarCheckPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 18.0;
    final sy = size.height / 18.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45 * sx
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2.0 * sx, 2.8 * sy, 14.0 * sx, 12.8 * sy),
      Radius.circular(3.0 * sx),
    );
    canvas.drawRRect(rect, paint);

    // Subtle top divider line inside calendar header
    canvas.drawLine(
      Offset(2.4 * sx, 6.2 * sy),
      Offset(15.6 * sx, 6.2 * sy),
      paint..strokeWidth = 1.25 * sx,
    );

    // Centered checkmark inside calendar body
    final check = Path()
      ..moveTo(6.2 * sx, 11.0 * sy)
      ..lineTo(8.3 * sx, 13.0 * sy)
      ..lineTo(12.2 * sx, 9.0 * sy);
    canvas.drawPath(check, paint..strokeWidth = 1.45 * sx);
  }

  @override
  bool shouldRepaint(covariant _CalendarCheckPainter oldDelegate) =>
      oldDelegate.color != color;
}
