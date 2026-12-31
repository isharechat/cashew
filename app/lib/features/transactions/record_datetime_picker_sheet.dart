import 'package:material_ui/material_ui.dart';

import '../../core/domain/cashew_clock.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';

/// A date-only change preserves the optional minute on historical records.
typedef RecordDateTimePick = ({String bizDate, String? bizTime});

enum _PickerView { calendar, month, time }

/// The calendar and its month and time selectors in Figma `31:4647`,
/// `31:4904`, and `31:5135`.
class RecordDateTimePickerSheet extends StatefulWidget {
  const RecordDateTimePickerSheet({
    super.key,
    required this.initialBizDate,
    this.initialBizTime,
  });

  final String initialBizDate;
  final String? initialBizTime;

  static Future<RecordDateTimePick?> show(
    BuildContext context, {
    required String initialBizDate,
    String? initialBizTime,
  }) {
    return showModalBottomSheet<RecordDateTimePick>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Keep wheel scrolling inside the time editor.
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: context.cashewColors.scrim,
      builder: (_) => RecordDateTimePickerSheet(
        initialBizDate: initialBizDate,
        initialBizTime: initialBizTime,
      ),
    );
  }

  @override
  State<RecordDateTimePickerSheet> createState() =>
      _RecordDateTimePickerSheetState();
}

class _RecordDateTimePickerSheetState extends State<RecordDateTimePickerSheet> {
  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  static const _shortcuts = ['今天', '昨天', '前天'];
  static const _midnight = TimeOfDay(hour: 0, minute: 0);

  late final DateTime _today;
  late final int _minYear;
  late final int _maxYear;
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  late int _browsedYear;
  TimeOfDay? _time;
  _PickerView _view = _PickerView.calendar;

