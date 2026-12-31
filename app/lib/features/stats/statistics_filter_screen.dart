import 'package:material_ui/material_ui.dart';

import '../../core/domain/statistics_engine.dart';
import '../../core/storage/cashew_database.dart';
import '../../core/theme/theme.dart';
import '../../core/widgets/widgets.dart';
import '../auth/cashew_app_controller.dart';
import '../ledgers/ledger_cover_art.dart';

class StatisticsFilterState {
  const StatisticsFilterState({
    this.datePreset,
    this.customStartDate,
    this.customEndDate,
    this.ledgerIds = const {},
    this.accountIds = const {},
    this.categoryIds = const {},
  });

  final StatisticsDatePreset? datePreset;
  final String? customStartDate;
  final String? customEndDate;
  final Set<String> ledgerIds;
  final Set<String> accountIds;
  final Set<String> categoryIds;
}

/// Full-page custom filter screen for Statistics matching the approved
/// `自定义筛选` layout (no 账本成员 section; expandable multi-select 分类;
/// reusable 3-column wheel date picker `19 筛选 · 选择日期`).
class StatisticsFilterScreen extends StatefulWidget {
  const StatisticsFilterScreen({
    super.key,
    required this.controller,
    required this.initialState,
    required this.referenceYear,
    required this.referenceMonth,
  });

  final CashewAppController controller;
  final StatisticsFilterState initialState;
  final int referenceYear;
  final int referenceMonth;

  @override
  State<StatisticsFilterScreen> createState() => _StatisticsFilterScreenState();
}

class _StatisticsFilterScreenState extends State<StatisticsFilterScreen> {
  StatisticsDatePreset? _datePreset;
  String? _customStartDate;
  String? _customEndDate;
  late Set<String> _selectedLedgerIds;
  late Set<String> _selectedAccountIds;
  late Set<String> _selectedCategoryIds;

  bool _categoryExpanded = false;
  bool _accountExpanded = false;
  final Set<String> _expandedRootCategoryIds = {};

  @override
  void initState() {
    super.initState();
    _datePreset = widget.initialState.datePreset;
    _customStartDate = widget.initialState.customStartDate;
    _customEndDate = widget.initialState.customEndDate;
    _selectedLedgerIds = {...widget.initialState.ledgerIds};
    _selectedAccountIds = {...widget.initialState.accountIds};
    _selectedCategoryIds = {...widget.initialState.categoryIds};
    _normalizeSelectedCategories();
  }

