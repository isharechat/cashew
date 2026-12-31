import 'package:material_ui/material_ui.dart';

import '../../core/storage/local_preferences_repository.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';

class BillDateSelection {
  const BillDateSelection({
    required this.mode,
    required this.year,
    required this.month,
  });

  final BillViewMode mode;
  final int year;
  final int month;
}

/// 1:1 Figma restoration of `11 选择日期 · 全部` (`10:2637`),
/// `12 选择日期 · 按月` (`10:2666`), and `13 选择日期 · 按年` (`10:2735`).
class BillDatePickerSheet extends StatefulWidget {
  const BillDatePickerSheet({
    super.key,
    required this.initialMode,
    required this.initialYear,
    required this.initialMonth,
  });

  final BillViewMode initialMode;
  final int initialYear;
  final int initialMonth;

  static Future<BillDateSelection?> show(
    BuildContext context, {
    required BillViewMode initialMode,
    required int initialYear,
    required int initialMonth,
  }) {
    return showModalBottomSheet<BillDateSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => BillDatePickerSheet(
        initialMode: initialMode,
        initialYear: initialYear,
        initialMonth: initialMonth,
      ),
    );
  }

  @override
  State<BillDatePickerSheet> createState() => _BillDatePickerSheetState();
}

class _BillDatePickerSheetState extends State<BillDatePickerSheet> {
  static const double _bodyCardHeight = 236;
  static const int _minSupportedYear = 1900;
  static const int _maxSupportedYear = 2199;
  static const double _tileHeight = 42;
  static const double _tileSpacing = 10;

  late BillViewMode _mode;
  late int _selectedYear;
  late int _selectedMonth;
  late final ScrollController _yearScrollController;

  int get _effectiveMinYear =>
      _selectedYear < _minSupportedYear ? _selectedYear : _minSupportedYear;
  int get _effectiveMaxYear =>
      _selectedYear > _maxSupportedYear ? _selectedYear : _maxSupportedYear;

  double _yearScrollOffsetFor(int year) {
    final minY = _effectiveMinYear;
    final index = (year - minY).clamp(0, _effectiveMaxYear - minY);
    final row = index ~/ 4;
    final targetTopRow = row > 0 ? row - 1 : 0;
    return targetTopRow * (_tileHeight + _tileSpacing);
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _selectedYear = widget.initialYear;
    _selectedMonth = widget.initialMonth;
    _yearScrollController = ScrollController(
      initialScrollOffset: _yearScrollOffsetFor(_selectedYear),
    );
  }

  @override
  void dispose() {
    _yearScrollController.dispose();
    super.dispose();
  }