  @override
  void initState() {
    super.initState();
    final now = CashewClock.nowShanghai();
    _today = DateTime.utc(now.year, now.month, now.day);
    final initial = DateTime.tryParse(widget.initialBizDate) ?? _today;
    _selectedDate = DateTime.utc(initial.year, initial.month, initial.day);
    _visibleMonth = DateTime.utc(initial.year, initial.month);
    _browsedYear = initial.year;
    _minYear = initial.year < 1900 ? initial.year : 1900;
    _maxYear = initial.year > 2199 ? initial.year : 2199;
    final timeParts = widget.initialBizTime?.split(':');
    if (timeParts != null) {
      _time = TimeOfDay(
        hour: (int.tryParse(timeParts.first) ?? 0).clamp(0, 23),
        minute: (timeParts.length == 2 ? int.tryParse(timeParts[1]) ?? 0 : 0)
            .clamp(0, 59),
      );
    }
  }

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = date;
      _visibleMonth = DateTime.utc(date.year, date.month);
    });
  }

  void _changeMonth(int offset) => setState(() {
    _visibleMonth = DateTime.utc(
      _visibleMonth.year,
      _visibleMonth.month + offset,
    );
  });

  void _confirm() {
    final date = _selectedDate;
    Navigator.of(context).pop((
      bizDate:
          '${date.year.toString().padLeft(4, '0')}-${_two(date.month)}-${_two(date.day)}',
      bizTime: _timeLabel,
    ));
  }

  String? get _timeLabel {
    final time = _time;
    return time == null ? null : '${_two(time.hour)}:${_two(time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    // Keep the 844 px baseline and spend extra height on the calendar rows.
    final rowHeight =
        48 + (MediaQuery.sizeOf(context).height - 844).clamp(0.0, 100.0) / 10;
    return CashewBottomSheetShell(
      key: const Key('record_datetime_sheet'),
      title: '选择时间',
      titleStyle: CashewTypography.sectionTitle(color: colors.ink),
      showHandle: false,
      headerPadding: const EdgeInsets.symmetric(horizontal: 12),
      padding: EdgeInsets.fromLTRB(
        10,
        12,
        10,
        26 - safeBottom.clamp(8.0, 26.0),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PickerPill(
            key: const Key('record_datetime_cancel_btn'),
            label: '取消',
            width: 66,
            height: 36,
            tapHeight: 40,
            fill: colors.surfaceCard,
            onTap: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 10),
          _PickerPill(
            key: const Key('record_datetime_confirm_btn'),
            label: '确定',
            width: 66,
            height: 36,
            tapHeight: 40,
            emphasized: true,
            fill: colors.brandGradientStart,
            ink: Colors.white,
            onTap: _confirm,
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Material(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 432 + 6 * (rowHeight - 48),
            child: switch (_view) {
              _PickerView.calendar => _calendar(colors, rowHeight),
              _PickerView.month => _monthSelector(colors),
              _PickerView.time => _timeSelector(colors),
            },
          ),
        ),
      ),
    );
  }

  Color _chipFill(CashewColors colors) =>
      Theme.of(context).brightness == Brightness.dark
      ? colors.surfaceSubtle
      : colors.canvas;

  Widget _calendar(CashewColors colors, double rowHeight) {
    final month = _visibleMonth;
    final firstColumn = month.weekday - DateTime.monday;
    final dayCount = DateTime.utc(month.year, month.month + 1, 0).day;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 2),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('record_calendar_month'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          foregroundColor: colors.ink,
                        ),
                        onPressed: () => setState(() {
                          _browsedYear = month.year;
                          _view = _PickerView.month;
                        }),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                '${month.year}年${month.month}月',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CashewTypography.numeric(fontSize: 16),
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _arrow(
                    label: '上个月',
                    previous: true,
                    onTap: month.year == _minYear && month.month == 1
                        ? null
                        : () => _changeMonth(-1),
                  ),
                  _arrow(
                    label: '下个月',
                    onTap: month.year == _maxYear && month.month == 12
                        ? null
                        : () => _changeMonth(1),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: Row(
              children: [
                for (final weekday in _weekdays)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          weekday,
                          style: CashewTypography.cjk(
                            fontSize: 13,
                            color: colors.ink2,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var row = 0; row < 6; row++)
            SizedBox(
              height: rowHeight,
              child: Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _dayCell(
                        row * 7 + column - firstColumn + 1,
                        dayCount,
                        colors,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Row(
              children: [
                for (var i = 0; i < _shortcuts.length; i++) ...[
                  Expanded(flex: 6, child: _shortcut(i, colors)),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 11,
                  child: _PickerPill(
                    key: const Key('record_calendar_time'),
                    label: '时间 ${_timeLabel ?? '--:--'}',
                    emphasized: true,
                    fill: _chipFill(colors),
                    onTap: () => setState(() => _view = _PickerView.time),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrow({
    required String label,
    bool previous = false,
    VoidCallback? onTap,
  }) {
    return SizedBox(
      width: 46,
      height: 48,
      child: IconButton(
        tooltip: label,
        iconSize: 28,
        onPressed: onTap,
        color: context.cashewColors.ink2,
        icon: Icon(
          previous ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
        ),
      ),
    );
  }

  Widget _dayCell(int day, int dayCount, CashewColors colors) {
    if (day < 1 || day > dayCount) return const SizedBox.shrink();
    final month = _visibleMonth;
    final date = DateTime.utc(month.year, month.month, day);
    final selected = date == _selectedDate;
    return Semantics(
      button: true,
      selected: selected,
      label: '${date.year}年${date.month}月${date.day}日',
      child: InkWell(
        key: ValueKey('record_calendar_day_$day'),
        borderRadius: BorderRadius.circular(24),
        onTap: () => _selectDate(date),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 48, maxHeight: 48),
            child: AspectRatio(
              aspectRatio: 1,
              child: Ink(
                decoration: ShapeDecoration(
                  shape: const CircleBorder(),
                  color: selected
                      ? colors.brandGradientStart
                      : Colors.transparent,
                ),
                child: Center(
                  child: ExcludeSemantics(
                    child: Text(
                      '$day',
                      style: CashewTypography.numeric(
                        fontSize: 16,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? Colors.white : colors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shortcut(int index, CashewColors colors) {
    final date = _today.subtract(Duration(days: index));
    final selected = date == _selectedDate;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _PickerPill(
      label: _shortcuts[index],
      selected: selected,
      emphasized: selected,
      fill: selected
          ? Color.alphaBlend(
              colors.brandText.withValues(alpha: 0.12),
              colors.surfaceCard,
            )
          : _chipFill(colors),
      ink: selected
          ? (isDark ? colors.brandText : colors.brandGradientStart)
          : null,
      onTap: () => _selectDate(date),
    );
  }

  Widget _monthSelector(CashewColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: [
          Row(
            children: [
              _arrow(
                label: '上一年',
                previous: true,
                onTap: _browsedYear == _minYear
                    ? null
                    : () => setState(() => _browsedYear--),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '$_browsedYear年',
                    style: CashewTypography.numeric(
                      fontSize: 18,
                      color: colors.ink,
                    ),
                  ),
                ),
              ),
              _arrow(
                label: '下一年',
                onTap: _browsedYear == _maxYear
                    ? null
                    : () => setState(() => _browsedYear++),
              ),
            ],
          ),
          const SizedBox(height: 24),
          for (var row = 0; row < 4; row++) ...[
            Row(
              spacing: 6,
              children: [
                for (var column = 1; column <= 3; column++)
                  Expanded(child: _monthPill(row * 3 + column, colors)),
              ],
            ),
            const SizedBox(height: 16),
          ],
          const Spacer(),
          _PickerPill(
            label: '返回日历',
            width: 108,
            fill: _chipFill(colors),
            emphasized: true,
            onTap: () => setState(() => _view = _PickerView.calendar),
          ),
        ],
      ),
    );
  }

  Widget _monthPill(int month, CashewColors colors) {
    final selected =
        _visibleMonth.year == _browsedYear && _visibleMonth.month == month;
    return _PickerPill(
      key: ValueKey('record_calendar_month_$month'),
      height: 48,
      tapHeight: 48,
      label: '$month月',
      selected: selected,
      fill: selected ? colors.brandGradientStart : _chipFill(colors),
      ink: selected ? Colors.white : null,
      emphasized: selected,
      onTap: () => setState(() {
        _visibleMonth = DateTime.utc(_browsedYear, month);
        _view = _PickerView.calendar;
      }),
    );
  }

  Widget _timeSelector(CashewColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Center(
              child: Text(
                '选择时分',
                style: CashewTypography.sectionTitle(color: colors.ink),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: _TimeWheels(
                time: _time ?? _midnight,
                bandColor: _chipFill(colors),
                onHourChanged: (hour) => setState(() {
                  _time = (_time ?? _midnight).replacing(hour: hour);
                }),
                onMinuteChanged: (minute) => setState(() {
                  _time = (_time ?? _midnight).replacing(minute: minute);
                }),
              ),
            ),
          ),
          _PickerPill(
            label: '完成',
            width: 108,
            emphasized: true,
            fill: _chipFill(colors),
            onTap: () => setState(() {
              _time ??= _midnight;
              _view = _PickerView.calendar;
            }),
          ),
        ],
      ),
    );
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

class _TimeWheels extends StatefulWidget {
  const _TimeWheels({
    required this.time,
    required this.bandColor,
    required this.onHourChanged,
    required this.onMinuteChanged,
  });

  final TimeOfDay time;
  final Color bandColor;
  final ValueChanged<int> onHourChanged;
  final ValueChanged<int> onMinuteChanged;

  @override
  State<_TimeWheels> createState() => _TimeWheelsState();
}

class _TimeWheelsState extends State<_TimeWheels> {
  late final _hours = FixedExtentScrollController(
    initialItem: widget.time.hour,
  );
  late final _minutes = FixedExtentScrollController(
    initialItem: widget.time.minute,
  );

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: widget.bandColor,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: _wheel(
                    key: const Key('record_wheel_hour'),
                    controller: _hours,
                    count: 24,
                    unit: '时',
                    selected: widget.time.hour,
                    onChanged: widget.onHourChanged,
                  ),
                ),
                Expanded(
                  child: _wheel(
                    key: const Key('record_wheel_minute'),
                    controller: _minutes,
                    count: 60,
                    unit: '分',
                    selected: widget.time.minute,
                    onChanged: widget.onMinuteChanged,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _wheel({
    required Key key,
    required FixedExtentScrollController controller,
    required int count,
    required String unit,
    required int selected,
    required ValueChanged<int> onChanged,
  }) {
    final colors = context.cashewColors;
    return ListWheelScrollView.useDelegate(
      key: key,
      controller: controller,
      itemExtent: 40,
      diameterRatio: 100,
      physics: const FixedExtentScrollPhysics(),
      onSelectedItemChanged: onChanged,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (_, index) => Center(
          child: Text(
            '${_two(index)}$unit',
            style: CashewTypography.numeric(
              fontSize: index == selected ? 18 : 16,
              fontWeight: index == selected ? FontWeight.w600 : FontWeight.w400,
              color: index == selected ? colors.ink : colors.ink2,
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerPill extends StatelessWidget {
  const _PickerPill({
    super.key,
    required this.label,
    required this.fill,
    required this.onTap,
    this.ink,
    this.selected,
    this.emphasized = false,
    this.width = double.infinity,
    this.height = 32,
    this.tapHeight = 44,
  });

  final String label;
  final Color fill;
  final Color? ink;
  final VoidCallback onTap;
  final bool? selected;
  final bool emphasized;
  final double width;
  final double height;
  final double tapHeight;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height / 2);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: tapHeight,
            child: Center(
              child: Ink(
                width: width,
                height: height,
                decoration: BoxDecoration(color: fill, borderRadius: radius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: CashewTypography.numeric(
                          fontSize: 14,
                          fontWeight: emphasized
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: ink ?? context.cashewColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