  void _normalizeSelectedCategories() {
    final cats = _scopedCategories();
    final childrenByParent = <String, List<LocalCategory>>{};
    for (final c in cats) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }
    for (final entry in childrenByParent.entries) {
      final rootId = entry.key;
      final children = entry.value;
      final selectedChildCount = children
          .where((c) => _selectedCategoryIds.contains(c.id))
          .length;
      if (_selectedCategoryIds.contains(rootId) && selectedChildCount == 0) {
        _selectedCategoryIds.addAll(children.map((c) => c.id));
      } else if (selectedChildCount == children.length && children.isNotEmpty) {
        _selectedCategoryIds.add(rootId);
      }
    }
  }

  int _selectedCategoryDisplayCount() {
    final cats = _scopedCategories();
    final roots = cats.where((c) => c.parentId == null);
    final childrenByParent = <String, List<LocalCategory>>{};
    for (final c in cats) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }
    var count = 0;
    for (final root in roots) {
      final children = childrenByParent[root.id] ?? const [];
      if (children.isEmpty) {
        if (_selectedCategoryIds.contains(root.id)) count += 1;
      } else {
        final selectedChildren = children
            .where((c) => _selectedCategoryIds.contains(c.id))
            .length;
        if (selectedChildren == children.length &&
            _selectedCategoryIds.contains(root.id)) {
          count += 1;
        } else {
          count += selectedChildren;
        }
      }
    }
    return count;
  }

  int get _todayYear {
    final parts = widget.controller.todayBizDate.split('-');
    return int.tryParse(parts.first) ?? widget.referenceYear;
  }

  void _resetAll() {
    setState(() {
      _datePreset = null;
      _customStartDate = null;
      _customEndDate = null;
      _selectedCategoryIds = {};
      _selectedAccountIds = {};
      final currentLedger = widget.controller.selectedLedger?.id;
      _selectedLedgerIds = currentLedger != null ? {currentLedger} : {};
    });
  }

  Future<void> _openWheelDatePicker({required bool isStart}) async {
    final current = isStart ? _customStartDate : _customEndDate;
    final picked = await CashewWheelDatePickerSheet.show(
      context,
      initialIso: current ?? widget.controller.todayBizDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _datePreset = StatisticsDatePreset.custom;
        if (isStart) {
          _customStartDate = picked;
        } else {
          _customEndDate = picked;
        }
      });
    }
  }

  void _selectPreset(StatisticsDatePreset preset) {
    setState(() {
      _datePreset = preset;
      _customStartDate = null;
      _customEndDate = null;
    });
  }

  void _confirm() {
    if (_datePreset == StatisticsDatePreset.custom &&
        _customStartDate != null &&
        _customEndDate != null &&
        _customStartDate!.compareTo(_customEndDate!) > 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('开始日期不能晚于截止日期')));
      return;
    }
    Navigator.of(context).pop(
      StatisticsFilterState(
        datePreset: _datePreset,
        customStartDate: _customStartDate,
        customEndDate: _customEndDate,
        ledgerIds: {..._selectedLedgerIds},
        accountIds: {..._selectedAccountIds},
        categoryIds: {..._selectedCategoryIds},
      ),
    );
  }

  List<LocalCategory> _scopedCategories() {
    final all = widget.controller.allCategories;
    return all.where((c) {
      if (c.deletedAt != null) return false;
      if (c.kind != 'expense' && c.kind != 'income') return false;
      if (_selectedLedgerIds.isNotEmpty &&
          !_selectedLedgerIds.contains(c.ledgerId)) {
        return false;
      }
      return true;
    }).toList();
  }

  String _accountSummaryLabel() {
    if (_selectedAccountIds.isEmpty) return '';
    if (_selectedAccountIds.length == 1) {
      final id = _selectedAccountIds.first;
      for (final a in widget.controller.accounts) {
        if (a.id == id) return a.name;
      }
    }
    return '已选 ${_selectedAccountIds.length} 项';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    final ctrl = widget.controller;
    final todayYear = _todayYear;
    final twoYearLabel = '${todayYear - 1}年 ~ $todayYear年';
    final selectedCategoryCount = _selectedCategoryDisplayCount();

    return Scaffold(
      key: const Key('stats_filter_screen'),
      body: Container(
        decoration: BoxDecoration(gradient: colors.canvasGradient),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Header: < 自定义筛选   重置
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: CashewBackTitleRow(
                  backKey: const Key('stats_filter_back_btn'),
                  title: '自定义筛选',
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: TextButton(
                    key: const Key('stats_filter_reset_btn'),
                    onPressed: _resetAll,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.ink,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      '重置',
                      style: CashewTypography.cjk(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: colors.ink,
                      ),
                    ),
                  ),
                ),
              ),

              // Scrollable Filter Cards
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  children: [
                    // Card 1: 日期范围 + 自定义日期
                    _FilterCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '日期范围',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ).copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              for (final (idx, preset) in const [
                                (0, StatisticsDatePreset.all),
                                (1, StatisticsDatePreset.thisMonth),
                                (2, StatisticsDatePreset.lastMonth),
                                (3, StatisticsDatePreset.thisYear),
                              ]) ...[
                                if (idx > 0) const SizedBox(width: 8),
                                Expanded(
                                  child: _DatePresetChip(
                                    key: Key('stats_filter_date_${preset.key}'),
                                    label: preset.label,
                                    selected: _datePreset == preset,
                                    onTap: () => _selectPreset(preset),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final colW = (constraints.maxWidth - 24) / 4;
                              return Row(
                                children: [
                                  SizedBox(
                                    width: colW,
                                    child: _DatePresetChip(
                                      key: const Key(
                                        'stats_filter_date_last_year',
                                      ),
                                      label:
                                          StatisticsDatePreset.lastYear.label,
                                      selected:
                                          _datePreset ==
                                          StatisticsDatePreset.lastYear,
                                      onTap: () => _selectPreset(
                                        StatisticsDatePreset.lastYear,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: colW * 2 + 8,
                                    child: _DatePresetChip(
                                      key: const Key(
                                        'stats_filter_date_recent_two_years',
                                      ),
                                      label: twoYearLabel,
                                      selected:
                                          _datePreset ==
                                          StatisticsDatePreset.recentTwoYears,
                                      onTap: () => _selectPreset(
                                        StatisticsDatePreset.recentTwoYears,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 18),
                          Text(
                            '自定义日期',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ).copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _CustomDateBox(
                                  key: const Key(
                                    'stats_filter_custom_start_btn',
                                  ),
                                  value: _customStartDate,
                                  placeholder: '开始日期',
                                  active:
                                      _datePreset ==
                                          StatisticsDatePreset.custom &&
                                      _customStartDate != null,
                                  onTap: () =>
                                      _openWheelDatePicker(isStart: true),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  '-',
                                  style: CashewTypography.body(
                                    color: colors.ink2,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _CustomDateBox(
                                  key: const Key('stats_filter_custom_end_btn'),
                                  value: _customEndDate,
                                  placeholder: '截止日期',
                                  active:
                                      _datePreset ==
                                          StatisticsDatePreset.custom &&
                                      _customEndDate != null,
                                  onTap: () =>
                                      _openWheelDatePicker(isStart: false),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Card 2: 分类 (click to expand dropdown inline, multi-select checkboxes)
                    _FilterCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InkWell(
                            key: const Key('stats_filter_category_header'),
                            borderRadius: BorderRadius.circular(
                              CashewRadius.card,
                            ),
                            onTap: () => setState(
                              () => _categoryExpanded = !_categoryExpanded,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 16,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    '分类',
                                    style: CashewTypography.drawerTitle(
                                      color: colors.ink,
                                    ).copyWith(fontSize: 15),
                                  ),
                                  const Spacer(),
                                  if (selectedCategoryCount > 0) ...[
                                    Text(
                                      '已选 $selectedCategoryCount 项',
                                      key: const Key(
                                        'stats_filter_category_summary',
                                      ),
                                      style: CashewTypography.captionMedium(
                                        color: colors.brandText,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Icon(
                                    _categoryExpanded
                                        ? Icons.keyboard_arrow_down_rounded
                                        : Icons.chevron_right_rounded,
                                    size: 20,
                                    color: colors.ink3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _categoryExpanded
                                ? _buildCategoryDropdown(context)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Card 3: 关联账户 (keeps account detail -> stats pre-selection working)
                    if (ctrl.accounts.isNotEmpty) ...[
                      _FilterCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              key: const Key('stats_filter_account_header'),
                              borderRadius: BorderRadius.circular(
                                CashewRadius.card,
                              ),
                              onTap: () => setState(
                                () => _accountExpanded = !_accountExpanded,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 16,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      '关联账户',
                                      style: CashewTypography.drawerTitle(
                                        color: colors.ink,
                                      ).copyWith(fontSize: 15),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _selectedAccountIds.isNotEmpty
                                          ? Text(
                                              _accountSummaryLabel(),
                                              key: const Key(
                                                'stats_filter_account_summary',
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.right,
                                              style:
                                                  CashewTypography.captionMedium(
                                                    color: colors.brandText,
                                                  ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                    if (_selectedAccountIds.isNotEmpty)
                                      const SizedBox(width: 4),
                                    Icon(
                                      _accountExpanded
                                          ? Icons.keyboard_arrow_down_rounded
                                          : Icons.chevron_right_rounded,
                                      size: 20,
                                      color: colors.ink3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: _accountExpanded
                                  ? _buildAccountDropdown(context)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Card 4: 选择账本
                    _FilterCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '选择账本',
                            style: CashewTypography.drawerTitle(
                              color: colors.ink,
                            ).copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < ctrl.ledgers.length; i++) ...[
                            if (i > 0) Divider(height: 1, color: colors.divider),
                            _buildLedgerRow(context, ctrl.ledgers[i]),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Fixed bottom confirm button
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: CashewPrimaryButton(
                    key: const Key('stats_filter_confirm_btn'),
                    label: '确定',
                    fullWidth: true,
                    borderRadius: 14,
                    minHeight: 48,
                    onPressed: _confirm,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryDropdown(BuildContext context) {
    final colors = context.cashewColors;
    final cats = _scopedCategories();
    final roots = cats.where((c) => c.parentId == null).toList();
    final childrenByParent = <String, List<LocalCategory>>{};
    for (final c in cats) {
      if (c.parentId != null) {
        childrenByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    if (roots.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Text(
          '当前账本暂无可选分类',
          style: CashewTypography.caption(color: colors.ink3),
        ),
      );
    }

    final expenseRoots = roots.where((c) => c.kind == 'expense').toList();
    final incomeRoots = roots.where((c) => c.kind == 'income').toList();

    Widget buildSection(String title, List<LocalCategory> sectionRoots) {
      if (sectionRoots.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
            child: Text(
              title,
              style: CashewTypography.captionMedium(color: colors.ink3),
            ),
          ),
          for (var i = 0; i < sectionRoots.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: colors.divider,
              ),
            _buildCategoryRootRow(
              context,
              sectionRoots[i],
              childrenByParent[sectionRoots[i].id] ?? const [],
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: colors.divider),
        buildSection('支出分类', expenseRoots),
        buildSection('收入分类', incomeRoots),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildCategoryRootRow(
    BuildContext context,
    LocalCategory root,
    List<LocalCategory> children,
  ) {
    final colors = context.cashewColors;
    final selectedChildCount = children
        .where((c) => _selectedCategoryIds.contains(c.id))
        .length;
    final bool? checkboxValue;
    if (children.isEmpty) {
      checkboxValue = _selectedCategoryIds.contains(root.id);
    } else if (selectedChildCount == children.length &&
        _selectedCategoryIds.contains(root.id)) {
      checkboxValue = true;
    } else if (selectedChildCount == 0 &&
        !_selectedCategoryIds.contains(root.id)) {
      checkboxValue = false;
    } else {
      checkboxValue = null;
    }
    final expanded = _expandedRootCategoryIds.contains(root.id);

    void toggleRoot() {
      setState(() {
        if (children.isEmpty) {
          if (_selectedCategoryIds.contains(root.id)) {
            _selectedCategoryIds.remove(root.id);
          } else {
            _selectedCategoryIds.add(root.id);
          }
        } else if (checkboxValue == true) {
          _selectedCategoryIds.remove(root.id);
          for (final child in children) {
            _selectedCategoryIds.remove(child.id);
          }
        } else {
          _selectedCategoryIds.add(root.id);
          for (final child in children) {
            _selectedCategoryIds.add(child.id);
          }
        }
      });
    }

    void toggleChild(LocalCategory child) {
      setState(() {
        if (_selectedCategoryIds.contains(child.id)) {
          _selectedCategoryIds.remove(child.id);
          _selectedCategoryIds.remove(root.id);
        } else {
          _selectedCategoryIds.add(child.id);
          final allChildrenSelected = children.every(
            (c) => _selectedCategoryIds.contains(c.id),
          );
          if (allChildrenSelected) {
            _selectedCategoryIds.add(root.id);
          }
        }
      });
    }

    return Column(
      children: [
        InkWell(
          key: Key('stats_filter_category_row_${root.id}'),
          onTap: toggleRoot,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              children: [
                CashewCategoryIcon(
                  icon: root.icon,
                  name: root.name,
                  diameter: 30,
                  size: 16,
                  background: colors.surfaceMuted,
                  color: colors.ink2,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    root.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.detailRow(color: colors.ink),
                  ),
                ),
                if (children.isNotEmpty)
                  InkWell(
                    key: Key('stats_filter_category_expand_${root.id}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() {
                      if (expanded) {
                        _expandedRootCategoryIds.remove(root.id);
                      } else {
                        _expandedRootCategoryIds.add(root.id);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        expanded
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.ink3,
                      ),
                    ),
                  ),
                _RoundedCheckbox(
                  key: Key('stats_filter_category_cb_${root.id}'),
                  value: checkboxValue,
                  tristate: children.isNotEmpty,
                  onChanged: (_) => toggleRoot(),
                ),
              ],
            ),
          ),
        ),
        if (expanded && children.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 58, right: 18, bottom: 6),
            child: Column(
              children: [
                for (final child in children)
                  InkWell(
                    key: Key('stats_filter_category_row_${child.id}'),
                    onTap: () => toggleChild(child),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          CashewCategoryIcon(
                            key: Key('stats_filter_category_icon_${child.id}'),
                            icon: child.icon,
                            name: child.name,
                            diameter: 26,
                            size: 14,
                            background: colors.surfaceMuted,
                            color: colors.ink2,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              child.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CashewTypography.body(color: colors.ink2),
                            ),
                          ),
                          _RoundedCheckbox(
                            key: Key('stats_filter_category_cb_${child.id}'),
                            value: _selectedCategoryIds.contains(child.id),
                            onChanged: (_) => toggleChild(child),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAccountDropdown(BuildContext context) {
    final colors = context.cashewColors;
    final accounts = widget.controller.accounts;
    return Column(
      children: [
        Divider(height: 1, color: colors.divider),
        for (var i = 0; i < accounts.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: 18,
              endIndent: 18,
              color: colors.divider,
            ),
          Builder(
            builder: (context) {
              final acc = accounts[i];
              final checked = _selectedAccountIds.contains(acc.id);
              void toggle() {
                setState(() {
                  if (checked) {
                    _selectedAccountIds.remove(acc.id);
                  } else {
                    _selectedAccountIds.add(acc.id);
                  }
                });
              }

              return InkWell(
                key: Key('stats_filter_account_row_${acc.id}'),
                onTap: toggle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      CashewAccountIcon(
                        iconKey: acc.iconKey,
                        subType: acc.subType,
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          acc.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CashewTypography.billTitle(color: colors.ink),
                        ),
                      ),
                      _RoundedCheckbox(
                        key: Key('stats_filter_account_cb_${acc.id}'),
                        value: checked,
                        onChanged: (_) => toggle(),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildLedgerRow(BuildContext context, LocalLedger ledger) {
    final colors = context.cashewColors;
    final checked = _selectedLedgerIds.contains(ledger.id);

    void toggle() {
      setState(() {
        if (checked) {
          _selectedLedgerIds.remove(ledger.id);
        } else {
          _selectedLedgerIds.add(ledger.id);
        }
      });
    }

    return InkWell(
      key: Key('stats_filter_ledger_row_${ledger.id}'),
      onTap: toggle,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              height: 44,
              child: CashewCoverArt(
                coverKey: ledger.coverKey,
                height: 44,
                borderRadius: 8,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ledger.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CashewTypography.billTitle(color: colors.ink),
                  ),
                  if (ledger.isInitial || ledger.hiddenAt != null) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ledger.isInitial
                            ? colors.incomeSoftBg
                            : colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        ledger.isInitial ? '初始账本' : '已隐藏',
                        style: CashewTypography.cjk(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: ledger.isInitial ? colors.income : colors.ink2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            _RoundedCheckbox(
              key: Key('stats_filter_ledger_cb_${ledger.id}'),
              value: checked,
              onChanged: (_) => toggle(),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Container(
      padding: padding,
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
      child: child,
    );
  }
}

class _DatePresetChip extends StatelessWidget {
  const _DatePresetChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? colors.brandSoftBg : colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: CashewTypography.cjk(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? colors.brandText : colors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomDateBox extends StatelessWidget {
  const _CustomDateBox({
    super.key,
    required this.value,
    required this.placeholder,
    required this.active,
    required this.onTap,
  });

  final String? value;
  final String placeholder;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? colors.brandSoftBg : colors.surfaceCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? colors.brandText : colors.borderSubtle,
          ),
        ),
        child: Text(
          value ?? placeholder,
          style: CashewTypography.numeric(
            fontSize: 13.5,
            fontWeight: value != null ? FontWeight.w500 : FontWeight.w400,
            color: active
                ? colors.brandText
                : (value != null ? colors.ink : colors.ink3),
          ),
        ),
      ),
    );
  }
}

class _RoundedCheckbox extends StatelessWidget {
  const _RoundedCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.tristate = false,
  });

  final bool? value;
  final ValueChanged<bool?> onChanged;
  final bool tristate;

  @override
  Widget build(BuildContext context) {
    final colors = context.cashewColors;
    return Checkbox(
      value: value,
      tristate: tristate,
      onChanged: onChanged,
      activeColor: colors.brandGradientStart,
      checkColor: Colors.white,
      side: BorderSide(color: colors.borderSubtle, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