  void _switchMode(BillViewMode next) {
    if (_mode == next) return;
    setState(() => _mode = next);
    if (next == BillViewMode.year) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_yearScrollController.hasClients) return;
        final maxScroll = _yearScrollController.position.maxScrollExtent;
        final target = _yearScrollOffsetFor(_selectedYear).clamp(
          0.0,
          maxScroll,
        );
        _yearScrollController.jumpTo(target);
      });
    }
  }

  void _confirm([int? year, int? month]) {
    Navigator.of(context).pop(
      BillDateSelection(
        mode: _mode,
        year: year ?? _selectedYear,
        month: month ?? _selectedMonth,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      key: const Key('bill_date_picker_sheet'),
      decoration: BoxDecoration(
        color: colors.drawerFill,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(CashewRadius.sheetTop),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        bottomInset > 0 ? bottomInset + 10 : 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: 选择日期 + close button
            Row(
              children: [
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '选择日期',
                    style: CashewTypography.cjk(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                CashewHeaderIconButton.close(
                  key: const Key('date_picker_close'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Card 1: 显示方式 (按月 / 按年 / 全部)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(CashewRadius.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '显示方式',
                    style: CashewTypography.cjk(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ModeTile(
                          key: const Key('date_mode_month'),
                          label: '按月',
                          icon: Icons.calendar_today_outlined,
                          selected: _mode == BillViewMode.month,
                          onTap: () => _switchMode(BillViewMode.month),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeTile(
                          key: const Key('date_mode_year'),
                          label: '按年',
                          icon: Icons.calendar_month_outlined,
                          selected: _mode == BillViewMode.year,
                          onTap: () => _switchMode(BillViewMode.year),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ModeTile(
                          key: const Key('date_mode_all'),
                          label: '全部',
                          icon: Icons.assignment_outlined,
                          selected: _mode == BillViewMode.all,
                          onTap: () => _switchMode(BillViewMode.all),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Card 2: Mode-specific body (fixed height matching Figma 11/12/13)
            Container(
              key: const Key('date_picker_body_card'),
              height: _bodyCardHeight,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(CashewRadius.card),
              ),
              child: switch (_mode) {
                BillViewMode.all => _buildAllBody(context),
                BillViewMode.month => _buildMonthBody(context),
                BillViewMode.year => _buildYearBody(context),
              },
            ),
            const SizedBox(height: 16),
            // The gesture indicator is system chrome on devices that draw one;
            // rendering it here would double-count the bottom safe area.
            if (bottomInset <= 0)
              Center(
                child: Container(
                  width: 134,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.homeIndicator,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAllBody(BuildContext context) {
    final colors = context.cashewColors;
    return Column(
      children: [
        const SizedBox(height: 3),
        Image.asset(
          'assets/date_picker/ledger.png',
          width: 74,
          height: 74,
          excludeFromSemantics: true,
        ),
        const Spacer(),
        Text(
          '在首页加载当前账本下所有时间范围内的数据',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: CashewTypography.caption(color: colors.ink2),
        ),
        const Spacer(),
        CashewPrimaryButton(
          key: const Key('date_picker_all_confirm'),
          label: '确定',
          fullWidth: true,
          borderRadius: 14,
          minHeight: 44,
          onPressed: _confirm,
        ),
      ],
    );
  }

  Widget _buildMonthBody(BuildContext context) {
    final colors = context.cashewColors;
    final years = [
      for (var y = _selectedYear - 2; y <= _selectedYear + 2; y++) y,
    ];
    return Column(
      children: [
        SizedBox(
          height: 36,
          child: Row(
            children: [
              for (final y in years)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      key: Key('date_month_year_$y'),
                      onTap: () => setState(() => _selectedYear = y),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: y == _selectedYear
                              ? colors.primaryGradient
                              : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$y',
                            style: CashewTypography.numeric(
                              fontSize: 14,
                              fontWeight: y == _selectedYear
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: y == _selectedYear
                                  ? Colors.white
                                  : colors.ink2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: _tileSpacing,
            crossAxisSpacing: _tileSpacing,
            mainAxisExtent: _tileHeight,
          ),
          itemBuilder: (context, index) {
            final month = index + 1;
            final active = month == _selectedMonth;
            return InkWell(
              key: Key('date_month_tile_$month'),
              onTap: () => _confirm(_selectedYear, month),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: BoxDecoration(
                  color: active ? colors.brandSoftBg : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$month月',
                  style: CashewTypography.cjk(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? colors.brandText : colors.ink,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildYearBody(BuildContext context) {
    final colors = context.cashewColors;
    final minYear = _effectiveMinYear;
    final yearCount = _effectiveMaxYear - minYear + 1;
    return GridView.builder(
      key: const Key('date_year_scroll_viewport'),
      controller: _yearScrollController,
      padding: EdgeInsets.zero,
      itemCount: yearCount,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: _tileSpacing,
        crossAxisSpacing: _tileSpacing,
        mainAxisExtent: _tileHeight,
      ),
      itemBuilder: (context, index) {
        final year = minYear + index;
        final active = year == _selectedYear;
        return InkWell(
          key: Key('date_year_tile_$year'),
          onTap: () => _confirm(year, _selectedMonth),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: active ? colors.brandSoftBg : colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              '$year',
              style: CashewTypography.numeric(
                fontSize: 14,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? colors.brandText : colors.ink,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? colors.brandSoftBg : colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 26,
              color: selected ? colors.brandText : colors.ink,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: CashewTypography.cjk(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? colors.brandText : colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
