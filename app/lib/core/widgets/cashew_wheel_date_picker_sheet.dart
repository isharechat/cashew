import 'package:material_ui/material_ui.dart';

import '../domain/cashew_clock.dart';
import '../theme/theme.dart';
import 'cashew_bottom_sheet.dart';

/// Shared universal 3-column wheel date picker matching Figma
/// `19 筛选 · 选择日期` (`15:3275`): `YYYY年` | `M月` | `D日`.
class CashewWheelDatePickerSheet extends StatefulWidget {
  const CashewWheelDatePickerSheet({
    super.key,
    required this.initialIso,
    this.title = '选择日期',
    this.monthOnly = false,
    this.validate,
    this.onClear,
  });

  final String? Function(String iso)? validate;
  final VoidCallback? onClear;

  final String initialIso;
  final String title;
  final bool monthOnly;

  static Future<String?> show(
    BuildContext context, {
    required String initialIso,
    String title = '选择日期',
    bool monthOnly = false,
    String? Function(String iso)? validate,
    VoidCallback? onClear,
  }) {
    return showCashewBottomSheet<String>(
      context: context,
      builder: (_) => CashewWheelDatePickerSheet(
        initialIso: initialIso,
        title: title,
        monthOnly: monthOnly,
        validate: validate,
        onClear: onClear,
      ),
    );
  }

  @override
  State<CashewWheelDatePickerSheet> createState() =>
      _CashewWheelDatePickerSheetState();
}

class _CashewWheelDatePickerSheetState
    extends State<CashewWheelDatePickerSheet> {
  static const int _defaultMinYear = 1900;
  static const int _defaultMaxYear = 2199;

  late final int _startYear;
  late final int _yearCount;
  String? _error;
  late int _year;
  late int _month;
  late int _day;
  late final FixedExtentScrollController _yearCtrl;
  late final FixedExtentScrollController _monthCtrl;
  late int _lastDaysInMonth;
  late FixedExtentScrollController _dayCtrl;

  @override
  void initState() {
    super.initState();
    final dt =
        DateTime.tryParse(widget.initialIso) ?? CashewClock.nowShanghai();
    // Never silently clamp existing out-of-range business dates (e.g. historical CSV imports)
    final minYear = dt.year < _defaultMinYear ? dt.year : _defaultMinYear;
    final maxYear = dt.year > _defaultMaxYear ? dt.year : _defaultMaxYear;
    _startYear = minYear;
    _yearCount = maxYear - minYear + 1;
    _year = dt.year;
    _month = dt.month;
    _day = dt.day;
    _lastDaysInMonth = DateTime.utc(_year, _month + 1, 0).day;
    _yearCtrl = FixedExtentScrollController(initialItem: _year - _startYear);
    _monthCtrl = FixedExtentScrollController(initialItem: _month - 1);
    _dayCtrl = FixedExtentScrollController(initialItem: _day - 1);
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _monthCtrl.dispose();
    _dayCtrl.dispose();
    super.dispose();
  }

  int get _daysInMonth => DateTime.utc(_year, _month + 1, 0).day;

  void _syncDayControllerIfNeeded() {
    final days = _daysInMonth;
    if (days == _lastDaysInMonth) return;
    _lastDaysInMonth = days;
    if (_day > days) _day = days;
    final oldCtrl = _dayCtrl;
    _dayCtrl = FixedExtentScrollController(initialItem: _day - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) => oldCtrl.dispose());
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int first,
    required int count,
    required int selected,
    required String unit,
    required ValueChanged<int> select,
  }) {
    return Expanded(
      child: CashewWheelColumn(
        key: ValueKey('$unit$count'),
        controller: controller,
        first: first,
        count: count,
        selected: selected,
        label: (value) => '$value$unit',
        onSelected: (value) => setState(() {
          _error = null;
          select(value);
          if (!widget.monthOnly) _syncDayControllerIfNeeded();
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final clampedDay = _day > _daysInMonth ? _daysInMonth : _day;

    return CashewBottomSheetShell(
      title: widget.title,
      showHandle: false,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: colors.surfaceCard,
              foregroundColor: colors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 34),
              shape: const StadiumBorder(),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              '取消',
              style: CashewTypography.labelMedium(color: colors.ink2),
            ),
          ),
          const SizedBox(width: 4),
          FilledButton(
            key: const Key('wheel_date_confirm_btn'),
            onPressed: () {
              final day = widget.monthOnly ? 1 : clampedDay;
              final iso =
                  '${_year.toString().padLeft(4, '0')}-${_month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
              final error = widget.validate?.call(iso);
              if (error != null) {
                setState(() => _error = error);
                return;
              }
              Navigator.of(context).pop(iso);
            },
            style: FilledButton.styleFrom(
              backgroundColor: colors.brandGradientStart,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 34),
            ),
            child: const Text('确定'),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
              height: 224,
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Row(
                    children: [
                      _wheel(
                        controller: _yearCtrl,
                        first: _startYear,
                        count: _yearCount,
                        selected: _year,
                        unit: '年',
                        select: (v) => _year = v,
                      ),
                      _wheel(
                        controller: _monthCtrl,
                        first: 1,
                        count: 12,
                        selected: _month,
                        unit: '月',
                        select: (v) => _month = v,
                      ),
                      if (!widget.monthOnly)
                        _wheel(
                          controller: _dayCtrl,
                          first: 1,
                          count: _daysInMonth,
                          selected: clampedDay,
                          unit: '日',
                          select: (v) => _day = v,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.onClear != null || _error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.onClear != null)
                      TextButton(
                        key: const Key('wheel_date_clear_btn'),
                        style: TextButton.styleFrom(
                          backgroundColor: colors.brandSoftBg,
                          foregroundColor: colors.brandText,
                        ),
                        onPressed: () {
                          widget.onClear!();
                          Navigator.of(context).pop();
                        },
                        child: const Text('设为无截止'),
                      ),
                    if (_error != null)
                      Text(
                        _error!,
                        style: CashewTypography.captionMedium(
                          color: colors.expense,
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

class CashewWheelColumn extends StatelessWidget {
  const CashewWheelColumn({
    super.key,
    required this.controller,
    this.first = 1,
    required this.count,
    required this.selected,
    required this.label,
    required this.onSelected,
  });
  final FixedExtentScrollController controller;
  final int first;
  final int count;
  final int selected;
  final String Function(int) label;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 40,
      diameterRatio: 100,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: (index) => onSelected(first + index),
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (_, index) {
          final value = first + index;
          final active = value == selected;
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label(value),
                style: CashewTypography.cjk(
                  fontSize: active ? 16 : 14,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? colors.ink : colors.ink2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
